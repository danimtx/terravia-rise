-- 003_postgis_geospatial.sql
-- Columnas geography(4326), validación de Bolivia, índices GiST y vista place_nearest_stop

-- 1. Centro geográfico de cada ciudad
ALTER TABLE public.cities
  ADD COLUMN IF NOT EXISTS center geography(Point, 4326);

-- 2. Ubicación exacta de cada establecimiento + caja geográfica de Bolivia
ALTER TABLE public.places
  ADD COLUMN IF NOT EXISTS location geography(Point, 4326);

DO $$
BEGIN
  IF NOT EXISTS (
    SELECT 1 FROM pg_constraint
    WHERE conname = 'chk_places_bolivia_bbox'
      AND conrelid = 'public.places'::regclass
  ) THEN
    ALTER TABLE public.places
      ADD CONSTRAINT chk_places_bolivia_bbox CHECK (
        location IS NULL OR (
          ST_Y(location::geometry) BETWEEN -23.5 AND -9.5
          AND ST_X(location::geometry) BETWEEN -70.0 AND -57.0
        )
      );
  END IF;
END
$$;

-- 3. Punto de cabecera y polilínea vial de cada línea de trufi/micro
ALTER TABLE public.transport_lines
  ADD COLUMN IF NOT EXISTS origin_location geography(Point, 4326),
  ADD COLUMN IF NOT EXISTS path geography(LineString, 4326);

-- 4. Ubicación exacta de cada parada rural
ALTER TABLE public.transport_stops
  ADD COLUMN IF NOT EXISTS location geography(Point, 4326);

-- 5. Índices espaciales GiST para búsquedas por cercanía
CREATE INDEX IF NOT EXISTS idx_places_location_gist
  ON public.places USING GIST (location);

CREATE INDEX IF NOT EXISTS idx_transport_stops_location_gist
  ON public.transport_stops USING GIST (location);

CREATE INDEX IF NOT EXISTS idx_transport_lines_path_gist
  ON public.transport_lines USING GIST (path);

-- 6. Vista place_nearest_stop (concordancia matemática exacta con TravelTimeModel en C#)
CREATE OR REPLACE VIEW public.place_nearest_stop
WITH (security_invoker = true) AS
SELECT
  p.id AS place_id,
  nearest.stop_id,
  nearest.line_id,
  ROUND(nearest.distance_m)::integer AS distance_m,
  GREATEST(1, CEIL((nearest.distance_m * 1.3) / 75.0)::integer) AS walk_min
FROM public.places p
CROSS JOIN LATERAL (
  SELECT
    s.id AS stop_id,
    s.line_id,
    ST_Distance(p.location, s.location) AS distance_m
  FROM public.transport_stops s
  INNER JOIN public.transport_lines l ON l.id = s.line_id
  WHERE l.city_id = p.city_id
  ORDER BY p.location <-> s.location
  LIMIT 1
) nearest;
