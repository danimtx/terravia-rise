-- 130_places_santacruz.sql
-- Muestra multiciudad (T1): 1 línea de transporte scz-samaipata + 5 lugares en Santa Cruz — Samaipata

INSERT INTO public.transport_lines (
  id, city_id, name_es, name_en, origin_name, origin_location,
  fare_centavos, frequency_min, first_departure, last_departure, last_return_departure,
  avg_duration_min, path, source
)
VALUES
  (
    'scz-samaipata',
    'santa-cruz',
    'Trufi Ex-Terminal — Samaipata',
    'Samaipata Shared Taxi Corridor',
    'Parada Ex-Terminal / Av. Grigotá',
    ST_SetSRID(ST_MakePoint(-63.1850, -17.7950), 4326)::geography,
    3000,
    30,
    '06:00'::time,
    '18:00'::time,
    '18:30'::time,
    135,
    ST_SetSRID(ST_MakeLine(ARRAY[
      ST_MakePoint(-63.1850, -17.7950),
      ST_MakePoint(-63.5120, -18.1650),
      ST_MakePoint(-63.7320, -18.1870),
      ST_MakePoint(-63.8755, -18.1795)
    ]), 4326)::geography,
    'Relevamiento Sindicato de Trufis Samaipata — Valles Cruceños'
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

INSERT INTO public.transport_stops (line_id, name, sequence, minutes_from_origin, location)
VALUES
  ('scz-samaipata', 'Parada Ex-Terminal (Av. Grigotá)', 1, 0,   ST_SetSRID(ST_MakePoint(-63.1850, -17.7950), 4326)::geography),
  ('scz-samaipata', 'La Angostura',                     2, 55,  ST_SetSRID(ST_MakePoint(-63.5120, -18.1650), 4326)::geography),
  ('scz-samaipata', 'Cuevas',                           3, 95,  ST_SetSRID(ST_MakePoint(-63.7320, -18.1870), 4326)::geography),
  ('scz-samaipata', 'Plaza Principal de Samaipata',     4, 135, ST_SetSRID(ST_MakePoint(-63.8755, -18.1795), 4326)::geography)
ON CONFLICT (line_id, sequence) DO UPDATE SET
  name = EXCLUDED.name,
  minutes_from_origin = EXCLUDED.minutes_from_origin,
  location = EXCLUDED.location;

INSERT INTO public.places (
  city_id, slug, zone, name_es, name_en, category, scale, max_capacity,
  description_es, description_en, tags, location,
  price_per_person_centavos, avg_visit_min, opening_hours,
  accepts_reservations, producer_link_code, source, source_url, is_active
)
VALUES
  (
    'santa-cruz', 'vinedo-el-fuerte-samaipata', 'samaipata',
    'Viñedo Familiar Tierra Alta Samaipata', 'Tierra Alta Family Vineyard — Samaipata',
    'winery', 'family', 14,
    'Viñedo familiar de valles cruceños en Samaipata con cata de Sauvignon Blanc de altura y vinos artesanales entre neblina de montaña.',
    'Family-run vineyard in the Samaipata valleys offering high-altitude Sauvignon Blanc and artisanal mountain wine tastings.',
    ARRAY['vino_patero','familiar','degustacion','altura','artesanal'],
    ST_SetSRID(ST_MakePoint(-63.8735, -18.1780), 4326)::geography,
    4500, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'SCZ-TIERRAALTA-01', 'Relevamiento Turístico Valles Cruceños', NULL, true
  ),
  (
    'santa-cruz', 'bodega-altura-1750-samaipata', 'samaipata',
    'Bodega Artesanal Altura 1750', 'Altura 1750 Artisanal Winery',
    'winery', 'artisanal', 16,
    'Bodega artesanal a 1.750 m s. n. m. en Samaipata con recorrido por viñas en terraza y degustación maridada con quesos del valle.',
    'Artisanal winery at 1,750 m elevation in Samaipata offering terraced vineyard tours and wine-and-cheese flights.',
    ARRAY['artesanal','degustacion','altura','familiar','queso_de_cabra'],
    ST_SetSRID(ST_MakePoint(-63.8780, -18.1810), 4326)::geography,
    5000, 65,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'SCZ-ALTURA1750-02', 'Relevamiento Turístico Valles Cruceños', NULL, true
  ),
  (
    'santa-cruz', 'finca-cafe-organico-samaipata', 'samaipata',
    'Finca de Café Orgánico y Miel Las Nubes', 'Las Nubes Organic Coffee & Honey Farm',
    'farm', 'family', 20,
    'Finca cafetalera familiar en laderas húmedas de Samaipata; cosecha, tueste artesanal en comal y degustación de café de especialidad.',
    'Family coffee farm in Samaipata''s cloud-forest foothills featuring harvesting walks, traditional roasting and specialty coffee tastings.',
    ARRAY['organico','cafe','miel','familiar','artesanal'],
    ST_SetSRID(ST_MakePoint(-63.8745, -18.1825), 4326)::geography,
    3500, 60,
    '{"mon":[["08:30","17:30"]],"tue":[["08:30","17:30"]],"wed":[["08:30","17:30"]],"thu":[["08:30","17:30"]],"fri":[["08:30","17:30"]],"sat":[["08:30","18:00"]],"sun":[["09:00","17:30"]]}'::jsonb,
    true, 'SCZ-CAFE-03', 'Red Agroecológica Samaipata', NULL, true
  ),
  (
    'santa-cruz', 'quinta-los-helechos-samaipata', 'samaipata',
    'Quinta Gastronómica Los Helechos', 'Los Helechos Country Kitchen — Samaipata',
    'restaurant', 'family', 55,
    'Comedor campestre rodeado de helechos gigantes en Samaipata; locro de gallina criolla, chancho a la cruz y pan de arroz.',
    'Country kitchen surrounded by giant ferns in Samaipata serving creole chicken locro, roasted pork and traditional rice bread.',
    ARRAY['gastronomia','familiar','grupos','chancho_a_la_cruz','almuerzo'],
    ST_SetSRID(ST_MakePoint(-63.8765, -18.1790), 4326)::geography,
    5500, 75,
    '{"tue":[["10:30","19:00"]],"wed":[["10:30","19:00"]],"thu":[["10:30","19:00"]],"fri":[["10:30","20:00"]],"sat":[["10:00","20:30"]],"sun":[["10:00","19:30"]]}'::jsonb,
    true, 'SCZ-HELECHOS-04', 'Directorio Gastronómico Samaipata', NULL, true
  ),
  (
    'santa-cruz', 'mirador-el-fuerte-patrimonio', 'samaipata',
    'Mirador Valle de Samaipata — Sendero El Fuerte', 'Samaipata Valley Overlook — El Fuerte Trail',
    'viewpoint', 'community', 60,
    'Mirador panorámico hacia la serranía y la ruta patrimonial de Samaipata; ideal para fotografía paisajística y descanso sin costo.',
    'Panoramic overlook toward Samaipata''s mountain ridges and heritage trail; ideal for photography and free scenic rest.',
    ARRAY['mirador','fotografia','gratis','naturaleza','senderismo'],
    ST_SetSRID(ST_MakePoint(-63.8720, -18.1765), 4326)::geography,
    0, 35,
    '{"mon":[["07:00","18:30"]],"tue":[["07:00","18:30"]],"wed":[["07:00","18:30"]],"thu":[["07:00","18:30"]],"fri":[["07:00","18:30"]],"sat":[["07:00","18:30"]],"sun":[["07:00","18:30"]]}'::jsonb,
    false, NULL, 'Dirección de Turismo Samaipata', NULL, true
  )
ON CONFLICT (slug) DO UPDATE SET
  city_id = EXCLUDED.city_id,
  zone = EXCLUDED.zone,
  name_es = EXCLUDED.name_es,
  name_en = EXCLUDED.name_en,
  category = EXCLUDED.category,
  scale = EXCLUDED.scale,
  max_capacity = EXCLUDED.max_capacity,
  description_es = EXCLUDED.description_es,
  description_en = EXCLUDED.description_en,
  tags = EXCLUDED.tags,
  location = EXCLUDED.location,
  price_per_person_centavos = EXCLUDED.price_per_person_centavos,
  avg_visit_min = EXCLUDED.avg_visit_min,
  opening_hours = EXCLUDED.opening_hours,
  accepts_reservations = EXCLUDED.accepts_reservations,
  producer_link_code = EXCLUDED.producer_link_code,
  source = EXCLUDED.source,
  source_url = EXCLUDED.source_url,
  is_active = EXCLUDED.is_active;
