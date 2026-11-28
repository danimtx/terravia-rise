-- 002_relational_tables.sql
-- Esquema relacional completo de TerraVia (P5 + P4): 8 tablas, funciones de cupo/agenda, vista institucional e índices

CREATE OR REPLACE FUNCTION public.set_updated_at()
RETURNS trigger
LANGUAGE plpgsql
SET search_path = public, extensions
AS $$
BEGIN
  NEW.updated_at = now();
  RETURN NEW;
END;
$$;

-- 1. Ciudades / regiones activas
CREATE TABLE IF NOT EXISTS public.cities (
  id text PRIMARY KEY CHECK (id ~ '^[a-z0-9-]+$'),
  name_es text NOT NULL,
  name_en text NOT NULL,
  default_zoom integer NOT NULL DEFAULT 11 CHECK (default_zoom BETWEEN 5 AND 18),
  timezone text NOT NULL DEFAULT 'America/La_Paz',
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now()
);

-- 2. Establecimientos, bodegas, fincas, comedores y miradores
CREATE TABLE IF NOT EXISTS public.places (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  city_id text NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  slug text NOT NULL UNIQUE CHECK (slug ~ '^[a-z0-9-]+$'),
  zone text NOT NULL CHECK (zone IN ('valle_concepcion','calamuchita','san_lorenzo','tomatitas','chocloca','santa_ana','centro','samaipata')),
  name_es text NOT NULL,
  name_en text NOT NULL,
  category text NOT NULL CHECK (category IN ('winery','farm','restaurant','viewpoint','lodging','experience')),
  scale text NOT NULL CHECK (scale IN ('industrial','artisanal','family','community')),
  max_capacity integer NOT NULL DEFAULT 15 CHECK (max_capacity BETWEEN 2 AND 200),
  description_es text NOT NULL,
  description_en text NOT NULL,
  tags text[] NOT NULL DEFAULT '{}',
  price_per_person_centavos integer NOT NULL CHECK (price_per_person_centavos BETWEEN 0 AND 200000),
  avg_visit_min integer NOT NULL CHECK (avg_visit_min BETWEEN 15 AND 300),
  opening_hours jsonb NOT NULL,
  accepts_reservations boolean NOT NULL DEFAULT true,
  producer_link_code text UNIQUE,
  producer_telegram_chat_id bigint NULL,
  source text NOT NULL,
  source_url text NULL,
  is_active boolean NOT NULL DEFAULT true,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_places_updated_at ON public.places;
CREATE TRIGGER trg_places_updated_at
  BEFORE UPDATE ON public.places
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 3. Líneas rurales de trufis / micros
CREATE TABLE IF NOT EXISTS public.transport_lines (
  id text PRIMARY KEY CHECK (id ~ '^[a-z0-9-]+$'),
  city_id text NOT NULL REFERENCES public.cities(id) ON DELETE RESTRICT,
  name_es text NOT NULL,
  name_en text NOT NULL,
  origin_name text NOT NULL,
  fare_centavos integer NOT NULL CHECK (fare_centavos BETWEEN 50 AND 50000),
  frequency_min integer NOT NULL CHECK (frequency_min BETWEEN 5 AND 180),
  first_departure time NOT NULL,
  last_departure time NOT NULL,
  last_return_departure time NOT NULL,
  avg_duration_min integer NOT NULL CHECK (avg_duration_min BETWEEN 5 AND 240),
  source text NOT NULL
);

-- 4. Paradas secuenciales de cada línea
CREATE TABLE IF NOT EXISTS public.transport_stops (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  line_id text NOT NULL REFERENCES public.transport_lines(id) ON DELETE CASCADE,
  name text NOT NULL,
  sequence integer NOT NULL CHECK (sequence >= 1),
  minutes_from_origin integer NOT NULL CHECK (minutes_from_origin >= 0),
  UNIQUE (line_id, sequence)
);

-- 5. Itinerarios generados
CREATE TABLE IF NOT EXISTS public.itineraries (
  id uuid PRIMARY KEY,
  client_session_id uuid NULL,
  auth_user_id uuid NULL,
  city_id text NOT NULL REFERENCES public.cities(id),
  engine text NOT NULL CHECK (engine IN ('ai','baseline','ai_fallback_baseline')),
  party_size integer NOT NULL DEFAULT 2 CHECK (party_size BETWEEN 1 AND 60),
  group_type text NOT NULL DEFAULT 'independent' CHECK (group_type IN ('independent','delegation','operator')),
  origin_region text NOT NULL DEFAULT 'tarija' CHECK (origin_region IN ('tarija','santa_cruz','la_paz','cochabamba','chuquisaca','oruro_potosi','beni_pando','international')),
  replan_count integer NOT NULL DEFAULT 0 CHECK (replan_count >= 0),
  request jsonb NOT NULL,
  response jsonb NOT NULL,
  total_latency_ms integer NOT NULL CHECK (total_latency_ms >= 0),
  llm_latency_ms integer NOT NULL DEFAULT 0 CHECK (llm_latency_ms >= 0),
  prompt_tokens integer NOT NULL DEFAULT 0 CHECK (prompt_tokens >= 0),
  output_tokens integer NOT NULL DEFAULT 0 CHECK (output_tokens >= 0),
  estimated_cost_usd_micros integer NOT NULL DEFAULT 0 CHECK (estimated_cost_usd_micros >= 0),
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_itineraries_updated_at ON public.itineraries;
CREATE TRIGGER trg_itineraries_updated_at
  BEFORE UPDATE ON public.itineraries
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 6. Registro unificado de reservas, control de cupos y agenda del anfitrión
CREATE TABLE IF NOT EXISTS public.reservations (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  itinerary_id uuid NULL REFERENCES public.itineraries(id) ON DELETE SET NULL,
  stop_order integer NULL CHECK (stop_order IS NULL OR stop_order >= 1),
  place_id uuid NOT NULL REFERENCES public.places(id) ON DELETE RESTRICT,
  client_session_id uuid NOT NULL,
  auth_user_id uuid NULL,
  visit_date date NOT NULL,
  arrival_time time NOT NULL,
  departure_time time NOT NULL CHECK (departure_time > arrival_time),
  party_size integer NOT NULL CHECK (party_size BETWEEN 1 AND 60),
  subgroup_label text NULL CHECK (subgroup_label IS NULL OR subgroup_label IN ('A','B')),
  group_type text NOT NULL DEFAULT 'independent' CHECK (group_type IN ('independent','delegation','operator')),
  origin_region text NOT NULL DEFAULT 'tarija' CHECK (origin_region IN ('tarija','santa_cruz','la_paz','cochabamba','chuquisaca','oruro_potosi','beni_pando','international')),
  tourist_language text NOT NULL CHECK (tourist_language IN ('es','en')),
  note text NULL CHECK (char_length(note) <= 140),
  status text NOT NULL DEFAULT 'pending' CHECK (status IN ('pending','confirmed','rejected','cancelled','expired')),
  replaced_by_place_id uuid NULL REFERENCES public.places(id) ON DELETE SET NULL,
  is_seed_history boolean NOT NULL DEFAULT false,
  telegram_message_id bigint NULL,
  producer_responded_at timestamptz NULL,
  created_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now()
);

DROP TRIGGER IF EXISTS trg_reservations_updated_at ON public.reservations;
CREATE TRIGGER trg_reservations_updated_at
  BEFORE UPDATE ON public.reservations
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- 7. Borradores privados de novedades diarias por Telegram (antes de confirmar)
CREATE TABLE IF NOT EXISTS public.place_daily_drafts (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  place_id uuid NOT NULL REFERENCES public.places(id) ON DELETE CASCADE,
  city_id text NOT NULL REFERENCES public.cities(id),
  valid_date date NOT NULL,
  is_open_today boolean NOT NULL,
  capacity_override integer NULL CHECK (capacity_override IS NULL OR capacity_override BETWEEN 1 AND 200),
  special_es text NULL CHECK (char_length(special_es) <= 140),
  special_en text NULL CHECK (char_length(special_en) <= 140),
  price_centavos integer NULL CHECK (price_centavos >= 0),
  available_until time NULL,
  source text NOT NULL CHECK (source IN ('telegram_text','telegram_voice')),
  raw_transcript text NOT NULL,
  status text NOT NULL DEFAULT 'draft' CHECK (status IN ('draft','published','discarded')),
  created_at timestamptz NOT NULL DEFAULT now(),
  decided_at timestamptz NULL
);

-- 8. Tablero público en vivo de novedades y cupos del día (100% confirmadas)
CREATE TABLE IF NOT EXISTS public.place_daily_updates (
  id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
  place_id uuid NOT NULL REFERENCES public.places(id) ON DELETE CASCADE,
  city_id text NOT NULL REFERENCES public.cities(id),
  valid_date date NOT NULL,
  is_open_today boolean NOT NULL,
  capacity_override integer NULL CHECK (capacity_override IS NULL OR capacity_override BETWEEN 1 AND 200),
  special_es text NULL CHECK (char_length(special_es) <= 140),
  special_en text NULL CHECK (char_length(special_en) <= 140),
  price_centavos integer NULL CHECK (price_centavos >= 0),
  available_until time NULL,
  source text NOT NULL CHECK (source IN ('telegram_text','telegram_voice')),
  published_at timestamptz NOT NULL DEFAULT now(),
  updated_at timestamptz NOT NULL DEFAULT now(),
  UNIQUE (place_id, valid_date)
);

DROP TRIGGER IF EXISTS trg_place_daily_updates_updated_at ON public.place_daily_updates;
CREATE TRIGGER trg_place_daily_updates_updated_at
  BEFORE UPDATE ON public.place_daily_updates
  FOR EACH ROW
  EXECUTE FUNCTION public.set_updated_at();

-- Función 1: Personas ya ocupando una franja horaria por solapamiento
CREATE OR REPLACE FUNCTION public.get_place_occupied_spots(
  p_place_id uuid,
  p_visit_date date,
  p_arrival time,
  p_departure time
)
RETURNS integer
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT COALESCE(SUM(r.party_size), 0)::integer
  FROM public.reservations r
  WHERE r.place_id = p_place_id
    AND r.visit_date = p_visit_date
    AND r.status IN ('pending', 'confirmed')
    AND r.arrival_time < p_departure
    AND r.departure_time > p_arrival;
$$;

REVOKE ALL ON FUNCTION public.get_place_occupied_spots(uuid, date, time, time) FROM PUBLIC, anon, authenticated;

-- Función 2: Agenda consolidada del productor para Telegram
CREATE OR REPLACE FUNCTION public.get_producer_agenda(
  p_place_id uuid,
  p_from_date date,
  p_days integer DEFAULT 7
)
RETURNS TABLE (
  reservation_id uuid,
  visit_date date,
  arrival_time time,
  departure_time time,
  party_size integer,
  subgroup_label text,
  group_type text,
  origin_region text,
  tourist_language text,
  status text,
  note text,
  effective_max_capacity integer,
  occupied_in_slot integer,
  remaining_in_slot integer
)
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  SELECT
    r.id AS reservation_id,
    r.visit_date,
    r.arrival_time,
    r.departure_time,
    r.party_size,
    r.subgroup_label,
    r.group_type,
    r.origin_region,
    r.tourist_language,
    r.status,
    r.note,
    COALESCE(du.capacity_override, p.max_capacity) AS effective_max_capacity,
    public.get_place_occupied_spots(r.place_id, r.visit_date, r.arrival_time, r.departure_time) AS occupied_in_slot,
    GREATEST(
      0,
      COALESCE(du.capacity_override, p.max_capacity)
      - public.get_place_occupied_spots(r.place_id, r.visit_date, r.arrival_time, r.departure_time)
    ) AS remaining_in_slot
  FROM public.reservations r
  INNER JOIN public.places p ON p.id = r.place_id
  LEFT JOIN public.place_daily_updates du
    ON du.place_id = p.id AND du.valid_date = r.visit_date
  WHERE r.place_id = p_place_id
    AND r.visit_date BETWEEN p_from_date AND (p_from_date + GREATEST(0, p_days - 1))
    AND r.status IN ('confirmed', 'pending')
  ORDER BY r.visit_date ASC, r.arrival_time ASC;
$$;

REVOKE ALL ON FUNCTION public.get_producer_agenda(uuid, date, integer) FROM PUBLIC, anon, authenticated;

-- Vista institucional anónima (security_invoker = true para Postgres 17)
CREATE OR REPLACE VIEW public.v_institutional_tourism_stats
WITH (security_invoker = true) AS
SELECT
  p.city_id,
  p.id AS place_id,
  p.name_es AS place_name_es,
  p.name_en AS place_name_en,
  p.zone,
  p.category,
  p.scale,
  r.visit_date,
  r.origin_region,
  r.group_type,
  r.status,
  COUNT(r.id)::integer AS reservation_count,
  COALESCE(SUM(r.party_size), 0)::integer AS total_visitors
FROM public.reservations r
INNER JOIN public.places p ON p.id = r.place_id
WHERE r.status IN ('confirmed', 'pending')
GROUP BY
  p.city_id, p.id, p.name_es, p.name_en, p.zone, p.category, p.scale,
  r.visit_date, r.origin_region, r.group_type, r.status;

-- Índices relacionales y de llaves foráneas
CREATE INDEX IF NOT EXISTS idx_places_city_active
  ON public.places (city_id, is_active);

CREATE INDEX IF NOT EXISTS idx_places_city_zone
  ON public.places (city_id, zone)
  WHERE is_active = true;

CREATE INDEX IF NOT EXISTS idx_places_telegram_chat
  ON public.places (producer_telegram_chat_id)
  WHERE producer_telegram_chat_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_transport_lines_city
  ON public.transport_lines (city_id);

CREATE INDEX IF NOT EXISTS idx_transport_stops_line_seq
  ON public.transport_stops (line_id, sequence);

CREATE INDEX IF NOT EXISTS idx_itineraries_city
  ON public.itineraries (city_id);

CREATE INDEX IF NOT EXISTS idx_itineraries_auth_user
  ON public.itineraries (auth_user_id)
  WHERE auth_user_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reservations_place_slot
  ON public.reservations (place_id, visit_date, arrival_time, departure_time)
  WHERE status IN ('pending', 'confirmed');

CREATE INDEX IF NOT EXISTS idx_reservations_itinerary
  ON public.reservations (itinerary_id, stop_order)
  WHERE itinerary_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reservations_session
  ON public.reservations (client_session_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_reservations_pending_exp
  ON public.reservations (created_at)
  WHERE status = 'pending';

CREATE INDEX IF NOT EXISTS idx_reservations_auth_user
  ON public.reservations (auth_user_id)
  WHERE auth_user_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_reservations_replaced_by
  ON public.reservations (replaced_by_place_id)
  WHERE replaced_by_place_id IS NOT NULL;

CREATE INDEX IF NOT EXISTS idx_daily_drafts_place_date
  ON public.place_daily_drafts (place_id, valid_date);

CREATE INDEX IF NOT EXISTS idx_daily_drafts_city
  ON public.place_daily_drafts (city_id);

CREATE INDEX IF NOT EXISTS idx_daily_updates_city_date
  ON public.place_daily_updates (city_id, valid_date);
