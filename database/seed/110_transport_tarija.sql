-- 110_transport_tarija.sql
-- 4 corredores reales de trufis/micros rurales del Valle Central de Tarija + paradas secuenciales alineadas a Ruta 45

INSERT INTO public.transport_lines (
  id, city_id, name_es, name_en, origin_name, origin_location,
  fare_centavos, frequency_min, first_departure, last_departure, last_return_departure,
  avg_duration_min, path, source
)
VALUES
  (
    'tja-concepcion',
    'tarija',
    'Trufi Valle de la Concepción (Ruta 45)',
    'Valle de la Concepción Shared Taxi (Route 45)',
    'Parada al Chaco / Mercado Campesino',
    ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography,
    700,
    20,
    '06:30'::time,
    '18:00'::time,
    '18:30'::time,
    35,
    ST_SetSRID(ST_MakeLine(ARRAY[
      ST_MakePoint(-64.7235, -21.5290),
      ST_MakePoint(-64.7005, -21.5630),
      ST_MakePoint(-64.6820, -21.5880),
      ST_MakePoint(-64.6380, -21.6265),
      ST_MakePoint(-64.6415, -21.6415),
      ST_MakePoint(-64.6455, -21.6960)
    ]), 4326)::geography,
    'Relevamiento Sindicato Trufis Uriondo / Ruta 45 La Pintada - San Isidro'
  ),
  (
    'tja-calamuchita',
    'tarija',
    'Trufi Calamuchita — La Compañía',
    'Calamuchita — La Compañía Shared Taxi',
    'Parada al Chaco / Mercado Campesino',
    ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography,
    800,
    30,
    '07:00'::time,
    '17:30'::time,
    '18:00'::time,
    45,
    ST_SetSRID(ST_MakeLine(ARRAY[
      ST_MakePoint(-64.7235, -21.5290),
      ST_MakePoint(-64.7005, -21.5630),
      ST_MakePoint(-64.6560, -21.6760),
      ST_MakePoint(-64.6455, -21.6960)
    ]), 4326)::geography,
    'Relevamiento Sindicato Trufis Calamuchita — Uriondo'
  ),
  (
    'tja-san-lorenzo',
    'tarija',
    'Trufi Tomatitas — San Lorenzo',
    'Tomatitas — San Lorenzo Shared Taxi',
    'Parada del Norte / Puente San Martín',
    ST_SetSRID(ST_MakePoint(-64.7385, -21.5295), 4326)::geography,
    500,
    15,
    '06:00'::time,
    '19:00'::time,
    '19:30'::time,
    25,
    ST_SetSRID(ST_MakeLine(ARRAY[
      ST_MakePoint(-64.7385, -21.5295),
      ST_MakePoint(-64.7650, -21.4840),
      ST_MakePoint(-64.7560, -21.4560),
      ST_MakePoint(-64.7490, -21.4180),
      ST_MakePoint(-64.7720, -21.3960)
    ]), 4326)::geography,
    'Relevamiento Transporte Rural Zona Norte — San Lorenzo'
  ),
  (
    'tja-chocloca',
    'tarija',
    'Micro Rural Chocloca — Juntas',
    'Chocloca — Juntas Rural Bus',
    'Parada al Chaco / Mercado Campesino',
    ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography,
    1000,
    40,
    '07:00'::time,
    '17:00'::time,
    '17:45'::time,
    55,
    ST_SetSRID(ST_MakeLine(ARRAY[
      ST_MakePoint(-64.7235, -21.5290),
      ST_MakePoint(-64.6455, -21.6960),
      ST_MakePoint(-64.6720, -21.7240),
      ST_MakePoint(-64.6960, -21.7510)
    ]), 4326)::geography,
    'Relevamiento Transporte Interprovincial Chocloca — Avilés'
  )
ON CONFLICT (id) DO UPDATE SET
  city_id = EXCLUDED.city_id,
  name_es = EXCLUDED.name_es,
  name_en = EXCLUDED.name_en,
  origin_name = EXCLUDED.origin_name,
  origin_location = EXCLUDED.origin_location,
  fare_centavos = EXCLUDED.fare_centavos,
  frequency_min = EXCLUDED.frequency_min,
  first_departure = EXCLUDED.first_departure,
  last_departure = EXCLUDED.last_departure,
  last_return_departure = EXCLUDED.last_return_departure,
  avg_duration_min = EXCLUDED.avg_duration_min,
  path = EXCLUDED.path,
  source = EXCLUDED.source;

-- Paradas secuenciales (idempotentes por UNIQUE (line_id, sequence))
INSERT INTO public.transport_stops (line_id, name, sequence, minutes_from_origin, location)
VALUES
  -- tja-concepcion (incluye La Pintada y San Isidro/Ancón sobre Ruta 45)
  ('tja-concepcion', 'Parada al Chaco (Mercado Campesino)', 1, 0,  ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography),
  ('tja-concepcion', 'El Portillo',                         2, 8,  ST_SetSRID(ST_MakePoint(-64.7005, -21.5630), 4326)::geography),
  ('tja-concepcion', 'Cruce Santa Ana',                     3, 14, ST_SetSRID(ST_MakePoint(-64.6820, -21.5880), 4326)::geography),
  ('tja-concepcion', 'La Pintada (Ruta 45)',                4, 20, ST_SetSRID(ST_MakePoint(-64.6380, -21.6265), 4326)::geography),
  ('tja-concepcion', 'Cruce San Isidro / Ancón (Ruta 45)',  5, 24, ST_SetSRID(ST_MakePoint(-64.6415, -21.6415), 4326)::geography),
  ('tja-concepcion', 'Plaza Valle de la Concepción',        6, 35, ST_SetSRID(ST_MakePoint(-64.6455, -21.6960), 4326)::geography),

  -- tja-calamuchita
  ('tja-calamuchita', 'Parada al Chaco (Mercado Campesino)', 1, 0,  ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography),
  ('tja-calamuchita', 'El Portillo',                         2, 10, ST_SetSRID(ST_MakePoint(-64.7005, -21.5630), 4326)::geography),
  ('tja-calamuchita', 'Calamuchita / La Compañía',           3, 35, ST_SetSRID(ST_MakePoint(-64.6560, -21.6760), 4326)::geography),
  ('tja-calamuchita', 'Plaza Valle de la Concepción',        4, 45, ST_SetSRID(ST_MakePoint(-64.6455, -21.6960), 4326)::geography),

  -- tja-san-lorenzo
  ('tja-san-lorenzo', 'Puente San Martín (Loma de San Juan)', 1, 0,  ST_SetSRID(ST_MakePoint(-64.7385, -21.5295), 4326)::geography),
  ('tja-san-lorenzo', 'Balneario Tomatitas',                  2, 10, ST_SetSRID(ST_MakePoint(-64.7650, -21.4840), 4326)::geography),
  ('tja-san-lorenzo', 'Rancho Norte',                         3, 16, ST_SetSRID(ST_MakePoint(-64.7560, -21.4560), 4326)::geography),
  ('tja-san-lorenzo', 'Plaza San Lorenzo',                    4, 22, ST_SetSRID(ST_MakePoint(-64.7490, -21.4180), 4326)::geography),
  ('tja-san-lorenzo', 'Lajas',                                5, 28, ST_SetSRID(ST_MakePoint(-64.7720, -21.3960), 4326)::geography),

  -- tja-chocloca
  ('tja-chocloca', 'Parada al Chaco (Mercado Campesino)', 1, 0,  ST_SetSRID(ST_MakePoint(-64.7235, -21.5290), 4326)::geography),
  ('tja-chocloca', 'Plaza Valle de la Concepción',        2, 32, ST_SetSRID(ST_MakePoint(-64.6455, -21.6960), 4326)::geography),
  ('tja-chocloca', 'Cruce Juntas',                        3, 44, ST_SetSRID(ST_MakePoint(-64.6720, -21.7240), 4326)::geography),
  ('tja-chocloca', 'Chocloca Centro',                     4, 55, ST_SetSRID(ST_MakePoint(-64.6960, -21.7510), 4326)::geography)
ON CONFLICT (line_id, sequence) DO UPDATE SET
  name = EXCLUDED.name,
  minutes_from_origin = EXCLUDED.minutes_from_origin,
  location = EXCLUDED.location;
