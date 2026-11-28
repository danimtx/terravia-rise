-- 140_historical_visits_seed.sql
-- Semilla idempotente de visitas históricas anónimas (is_seed_history = true, visit_date < CURRENT_DATE)
-- Tarija: 10 reservas confirmadas = 100 visitantes distribuidos:
--   santa_cruz (42%), la_paz (25%), cochabamba (15%), international (10%), tarija (8%)
-- Santa Cruz (Samaipata): 2 reservas confirmadas adicionales = 18 visitantes.

WITH seed_rows (
  id, place_slug, client_session_id, days_ago, arrival_time, departure_time,
  party_size, subgroup_label, group_type, origin_region, tourist_language, note
) AS (
  VALUES
    -- Tarija (100 visitantes totales en días pasados)
    ('a1000001-0000-4000-8000-000000000001'::uuid, 'vinedo-don-benigno',             'd1000001-0000-4000-8000-000000000001'::uuid, 4, '10:30'::time, '11:30'::time, 12, 'A', 'delegation',  'santa_cruz',    'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000002'::uuid, 'bodega-la-pampa',                'd1000001-0000-4000-8000-000000000001'::uuid, 4, '10:30'::time, '11:30'::time, 12, 'B', 'delegation',  'santa_cruz',    'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000003'::uuid, 'quinta-don-manuel-concepcion',   'd1000001-0000-4000-8000-000000000002'::uuid, 3, '12:30'::time, '13:50'::time, 18, NULL, 'operator',   'santa_cruz',    'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000004'::uuid, 'bodega-campos-de-solana',        'd1000001-0000-4000-8000-000000000003'::uuid, 3, '15:00'::time, '16:15'::time, 15, NULL, 'operator',   'la_paz',        'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000005'::uuid, 'vinedo-el-molino',               'd1000001-0000-4000-8000-000000000004'::uuid, 2, '10:00'::time, '11:00'::time, 10, NULL, 'delegation', 'la_paz',        'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000006'::uuid, 'comedor-el-rancho-tomatitas',    'd1000001-0000-4000-8000-000000000005'::uuid, 2, '13:00'::time, '14:15'::time, 11, NULL, 'operator',   'cochabamba',    'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000007'::uuid, 'casa-de-las-empanadas-san-lorenzo','d1000001-0000-4000-8000-000000000006'::uuid, 2, '16:00'::time, '17:05'::time,  4, NULL, 'independent','cochabamba',    'es', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000008'::uuid, 'vinedo-calamuchita-viejo',       'd1000001-0000-4000-8000-000000000007'::uuid, 1, '10:30'::time, '11:30'::time,  6, NULL, 'independent','international', 'en', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000009'::uuid, 'finca-quesos-san-lorenzo',       'd1000001-0000-4000-8000-000000000008'::uuid, 1, '14:30'::time, '15:30'::time,  4, NULL, 'independent','international', 'en', 'Semilla histórica P5'),
    ('a1000001-0000-4000-8000-000000000010'::uuid, 'bodega-familia-mendez',          'd1000001-0000-4000-8000-000000000009'::uuid, 1, '16:00'::time, '17:00'::time,  8, NULL, 'independent','tarija',        'es', 'Semilla histórica P5'),

    -- Santa Cruz — Samaipata (muestra multiciudad)
    ('a1000001-0000-4000-8000-000000000011'::uuid, 'vinedo-el-fuerte-samaipata',     'd1000001-0000-4000-8000-000000000010'::uuid, 2, '10:30'::time, '11:30'::time, 10, NULL, 'delegation', 'santa_cruz',    'es', 'Semilla histórica multiciudad'),
    ('a1000001-0000-4000-8000-000000000012'::uuid, 'quinta-los-helechos-samaipata',  'd1000001-0000-4000-8000-000000000010'::uuid, 2, '12:30'::time, '13:45'::time,  8, NULL, 'independent','international', 'en', 'Semilla histórica multiciudad')
)
INSERT INTO public.reservations (
  id, itinerary_id, stop_order, place_id, client_session_id, auth_user_id,
  visit_date, arrival_time, departure_time, party_size, subgroup_label,
  group_type, origin_region, tourist_language, note, status,
  replaced_by_place_id, is_seed_history, producer_responded_at
)
SELECT
  sr.id,
  NULL,
  NULL,
  p.id,
  sr.client_session_id,
  NULL,
  (CURRENT_DATE - (sr.days_ago || ' days')::interval)::date,
  sr.arrival_time,
  sr.departure_time,
  sr.party_size,
  sr.subgroup_label,
  sr.group_type,
  sr.origin_region,
  sr.tourist_language,
  sr.note,
  'confirmed',
  NULL,
  true,
  now() - (sr.days_ago || ' days')::interval
FROM seed_rows sr
INNER JOIN public.places p ON p.slug = sr.place_slug
ON CONFLICT (id) DO NOTHING;
