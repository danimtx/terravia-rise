import 'dart:math' as math;
import '../../models/catalog_models.dart';
import '../../models/itinerary_models.dart';

class OfflineSwapResult {
  const OfflineSwapResult({
    required this.updatedItinerary,
    required this.previousPlace,
    required this.replacementPlace,
    required this.elapsedMs,
  });

  final ItineraryResponse updatedItinerary;
  final ItineraryStopDto previousPlace;
  final PlaceDto replacementPlace;
  final int elapsedMs;
}

/// Pure deterministic Dart engine (`< 15 ms`, zero network) for swapping a stop
/// while in Airplane Mode / rural valleys without 4G connectivity.
/// Strictly respects opening hours, daily updates, max capacity / override,
/// Haversine <= 2.5 km subgroup cohesion, transit walk <= 20 min & last return,
/// and exact integer centavos budget math.
class OfflineStopReplacer {
  const OfflineStopReplacer();

  static const Set<String> _smallProducerScales = {
    'family',
    'artisanal',
    'community',
  };

  OfflineSwapResult? replaceStop({
    required ItineraryResponse itinerary,
    required ItineraryStopDto targetStop,
    required CatalogResponse catalog,
  }) {
    final sw = Stopwatch()..start();

    final usedPlaceIds = itinerary.stops.map((s) => s.placeId).toSet();
    final oldPlace = catalog.placeById(targetStop.placeId);
    final mobility = itinerary.inferredMobility;
    final weekdayKey = _weekdayKeyFromIsoDate(itinerary.date);

    // Find partner subgroup stop (if A or B) to verify <= 2.5 km cohesion.
    ItineraryStopDto? partnerStop;
    if (targetStop.subgroupLabel != null) {
      for (final s in itinerary.stops) {
        if (s.placeId != targetStop.placeId &&
            s.subgroupLabel != null &&
            s.subgroupLabel != targetStop.subgroupLabel &&
            s.arrivalTime == targetStop.arrivalTime) {
          partnerStop = s;
          break;
        }
      }
    }

    // Build ordered candidate pool:
    // 1) Precomputed similarPlaceIds from oldPlace
    // 2) Same category & same zone
    // 3) Same category across city
    final orderedCandidates = <PlaceDto>[];
    final seenIds = <String>{};

    void addCandidate(PlaceDto? place) {
      if (place == null) return;
      if (usedPlaceIds.contains(place.id)) return;
      if (seenIds.add(place.id)) {
        orderedCandidates.add(place);
      }
    }

    if (oldPlace != null) {
      for (final simId in oldPlace.similarPlaceIds) {
        addCandidate(catalog.placeById(simId));
      }
    }
    for (final p in catalog.places) {
      if (p.category == targetStop.category && p.zone == targetStop.zone) {
        addCandidate(p);
      }
    }
    for (final p in catalog.places) {
      if (p.category == targetStop.category) {
        addCandidate(p);
      }
    }

    final maxAllowedStopCost =
        itinerary.budget.remainingCentavos + targetStop.activityCostCentavos;

    PlaceDto? chosen;
    DailyUpdateDto? chosenUpdate;
    int chosenStopCost = 0;

    for (final candidate in orderedCandidates) {
      final daily = catalog.dailyUpdateForPlace(candidate.id);

      // Check open today & opening hours & availableUntil
      if (daily != null && !daily.isOpenToday) continue;
      if (!_isOpenDuring(
        candidate.openingHours,
        weekdayKey,
        targetStop.arrivalTime,
        targetStop.departureTime,
      )) {
        continue;
      }
      if (daily?.availableUntil != null) {
        final untilMin = _toMinutes(daily!.availableUntil!);
        final depMin = _toMinutes(targetStop.departureTime);
        if (depMin > untilMin) continue;
      }

      // Check capacity
      final effectiveCapacity = daily?.capacityOverride ?? candidate.maxCapacity;
      if (effectiveCapacity < targetStop.assignedPartySize) continue;

      // Check subgroup cohesion (Haversine <= 2.5 km)
      if (partnerStop != null) {
        final distKm = haversineKm(
          candidate.location.lat,
          candidate.location.lng,
          partnerStop.location.lat,
          partnerStop.location.lng,
        );
        if (distKm > 2.5) continue;
      }

      // Check transit walk <= 20 min, non-suspended line, and lastReturnDeparture
      if (mobility == 'transit') {
        final nearest = candidate.nearestStop;
        if (nearest == null || nearest.walkMin > 20) continue;
        final line = catalog.lineById(nearest.lineId);
        if (line != null) {
          if (line.isSuspended) continue;
          final lastRet = _toMinutes(line.lastReturnDeparture);
          final depMin = _toMinutes(targetStop.departureTime);
          if (depMin + nearest.walkMin > lastRet) continue;
        }
      }

      // Check exact integer centavos budget
      final effectivePricePp =
          daily?.priceCentavos ?? candidate.pricePerPersonCentavos;
      final candidateCost = effectivePricePp * targetStop.assignedPartySize;
      if (candidateCost > maxAllowedStopCost) continue;

      chosen = candidate;
      chosenUpdate = daily;
      chosenStopCost = candidateCost;
      break;
    }

    if (chosen == null) {
      sw.stop();
      return null;
    }

    final effectiveCap = chosenUpdate?.capacityOverride ?? chosen.maxCapacity;
    final replacementStop = ItineraryStopDto(
      order: targetStop.order,
      placeId: chosen.id,
      zone: chosen.zone,
      nameEs: chosen.nameEs,
      nameEn: chosen.nameEn,
      category: chosen.category,
      scale: chosen.scale,
      maxCapacity: effectiveCap,
      availableSpotsAtArrival: effectiveCap,
      assignedPartySize: targetStop.assignedPartySize,
      subgroupLabel: targetStop.subgroupLabel,
      location: chosen.location,
      arrivalTime: targetStop.arrivalTime,
      departureTime: targetStop.departureTime,
      activityCostCentavos: chosenStopCost,
      transportToHere: TransportLegDto(
        mode: targetStop.transportToHere.mode,
        lineId: chosen.nearestStop?.lineId ?? targetStop.transportToHere.lineId,
        costCentavos: targetStop.transportToHere.costCentavos,
        durationMin: targetStop.transportToHere.durationMin,
        walkMin: chosen.nearestStop?.walkMin ?? targetStop.transportToHere.walkMin,
      ),
      reasonEs:
          'Reemplazo determinista sin conexión respetando horario, cupo ($effectiveCap pers.) y saldo en Bs.',
      reasonEn:
          'Offline deterministic replacement respecting schedule, capacity ($effectiveCap pax) and exact Bs budget.',
      matchedIntentTags: chosen.tags.take(3).toList(),
      dailySpecial: chosenUpdate != null && chosenUpdate.isOpenToday && chosenUpdate.hasSpecialText
          ? DailySpecialSummaryDto(
              specialEs: chosenUpdate.specialEs,
              specialEn: chosenUpdate.specialEn,
              priceCentavos: chosenUpdate.priceCentavos,
              availableUntil: chosenUpdate.availableUntil,
            )
          : null,
    );

    final updatedStops = itinerary.stops
        .map(
          (s) => (s.placeId == targetStop.placeId &&
                  s.order == targetStop.order &&
                  s.subgroupLabel == targetStop.subgroupLabel)
              ? replacementStop
              : s,
        )
        .toList();

    // Exact integer centavos recalculation
    final newActivities = itinerary.budget.activitiesCentavos -
        targetStop.activityCostCentavos +
        chosenStopCost;
    final newTotal = itinerary.budget.transportCentavos + newActivities;
    final newRemaining = itinerary.budget.limitCentavos - newTotal;

    final newLocalEconomyShareBp = _computeLocalEconomyShareBp(
      stops: updatedStops,
      mobility: mobility,
      transportCentavos: itinerary.budget.transportCentavos,
      totalCentavos: newTotal,
    );

    final updatedBudget = BudgetDto(
      limitCentavos: itinerary.budget.limitCentavos,
      transportCentavos: itinerary.budget.transportCentavos,
      activitiesCentavos: newActivities,
      totalCentavos: newTotal,
      remainingCentavos: newRemaining,
      localEconomyShareBp: newLocalEconomyShareBp,
      taxiEstimateCentavos: itinerary.budget.taxiEstimateCentavos,
      savedVsTaxiCentavos: itinerary.budget.savedVsTaxiCentavos,
    );

    // Update polyline cleanly using existing start/end anchors + updated stops
    final newPolyline = <LatLngDto>[
      if (itinerary.polyline.isNotEmpty) itinerary.polyline.first,
      ...updatedStops.map((s) => s.location),
      if (itinerary.polyline.length > 1) itinerary.polyline.last,
    ];

    final bannerEs =
        'Reemplazo Edge sin conexión: ${targetStop.nameEs} → ${chosen.nameEs} (${targetStop.arrivalTime}–${targetStop.departureTime}).';
    final bannerEn =
        'Offline Edge replacement: ${targetStop.nameEn} → ${chosen.nameEn} (${targetStop.arrivalTime}–${targetStop.departureTime}).';

    final updatedItinerary = itinerary.copyWith(
      replanCount: itinerary.replanCount + 1,
      lastReplanBannerEs: bannerEs,
      lastReplanBannerEn: bannerEn,
      stops: updatedStops,
      budget: updatedBudget,
      guarantees: GuaranteesDto(
        withinBudget: newRemaining >= 0,
        allOpenAtArrival: true,
        capacityVerified: true,
        returnGuaranteed: itinerary.guarantees.returnGuaranteed,
      ),
      polyline: newPolyline,
    );

    sw.stop();
    return OfflineSwapResult(
      updatedItinerary: updatedItinerary,
      previousPlace: targetStop,
      replacementPlace: chosen,
      elapsedMs: sw.elapsedMilliseconds,
    );
  }

  static int _computeLocalEconomyShareBp({
    required List<ItineraryStopDto> stops,
    required String mobility,
    required int transportCentavos,
    required int totalCentavos,
  }) {
    if (totalCentavos <= 0) return 10000;
    var smallProdActivities = 0;
    for (final stop in stops) {
      if (_smallProducerScales.contains(stop.scale)) {
        smallProdActivities += stop.activityCostCentavos;
      }
    }
    final localTransport =
        (mobility == 'transit' || mobility == 'charter') ? transportCentavos : 0;
    final bp = (((smallProdActivities + localTransport) * 10000.0) / totalCentavos)
        .round();
    return bp.clamp(0, 10000);
  }

  static bool _isOpenDuring(
    Map<String, List<List<String>>> openingHours,
    String weekdayKey,
    String arrivalHhMm,
    String departureHhMm,
  ) {
    if (openingHours.isEmpty) return true;
    final intervals = openingHours[weekdayKey];
    if (intervals == null || intervals.isEmpty) return false;
    final arr = _toMinutes(arrivalHhMm);
    final dep = _toMinutes(departureHhMm);
    for (final range in intervals) {
      if (range.length < 2) continue;
      final openMin = _toMinutes(range[0]);
      final closeMin = _toMinutes(range[1]);
      if (arr >= openMin && dep <= closeMin) {
        return true;
      }
    }
    return false;
  }

  static String _weekdayKeyFromIsoDate(String isoDate) {
    final dt = DateTime.tryParse(isoDate) ?? DateTime.now();
    return switch (dt.weekday) {
      DateTime.monday => 'mon',
      DateTime.tuesday => 'tue',
      DateTime.wednesday => 'wed',
      DateTime.thursday => 'thu',
      DateTime.friday => 'fri',
      DateTime.saturday => 'sat',
      DateTime.sunday => 'sun',
      _ => 'sat',
    };
  }

  static int _toMinutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return 0;
    final h = int.tryParse(parts[0]) ?? 0;
    final m = int.tryParse(parts[1]) ?? 0;
    return h * 60 + m;
  }

  /// Great-circle Haversine distance in kilometers.
  static double haversineKm(
    double lat1,
    double lon1,
    double lat2,
    double lon2,
  ) {
    const r = 6371.0;
    final dLat = _degToRad(lat2 - lat1);
    final dLon = _degToRad(lon2 - lon1);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_degToRad(lat1)) *
            math.cos(_degToRad(lat2)) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return r * c;
  }

  static double _degToRad(double deg) => deg * math.pi / 180.0;
}
