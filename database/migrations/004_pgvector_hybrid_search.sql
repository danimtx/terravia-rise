-- 004_pgvector_hybrid_search.sql
-- Soporte vectorial 768 dims, índice HNSW coseno, RPC match_places_hybrid y función get_similar_places

ALTER TABLE public.places
  ADD COLUMN IF NOT EXISTS embedding vector(768),
  ADD COLUMN IF NOT EXISTS embedding_model text;

CREATE INDEX IF NOT EXISTS idx_places_embedding_hnsw
  ON public.places
  USING hnsw (embedding vector_cosine_ops);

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
      OR (ns.walk_min IS NOT NULL AND ns.walk_min <= p_max_walk_min)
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

CREATE OR REPLACE FUNCTION public.get_similar_places(
  p_place_id uuid,
  p_limit integer DEFAULT 5
)
RETURNS uuid[]
LANGUAGE sql
STABLE
SET search_path = public, extensions
AS $$
  WITH target AS (
    SELECT id, city_id, category, location, embedding
    FROM public.places
    WHERE id = p_place_id
  )
  SELECT COALESCE(array_agg(sub.id), '{}'::uuid[])
  FROM (
    SELECT p2.id
    FROM public.places p2
    CROSS JOIN target t
    WHERE p2.city_id = t.city_id
      AND p2.is_active = true
      AND p2.id <> t.id
    ORDER BY
      CASE
        WHEN t.embedding IS NOT NULL AND p2.embedding IS NOT NULL
          THEN (p2.embedding <=> t.embedding)
        ELSE
          (CASE WHEN p2.category = t.category THEN 0.0 ELSE 1.0 END)
      END ASC,
      ST_Distance(p2.location, t.location) ASC
    LIMIT p_limit
  ) sub;
$$;

REVOKE ALL ON FUNCTION public.get_similar_places(uuid, integer) FROM PUBLIC, anon, authenticated;
