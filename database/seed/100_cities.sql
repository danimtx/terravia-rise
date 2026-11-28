-- 100_cities.sql
-- Ciudades activas (Tarija T0 y Santa Cruz - Samaipata T1)

INSERT INTO public.cities (
  id, name_es, name_en, center, default_zoom, timezone, is_active
)
VALUES
  (
    'tarija',
    'Tarija — Valle Central',
    'Tarija — Central Valley',
    ST_SetSRID(ST_MakePoint(-64.7296, -21.5355), 4326)::geography,
    11,
    'America/La_Paz',
    true
  ),
  (
    'santa-cruz',
    'Santa Cruz — Samaipata',
    'Santa Cruz — Samaipata',
    ST_SetSRID(ST_MakePoint(-63.8755, -18.1795), 4326)::geography,
    12,
    'America/La_Paz',
    true
  )
ON CONFLICT (id) DO UPDATE SET
  name_es = EXCLUDED.name_es,
  name_en = EXCLUDED.name_en,
  center = EXCLUDED.center,
  default_zoom = EXCLUDED.default_zoom,
  timezone = EXCLUDED.timezone,
  is_active = EXCLUDED.is_active;
