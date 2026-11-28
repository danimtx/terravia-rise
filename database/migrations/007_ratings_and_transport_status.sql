-- 007_ratings_and_transport_status.sql
-- Aditivo e idempotente: reputación verificada (estrellas), conteo de visitas y alertas de paro en transporte

-- 1. Columnas de reputación en places
ALTER TABLE public.places
  ADD COLUMN IF NOT EXISTS rating_avg double precision NOT NULL DEFAULT 4.8 CHECK (rating_avg BETWEEN 1.0 AND 5.0),
  ADD COLUMN IF NOT EXISTS rating_count integer NOT NULL DEFAULT 0 CHECK (rating_count >= 0);

-- 2. Columnas de estado operativo en transport_lines (paros / bloqueos)
ALTER TABLE public.transport_lines
  ADD COLUMN IF NOT EXISTS service_status text NOT NULL DEFAULT 'normal' CHECK (service_status IN ('normal', 'suspended')),
  ADD COLUMN IF NOT EXISTS status_message_es text NULL CHECK (char_length(status_message_es) <= 160),
  ADD COLUMN IF NOT EXISTS status_message_en text NULL CHECK (char_length(status_message_en) <= 160);

-- 3. Tabla de calificaciones verificadas (1 por reserva confirmada)
CREATE TABLE IF NOT EXISTS public.place_ratings (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  place_id uuid NOT NULL REFERENCES public.places(id) ON DELETE CASCADE,
  reservation_id uuid NULL UNIQUE REFERENCES public.reservations(id) ON DELETE CASCADE,
  client_session_id uuid NOT NULL,
  stars integer NOT NULL CHECK (stars BETWEEN 1 AND 5),
  comment text NULL CHECK (char_length(comment) <= 160),
  is_seed boolean NOT NULL DEFAULT false,
  created_at timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_place_ratings_place
  ON public.place_ratings (place_id);

-- Seguridad RLS para place_ratings (solo lectura pública, escritura exclusiva del Backend)
REVOKE INSERT, UPDATE, DELETE, TRUNCATE ON public.place_ratings FROM anon, authenticated;
GRANT SELECT ON public.place_ratings TO anon, authenticated;
ALTER TABLE public.place_ratings ENABLE ROW LEVEL SECURITY;

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_policies
    WHERE schemaname = 'public' AND tablename = 'place_ratings' AND policyname = 'place_ratings_select_public'
  ) THEN
    CREATE POLICY place_ratings_select_public ON public.place_ratings
      FOR SELECT TO anon, authenticated
      USING (true);
  END IF;
END
$$;

-- 4. Función y trigger para mantener sincronizados rating_avg y rating_count en places
CREATE OR REPLACE FUNCTION public.refresh_place_rating_summary(p_place_id uuid)
RETURNS void
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
DECLARE
  v_cnt integer;
  v_avg double precision;
BEGIN
  SELECT COUNT(*)::integer, ROUND(AVG(stars)::numeric, 1)::double precision
  INTO v_cnt, v_avg
  FROM public.place_ratings
  WHERE place_id = p_place_id;

  IF v_cnt > 0 THEN
    UPDATE public.places
    SET rating_count = v_cnt,
        rating_avg = v_avg
    WHERE id = p_place_id;
  ELSE
    UPDATE public.places
    SET rating_count = 0,
        rating_avg = 4.8
    WHERE id = p_place_id;
  END IF;
END;
$$;

REVOKE ALL ON FUNCTION public.refresh_place_rating_summary(uuid) FROM PUBLIC, anon, authenticated;

CREATE OR REPLACE FUNCTION public.trg_fn_sync_place_ratings()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  IF TG_OP = 'DELETE' THEN
    PERFORM public.refresh_place_rating_summary(OLD.place_id);
    RETURN OLD;
  ELSE
    PERFORM public.refresh_place_rating_summary(NEW.place_id);
    RETURN NEW;
  END IF;
END;
$$;

CREATE OR REPLACE TRIGGER trg_sync_place_ratings
  AFTER INSERT OR UPDATE OR DELETE ON public.place_ratings
  FOR EACH ROW
  EXECUTE FUNCTION public.trg_fn_sync_place_ratings();

-- 5. Vista de visitantes confirmados por establecimiento ("Visitado por X personas")
CREATE OR REPLACE VIEW public.place_visit_counts
WITH (security_invoker = true) AS
SELECT
  p.id AS place_id,
  COALESCE(SUM(r.party_size) FILTER (WHERE r.status = 'confirmed'), 0)::integer AS confirmed_visitors_count
FROM public.places p
LEFT JOIN public.reservations r ON r.place_id = p.id
GROUP BY p.id;

GRANT SELECT ON public.place_visit_counts TO anon, authenticated;

-- 6. Actualizar match_places_hybrid para respetar paros/bloqueos en modo 'transit'
CREATE OR REPLACE FUNCTION public.match_places_hybrid(
  p_city_id text,
  p_query_embedding vector(768),
  p_max_price_pp_centavos integer,
  p_mobility text,
  p_min_unit_capacity integer DEFAULT 1,
  p_max_walk_min integer DEFAULT 20,
  p_limit integer DEFAULT 28,
  p_visit_date date DEFAULT NULL
)
RETURNS TABLE (
  place_id uuid,
  zone text,
  max_capacity integer,
  semantic_score double precision,
  walk_min integer,
  line_id text,
  stop_id uuid
)
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT
    p.id AS place_id,
    p.zone,
    COALESCE(du.capacity_override, p.max_capacity) AS max_capacity,
    CASE
      WHEN p_query_embedding IS NULL OR p.embedding IS NULL THEN 0.5::double precision
      ELSE GREATEST(0.0, LEAST(1.0, 1.0 - (p.embedding <=> p_query_embedding)))::double precision
    END AS semantic_score,
    ns.walk_min,
    ns.line_id,
    ns.stop_id
  FROM public.places p
  LEFT JOIN public.place_nearest_stop ns ON ns.place_id = p.id
  LEFT JOIN public.transport_lines tl ON tl.id = ns.line_id
  LEFT JOIN public.place_daily_updates du
    ON p_visit_date IS NOT NULL
   AND du.place_id = p.id
   AND du.valid_date = p_visit_date
  WHERE p.city_id = p_city_id
    AND p.is_active = true
    AND COALESCE(du.is_open_today, true) = true
    AND COALESCE(du.price_centavos, p.price_per_person_centavos) <= p_max_price_pp_centavos
    AND COALESCE(du.capacity_override, p.max_capacity) >= p_min_unit_capacity
    AND (
      p_mobility <> 'transit'
      OR (
        ns.walk_min IS NOT NULL
        AND ns.walk_min <= p_max_walk_min
        AND COALESCE(tl.service_status, 'normal') = 'normal'
      )
    )
  ORDER BY
    CASE
      WHEN p_query_embedding IS NULL OR p.embedding IS NULL THEN 0.5
      ELSE (p.embedding <=> p_query_embedding)
    END ASC,
    COALESCE(du.price_centavos, p.price_per_person_centavos) ASC
  LIMIT p_limit;
$$;

REVOKE ALL ON FUNCTION public.match_places_hybrid(text, vector, integer, text, integer, integer, integer, date) FROM PUBLIC, anon, authenticated;

-- 7. Actualizar reset_demo_state para restaurar líneas en paro y limpiar calificaciones de prueba
CREATE OR REPLACE FUNCTION public.reset_demo_state(
  p_clear_itineraries boolean DEFAULT false
)
RETURNS TABLE (
  deleted_reservations integer,
  deleted_daily_updates integer,
  deleted_daily_drafts integer,
  deleted_itineraries integer,
  preserved_linked_producers integer,
  preserved_seed_visits integer
)
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public, extensions
AS $$
DECLARE
  v_res integer := 0;
  v_upd integer := 0;
  v_drf integer := 0;
  v_iti integer := 0;
  v_lnk integer := 0;
  v_his integer := 0;
BEGIN
  DELETE FROM public.place_ratings WHERE is_seed = false;

  DELETE FROM public.reservations WHERE is_seed_history = false;
  GET DIAGNOSTICS v_res = ROW_COUNT;

  DELETE FROM public.place_daily_updates WHERE true;
  GET DIAGNOSTICS v_upd = ROW_COUNT;

  DELETE FROM public.place_daily_drafts WHERE true;
  GET DIAGNOSTICS v_drf = ROW_COUNT;

  UPDATE public.transport_lines
  SET service_status = 'normal',
      status_message_es = NULL,
      status_message_en = NULL
  WHERE service_status <> 'normal';

  IF p_clear_itineraries THEN
    DELETE FROM public.itineraries WHERE true;
    GET DIAGNOSTICS v_iti = ROW_COUNT;
  END IF;

  SELECT count(*)::integer INTO v_lnk
  FROM public.places
  WHERE producer_telegram_chat_id IS NOT NULL;

  SELECT count(*)::integer INTO v_his
  FROM public.reservations
  WHERE is_seed_history = true;

  RETURN QUERY SELECT v_res, v_upd, v_drf, v_iti, v_lnk, v_his;
END;
$$;

REVOKE ALL ON FUNCTION public.reset_demo_state(boolean) FROM PUBLIC, anon, authenticated;
