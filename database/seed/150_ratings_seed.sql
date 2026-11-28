-- 150_ratings_seed.sql
-- Calificaciones semilla idempotentes (is_seed = true) para romper sesgo de popularidad desde el primer arranque
-- Promedios calibrados entre 4.6 y 5.0 estrellas con 8 a 26 valoraciones por lugar.

WITH rating_profiles (slug, total_count, four_star_count, sample_comment) AS (
  VALUES
    -- Viñedos familiares en Valle de la Concepción (4.8 - 5.0)
    ('vinedo-don-benigno',              22, 2, 'Vino patero pisado a pie increíble y empanadas blanqueadas recién salidas del horno.'),
    ('bodega-la-pampa',                 18, 2, 'Atención directa de los dueños bajo los parrales; excelente maridaje con queso local.'),
    ('vinedo-el-molino',                16, 2, 'Cata muy auténtica junto al antiguo molino de piedra, sin aglomeraciones.'),
    ('vinedo-los-parrales',             14, 1, 'Cuatro generaciones de historia; el singani de moscatel y el pan casero son imperdibles.'),
    ('bodega-familia-mendez',           15, 3, 'Muy buen Tannat artesanal en tinajas de barro y tabla chapaca generosa.'),

    -- Viñedos familiares en Calamuchita y Santa Ana (4.7 - 4.9)
    ('vinedo-calamuchita-viejo',        13, 2, 'Cepas patrimoniales y recorrido tranquilo entre viñedos familiares.'),
    ('bodega-la-compania',              11, 2, 'Pequeño lote de singani artesanal y conservas caseras de excelente calidad.'),
    ('vinedo-dona-elena',               14, 2, 'Finca agroecológica muy acogedora bajo molles centenarios.'),
    ('vinedo-santa-ana-altura',         12, 2, 'Vista espectacular del valle y muy buena explicación de los vinos de altura.'),
    ('bodega-los-ceibos',               10, 2, 'Fermentación natural con mucho carácter y trato súper cercano.'),

    -- Bodegas artesanales medianas (4.7 - 4.9)
    ('bodega-artesanal-sanjuan',        16, 3, 'Cava subterránea de piedra y adobe con singani reserva memorable.'),
    ('bodega-casa-vieja',               20, 4, 'Casona patrimonial llena de música chapaca y vino en vasijas tradicionales.'),
    ('bodega-terruno-muturayo',         12, 3, 'Degustación técnica muy cuidada sobre la ruta a Concepción.'),

    -- Bodegas industriales icónicas (4.6 - 4.7)
    ('bodega-campos-de-solana',         24, 8, 'Planta moderna impecable y muy buena cata de vinos de altura.'),
    ('bodega-kohlberg',                 26, 9, 'Amplios jardines y cavas históricas ideales para grupos grandes.'),
    ('bodega-la-concepcion',            20, 7, 'Excelente sala panorámica y explicación enológica profesional.'),
    ('casa-real-singani',               24, 8, 'Recorrido fascinante por los alambiques franceses del Singani boliviano.'),

    -- Quintas gastronómicas y comedores rurales (4.7 - 4.9)
    ('quinta-don-manuel-concepcion',    24, 4, 'El mejor chancho a la cruz del valle y espacio amplio para toda la delegación.'),
    ('comedor-el-rancho-tomatitas',     22, 5, 'Cangrejitos crocantes a orillas del río Guadalquivir con chicha bien fría.'),
    ('quinta-los-sauces-tomatitas',     17, 3, 'Jardín amplio bajo sauces; comida casera abundante y atención rápida.'),
    ('casa-de-las-empanadas-san-lorenzo',19, 2, 'Empanadas blanqueadas tibias y picante de gallina criolla espectacular.'),
    ('quinta-la-arboleda-calamuchita',  15, 3, 'Almuerzo campestre inolvidable rodeado de viñedos.'),
    ('restaurante-el-marques-centro',   21, 6, 'Saice tarijeño tradicional y sopa de maní en pleno centro histórico.'),

    -- Fincas agroturísticas y experiencias (4.8 - 4.9)
    ('finca-quesos-san-lorenzo',        14, 2, 'Quesos de cabra madurados con hierbas andinas y recorrido por la huerta.'),
    ('apiario-miel-chocloca',           11, 2, 'Cata de miel pura de molle y algarrobo en un entorno rural muy tranquilo.'),
    ('experiencia-horno-lajas',         13, 2, 'Amasar pan en horno de barro junto a la comunidad fue lo mejor del viaje.'),

    -- Miradores (4.7 - 4.8)
    ('mirador-de-los-suenos',           15, 3, 'Panorámica completa de la ciudad de Tarija al atardecer.'),
    ('mirador-valle-san-lorenzo',        9, 2, 'Vista limpia hacia las chacras y alamedas de San Lorenzo.'),

    -- Santa Cruz — Samaipata (4.7 - 4.9)
    ('vinedo-el-fuerte-samaipata',      14, 2, 'Sauvignon Blanc de altura entre la neblina de los valles cruceños.'),
    ('bodega-altura-1750-samaipata',    12, 2, 'Viñas en terraza a 1.750 metros con excelente maridaje de quesos.'),
    ('finca-cafe-organico-samaipata',   16, 2, 'Tueste artesanal en comal y café orgánico de especialidad recién molido.'),
    ('quinta-los-helechos-samaipata',   15, 3, 'Locro de gallina criolla delicioso rodeado de helechos gigantes.'),
    ('mirador-el-fuerte-patrimonio',    10, 2, 'Descanso panorámico ideal frente a las serranías de Samaipata.')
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
