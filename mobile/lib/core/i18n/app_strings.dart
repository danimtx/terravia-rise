enum AppLanguage {
  es('es'),
  en('en');

  const AppLanguage(this.code);
  final String code;

  AppLanguage get toggled => this == AppLanguage.es ? AppLanguage.en : AppLanguage.es;
}

/// Instant zero-latency bilingual ES/EN string table and helpers.
final class AppStrings {
  const AppStrings(this.lang);

  final AppLanguage lang;
  bool get isEs => lang == AppLanguage.es;

  String pick(String es, String en) => isEs ? es : en;

  String? pickNullable(String? es, String? en) => isEs ? (es ?? en) : (en ?? es);

  // App & Navigation
  String get appName => 'TerraVia';
  String get navExplore => pick('Explorar', 'Explore');
  String get navBuilder => pick('Armar Ruta', 'Build Route');
  String get navItinerary => pick('Mi Recorrido', 'My Route');
  String get navStats => pick('Pulso', 'Pulse');

  // Top status & connectivity
  String get offlineBadge => pick('Modo Rural Offline', 'Rural Offline Mode');
  String get onlineLive => pick('En vivo', 'Live');
  String get cachedDataNotice => pick(
        'Mostrando catálogo guardado localmente (sin conexión)',
        'Showing locally cached catalog (offline)',
      );
  String get realtimeConnected => pick('Sincronizado en vivo', 'Live synced');

  // Cities
  String cityShortName(String cityId) => switch (cityId) {
        'tarija' => 'Tarija',
        'santa-cruz' => 'Santa Cruz',
        _ => cityId,
      };

  // Explore screen
  String get exploreGreeting => pick('Hola, viajero', 'Hey traveler');
  String get exploreSubtitle => pick('Explora el valle en vivo', 'Explore the valley live');
  String get expressRouteTitle => pick('Armar Ruta Express', 'Build Express Route');
  String get expressRouteSubtitle => pick('2.5 – 3 h · 1 bodega + comida casera', '2.5 – 3 h · 1 winery + homemade meal');
  String get expressRoutePill => pick('2.5 h', '2.5 h');
  String get flashDealsTitle => pick('Ofertas por tiempo limitado', 'Limited-time farm offers');
  String get todayOnFarm => pick('Hoy en la finca', 'Today on the farm');
  String get freeLabel => pick('Gratis', 'Free');
  String formatDailySpecialBanner({
    required String specialText,
    String? priceLabel,
    String? availableUntil,
  }) {
    final parts = <String>[
      pick('Especial hoy: $specialText', "Today's special: $specialText"),
      if (priceLabel != null && priceLabel.isNotEmpty) priceLabel,
      if (availableUntil != null && availableUntil.isNotEmpty)
        availableUntilLabel(availableUntil),
    ];
    return parts.join(' · ');
  }
  String get recommendedTitle => pick('Dónde va la gente', 'Where travelers go');
  String get recommendedSubtitle => pick(
        'Bodegas artesanales y comida casera verificadas',
        'Verified artisanal wineries & homemade kitchens',
      );
  String get filterAll => pick('Todos', 'All');
  String get filterWineries => pick('Bodegas', 'Wineries');
  String get filterRestaurants => pick('Comedores', 'Kitchens');
  String get filterTrufis => pick('Trufis', 'Trufis');
  String get filterFlash => pick('Hoy', 'Today');
  String get closedToday => pick('Cerrado hoy', 'Closed today');
  String get strikeAlertPrefix => pick('Aviso vial hoy:', 'Road alert today:');
  String get noTransitLineNotice => pick(
        'Sin servicio de trufis en este tramo',
        'No public trufi service on this corridor',
      );
  String maxCapacityLabel(int cap) => pick('Cupo máx: $cap pers.', 'Max capacity: $cap pax');
  String maxCapacityPerTurn(int cap) => pick('Cupo máx por turno: $cap personas', 'Max per slot: $cap guests');
  String confirmedVisitsCount(int count) => pick('$count visitas confirmadas', '$count confirmed visits');
  String walkMinToStop(int min, String stopName) =>
      pick('A $min min a pie de $stopName', '$min min walk to $stopName');
  String get includeInRoute => pick('Incluir / Armar ruta aquí', 'Include / Plan route here');
  String get acceptsDirectConfirm => pick('Confirmación directa con anfitrión', 'Direct host confirmation');
  String get directConfirmShort => pick('Confirmación directa', 'Direct confirm');
  String availableUntilLabel(String hhmm) => pick('Hasta las $hhmm', 'Until $hhmm');
  String flashAvailableWindow(String hhmm, String priceFormatted, String? oldPriceFormatted) {
    if (oldPriceFormatted != null) {
      return pick(
        'Disponible hoy hasta las $hhmm — $priceFormatted (antes $oldPriceFormatted)',
        'Available today until $hhmm — $priceFormatted (was $oldPriceFormatted)',
      );
    }
    return pick(
      'Disponible hoy hasta las $hhmm — $priceFormatted',
      'Available today until $hhmm — $priceFormatted',
    );
  }
  String saveAmountLabel(String savedFormatted) => pick('Ahorras $savedFormatted', 'Save $savedFormatted');
  String beforePriceLabel(String formatted) => pick('antes $formatted', 'was $formatted');
  String moreSuspendedLines(int extraCount) => pick('+$extraCount tramo(s) afectado(s)', '+$extraCount affected route(s)');
  String get transportDisruptionTitle => pick('Desvío preventivo por paro de transporte', 'Preventive detour due to transit strike');
  String get lastReturnGuaranteed => pick('Último retorno garantizado', 'Last guaranteed return');
  String everyMinutes(int min) => pick('cada $min min', 'every $min min');
  String get originTerminal => pick('Cabecera de salida', 'Departure hub');
  String get serviceSuspended => pick('Servicio suspendido hoy', 'Service suspended today');
  String get serviceNormal => pick('Operando normal', 'Operating normally');
  String get noPlacesFound => pick('Sin lugares en este filtro', 'No places match this filter');
  String get retry => pick('Reintentar', 'Retry');

  // Categories
  String categoryLabel(String category) => switch (category) {
        'winery' => pick('Bodega / Viñedo', 'Winery / Vineyard'),
        'farm' => pick('Finca Rural', 'Rural Farm'),
        'restaurant' => pick('Comedor Casero', 'Homemade Kitchen'),
        'viewpoint' => pick('Mirador', 'Viewpoint'),
        'lodging' => pick('Hospedaje', 'Lodging'),
        'experience' => pick('Experiencia', 'Experience'),
        _ => category,
      };

  // Scales
  String scaleLabel(String scale) => switch (scale) {
        'family' => pick('Productor Familiar', 'Family Producer'),
        'artisanal' => pick('Artesanal', 'Artisanal'),
        'community' => pick('Comunitario', 'Community'),
        'industrial' => pick('Industrial', 'Industrial'),
        _ => scale,
      };

  // Zones
  String zoneLabel(String zone) => switch (zone) {
        'valle_concepcion' => 'Valle de la Concepción',
        'calamuchita' => 'Calamuchita',
        'san_lorenzo' => 'San Lorenzo',
        'tomatitas' => 'Tomatitas',
        'chocloca' => 'Chocloca',
        'santa_ana' => 'Santa Ana',
        'centro' => pick('Centro Histórico', 'Historic Center'),
        'samaipata' => 'Samaipata',
        _ => zone.replaceAll('_', ' '),
      };

  // Origin regions (all 9 Bolivian departments individually + international)
  String originRegionLabel(String region) => switch (region) {
        'tarija' => 'Tarija',
        'santa_cruz' => 'Santa Cruz',
        'la_paz' => 'La Paz',
        'cochabamba' => 'Cochabamba',
        'chuquisaca' => 'Chuquisaca',
        'oruro' => 'Oruro',
        'potosi' => 'Potosí',
        'beni' => 'Beni',
        'pando' => 'Pando',
        'oruro_potosi' => 'Oruro / Potosí',
        'beni_pando' => 'Beni / Pando',
        'international' => pick('Exterior / Internacional', 'International'),
        _ => region,
      };

  // Group types
  String groupTypeLabel(String groupType) => switch (groupType) {
        'independent' => pick('Independiente (1–6)', 'Independent (1–6)'),
        'delegation' => pick('Grupo (7–15)', 'Group (7–15)'),
        'operator' => pick('Operador', 'Tour Operator'),
        _ => groupType,
      };

  String groupTypeShort(String groupType) => switch (groupType) {
        'independent' => pick('Independientes', 'Independent'),
        'delegation' => pick('Grupos / Delegaciones', 'Groups / Delegations'),
        'operator' => pick('Operadores', 'Operators'),
        _ => groupType,
      };

  // Mobility
  String mobilityLabel(String mobility) => switch (mobility) {
        'transit' => pick('Transporte Público', 'Public Transport'),
        'charter' => pick('Transporte Grupal', 'Group Transport'),
        'car' => pick('Taxi / Auto Propio', 'Taxi / Own Car'),
        _ => mobility,
      };

  String mobilitySubtitle(String mobility) => switch (mobility) {
        'transit' => pick('Trufis y micros rurales económicos', 'Affordable rural trufis & buses'),
        'charter' => pick('Coordinado para grupos grandes', 'Coordinated for larger groups'),
        'car' => pick('Taxi compartido o vehículo particular', 'Shared taxi or private vehicle'),
        _ => '',
      };

  // Route Builder screen
  String get builderTitle => pick('Arma tu recorrido', 'Build your route');
  String get builderSubtitle => pick(
        'Personaliza fecha, horario y preferencias',
        'Customize date, schedule & preferences',
      );
  String get dateSectionLabel => pick('Fecha del recorrido', 'Trip date');
  String get todayLabel => pick('Hoy', 'Today');
  String get tomorrowLabel => pick('Mañana', 'Tomorrow');
  String get pickDateLabel => pick('Otra fecha', 'Pick date');
  String get todayMinTimeNotice => pick(
        'Para hoy solo se muestran horarios desde la hora actual hasta las 8:00 PM.',
        'For today, only available times from now until 8:00 PM are shown.',
      );
  String get tooLateTodayNotice => pick(
        'El horario máximo de recorrido es 8:00 PM; se programó para mañana automáticamente.',
        'Routes run until 8:00 PM max; tomorrow was automatically selected.',
      );
  String get groupProfileLabel => pick('Cantidad de personas (máx. 15)', 'Group size (max 15)');
  String peopleCountLabel(int n) => pick('$n ${n == 1 ? 'persona' : 'personas'}', '$n ${n == 1 ? 'guest' : 'guests'}');
  String get autoCharterNote => pick(
        'Para grupos de 9 a 15 personas coordinamos unidades adicionales automáticamente para respetar aforos.',
        'For groups of 9–15 guests we automatically coordinate extra transport units to respect capacity.',
      );
  String get originQuestion => pick('¿De qué departamento nos visitan?', 'Where are you visiting from?');
  String get budgetTotalLabel => pick('Presupuesto total del grupo', 'Total group budget');
  String perPersonEquivalent(String formatted) => pick('Equivale a $formatted / persona', 'Equals $formatted / person');
  String get scheduleLabel => pick('Fecha y ventana horaria', 'Date & time window');
  String get startLabel => pick('Hora de salida', 'Start time');
  String get endLabel => pick('Hora de retorno', 'Return time');
  String get mobilitySectionLabel => pick('Movilidad', 'Mobility');
  String get intentLabel => pick('¿Qué experiencia buscan?', 'What experience are you looking for?');
  String get intentHint => pick(
        'Ej. Viñedo familiar con vino patero, comida casera y vista al valle...',
        'E.g. Authentic small family winery, artisanal singani & countryside view...',
      );
  String get generateRouteCta => pick('Generar Recorrido Coordinado', 'Generate Coordinated Route');
  String get generatingRoute => pick('Calculando cupos, rutas y presupuesto...', 'Checking capacity, routes & budget...');
  String get switchToCharterCta => pick('Ajustar movilidad grupal', 'Adjust group transport');
  String get switchToCarCta => pick('Recalcular en Taxi / Auto', 'Recalculate with Taxi / Car');

  // Mi Recorrido 2-tab split + Live Turn-by-Turn Navigation
  String get itineraryTabDetails => pick('Detalle y Reservas', 'Details & Bookings');
  String get itineraryTabLiveNav => pick('Guía en Vivo', 'Live Guide');
  String bookingProgressSummary(int confirmed, int total) => pick(
        '$confirmed de $total establecimientos confirmados',
        '$confirmed of $total venues confirmed',
      );
  String pendingConfirmSummary(int pending) => pick(
        '$pending ${pending == 1 ? 'pendiente' : 'pendientes'} a confirmación',
        '$pending pending confirmation',
      );
  String get openLiveGuideCta => pick('Ir a Guía en Vivo', 'Open Live Guide');
  String get navFollowingStreets => pick('Ruta por calles', 'Street route');
  String get navCalculatingStreets => pick('Trazando ruta por calles...', 'Tracing street route...');
  String get navNextDestination => pick('Próxima parada', 'Next stop');
  String get navCenterGps => pick('Mi ubicación', 'My location');
  String get navGpsActive => pick('GPS activo en vivo', 'Live GPS active');
  String get navGpsOff => pick('Activar GPS en vivo', 'Enable live GPS');
  String get navPrevStep => pick('Anterior', 'Previous');
  String get navNextStep => pick('Siguiente paso', 'Next step');
  String get navArrivedStop => pick('Ya llegué — Siguiente parada', 'Arrived — Next stop');
  String get navFinishRoute => pick('Terminar recorrido', 'Finish route');
  String get navRouteCompleted => pick('¡Recorrido completado!', 'Route completed!');
  String get navAutoCompletedSubtitle => pick(
        'Llegaste al destino final de tu recorrido automáticamente.',
        'You reached the final destination of your route automatically.',
      );
  String get navRouteFinishedSnack => pick(
        'Recorrido terminado. ¡Gracias por viajar con TerraVia!',
        'Route finished. Thanks for traveling with TerraVia!',
      );
  String headDirectionToward(String dir, String target) =>
      pick('Avanza hacia el $dir rumbo a $target', 'Head $dir toward $target');

  // Active Itinerary screen
  String get emptyItineraryTitle => pick('Aún no tienes un recorrido activo', 'No active itinerary yet');
  String get emptyItinerarySubtitle => pick(
        'Crea tu primer recorrido coordinado o prueba la Ruta Express en 1 toque.',
        'Create your first coordinated itinerary or try the 1-tap Express Route.',
      );
  String get goToBuilderCta => pick('Ir a Armar Ruta', 'Go to Route Builder');
  String get xrayButtonLabel => pick('Rayos X: IA vs. Sin IA', 'X-Ray: AI vs. Baseline');
  String get confirmAllPrefix => pick('Avisar de mi recorrido', 'Notify hosts of my route');
  String confirmAllCta(int count) => pick(
        'Avisar de mi recorrido ($count ${count == 1 ? 'lugar' : 'lugares'})',
        'Notify hosts of my route ($count ${count == 1 ? 'place' : 'places'})',
      );
  String get confirmingAll => pick('Enviando aviso a los anfitriones...', 'Notifying hosts...');
  String get allConfirmedBanner => pick('Todo el recorrido confirmado', 'Entire route confirmed');
  String get confirmSavedBanner => pick('¡Aviso enviado! Recorrido guardado', 'Hosts notified! Route saved');
  String get liveTrafficLight => pick('Semáforo en vivo', 'Live traffic light');
  String get totalBudget => pick('Total', 'Total');
  String get transportCost => pick('Transporte', 'Transport');
  String get activitiesCost => pick('Experiencias', 'Experiences');
  String get remainingBudget => pick('Saldo libre', 'Remaining');
  String get guaranteeCapacity => pick('Cupos verificados', 'Capacity verified');
  String get guaranteeBudget => pick('Dentro del presupuesto', 'Within budget');
  String guaranteeLastTrufi(String hhmm) => pick('Último trufi $hhmm', 'Last trufi $hhmm');
  String get guaranteeOpen => pick('Horarios validados', 'Hours verified');

  String get localImpactTitle => pick('Impacto económico local directo', 'Direct local economic impact');
  String localImpactSubtitle(String pct) => pick(
        '$pct destinado a familias productoras y transporte local',
        '$pct goes directly to family producers & local transport',
      );
  String savedVsTaxiLabel(String formatted) => pick('Ahorro vs. taxis: $formatted', 'Saved vs. taxis: $formatted');

  String simultaneousTitle(String start, String end) =>
      pick('Distribución Simultánea ($start – $end)', 'Simultaneous Rotation ($start – $end)');
  String simultaneousSubtitle(int partySize) => pick(
        'Para respetar el aforo familiar sin saturar a los productores, el grupo de $partySize se divide en dos locales vecinos y luego se reúne:',
        'To respect family-scale capacity without crowding hosts, the group of $partySize splits across two nearby venues and reunites afterwards:',
      );
  String subgroupHeader(String label, int pax) =>
      pick('Subgrupo $label ($pax pers.)', 'Subgroup $label ($pax pax)');
  String fullGroupBadge(int pax) => pick('Grupo Completo Reunido ($pax pers.)', 'Full Group Reunited ($pax pax)');

  String get statusPending => pick('Esperando respuesta del anfitrión', 'Waiting for host response');
  String get statusConfirmed => pick('Confirmado por el anfitrión', 'Confirmed by host');
  String get statusConfirmedDirect => pick('Confirmado · Acceso libre', 'Confirmed · Open access');
  String get statusRejected => pick('Sin cupo — Reorganizado', 'No availability — Reorganized');
  String get statusRejectedManual => pick('Sin cupo — Cambia esta parada', 'No availability — Swap this stop');
  String get statusExpired => pick('Sin respuesta (expirada)', 'No response (expired)');
  String get statusCancelled => pick('Parada reemplazada', 'Stop replaced');
  String get statusUnbooked => pick('Pendiente a confirmación', 'Pending confirmation');
  String get stopSyncedAfterReplan => pick(
        'El recorrido ya se actualizó automáticamente con la última parada.',
        'The itinerary was automatically synced with the latest stop.',
      );
  String get expiredActionHint => pick(
        'Pasaron 15 min sin respuesta del anfitrión. Cambia esta parada en 1 toque.',
        '15 min passed with no host reply. Swap this stop in 1 tap.',
      );

  String get replanBannerTitle => pick('Contingencia resuelta automáticamente', 'Contingency resolved automatically');
  String get assistantNoteTitle => pick('Nota del asistente TerraVia', 'TerraVia assistant note');
  String get assistantAdjustmentTitle => pick('Ajuste de ruta · Asistente TerraVia', 'Route note · TerraVia assistant');
  String get notifyNewHostCta => pick('Enviar aviso al nuevo establecimiento', 'Notify new establishment');
  String get notifyingNewHost => pick('Enviando solicitud...', 'Sending request...');
  String get swapStopCta => pick('Cambiar parada', 'Swap stop');
  String get swapStopOfflineCta => pick('Cambiar parada (Offline)', 'Swap stop (Offline)');
  String get offlineEdgeBadge => pick(
        'Recalculado localmente sin conexión (Edge)',
        'Recalculated locally offline (Edge)',
      );
  String get rateVisitCta => pick('Calificar visita', 'Rate visit');
  String get visitRatedBadge => pick('Visita calificada', 'Visit rated');
  String get rateModalTitle => pick('Califica tu visita confirmada', 'Rate your confirmed visit');
  String get rateCommentHint => pick('Comentario breve opcional (máx 160 caracteres)...', 'Optional short comment (max 160 chars)...');
  String get submitRatingCta => pick('Enviar calificación', 'Submit rating');
  String get ratingThanks => pick('¡Gracias! Tu reseña verificada ya suma al productor.', 'Thank you! Your verified review now supports this host.');
  String get returnTripTitle => pick('Retorno asegurado', 'Guaranteed return');

  // X-Ray Sheet
  String get xrayTitle => pick('Modo Rayos X: IA vs. Sin IA', 'X-Ray Mode: AI vs. Baseline');
  String get xraySubtitle => pick(
        'Misma solicitud ejecutada en vivo sobre el motor RAG Híbrido y el Baseline determinista',
        'Same request executed live across the Hybrid RAG engine and deterministic Baseline',
      );
  String get xrayAiCol => pick('TerraVia IA (RAG Híbrido)', 'TerraVia AI (Hybrid RAG)');
  String get xrayBaseCol => pick('Tradicional Sin IA (Baseline)', 'Traditional No-AI (Baseline)');
  String get xrayLoadingBaseline => pick('Ejecutando motor Sin IA (Baseline) en vivo...', 'Running live Baseline engine...');
  String get xrayStopsLabel => pick('Paradas y distribución', 'Stops & distribution');
  String get xrayIntentLabel => pick('Coincidencia con intención', 'Intent matching');
  String get xraySmallProdLabel => pick('Economía familiar/artesanal', 'Family/artisanal share');
  String get xrayGuaranteesLabel => pick('Garantías deterministas (C#)', 'Deterministic guarantees (C#)');
  String get xrayLatencyCostLabel => pick('Latencia y costo real', 'Real latency & cost');
  String get xrayJuryNote => pick(
        '¿Qué usa IA y qué NO? La IA comprende intención semántica y explica el recorrido; el código determinista C# verifica aforos por hora, divide subgrupos, calcula centavos y garantiza horarios de transporte.',
        'What uses AI and what does NOT? AI understands semantic intent and explains the route; deterministic C# verifies hourly capacity, splits subgroups, computes exact centavos, and guarantees transport schedules.',
      );

  // Institutional Stats screen
  String get statsTitle => pick('Pulso Turístico', 'Tourism Pulse');
  String get statsSubtitle => pick('Analítica institucional en tiempo real', 'Real-time institutional analytics');
  String get kpiVisitors => pick('Visitantes Confirmados', 'Confirmed Visitors');
  String get kpiSmallProducers => pick('Pequeños Productores', 'Small Producers');
  String get kpiVisits => pick('Visitas Coordinadas', 'Coordinated Visits');
  String pendingSuffix(int count) => pick('+$count en curso', '+$count pending');
  String get chartOriginTitle => pick('¿De dónde nos visitan?', 'Where do visitors come from?');
  String get chartGroupTypeTitle => pick('Distribución por tipo de grupo', 'Distribution by group type');
  String get chartZoneTitle => pick('Flujo por zona rural', 'Flow by rural zone');
  String get chartTopPlacesTitle => pick('Establecimientos más visitados', 'Most visited establishments');
  String get statsPrivacyFooter => pick(
        'Estadísticas agregadas 100% anónimas generadas sin recolectar nombres, documentos ni teléfonos de los visitantes.',
        '100% anonymous aggregated statistics generated without collecting visitor names, IDs, or phone numbers.',
      );
  String get noStatsYet => pick('Aún no hay visitas registradas para esta ciudad.', 'No visits recorded for this city yet.');

  // Backend ProblemDetails code translation
  String errorMessageForCode(String? code, String? fallbackDetail) {
    return switch (code) {
      'BUDGET_INFEASIBLE' => pick(
          'El presupuesto no alcanza para este grupo y horario. Prueba aumentar un poco el monto en Bs o reducir el grupo.',
          'The budget is not enough for this group and schedule. Try raising the Bs amount or reducing party size.',
        ),
      'TRANSIT_GROUP_TOO_LARGE' => pick(
          'Un grupo de más de 8 personas no cabe en un solo trufi público. Cambia a Transporte Grupal Expreso en 1 toque.',
          'Groups larger than 8 cannot fit in a single public trufi. Switch to Group Charter Bus in 1 tap.',
        ),
      'CAR_GROUP_TOO_LARGE' => pick(
          'Un grupo de más de 10 personas excede vehículos particulares. Cambia a Transporte Grupal Expreso en 1 toque.',
          'Groups larger than 10 exceed private car capacity. Switch to Group Charter Bus in 1 tap.',
        ),
      'TRANSIT_SUSPENDED' => pick(
          'Hoy no sale transporte público rural por paro o bloqueo en los corredores. Puedes recalcular inmediatamente en Auto / Taxi o Expreso Grupal.',
          'Public rural transit is suspended today due to a strike or roadblock. Recalculate instantly with Car / Taxi or Group Charter.',
        ),
      'CAPACITY_UNAVAILABLE' || 'CAPACITY_EXCEEDED' => pick(
          'No queda cupo disponible en ese horario para el tamaño del grupo. Prueba ajustar la hora de inicio.',
          'Not enough available capacity for that group size in this slot. Try adjusting the start time.',
        ),
      'NO_REPLACEMENT_AVAILABLE' => pick(
          'No se encontró un reemplazo automático dentro del presupuesto y horario actual. Puedes ajustar o cambiar la parada manualmente.',
          'No automatic replacement matched the current budget and schedule. You can swap or adjust manually.',
        ),
      'RESERVATION_NOT_CONFIRMED' => pick(
          'Solo puedes calificar visitas que ya hayan sido confirmadas por el anfitrión.',
          'You can only rate visits that have been confirmed by the host.',
        ),
      'RESERVATION_ALREADY_RATED' => pick(
          'Ya calificaste esta visita anteriormente.',
          'You have already rated this visit.',
        ),
      'NO_CANDIDATES' => pick(
          'No hay establecimientos abiertos que coincidan con los filtros actuales.',
          'No open establishments match the current filters.',
        ),
      _ => (fallbackDetail != null && fallbackDetail.trim().isNotEmpty)
          ? fallbackDetail
          : pick(
              'Ocurrió un problema al conectar con TerraVia. Intenta nuevamente.',
              'Could not complete the request with TerraVia. Please try again.',
            ),
    };
  }
}
