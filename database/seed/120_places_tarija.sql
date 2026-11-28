-- 120_places_tarija.sql
-- 28 lugares en Tarija calibrados para P5 (rotación en subgrupos A/B, equidad territorial y contingencia)
-- Regla de oro: ON CONFLICT (slug) DO UPDATE preserva embedding, embedding_model y producer_telegram_chat_id.

INSERT INTO public.places (
  city_id, slug, zone, name_es, name_en, category, scale, max_capacity,
  description_es, description_en, tags, location,
  price_per_person_centavos, avg_visit_min, opening_hours,
  accepts_reservations, producer_link_code, source, source_url, is_active
)
VALUES
  -- =========================================================================
  -- A. CLÚSTER DE VIÑEDOS FAMILIARES EN VALLE DE LA CONCEPCIÓN (5 lugares < 1.2 km, cupo 12..15)
  -- =========================================================================
  (
    'tarija', 'vinedo-don-benigno', 'valle_concepcion',
    'Viñedo Familiar Don Benigno', 'Don Benigno Family Vineyard',
    'winery', 'family', 14,
    'Bodega familiar en Valle de la Concepción con vino patero pisado a pie, singani artesanal en alambique de cobre y empanadas blanqueadas bajo parrales centenarios.',
    'Family-run vineyard in Valle de la Concepción offering traditional foot-trodden patero wine, copper-pot singani and homemade empanadas under old pergolas.',
    ARRAY['vino_patero','familiar','singani','artesanal','empanadas_blanqueadas','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6430, -21.6945), 4326)::geography,
    3500, 60,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-BENIGNO-01', 'Relevamiento Ruta del Vino Valle de la Concepción', NULL, true
  ),
  (
    'tarija', 'bodega-la-pampa', 'valle_concepcion',
    'Bodega Artesanal La Pampa', 'La Pampa Artisanal Winery',
    'winery', 'family', 14,
    'Viñedo familiar atendido por sus dueños a pasos de la plaza de Concepción, especializado en uva moscatel de Alejandría, vino patero joven y maridaje con quesos locales.',
    'Owner-operated family winery near Concepción square specializing in Muscat of Alexandria grapes, young patero wine and local cheese pairings.',
    ARRAY['vino_patero','familiar','degustacion','queso_de_cabra','artesanal'],
    ST_SetSRID(ST_MakePoint(-64.6485, -21.6975), 4326)::geography,
    3500, 60,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-LAPAMPA-02', 'Relevamiento Ruta del Vino Valle de la Concepción', NULL, true
  ),
  (
    'tarija', 'vinedo-el-molino', 'valle_concepcion',
    'Viñedo Familiar El Molino', 'El Molino Family Vineyard',
    'winery', 'family', 14,
    'Viñedo ribereño junto al antiguo molino de piedra en Concepción; cata guiada de vinos pateros de cepa criolla, mistela y dulce de cayote casero.',
    'Riverside vineyard next to an old stone mill in Concepción offering guided tastings of criolla patero wine, mistela and homemade cayote preserve.',
    ARRAY['vino_patero','familiar','mistela','artesanal','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6415, -21.6985), 4326)::geography,
    3000, 60,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-MOLINO-03', 'Relevamiento Ruta del Vino Valle de la Concepción', NULL, true
  ),
  (
    'tarija', 'vinedo-los-parrales', 'valle_concepcion',
    'Viñedo Los Parrales de Concepción', 'Los Parrales Family Vineyard',
    'winery', 'family', 12,
    'Pequeño parral familiar con historia de cuatro generaciones; degustación íntima de vino tinto de altura, singani de uva moscatel y pan casero.',
    'Small four-generation family vineyard offering intimate tastings of high-altitude red wine, muscat singani and wood-fired bread.',
    ARRAY['vino_patero','familiar','singani','degustacion','organico'],
    ST_SetSRID(ST_MakePoint(-64.6470, -21.6925), 4326)::geography,
    3200, 55,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-PARRALES-04', 'Relevamiento Ruta del Vino Valle de la Concepción', NULL, true
  ),
  (
    'tarija', 'bodega-familia-mendez', 'valle_concepcion',
    'Bodega Familia Méndez', 'Méndez Family Winery',
    'winery', 'family', 15,
    'Casa vitivinícola familiar que combina tinajas de barro tradicionales con pequeños lotes de Tannat y Cabernet Sauvignon, acompañada de tabla chapaca.',
    'Family winery blending traditional clay jars with small-batch Tannat and Cabernet Sauvignon, served with a local Tarija tasting board.',
    ARRAY['vino_patero','familiar','degustacion','tannat','artesanal'],
    ST_SetSRID(ST_MakePoint(-64.6510, -21.6940), 4326)::geography,
    4000, 60,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-MENDEZ-05', 'Relevamiento Ruta del Vino Valle de la Concepción', NULL, true
  ),

  -- =========================================================================
  -- B. VIÑEDOS FAMILIARES EN CALAMUCHITA Y SANTA ANA (5 lugares, cupo 12..15)
  -- =========================================================================
  (
    'tarija', 'vinedo-calamuchita-viejo', 'calamuchita',
    'Viñedo Calamuchita Viejo', 'Calamuchita Viejo Vineyard',
    'winery', 'family', 14,
    'Bodega familiar en la ruta de Calamuchita con cepas patrimoniales, vino patero dulce y seco y recorrido guiado entre viñas.',
    'Family vineyard along the Calamuchita trail featuring heritage vines, dry and sweet patero wines and guided vineyard walks.',
    ARRAY['vino_patero','familiar','degustacion','artesanal'],
    ST_SetSRID(ST_MakePoint(-64.6545, -21.6748), 4326)::geography,
    3500, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-CALAMUCHITA-06', 'Relevamiento vitivinícola Calamuchita', NULL, true
  ),
  (
    'tarija', 'bodega-la-compania', 'calamuchita',
    'Bodega Familiar La Compañía', 'La Compañía Family Winery',
    'winery', 'family', 12,
    'Finca familiar con producción limitada de singani artesanal, vinos jóvenes y conservas frutales del valle.',
    'Small-batch family estate producing artisanal singani, young valley wines and seasonal fruit preserves.',
    ARRAY['vino_patero','familiar','singani','artesanal'],
    ST_SetSRID(ST_MakePoint(-64.6580, -21.6775), 4326)::geography,
    3000, 55,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-COMPANIA-07', 'Relevamiento vitivinícola Calamuchita', NULL, true
  ),
  (
    'tarija', 'vinedo-dona-elena', 'calamuchita',
    'Viñedo Doña Elena', 'Doña Elena Vineyard',
    'winery', 'family', 15,
    'Viñedo agroecológico familiar con cata bajo molles centenarios, vino patero orgánico y uvas de mesa en temporada.',
    'Agroecological family vineyard offering tastings beneath ancient molle trees, organic patero wine and fresh table grapes.',
    ARRAY['vino_patero','familiar','organico','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6530, -21.6780), 4326)::geography,
    3200, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-ELENA-08', 'Relevamiento vitivinícola Calamuchita', NULL, true
  ),
  (
    'tarija', 'vinedo-santa-ana-altura', 'santa_ana',
    'Viñedo Santa Ana de Altura', 'Santa Ana High-Altitude Vineyard',
    'winery', 'family', 14,
    'Bodega familiar en las laderas de Santa Ana a 1.950 m s. n. m., con vista panorámica y cata de vinos de altura.',
    'Family-run hillside winery in Santa Ana at 1,950 m elevation featuring panoramic valley views and high-altitude wine flights.',
    ARRAY['vino_patero','familiar','degustacion','altura'],
    ST_SetSRID(ST_MakePoint(-64.6800, -21.5865), 4326)::geography,
    4000, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-SANTAANA-09', 'Relevamiento Ruta del Vino Santa Ana', NULL, true
  ),
  (
    'tarija', 'bodega-los-ceibos', 'santa_ana',
    'Bodega Los Ceibos', 'Los Ceibos Family Winery',
    'winery', 'family', 13,
    'Viñedo boutique familiar junto a Cruce Santa Ana; fermentación natural y degustación de vino patero y singani.',
    'Boutique family vineyard near Santa Ana junction offering natural fermentations and patero wine plus singani flights.',
    ARRAY['vino_patero','familiar','singani','artesanal'],
    ST_SetSRID(ST_MakePoint(-64.6840, -21.5895), 4326)::geography,
    3500, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-CEIBOS-10', 'Relevamiento Ruta del Vino Santa Ana', NULL, true
  ),

  -- =========================================================================
  -- C. BODEGAS ARTESANALES MEDIANAS (3 lugares, cupo 18..24)
  -- =========================================================================
  (
    'tarija', 'bodega-artesanal-sanjuan', 'valle_concepcion',
    'Bodega Artesanal San Juan de la Cruz', 'San Juan de la Cruz Artisanal Winery',
    'winery', 'artisanal', 20,
    'Bodega artesanal de piedra y adobe en Valle de la Concepción con cava subterránea, vino varietal y singani reserva.',
    'Stone-and-adobe artisanal winery in Valle de la Concepción with underground cellar, varietal wines and reserve singani.',
    ARRAY['artesanal','degustacion','singani','cava'],
    ST_SetSRID(ST_MakePoint(-64.6440, -21.6910), 4326)::geography,
    4500, 65,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-SANJUAN-11', 'Catálogo Turístico Uriondo', NULL, true
  ),
  (
    'tarija', 'bodega-casa-vieja', 'valle_concepcion',
    'Bodega Histórica Casa Vieja', 'Casa Vieja Historic Winery',
    'winery', 'artisanal', 24,
    'Casona vitivinícola patrimonial en Concepción famosa por sus vinos en vasijas tradicionales y música chapaca en fines de semana.',
    'Heritage winery estate in Concepción renowned for wines aged in traditional vessels and live folk music on weekends.',
    ARRAY['vino_patero','artesanal','patrimonio','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6495, -21.6995), 4326)::geography,
    4500, 70,
    '{"mon":[["09:00","18:30"]],"tue":[["09:00","18:30"]],"wed":[["09:00","18:30"]],"thu":[["09:00","18:30"]],"fri":[["09:00","18:30"]],"sat":[["09:00","19:00"]],"sun":[["09:00","18:30"]]}'::jsonb,
    true, 'TJA-CASAVIEJA-12', 'Guía Oficial Ruta del Vino y Singani de Altura', NULL, true
  ),
  (
    'tarija', 'bodega-terruno-muturayo', 'valle_concepcion',
    'Bodega Terruño de Muturayo', 'Muturayo Terroir Winery',
    'winery', 'artisanal', 18,
    'Bodega artesanal en Muturayo sobre el corredor a Concepción; recorridos por viñedos en espaldera y degustación técnica.',
    'Artisanal winery in Muturayo along the Concepción corridor offering trellised vineyard walks and technical tastings.',
    ARRAY['artesanal','degustacion','altura','tannat'],
    ST_SetSRID(ST_MakePoint(-64.6615, -21.6365), 4326)::geography,
    4000, 60,
    '{"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:00","18:00"]]}'::jsonb,
    true, 'TJA-MUTURAYO-13', 'Relevamiento Vitivinícola Valle Central', NULL, true
  ),

  -- =========================================================================
  -- D. BODEGAS INDUSTRIALES ICÓNICAS (4 lugares, cupo 55..80)
  -- =========================================================================
  (
    'tarija', 'bodega-campos-de-solana', 'santa_ana',
    'Bodegas y Viñedos Campos de Solana', 'Campos de Solana Winery & Vineyards',
    'winery', 'industrial', 65,
    'Bodega emblemática de vinos de altura en Santa Ana; recorrido arquitectónico por planta de acero inoxidable, sala de barricas y cata guiada.',
    'Iconic high-altitude winery in Santa Ana featuring architectural tours of the fermentation hall, barrel cellar and guided wine flights.',
    ARRAY['industrial','altura','degustacion','barricas','tannat'],
    ST_SetSRID(ST_MakePoint(-64.6770, -21.5830), 4326)::geography,
    7000, 75,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:30","17:30"]]}'::jsonb,
    true, 'TJA-SOLANA-14', 'Guía Oficial Ruta del Vino y Singani de Altura', NULL, true
  ),
  (
    'tarija', 'bodega-kohlberg', 'santa_ana',
    'Bodegas y Viñedos Kohlberg', 'Kohlberg Winery & Vineyards',
    'winery', 'industrial', 80,
    'Una de las bodegas históricas más grandes de Bolivia en Santa Ana la Nueva, con amplia capacidad para grupos, cavas y jardines.',
    'One of Bolivia''s largest historic wineries in Santa Ana la Nueva with full group tour capacity, cellars and vineyard gardens.',
    ARRAY['industrial','patrimonio','degustacion','grupos'],
    ST_SetSRID(ST_MakePoint(-64.6860, -21.5920), 4326)::geography,
    6500, 75,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:30","17:30"]]}'::jsonb,
    true, 'TJA-KOHLBERG-15', 'Guía Oficial Ruta del Vino y Singani de Altura', NULL, true
  ),
  (
    'tarija', 'bodega-la-concepcion', 'valle_concepcion',
    'Bodegas y Viñedos La Concepción', 'La Concepción Winery & Vineyards',
    'winery', 'industrial', 60,
    'Bodega referente en Valle de la Concepción con tecnología enológica moderna, sala de degustación panorámica y parque vitivinícola.',
    'Landmark winery in Valle de la Concepción offering modern enology tours, panoramic tasting room and vineyard park.',
    ARRAY['industrial','degustacion','grupos','tannat'],
    ST_SetSRID(ST_MakePoint(-64.6515, -21.7010), 4326)::geography,
    7000, 75,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:30"]],"sun":[["09:30","17:30"]]}'::jsonb,
    true, 'TJA-CONCEPCION-16', 'Guía Oficial Ruta del Vino y Singani de Altura', NULL, true
  ),
  (
    'tarija', 'casa-real-singani', 'santa_ana',
    'Destilería Casa Real — Singani', 'Casa Real Singani Distillery',
    'winery', 'industrial', 55,
    'Destilería insignia del Singani boliviano; recorrido por alambiques franceses, historia de la Denominación de Origen y coctelería.',
    'Flagship Bolivian Singani distillery featuring French copper stills, Protected Designation of Origin history and cocktail tastings.',
    ARRAY['industrial','singani','patrimonio','degustacion'],
    ST_SetSRID(ST_MakePoint(-64.6740, -21.5800), 4326)::geography,
    6000, 70,
    '{"mon":[["09:00","18:00"]],"tue":[["09:00","18:00"]],"wed":[["09:00","18:00"]],"thu":[["09:00","18:00"]],"fri":[["09:00","18:00"]],"sat":[["09:00","18:00"]],"sun":[["10:00","17:00"]]}'::jsonb,
    true, 'TJA-CASAREAL-17', 'Guía Oficial Ruta del Vino y Singani de Altura', NULL, true
  ),

  -- =========================================================================
  -- E. QUINTAS GASTRONÓMICAS Y COMEDORES RURALES (6 lugares, cupo 45..80 para reencuentro grupal)
  -- =========================================================================
  (
    'tarija', 'quinta-don-manuel-concepcion', 'valle_concepcion',
    'Quinta Campestre Don Manuel', 'Don Manuel Country Restaurant',
    'restaurant', 'family', 60,
    'Quinta arbolada en Valle de la Concepción ideal para reencuentro de delegaciones; especialidad en chancho a la cruz, saice chapaco y chicha de uva.',
    'Shaded country restaurant in Valle de la Concepción ideal for group reunions; renowned for slow-roasted pork (chancho a la cruz) and traditional saice.',
    ARRAY['chancho_a_la_cruz','familiar','grupos','gastronomia','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.6460, -21.6950), 4326)::geography,
    5500, 80,
    '{"mon":[["10:00","18:00"]],"tue":[["10:00","18:00"]],"wed":[["10:00","18:00"]],"thu":[["10:00","18:00"]],"fri":[["10:00","19:00"]],"sat":[["10:00","20:00"]],"sun":[["10:00","19:00"]]}'::jsonb,
    true, 'TJA-DONMANUEL-18', 'Relevamiento Gastronómico Valle de la Concepción', NULL, true
  ),
  (
    'tarija', 'comedor-el-rancho-tomatitas', 'tomatitas',
    'Comedor Ribereño El Rancho de Tomatitas', 'El Rancho Riverside Kitchen — Tomatitas',
    'restaurant', 'community', 70,
    'Tradicional patio gastronómico a orillas del río Guadalquivir en Tomatitas; cangrejitos crocantes, misquinchos, doraditos y chicha chapaca.',
    'Traditional riverside food court along the Guadalquivir River in Tomatitas serving crispy river crabs (cangrejitos), misquinchos and local chicha.',
    ARRAY['cangrejitos','gastronomia','rio','grupos','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.7640, -21.4830), 4326)::geography,
    4500, 75,
    '{"mon":[["10:00","18:30"]],"tue":[["10:00","18:30"]],"wed":[["10:00","18:30"]],"thu":[["10:00","18:30"]],"fri":[["10:00","19:30"]],"sat":[["09:30","20:00"]],"sun":[["09:30","19:30"]]}'::jsonb,
    true, 'TJA-TOMATITAS-19', 'Asociación Gastronómica Balneario Tomatitas', NULL, true
  ),
  (
    'tarija', 'quinta-los-sauces-tomatitas', 'tomatitas',
    'Quinta Los Sauces de Tomatitas', 'Los Sauces Country Garden — Tomatitas',
    'restaurant', 'family', 55,
    'Amplios jardines bajo sauces en Tomatitas con parrilla de chancho a la cruz, cangrejitos de río y mesas largas para grupos y familias.',
    'Spacious willow-shaded gardens in Tomatitas serving slow-roasted pork, river crabs and long tables suited for groups and families.',
    ARRAY['chancho_a_la_cruz','cangrejitos','familiar','grupos','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.7665, -21.4855), 4326)::geography,
    5500, 80,
    '{"tue":[["10:30","18:30"]],"wed":[["10:30","18:30"]],"thu":[["10:30","18:30"]],"fri":[["10:30","19:30"]],"sat":[["10:00","20:00"]],"sun":[["10:00","19:30"]]}'::jsonb,
    true, 'TJA-SAUCES-20', 'Relevamiento Gastronómico Tomatitas', NULL, true
  ),
  (
    'tarija', 'casa-de-las-empanadas-san-lorenzo', 'san_lorenzo',
    'Casona de las Empanadas Blanqueadas', 'Blanqueadas Empanada House — San Lorenzo',
    'restaurant', 'family', 45,
    'Patio colonial en San Lorenzo famoso por sus empanadas blanqueadas al horno de barro, rosquetes, hojarascas y picante de gallina criolla.',
    'Colonial courtyard in San Lorenzo famous for clay-oven glazed empanadas, rosquetes pastries and traditional creole chicken stew.',
    ARRAY['empanadas_blanqueadas','picante_de_gallina','familiar','patrimonio','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.7485, -21.4175), 4326)::geography,
    3800, 65,
    '{"mon":[["08:30","18:30"]],"tue":[["08:30","18:30"]],"wed":[["08:30","18:30"]],"thu":[["08:30","18:30"]],"fri":[["08:30","19:00"]],"sat":[["08:30","19:30"]],"sun":[["08:30","19:00"]]}'::jsonb,
    true, 'TJA-SANLORENZO-21', 'Relevamiento Cultural San Lorenzo', NULL, true
  ),
  (
    'tarija', 'quinta-la-arboleda-calamuchita', 'calamuchita',
    'Quinta La Arboleda de Calamuchita', 'La Arboleda Country Kitchen — Calamuchita',
    'restaurant', 'family', 65,
    'Quinta rural rodeada de viñedos en Calamuchita; chancho a la cruz a la leña, picante de gallina y choclo con queso de cabra.',
    'Vineyard-surrounded country kitchen in Calamuchita serving wood-fired chancho a la cruz, creole chicken and corn with goat cheese.',
    ARRAY['chancho_a_la_cruz','picante_de_gallina','familiar','grupos','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.6555, -21.6750), 4326)::geography,
    5200, 80,
    '{"tue":[["10:00","18:00"]],"wed":[["10:00","18:00"]],"thu":[["10:00","18:00"]],"fri":[["10:00","19:00"]],"sat":[["10:00","19:30"]],"sun":[["10:00","19:00"]]}'::jsonb,
    true, 'TJA-ARBOLEDA-22', 'Relevamiento Gastronómico Calamuchita', NULL, true
  ),
  (
    'tarija', 'restaurante-el-marques-centro', 'centro',
    'El Marqués Cocina Chapaca', 'El Marqués Chapaca Kitchen',
    'restaurant', 'family', 80,
    'Restaurante tradicional en el centro histórico de Tarija; saice tarijeño, sopa de maní, keperí y maridaje con vinos del Valle Central.',
    'Traditional restaurant in historic downtown Tarija serving saice, peanut soup, keperí and Central Valley wine pairings.',
    ARRAY['saice','gastronomia','grupos','patrimonio','almuerzo'],
    ST_SetSRID(ST_MakePoint(-64.7305, -21.5345), 4326)::geography,
    5000, 70,
    '{"mon":[["11:00","22:00"]],"tue":[["11:00","22:00"]],"wed":[["11:00","22:00"]],"thu":[["11:00","22:00"]],"fri":[["11:00","22:30"]],"sat":[["11:00","22:30"]],"sun":[["11:00","21:00"]]}'::jsonb,
    true, 'TJA-MARQUES-23', 'Directorio Gastronómico Ciudad de Tarija', NULL, true
  ),

  -- =========================================================================
  -- F. FINCAS AGROTURÍSTICAS Y EXPERIENCIAS RURALES (3 lugares, cupo 16..25)
  -- =========================================================================
  (
    'tarija', 'finca-quesos-san-lorenzo', 'san_lorenzo',
    'Finca Caprina El Molle — Quesos de Cabra', 'El Molle Goat Farm & Artisan Cheeses',
    'farm', 'family', 18,
    'Granja familiar en San Lorenzo dedicada a quesos madurados de cabra con hierbas andinas, yogur natural y recorrido por corrales y huerta.',
    'Family farm in San Lorenzo crafting aged goat cheeses with Andean herbs, natural yogurt and guided pasture and garden tours.',
    ARRAY['queso_de_cabra','familiar','organico','artesanal','granja'],
    ST_SetSRID(ST_MakePoint(-64.7505, -21.4195), 4326)::geography,
    3000, 60,
    '{"mon":[["08:30","17:30"]],"tue":[["08:30","17:30"]],"wed":[["08:30","17:30"]],"thu":[["08:30","17:30"]],"fri":[["08:30","17:30"]],"sat":[["08:30","18:00"]],"sun":[["09:00","17:00"]]}'::jsonb,
    true, 'TJA-QUESOS-24', 'Red Agroturística San Lorenzo', NULL, true
  ),
  (
    'tarija', 'apiario-miel-chocloca', 'chocloca',
    'Apiario y Finca Orgánica Chocloca', 'Chocloca Organic Apiary & Orchard',
    'farm', 'community', 16,
    'Experiencia apícola y huerta agroecológica en Chocloca; cata de miel de flores de molle y algarrobo, polen y frutas de temporada.',
    'Community apiary and agroecological orchard in Chocloca offering molle and carob blossom honey tastings, pollen and seasonal fruit picking.',
    ARRAY['miel','organico','artesanal','cosecha','familiar'],
    ST_SetSRID(ST_MakePoint(-64.6945, -21.7495), 4326)::geography,
    2800, 60,
    '{"tue":[["08:30","17:00"]],"wed":[["08:30","17:00"]],"thu":[["08:30","17:00"]],"fri":[["08:30","17:00"]],"sat":[["08:30","17:30"]],"sun":[["09:00","17:00"]]}'::jsonb,
    true, 'TJA-CHOCLOCA-25', 'Asociación de Productores de Chocloca', NULL, true
  ),
  (
    'tarija', 'experiencia-horno-lajas', 'san_lorenzo',
    'Taller Rural Horno y Cerámica de Lajas', 'Lajas Clay Oven & Pottery Experience',
    'experience', 'community', 25,
    'Taller comunitario en Lajas para amasar pan chapaco en horno de barro, modelar vasijas de arcilla y caminar por senderos del río.',
    'Community workshop in Lajas featuring clay-oven chapaco bread baking, traditional pottery making and riverside walking trails.',
    ARRAY['artesanal','senderismo','patrimonio','familiar','horno_barro'],
    ST_SetSRID(ST_MakePoint(-64.7705, -21.3970), 4326)::geography,
    3500, 75,
    '{"tue":[["09:00","17:30"]],"wed":[["09:00","17:30"]],"thu":[["09:00","17:30"]],"fri":[["09:00","17:30"]],"sat":[["09:00","18:00"]],"sun":[["09:00","17:30"]]}'::jsonb,
    true, 'TJA-LAJAS-26', 'Comunidad Artesanal de Lajas', NULL, true
  ),

  -- =========================================================================
  -- G. MIRADORES Y PATRIMONIO LIBRE (2 lugares, gratis, sin reserva)
  -- =========================================================================
  (
    'tarija', 'mirador-de-los-suenos', 'centro',
    'Mirador de los Sueños — Loma de San Juan', 'Mirador de los Sueños Overlook',
    'viewpoint', 'community', 100,
    'Mirador panorámico sobre la ciudad de Tarija, el río Guadalquivir y las serranías del Valle Central; acceso libre todo el día.',
    'Panoramic overlook above downtown Tarija, the Guadalquivir River and Central Valley ridges; free public access.',
    ARRAY['mirador','fotografia','gratis','patrimonio','senderismo'],
    ST_SetSRID(ST_MakePoint(-64.7240, -21.5315), 4326)::geography,
    0, 30,
    '{"mon":[["07:00","21:00"]],"tue":[["07:00","21:00"]],"wed":[["07:00","21:00"]],"thu":[["07:00","21:00"]],"fri":[["07:00","21:00"]],"sat":[["07:00","21:30"]],"sun":[["07:00","21:30"]]}'::jsonb,
    false, NULL, 'Gobierno Autónomo Municipal de Tarija', NULL, true
  ),
  (
    'tarija', 'mirador-valle-san-lorenzo', 'san_lorenzo',
    'Mirador del Valle — Alto San Lorenzo', 'Alto San Lorenzo Valley Overlook',
    'viewpoint', 'community', 100,
    'Balcón natural al ingreso de San Lorenzo con vista a las chacras y alamedas del valle histórico de Moto Méndez.',
    'Natural scenic balcony overlooking the orchards and historic valley of San Lorenzo; free public access.',
    ARRAY['mirador','fotografia','gratis','naturaleza','senderismo'],
    ST_SetSRID(ST_MakePoint(-64.7460, -21.4210), 4326)::geography,
    0, 30,
    '{"mon":[["07:00","20:00"]],"tue":[["07:00","20:00"]],"wed":[["07:00","20:00"]],"thu":[["07:00","20:00"]],"fri":[["07:00","20:00"]],"sat":[["07:00","20:00"]],"sun":[["07:00","20:00"]]}'::jsonb,
    false, NULL, 'Gobierno Autónomo Municipal de San Lorenzo', NULL, true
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
