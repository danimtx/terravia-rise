-- 150_ratings_seed.sql
-- Calificaciones semilla idempotentes (is_seed = true) para los 9 lugares reales de Tarija y 5 de Samaipata

WITH rating_profiles (slug, total_count, four_star_count, sample_comment) AS (
  VALUES
    -- Tarija: 9 lugares reales
    ('bodega-herencia-de-mi-abuelo', 18, 1, 'Vinos pateros artesanales y singani con verdadera tradición familiar en San Isidro.'),
    ('bodega-tarijenito',            24, 5, 'Excelentes vinos de altura, etiquetas creativas y atención cálida en Ruta 45.'),
    ('finca-la-magdalena',           14, 1, 'Entorno campestre tranquilo en La Pintada con muy buenos vinos artesanales.'),
    ('tierra-chapaca-bodega',        22, 6, 'Espacios al aire libre entre viñedos y una experiencia ecoturística muy cuidada.'),
    ('casa-del-campo-restaurant',    24, 9, 'Muy buen saice, chancho a la cruz y carnes a la parrilla camino al Valle.'),
    ('aves-del-paraiso',             16, 3, 'Excelente comida criolla y atención familiar en Ancón.'),
    ('estancia-el-romeral',          10, 4, 'Ambiente campestre tranquilo en San Isidro para almorzar en familia.'),
    ('mirador-de-la-loma',           20, 8, 'Vista panorámica clásica de toda la ciudad de Tarija desde la Loma de San Juan.'),
    ('mirador-de-la-copa',           18, 7, 'Arquitectura única en forma de copa de vino y gran vista del Valle Central.'),

    -- Santa Cruz — Samaipata (muestra multiciudad)
    ('vinedo-el-fuerte-samaipata',    14, 2, 'Sauvignon Blanc de altura entre la neblina de los valles cruceños.'),
    ('bodega-altura-1750-samaipata',  12, 2, 'Viñas en terraza a 1.750 metros con excelente maridaje de quesos.'),
    ('finca-cafe-organico-samaipata', 16, 2, 'Tueste artesanal en comal y café orgánico de especialidad recién molido.'),
    ('quinta-los-helechos-samaipata', 15, 3, 'Locro de gallina criolla delicioso rodeado de helechos gigantes.'),
    ('mirador-el-fuerte-patrimonio',  10, 2, 'Descanso panorámico ideal frente a las serranías de Samaipata.')
),
expanded AS (
  SELECT
    p.id AS place_id,
    p.slug,
    gs.n,
    CASE WHEN gs.n <= rp.four_star_count THEN 4 ELSE 5 END AS stars,
    CASE WHEN gs.n = 1 THEN rp.sample_comment ELSE NULL END AS comment,
    md5(p.slug || ':seed-rating:' || gs.n::text)::uuid AS rating_id,
    md5('seed-session:' || p.slug || ':' || gs.n::text)::uuid AS session_id,
    now() - ((gs.n || ' hours')::interval) AS created_at
  FROM rating_profiles rp
  INNER JOIN public.places p ON p.slug = rp.slug
  CROSS JOIN LATERAL generate_series(1, rp.total_count) AS gs(n)
)
INSERT INTO public.place_ratings (
  id, place_id, reservation_id, client_session_id, stars, comment, is_seed, created_at
)
SELECT
  e.rating_id,
  e.place_id,
  NULL,
  e.session_id,
  e.stars,
  e.comment,
  true,
  e.created_at
FROM expanded e
ON CONFLICT (id) DO NOTHING;
