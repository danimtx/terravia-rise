import 'catalog_models.dart';

class RouteRequest {
  const RouteRequest({
    required this.cityId,
    required this.date,
    required this.startTime,
    required this.endTime,
    required this.budgetCentavos,
    required this.partySize,
    this.groupType,
    this.originRegion,
    required this.mobility,
    this.intent,
    required this.language,
    this.excludePlaceIds,
  });

  final String cityId;
  final String date; // yyyy-MM-dd
  final String startTime; // HH:mm
  final String endTime; // HH:mm
  final int budgetCentavos;
  final int partySize;
  final String? groupType;
  final String? originRegion;
  final String mobility; // transit | charter | car
  final String? intent;
  final String language; // es | en
  final List<String>? excludePlaceIds;

  RouteRequest copyWith({
    String? cityId,
    String? date,
    String? startTime,
    String? endTime,
    int? budgetCentavos,
    int? partySize,
    String? groupType,
    String? originRegion,
    String? mobility,
    String? intent,
    String? language,
    List<String>? excludePlaceIds,
  }) =>
      RouteRequest(
        cityId: cityId ?? this.cityId,
        date: date ?? this.date,
        startTime: startTime ?? this.startTime,
        endTime: endTime ?? this.endTime,
        budgetCentavos: budgetCentavos ?? this.budgetCentavos,
        partySize: partySize ?? this.partySize,
        groupType: groupType ?? this.groupType,
        originRegion: originRegion ?? this.originRegion,
        mobility: mobility ?? this.mobility,
        intent: intent ?? this.intent,
        language: language ?? this.language,
        excludePlaceIds: excludePlaceIds ?? this.excludePlaceIds,
      );

  factory RouteRequest.fromJson(Map<String, dynamic> json) => RouteRequest(
        cityId: json['cityId'] as String,
        date: json['date'] as String,
        startTime: normalizeTimeHhMm(json['startTime']) ?? '10:00',
        endTime: normalizeTimeHhMm(json['endTime']) ?? '17:00',
        budgetCentavos: (json['budgetCentavos'] as num).toInt(),
        partySize: (json['partySize'] as num).toInt(),
        groupType: json['groupType'] as String?,
        originRegion: json['originRegion'] as String?,
        mobility: json['mobility'] as String,
        intent: json['intent'] as String?,
        language: json['language'] as String? ?? 'es',
        excludePlaceIds: (json['excludePlaceIds'] as List<dynamic>?)
            ?.map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'cityId': cityId,
        'date': date,
        'startTime': startTime,
        'endTime': endTime,
        'budgetCentavos': budgetCentavos,
        'partySize': partySize,
        if (groupType != null) 'groupType': groupType,
        if (originRegion != null) 'originRegion': originRegion,
        'mobility': mobility,
        if (intent != null && intent!.trim().isNotEmpty) 'intent': intent!.trim(),
        'language': language,
        if (excludePlaceIds != null && excludePlaceIds!.isNotEmpty)
          'excludePlaceIds': excludePlaceIds,
      };
}

class TransportLegDto {
  const TransportLegDto({
    required this.mode,
    this.lineId,
    required this.costCentavos,
    required this.durationMin,
    required this.walkMin,
  });

  final String mode;
  final String? lineId;
  final int costCentavos;
  final int durationMin;
  final int walkMin;

  factory TransportLegDto.fromJson(Map<String, dynamic> json) =>
      TransportLegDto(
        mode: json['mode'] as String? ?? 'transit',
        lineId: json['lineId'] as String?,
        costCentavos: (json['costCentavos'] as num?)?.toInt() ?? 0,
        durationMin: (json['durationMin'] as num?)?.toInt() ?? 0,
        walkMin: (json['walkMin'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode,
        'lineId': lineId,
        'costCentavos': costCentavos,
        'durationMin': durationMin,
        'walkMin': walkMin,
      };
}

class DailySpecialSummaryDto {
  const DailySpecialSummaryDto({
    this.specialEs,
    this.specialEn,
    this.priceCentavos,
    this.availableUntil,
  });

  final String? specialEs;
  final String? specialEn;
  final int? priceCentavos;
  final String? availableUntil;

  factory DailySpecialSummaryDto.fromJson(Map<String, dynamic> json) =>
      DailySpecialSummaryDto(
        specialEs: json['specialEs'] as String?,
        specialEn: json['specialEn'] as String?,
        priceCentavos: (json['priceCentavos'] as num?)?.toInt(),
        availableUntil: normalizeTimeHhMm(json['availableUntil']),
      );

  Map<String, dynamic> toJson() => {
        'specialEs': specialEs,
        'specialEn': specialEn,
        'priceCentavos': priceCentavos,
        'availableUntil': availableUntil,
      };
}

class ItineraryStopDto {
  const ItineraryStopDto({
    required this.order,
    required this.placeId,
    required this.zone,
    required this.nameEs,
    required this.nameEn,
    required this.category,
    required this.scale,
    required this.maxCapacity,
    required this.availableSpotsAtArrival,
    required this.assignedPartySize,
    this.subgroupLabel,
    required this.location,
    required this.arrivalTime,
    required this.departureTime,
    required this.activityCostCentavos,
    required this.transportToHere,
    required this.reasonEs,
    required this.reasonEn,
    required this.matchedIntentTags,
    this.dailySpecial,
  });

  final int order;
  final String placeId;
  final String zone;
  final String nameEs;
  final String nameEn;
  final String category;
  final String scale;
  final int maxCapacity;
  final int availableSpotsAtArrival;
  final int assignedPartySize;
  final String? subgroupLabel;
  final LatLngDto location;
  final String arrivalTime;
  final String departureTime;
  final int activityCostCentavos;
  final TransportLegDto transportToHere;
  final String reasonEs;
  final String reasonEn;
  final List<String> matchedIntentTags;
  final DailySpecialSummaryDto? dailySpecial;

  bool get isSmallProducer => scale != 'industrial';

  /// Viewpoints (`category == 'viewpoint'`) are open-access stops that appear
  /// confirmed immediately without requiring host approval.
  bool get isAutoConfirmedStop =>
      category.toLowerCase() == 'viewpoint' ||
      nameEs.toLowerCase().contains('mirador');

  factory ItineraryStopDto.fromJson(Map<String, dynamic> json) =>
      ItineraryStopDto(
        order: (json['order'] as num).toInt(),
        placeId: json['placeId'] as String,
        zone: json['zone'] as String? ?? '',
        nameEs: json['nameEs'] as String,
        nameEn: json['nameEn'] as String,
        category: json['category'] as String,
        scale: json['scale'] as String,
        maxCapacity: (json['maxCapacity'] as num).toInt(),
        availableSpotsAtArrival:
            (json['availableSpotsAtArrival'] as num?)?.toInt() ??
                (json['maxCapacity'] as num).toInt(),
        assignedPartySize: (json['assignedPartySize'] as num).toInt(),
        subgroupLabel: json['subgroupLabel'] as String?,
        location: LatLngDto.fromJson(json['location'] as Map<String, dynamic>),
        arrivalTime: normalizeTimeHhMm(json['arrivalTime']) ?? '10:00',
        departureTime: normalizeTimeHhMm(json['departureTime']) ?? '11:00',
        activityCostCentavos: (json['activityCostCentavos'] as num).toInt(),
        transportToHere: TransportLegDto.fromJson(
          json['transportToHere'] as Map<String, dynamic>,
        ),
        reasonEs: json['reasonEs'] as String? ?? '',
        reasonEn: json['reasonEn'] as String? ?? '',
        matchedIntentTags:
            (json['matchedIntentTags'] as List<dynamic>? ?? const [])
                .map((e) => e.toString())
                .toList(),
        dailySpecial: json['dailySpecial'] == null
            ? null
            : DailySpecialSummaryDto.fromJson(
                json['dailySpecial'] as Map<String, dynamic>,
              ),
      );

  Map<String, dynamic> toJson() => {
        'order': order,
        'placeId': placeId,
        'zone': zone,
        'nameEs': nameEs,
        'nameEn': nameEn,
        'category': category,
        'scale': scale,
        'maxCapacity': maxCapacity,
        'availableSpotsAtArrival': availableSpotsAtArrival,
        'assignedPartySize': assignedPartySize,
        'subgroupLabel': subgroupLabel,
        'location': location.toJson(),
        'arrivalTime': arrivalTime,
        'departureTime': departureTime,
        'activityCostCentavos': activityCostCentavos,
        'transportToHere': transportToHere.toJson(),
        'reasonEs': reasonEs,
        'reasonEn': reasonEn,
        'matchedIntentTags': matchedIntentTags,
        'dailySpecial': dailySpecial?.toJson(),
      };
}

class ReturnTripDto {
  const ReturnTripDto({
    required this.mode,
    this.lineId,
    this.boardingStopId,
    required this.departureTime,
    this.lastDepartureTime,
    required this.costCentavos,
  });

  final String mode;
  final String? lineId;
  final String? boardingStopId;
  final String departureTime;
  final String? lastDepartureTime;
  final int costCentavos;

  factory ReturnTripDto.fromJson(Map<String, dynamic> json) => ReturnTripDto(
        mode: json['mode'] as String? ?? 'transit',
        lineId: json['lineId'] as String?,
        boardingStopId: json['boardingStopId'] as String?,
        departureTime: normalizeTimeHhMm(json['departureTime']) ?? '17:00',
        lastDepartureTime: normalizeTimeHhMm(json['lastDepartureTime']),
        costCentavos: (json['costCentavos'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'mode': mode,
        'lineId': lineId,
        'boardingStopId': boardingStopId,
        'departureTime': departureTime,
        'lastDepartureTime': lastDepartureTime,
        'costCentavos': costCentavos,
      };
}

class BudgetDto {
  const BudgetDto({
    required this.limitCentavos,
    required this.transportCentavos,
    required this.activitiesCentavos,
    required this.totalCentavos,
    required this.remainingCentavos,
    required this.localEconomyShareBp,
    required this.taxiEstimateCentavos,
    required this.savedVsTaxiCentavos,
  });

  final int limitCentavos;
  final int transportCentavos;
  final int activitiesCentavos;
  final int totalCentavos;
  final int remainingCentavos;
  final int localEconomyShareBp;
  final int taxiEstimateCentavos;
  final int savedVsTaxiCentavos;

  factory BudgetDto.fromJson(Map<String, dynamic> json) => BudgetDto(
        limitCentavos: (json['limitCentavos'] as num).toInt(),
        transportCentavos: (json['transportCentavos'] as num).toInt(),
        activitiesCentavos: (json['activitiesCentavos'] as num).toInt(),
        totalCentavos: (json['totalCentavos'] as num).toInt(),
        remainingCentavos: (json['remainingCentavos'] as num).toInt(),
        localEconomyShareBp: (json['localEconomyShareBp'] as num).toInt(),
        taxiEstimateCentavos: (json['taxiEstimateCentavos'] as num?)?.toInt() ?? 0,
        savedVsTaxiCentavos: (json['savedVsTaxiCentavos'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'limitCentavos': limitCentavos,
        'transportCentavos': transportCentavos,
        'activitiesCentavos': activitiesCentavos,
        'totalCentavos': totalCentavos,
        'remainingCentavos': remainingCentavos,
        'localEconomyShareBp': localEconomyShareBp,
        'taxiEstimateCentavos': taxiEstimateCentavos,
        'savedVsTaxiCentavos': savedVsTaxiCentavos,
      };
}

class GuaranteesDto {
  const GuaranteesDto({
    required this.withinBudget,
    required this.allOpenAtArrival,
    required this.capacityVerified,
    required this.returnGuaranteed,
  });

  final bool withinBudget;
  final bool allOpenAtArrival;
  final bool capacityVerified;
  final bool returnGuaranteed;

  factory GuaranteesDto.fromJson(Map<String, dynamic> json) => GuaranteesDto(
        withinBudget: json['withinBudget'] as bool? ?? true,
        allOpenAtArrival: json['allOpenAtArrival'] as bool? ?? true,
        capacityVerified: json['capacityVerified'] as bool? ?? true,
        returnGuaranteed: json['returnGuaranteed'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'withinBudget': withinBudget,
        'allOpenAtArrival': allOpenAtArrival,
        'capacityVerified': capacityVerified,
        'returnGuaranteed': returnGuaranteed,
      };
}

class RouteMetricsDto {
  const RouteMetricsDto({
    required this.totalLatencyMs,
    required this.llmLatencyMs,
    required this.embeddingLatencyMs,
    required this.promptTokens,
    required this.outputTokens,
    required this.estimatedCostUsdMicros,
    this.model,
    required this.candidatesConsidered,
    required this.validationRepairs,
  });

  final int totalLatencyMs;
  final int llmLatencyMs;
  final int embeddingLatencyMs;
  final int promptTokens;
  final int outputTokens;
  final int estimatedCostUsdMicros;
  final String? model;
  final int candidatesConsidered;
  final int validationRepairs;

  factory RouteMetricsDto.fromJson(Map<String, dynamic> json) =>
      RouteMetricsDto(
        totalLatencyMs: (json['totalLatencyMs'] as num?)?.toInt() ?? 0,
        llmLatencyMs: (json['llmLatencyMs'] as num?)?.toInt() ?? 0,
        embeddingLatencyMs: (json['embeddingLatencyMs'] as num?)?.toInt() ?? 0,
        promptTokens: (json['promptTokens'] as num?)?.toInt() ?? 0,
        outputTokens: (json['outputTokens'] as num?)?.toInt() ?? 0,
        estimatedCostUsdMicros:
            (json['estimatedCostUsdMicros'] as num?)?.toInt() ?? 0,
        model: json['model'] as String?,
        candidatesConsidered:
            (json['candidatesConsidered'] as num?)?.toInt() ?? 0,
        validationRepairs: (json['validationRepairs'] as num?)?.toInt() ?? 0,
      );

  Map<String, dynamic> toJson() => {
        'totalLatencyMs': totalLatencyMs,
        'llmLatencyMs': llmLatencyMs,
        'embeddingLatencyMs': embeddingLatencyMs,
        'promptTokens': promptTokens,
        'outputTokens': outputTokens,
        'estimatedCostUsdMicros': estimatedCostUsdMicros,
        'model': model,
        'candidatesConsidered': candidatesConsidered,
        'validationRepairs': validationRepairs,
      };
}

class ItineraryResponse {
  static String? _trimmedOrNull(dynamic raw) {
    if (raw == null) return null;
    final text = raw.toString().trim();
    return text.isEmpty ? null : text;
  }

  const ItineraryResponse({
    required this.itineraryId,
    required this.engine,
    required this.cityId,
    required this.date,
    required this.partySize,
    required this.groupType,
    required this.originRegion,
    required this.hasSubgroupRotation,
    required this.replanCount,
    this.lastReplanBannerEs,
    this.lastReplanBannerEn,
    required this.stops,
    required this.returnTrip,
    required this.budget,
    required this.guarantees,
    required this.polyline,
    required this.summaryEs,
    required this.summaryEn,
    this.assistantMessageEs,
    this.assistantMessageEn,
    required this.metrics,
    required this.warnings,
  });

  final String itineraryId;
  final String engine;
  final String cityId;
  final String date;
  final int partySize;
  final String groupType;
  final String originRegion;
  final bool hasSubgroupRotation;
  final int replanCount;
  final String? lastReplanBannerEs;
  final String? lastReplanBannerEn;
  final List<ItineraryStopDto> stops;
  final ReturnTripDto returnTrip;
  final BudgetDto budget;
  final GuaranteesDto guarantees;
  final List<LatLngDto> polyline;
  final String summaryEs;
  final String summaryEn;
  final String? assistantMessageEs;
  final String? assistantMessageEn;
  final RouteMetricsDto metrics;
  final List<String> warnings;

  /// Returns the localized conversational note from the route assistant
  /// (`es` -> `assistantMessageEs ?? assistantMessageEn`,
  /// `en` -> `assistantMessageEn ?? assistantMessageEs`), or `null` if absent.
  String? localizedAssistantMessage(String languageCode) {
    final es = _trimmedOrNull(assistantMessageEs);
    final en = _trimmedOrNull(assistantMessageEn);
    if (languageCode == 'en') return en ?? es;
    return es ?? en;
  }

  /// True when the itinerary carries warnings or the assistant message explains
  /// a schedule/budget adjustment or unavailable requested stop.
  bool isAssistantAdjustmentNote(String message) {
    if (warnings.isNotEmpty) return true;
    final lower = message.toLowerCase();
    return lower.contains('lo siento') ||
        lower.contains('no encontramos') ||
        lower.contains('no pudimos') ||
        lower.contains('no hay') ||
        lower.contains('ajustamos') ||
        lower.contains('sorry') ||
        lower.contains("couldn't find") ||
        lower.contains('could not find') ||
        lower.contains('unable to') ||
        lower.contains('adjusted');
  }

  String get inferredMobility {
    if (stops.isNotEmpty) {
      final m = stops.first.transportToHere.mode;
      if (m == 'transit' || m == 'charter' || m == 'car') return m;
    }
    return returnTrip.mode;
  }

  ItineraryResponse copyWith({
    int? replanCount,
    String? lastReplanBannerEs,
    String? lastReplanBannerEn,
    List<ItineraryStopDto>? stops,
    ReturnTripDto? returnTrip,
    BudgetDto? budget,
    GuaranteesDto? guarantees,
    List<LatLngDto>? polyline,
    String? assistantMessageEs,
    String? assistantMessageEn,
    List<String>? warnings,
  }) =>
      ItineraryResponse(
        itineraryId: itineraryId,
        engine: engine,
        cityId: cityId,
        date: date,
        partySize: partySize,
        groupType: groupType,
        originRegion: originRegion,
        hasSubgroupRotation: hasSubgroupRotation,
        replanCount: replanCount ?? this.replanCount,
        lastReplanBannerEs: lastReplanBannerEs ?? this.lastReplanBannerEs,
        lastReplanBannerEn: lastReplanBannerEn ?? this.lastReplanBannerEn,
        stops: stops ?? this.stops,
        returnTrip: returnTrip ?? this.returnTrip,
        budget: budget ?? this.budget,
        guarantees: guarantees ?? this.guarantees,
        polyline: polyline ?? this.polyline,
        summaryEs: summaryEs,
        summaryEn: summaryEn,
        assistantMessageEs: assistantMessageEs ?? this.assistantMessageEs,
        assistantMessageEn: assistantMessageEn ?? this.assistantMessageEn,
        metrics: metrics,
        warnings: warnings ?? this.warnings,
      );

  factory ItineraryResponse.fromJson(Map<String, dynamic> json) =>
      ItineraryResponse(
        itineraryId: json['itineraryId'] as String,
        engine: json['engine'] as String? ?? 'ai',
        cityId: json['cityId'] as String,
        date: json['date'] as String,
        partySize: (json['partySize'] as num).toInt(),
        groupType: json['groupType'] as String? ?? 'independent',
        originRegion: json['originRegion'] as String? ?? 'tarija',
        hasSubgroupRotation: json['hasSubgroupRotation'] as bool? ?? false,
        replanCount: (json['replanCount'] as num?)?.toInt() ?? 0,
        lastReplanBannerEs: json['lastReplanBannerEs'] as String?,
        lastReplanBannerEn: json['lastReplanBannerEn'] as String?,
        stops: (json['stops'] as List<dynamic>? ?? const [])
            .map((e) => ItineraryStopDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        returnTrip: ReturnTripDto.fromJson(
          json['returnTrip'] as Map<String, dynamic>,
        ),
        budget: BudgetDto.fromJson(json['budget'] as Map<String, dynamic>),
        guarantees:
            GuaranteesDto.fromJson(json['guarantees'] as Map<String, dynamic>),
        polyline: (json['polyline'] as List<dynamic>? ?? const [])
            .map((e) => LatLngDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        summaryEs: json['summaryEs'] as String? ?? '',
        summaryEn: json['summaryEn'] as String? ?? '',
        assistantMessageEs: _trimmedOrNull(json['assistantMessageEs']),
        assistantMessageEn: _trimmedOrNull(json['assistantMessageEn']),
        metrics: RouteMetricsDto.fromJson(
          json['metrics'] as Map<String, dynamic>? ?? const {},
        ),
        warnings: (json['warnings'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'itineraryId': itineraryId,
        'engine': engine,
        'cityId': cityId,
        'date': date,
        'partySize': partySize,
        'groupType': groupType,
        'originRegion': originRegion,
        'hasSubgroupRotation': hasSubgroupRotation,
        'replanCount': replanCount,
        'lastReplanBannerEs': lastReplanBannerEs,
        'lastReplanBannerEn': lastReplanBannerEn,
        'stops': stops.map((e) => e.toJson()).toList(),
        'returnTrip': returnTrip.toJson(),
        'budget': budget.toJson(),
        'guarantees': guarantees.toJson(),
        'polyline': polyline.map((e) => e.toJson()).toList(),
        'summaryEs': summaryEs,
        'summaryEn': summaryEn,
        if (assistantMessageEs != null)
          'assistantMessageEs': assistantMessageEs,
        if (assistantMessageEn != null)
          'assistantMessageEn': assistantMessageEn,
        'metrics': metrics.toJson(),
        'warnings': warnings,
      };
}

class ReplanStopRequest {
  const ReplanStopRequest({
    required this.rejectedPlaceId,
    this.subgroupLabel,
    this.reason,
    this.autoDispatchNotification = false,
  });

  final String rejectedPlaceId;
  final String? subgroupLabel;
  final String? reason;
  final bool autoDispatchNotification;

  Map<String, dynamic> toJson() => {
        'rejectedPlaceId': rejectedPlaceId,
        'subgroupLabel': subgroupLabel,
        if (reason != null) 'reason': reason,
        'autoDispatchNotification': autoDispatchNotification,
      };
}

class ReplanStopResponse {
  const ReplanStopResponse({
    required this.itineraryId,
    required this.replanCount,
    required this.stopOrder,
    this.subgroupLabel,
    required this.previousPlaceId,
    required this.replacementPlaceId,
    required this.bannerEs,
    required this.bannerEn,
    this.newReservationId,
    required this.updatedItinerary,
  });

  final String itineraryId;
  final int replanCount;
  final int stopOrder;
  final String? subgroupLabel;
  final String previousPlaceId;
  final String replacementPlaceId;
  final String bannerEs;
  final String bannerEn;
  final String? newReservationId;
  final ItineraryResponse updatedItinerary;

  factory ReplanStopResponse.fromJson(Map<String, dynamic> json) =>
      ReplanStopResponse(
        itineraryId: json['itineraryId'] as String,
        replanCount: (json['replanCount'] as num).toInt(),
        stopOrder: (json['stopOrder'] as num).toInt(),
        subgroupLabel: json['subgroupLabel'] as String?,
        previousPlaceId: json['previousPlaceId'] as String,
        replacementPlaceId: json['replacementPlaceId'] as String,
        bannerEs: json['bannerEs'] as String? ?? '',
        bannerEn: json['bannerEn'] as String? ?? '',
        newReservationId: json['newReservationId'] as String?,
        updatedItinerary: ItineraryResponse.fromJson(
          json['updatedItinerary'] as Map<String, dynamic>,
        ),
      );
}
