-- 120_places_tarija.sql
-- 9 lugares reales en Tarija con coordenadas GPS verificadas en Google Maps y códigos de 1 palabra para Telegram
-- Regla de oro: ON CONFLICT (slug) DO UPDATE preserva embedding, embedding_model y producer_telegram_chat_id.

INSERT INTO public.places (
  city_id, slug, zone, name_es, name_en, category, scale, max_capacity,
  description_es, description_en, tags, location,
  price_per_person_centavos, avg_visit_min, opening_hours,
  accepts_reservations, producer_link_code, source, source_url, is_active
)
VALUES
  -- =========================================================================
  -- A. BODEGAS ARTESANALES Y FAMILIARES REALES (4 lugares, cupo 12..18)
  -- =========================================================================
  (
    'tarija', 'bodega-herencia-de-mi-abuelo', 'valle_concepcion',
    'Bodega Artesanal "Herencia de mi Abuelo"', 'Herencia de mi Abuelo Artisanal Winery',
    'winery', 'family', 12,
    'Bodega familiar de vinos pateros artesanales, mistelas y singanis con sede en la comunidad de San Isidro, valle de Uriondo.',
    'Family-run artisanal winery in San Isidro (Uriondo valley) crafting traditional patero wines, mistelas and small-batch singani.',
    ARRAY['vino_patero','singani','artesanal','familiar','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6421805, -21.6421262), 4326)::geography,
    2500, 45,
    '{"mon":[["08:00","19:00"]],"tue":[["08:00","19:00"]],"wed":[["08:00","19:00"]],"thu":[["08:00","19:00"]],"fri":[["08:00","19:00"]],"sat":[["09:00","19:00"]],"sun":[["09:00","19:00"]]}'::jsonb,
    true, 'abuelo', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/oUACJJiCJTjLFkW78', true
  ),
  (
    'tarija', 'bodega-tarijenito', 'valle_concepcion',
    'Bodega Artesanal Tarijeñito', 'Tarijeñito Artisanal Winery',
    'winery', 'family', 14,
    'Emprendimiento familiar boliviano en San Isidro (Ruta 45, valle de Tarija) enfocado en vinos de altura artesanales, etiquetas creativas y singani.',
    'Bolivian family winery in San Isidro (Route 45, Tarija valley) focused on artisanal high-altitude wines, creative labels and singani.',
    ARRAY['vino_patero','altura','artesanal','familiar','singani','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6427276, -21.6428763), 4326)::geography,
    2500, 45,
    '{"mon":[["09:00","17:00"]],"tue":[["09:00","17:00"]],"wed":[["09:00","17:00"]],"thu":[["09:00","17:00"]],"fri":[["09:00","17:00"]],"sat":[["09:00","17:00"]],"sun":[["09:00","17:00"]]}'::jsonb,
    true, 'tarijenito', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/jy5QHiiko7PdEzoS8', true
  ),
  (
    'tarija', 'finca-la-magdalena', 'santa_ana',
    'Finca La Magdalena', 'Finca La Magdalena Estate & Winery',
    'winery', 'artisanal', 15,
    'Bodega artesanal y finca turística en La Pintada (camino al Valle); combina producción de vinos artesanales con un entorno campestre y familiar.',
    'Artisanal winery and tourist farm in La Pintada along the valley road, pairing handcrafted wines with a tranquil countryside setting.',
    ARRAY['vino_patero','artesanal','familiar','finca','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6350718, -21.6272284), 4326)::geography,
    2500, 45,
    '{"thu":[["09:00","19:00"]],"fri":[["09:00","19:00"]],"sat":[["09:00","19:00"]],"sun":[["09:00","19:00"]]}'::jsonb,
    true, 'magdalena', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/FSnT8xwFciNz651i9', true
  ),
  (
    'tarija', 'tierra-chapaca-bodega', 'calamuchita',
    'Tierra Chapaca Bodega Ecoturística', 'Tierra Chapaca Ecotourism Winery',
    'winery', 'artisanal', 18,
    'Bodega artesanal ecoturística en el Valle de la Concepción (Uriondo, Ruta 45) que combina enoturismo, viñedos y espacios al aire libre.',
    'Ecotourism artisanal winery in Valle de la Concepción (Uriondo, Route 45) blending wine tasting, vineyards and open-air rural gardens.',
    ARRAY['ecoturismo','artesanal','vinedos','degustacion','naturaleza'],
    ST_SetSRID(ST_MakePoint(-64.6605781, -21.6744084), 4326)::geography,
    3000, 60,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:00"]],"sun":[["08:00","18:00"]]}'::jsonb,
    true, 'chapaca', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/5Ssqi95JdLh5K5Le8', true
  ),

  -- =========================================================================
  -- B. RESTAURANTES Y ESTANCIAS RURALES REALES (3 lugares, cupo 25..30)
  -- =========================================================================
  (
    'tarija', 'casa-del-campo-restaurant', 'santa_ana',
    'Casa de Campo Restaurant', 'Casa de Campo Restaurant',
    'restaurant', 'family', 30,
    'Restaurante campestre camino al Valle pasando La Pintada; cocina criolla tarijeña con saice, sopa de maní, ranga, chancho a la cruz, parrilla y pescados.',
    'Country restaurant past La Pintada on the valley road serving traditional Tarija cuisine: saice, peanut soup, chancho a la cruz, grill and fish.',
    ARRAY['saice','chancho_a_la_cruz','parrilla','pescado','criollo','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.6393667, -21.6253314), 4326)::geography,
    3500, 60,
    '{"mon":[["08:00","20:00"]],"tue":[["08:00","20:00"]],"wed":[["08:00","20:00"]],"thu":[["08:00","20:00"]],"fri":[["08:00","20:00"]],"sat":[["08:00","20:00"]],"sun":[["10:00","16:00"]]}'::jsonb,
    true, 'casacampo', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/fzpPVQsSMR2Kno947', true
  ),
  (
    'tarija', 'aves-del-paraiso', 'valle_concepcion',
    'Restaurante Aves del Paraíso', 'Aves del Paraíso Restaurant',
    'restaurant', 'family', 30,
    'Restaurante rural en la zona de Ancón camino al Valle de la Concepción; almuerzos campestres y gastronomía tradicional tarijeña.',
    'Rural restaurant in Ancón along the road to Valle de la Concepción serving countryside lunches and traditional Tarija dishes.',
    ARRAY['gastronomia','familiar','criollo','almuerzo','grupos'],
    ST_SetSRID(ST_MakePoint(-64.6400985, -21.6396810), 4326)::geography,
    3000, 60,
    '{"tue":[["10:00","18:30"]],"wed":[["10:00","18:30"]],"thu":[["10:00","18:30"]],"fri":[["10:00","18:30"]],"sat":[["10:00","18:30"]],"sun":[["10:00","18:30"]]}'::jsonb,
    true, 'aves', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/UvUWY39b7UxoRMVZ7', true
  ),
  (
    'tarija', 'estancia-el-romeral', 'valle_concepcion',
    'Estancia El Romeral Tarija', 'Estancia El Romeral Tarija',
    'restaurant', 'family', 25,
    'Estancia restaurante en San Isidro (Uriondo) con servicio a la mesa, comida para llevar, estacionamiento gratuito y ambiente rural.',
    'Countryside restaurant in San Isidro (Uriondo) offering table service, takeaway, free parking and a relaxed rural atmosphere.',
    ARRAY['gastronomia','familiar','criollo','almuerzo','estancia'],
    ST_SetSRID(ST_MakePoint(-64.6400118, -21.6383820), 4326)::geography,
    3500, 60,
    '{"sat":[["10:00","16:00"]],"sun":[["10:00","16:00"]]}'::jsonb,
    true, 'romeral', 'Google Maps / Relevamiento directo equipo Tarija', 'https://maps.app.goo.gl/fEmZYzF4Kbks6qpv7', true
  ),

  -- =========================================================================
  -- C. MIRADORES REALES EN TARIJA (2 lugares gratuitos, sin reserva)
  -- =========================================================================
  (
    'tarija', 'mirador-de-la-loma', 'centro',
    'Mirador de la Loma de San Juan', 'Loma de San Juan Overlook',
    'viewpoint', 'community', 30,
    'Mirador tradicional en la Loma de San Juan con vista panorámica del centro histórico de Tarija, su capilla y gradas rodeadas de arboleda.',
    'Classic hilltop overlook in Loma de San Juan with panoramic views of downtown Tarija, its historic chapel and tree-lined steps.',
    ARRAY['mirador','fotografia','gratis','patrimonio','senderismo'],
    ST_SetSRID(ST_MakePoint(-64.7381213, -21.5293268), 4326)::geography,
    0, 30,
    '{"mon":[["08:00","19:00"]],"tue":[["08:00","19:00"]],"wed":[["08:00","19:00"]],"thu":[["08:00","19:00"]],"fri":[["08:00","19:00"]],"sat":[["08:00","19:00"]],"sun":[["08:00","19:00"]]}'::jsonb,
    false, NULL, 'Google Maps — Mirador de la Loma de San Juan, Tarija', NULL, true
  ),
  (
    'tarija', 'mirador-de-la-copa', 'centro',
    'Mirador de la Copa (de los Sueños)', 'La Copa / Mirador de los Sueños Overlook',
    'viewpoint', 'community', 30,
    'Emblemático mirador con arquitectura en forma de copa de vino en homenaje al Valle Central de Tarija; vistas panorámicas de toda la ciudad.',
    'Iconic wine-glass-shaped architectural overlook honoring Tarija''s Central Valley viticulture with sweeping city views.',
    ARRAY['mirador','copa','fotografia','gratis','patrimonio'],
    ST_SetSRID(ST_MakePoint(-64.7438985, -21.5342710), 4326)::geography,
    0, 30,
    '{"mon":[["09:00","19:00"]],"tue":[["09:00","19:00"]],"wed":[["09:00","19:00"]],"thu":[["09:00","19:00"]],"fri":[["09:00","19:00"]],"sat":[["09:00","19:00"]],"sun":[["09:00","19:00"]]}'::jsonb,
    false, NULL, 'Google Maps — Mirador de los Sueños (La Copa), Tarija', NULL, true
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
