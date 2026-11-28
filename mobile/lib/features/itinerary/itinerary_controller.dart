import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/network/realtime_service.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/storage/local_cache_store.dart';
import '../../models/itinerary_models.dart';
import '../../models/reservation_models.dart';
import '../explore/catalog_controller.dart';
import 'offline_stop_replacer.dart';

class ReplanAlertInfo {
  const ReplanAlertInfo({
    required this.bannerEs,
    required this.bannerEn,
    this.replacementStop,
    this.requiresManualSwap = false,
  });

  final String bannerEs;
  final String bannerEn;
  final ItineraryStopDto? replacementStop;
  final bool requiresManualSwap;
}

class ItineraryState {
  const ItineraryState({
    this.itinerary,
    this.lastRequest,
    this.baselineComparison,
    this.isGenerating = false,
    this.isLoadingBaseline = false,
    this.isConfirmingAll = false,
    this.isNotifyingReplacement = false,
    this.swappingPlaceId,
    this.reservations = const [],
    this.ratedReservationIds = const {},
    this.replanAlert,
    this.recalculatedOfflineEdge = false,
    this.lastEdgeElapsedMs,
    this.lastError,
  });

  final ItineraryResponse? itinerary;
  final RouteRequest? lastRequest;
  final ItineraryResponse? baselineComparison;
  final bool isGenerating;
  final bool isLoadingBaseline;
  final bool isConfirmingAll;
  final bool isNotifyingReplacement;
  final String? swappingPlaceId;
  final List<ItineraryReservationSummaryDto> reservations;
  final Set<String> ratedReservationIds;
  final ReplanAlertInfo? replanAlert;
  final bool recalculatedOfflineEdge;
  final int? lastEdgeElapsedMs;
  final TerraViaApiException? lastError;

  bool get hasPendingReservations =>
      reservations.any((r) => r.status == 'pending');

  bool get allConfirmed =>
      reservations.isNotEmpty &&
      reservations.every((r) => r.status == 'confirmed');

  ItineraryReservationSummaryDto? reservationForStop(ItineraryStopDto stop) {
    // Match exact placeId + subgroupLabel first, then placeId.
    for (final r in reservations) {
      if (r.placeId == stop.placeId &&
          (r.subgroupLabel ?? '') == (stop.subgroupLabel ?? '')) {
        return r;
      }
    }
    for (final r in reservations) {
      if (r.placeId == stop.placeId) return r;
    }
    return null;
  }

  ItineraryState copyWith({
    ItineraryResponse? itinerary,
    RouteRequest? lastRequest,
    ItineraryResponse? baselineComparison,
    bool clearBaseline = false,
    bool? isGenerating,
    bool? isLoadingBaseline,
    bool? isConfirmingAll,
    bool? isNotifyingReplacement,
    String? swappingPlaceId,
    bool clearSwappingPlaceId = false,
    List<ItineraryReservationSummaryDto>? reservations,
    Set<String>? ratedReservationIds,
    ReplanAlertInfo? replanAlert,
    bool clearReplanAlert = false,
    bool? recalculatedOfflineEdge,
    int? lastEdgeElapsedMs,
    TerraViaApiException? lastError,
    bool clearError = false,
  }) =>
      ItineraryState(
        itinerary: itinerary ?? this.itinerary,
        lastRequest: lastRequest ?? this.lastRequest,
        baselineComparison: clearBaseline
            ? null
            : (baselineComparison ?? this.baselineComparison),
        isGenerating: isGenerating ?? this.isGenerating,
        isLoadingBaseline: isLoadingBaseline ?? this.isLoadingBaseline,
        isConfirmingAll: isConfirmingAll ?? this.isConfirmingAll,
        isNotifyingReplacement:
            isNotifyingReplacement ?? this.isNotifyingReplacement,
        swappingPlaceId: clearSwappingPlaceId
            ? null
            : (swappingPlaceId ?? this.swappingPlaceId),
        reservations: reservations ?? this.reservations,
        ratedReservationIds: ratedReservationIds ?? this.ratedReservationIds,
        replanAlert:
            clearReplanAlert ? null : (replanAlert ?? this.replanAlert),
        recalculatedOfflineEdge:
            recalculatedOfflineEdge ?? this.recalculatedOfflineEdge,
        lastEdgeElapsedMs: lastEdgeElapsedMs ?? this.lastEdgeElapsedMs,
        lastError: clearError ? null : (lastError ?? this.lastError),
      );
}

final itineraryProvider = NotifierProvider<ItineraryController, ItineraryState>(
  ItineraryController.new,
);

class ItineraryController extends Notifier<ItineraryState> {
  StreamSubscription<ItineraryReservationSummaryDto>? _reservationSub;
  Timer? _pollingTimer;
  final _offlineReplacer = const OfflineStopReplacer();
  bool _handlingRejection = false;

  @override
  ItineraryState build() {
    final cache = ref.read(localCacheStoreProvider);
    final cachedItinerary = cache.getActiveItinerary();
    final cachedRequest = cache.getActiveRouteRequest();
    final cachedReservations = cache.getActiveReservations();
    final ratedIds = cache.getRatedReservationIds();

    _bindRealtimeReservationStream();

    if (cachedItinerary != null &&
        cachedReservations.any((r) => r.status == 'pending')) {
      Future.microtask(() => _startLiveTracking(cachedItinerary.itineraryId));
    }

    ref.onDispose(() {
      _pollingTimer?.cancel();
      _reservationSub?.cancel();
    });

    return ItineraryState(
      itinerary: cachedItinerary,
      lastRequest: cachedRequest,
      reservations: cachedReservations,
      ratedReservationIds: ratedIds,
    );
  }

  void _bindRealtimeReservationStream() {
    _reservationSub?.cancel();
    final realtime = ref.read(realtimeServiceProvider);
    _reservationSub = realtime.reservationsStream.listen((event) {
      final active = state.itinerary;
      if (active == null) return;
      _mergeReservationAndReact(event, active);
    });
  }

  Future<bool> generateAiRoute(RouteRequest request) async {
    final api = ref.read(terraViaApiClientProvider);
    final cache = ref.read(localCacheStoreProvider);

    state = state.copyWith(
      isGenerating: true,
      clearError: true,
      clearBaseline: true,
      clearReplanAlert: true,
      recalculatedOfflineEdge: false,
    );

    try {
      final itinerary = await api.generateAiRoute(request);
      _stopLiveTracking();
      await cache.saveActiveItinerary(itinerary);
      await cache.saveActiveRouteRequest(request);
      await cache.saveActiveReservations(const []);

      state = state.copyWith(
        itinerary: itinerary,
        lastRequest: request,
        reservations: const [],
        isGenerating: false,
        clearError: true,
        clearBaseline: true,
        clearReplanAlert: true,
        recalculatedOfflineEdge: false,
      );
      ref.read(appSettingsProvider.notifier).setOfflineOverride(false);
      ref.read(appSettingsProvider.notifier).setTab(2);
      return true;
    } on TerraViaApiException catch (e) {
      if (e.isNetworkError) {
        ref.read(appSettingsProvider.notifier).setOfflineOverride(true);
      }
      state = state.copyWith(isGenerating: false, lastError: e);
      return false;
    } catch (e) {
      state = state.copyWith(
        isGenerating: false,
        lastError: TerraViaApiException(message: e.toString()),
      );
      return false;
    }
  }

  /// 1-tap Express Route (`2.5 - 3h`, 1 artisanal winery + 1 homemade kitchen).
  Future<bool> generateExpressRoute({
    required String cityId,
    required String languageCode,
    int partySize = 2,
    String mobility = 'transit',
  }) async {
    final now = DateTime.now();
    // Clamp sensible express window (2h 45m) within valid backend hours 06:00..23:30
    int startHour = now.hour;
    int startMin = now.minute >= 30 ? 30 : 0;
    if (startHour < 9 || startHour > 16) {
      startHour = 10;
      startMin = 0;
    }
    final startTotalMin = startHour * 60 + startMin;
    final endTotalMin = startTotalMin + 165; // 2h 45m
    final startStr = _formatMinutes(startTotalMin);
    final endStr = _formatMinutes(endTotalMin);
    final dateStr =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final request = RouteRequest(
      cityId: cityId,
      date: dateStr,
      startTime: startStr,
      endTime: endStr,
      budgetCentavos: partySize * 12000,
      partySize: partySize,
      groupType: partySize <= 6 ? 'independent' : 'delegation',
      originRegion: 'tarija',
      mobility: partySize > 8 ? 'charter' : mobility,
      intent: languageCode == 'en'
          ? 'Express 2.5h trip: 1 artisanal family winery and 1 nearby homemade food kitchen'
          : 'Ruta express de 2.5 horas: 1 bodega artesanal familiar y 1 comedor de comida casera cercano',
      language: languageCode,
    );
    return generateAiRoute(request);
  }

  /// Live X-Ray comparison: calls `/generate-baseline` with the exact same `RouteRequest`.
  Future<void> loadBaselineForXRay() async {
    if (state.baselineComparison != null || state.isLoadingBaseline) return;
    final active = state.itinerary;
    if (active == null) return;

    final req = state.lastRequest ?? _reconstructRequestFromItinerary(active);
    state = state.copyWith(isLoadingBaseline: true, clearError: true);

    try {
      final api = ref.read(terraViaApiClientProvider);
      final baseline = await api.generateBaselineRoute(req);
      state = state.copyWith(
        baselineComparison: baseline,
        isLoadingBaseline: false,
      );
    } on TerraViaApiException catch (e) {
      state = state.copyWith(isLoadingBaseline: false, lastError: e);
    } catch (e) {
      state = state.copyWith(
        isLoadingBaseline: false,
        lastError: TerraViaApiException(message: e.toString()),
      );
    }
  }

  /// 1-click parallel confirmation of all reservable stops in the active itinerary.
  Future<bool> confirmAll() async {
    final active = state.itinerary;
    if (active == null) return false;

    state = state.copyWith(isConfirmingAll: true, clearError: true);
    try {
      final api = ref.read(terraViaApiClientProvider);
      final batch = await api.confirmAllItinerary(active.itineraryId);
      final summaries = batch.reservations.map((r) => r.toSummary()).toList();
      await ref.read(localCacheStoreProvider).saveActiveReservations(summaries);

      state = state.copyWith(
        reservations: summaries,
        isConfirmingAll: false,
      );

      await _startLiveTracking(active.itineraryId);
      return true;
    } on TerraViaApiException catch (e) {
      state = state.copyWith(isConfirmingAll: false, lastError: e);
      return false;
    } catch (e) {
      state = state.copyWith(
        isConfirmingAll: false,
        lastError: TerraViaApiException(message: e.toString()),
      );
      return false;
    }
  }

  /// Sends a single reservation notification to the newly assigned replacement stop.
  Future<bool> notifyReplacementStop(ItineraryStopDto replacementStop) async {
    final active = state.itinerary;
    if (active == null) return false;

    state = state.copyWith(isNotifyingReplacement: true, clearError: true);
    try {
      final lang = ref.read(appSettingsProvider).language.code;
      final api = ref.read(terraViaApiClientProvider);
      final created = await api.createReservation(
        CreateReservationRequest(
          placeId: replacementStop.placeId,
          itineraryId: active.itineraryId,
          stopOrder: replacementStop.order,
          subgroupLabel: replacementStop.subgroupLabel,
          visitDate: active.date,
          arrivalTime: replacementStop.arrivalTime,
          partySize: replacementStop.assignedPartySize,
          groupType: active.groupType,
          originRegion: active.originRegion,
          touristLanguage: lang,
        ),
      );

      final nextList = [
        for (final r in state.reservations)
          if (r.reservationId != created.reservationId &&
              !(r.placeId == created.placeId &&
                  (r.subgroupLabel ?? '') == (created.subgroupLabel ?? '')))
            r,
        created.toSummary(),
      ];
      await ref.read(localCacheStoreProvider).saveActiveReservations(nextList);

      state = state.copyWith(
        reservations: nextList,
        isNotifyingReplacement: false,
        clearReplanAlert: true,
      );
      await _startLiveTracking(active.itineraryId);
      return true;
    } on TerraViaApiException catch (e) {
      state = state.copyWith(isNotifyingReplacement: false, lastError: e);
      return false;
    } catch (e) {
      state = state.copyWith(
        isNotifyingReplacement: false,
        lastError: TerraViaApiException(message: e.toString()),
      );
      return false;
    }
  }

  /// Swaps a stop: online via `/replan-stop`, or offline via pure Dart `OfflineStopReplacer` (`< 15 ms`).
  Future<bool> swapStop(ItineraryStopDto stop) async {
    final active = state.itinerary;
    if (active == null) return false;

    final isOffline = ref.read(appSettingsProvider).isOffline;
    state = state.copyWith(swappingPlaceId: stop.placeId, clearError: true);

    if (!isOffline) {
      try {
        final api = ref.read(terraViaApiClientProvider);
        final replanned = await api.replanStop(
          active.itineraryId,
          ReplanStopRequest(
            rejectedPlaceId: stop.placeId,
            subgroupLabel: stop.subgroupLabel,
            reason: 'manual_change',
            autoDispatchNotification: false,
          ),
        );
        await ref
            .read(localCacheStoreProvider)
            .saveActiveItinerary(replanned.updatedItinerary);

        ItineraryStopDto? newStop;
        for (final s in replanned.updatedItinerary.stops) {
          if (s.placeId == replanned.replacementPlaceId) {
            newStop = s;
            break;
          }
        }

        state = state.copyWith(
          itinerary: replanned.updatedItinerary,
          clearSwappingPlaceId: true,
          clearBaseline: true,
          recalculatedOfflineEdge: false,
          replanAlert: ReplanAlertInfo(
            bannerEs: replanned.bannerEs,
            bannerEn: replanned.bannerEn,
            replacementStop: newStop,
          ),
        );
        return true;
      } on TerraViaApiException catch (e) {
        if (!e.isNetworkError) {
          state = state.copyWith(clearSwappingPlaceId: true, lastError: e);
          return false;
        }
        // Network dropped mid-trip -> seamlessly fall through to Edge offline replacer!
        ref.read(appSettingsProvider.notifier).setOfflineOverride(true);
      }
    }

    // Offline / Edge deterministic Dart swap (< 15 ms)
    final catalog = ref.read(catalogProvider).catalog ??
        ref.read(localCacheStoreProvider).getCatalog(active.cityId);
    if (catalog == null) {
      state = state.copyWith(
        clearSwappingPlaceId: true,
        lastError: const TerraViaApiException(
          code: 'NO_REPLACEMENT_AVAILABLE',
          message: 'Local catalog unavailable for offline swap.',
        ),
      );
      return false;
    }

    final edgeResult = _offlineReplacer.replaceStop(
      itinerary: active,
      targetStop: stop,
      catalog: catalog,
    );
    if (edgeResult == null) {
      state = state.copyWith(
        clearSwappingPlaceId: true,
        lastError: const TerraViaApiException(
          code: 'NO_REPLACEMENT_AVAILABLE',
          message: 'No compatible offline replacement found in local cache.',
        ),
      );
      return false;
    }

    await ref
        .read(localCacheStoreProvider)
        .saveActiveItinerary(edgeResult.updatedItinerary);

    state = state.copyWith(
      itinerary: edgeResult.updatedItinerary,
      clearSwappingPlaceId: true,
      recalculatedOfflineEdge: true,
      lastEdgeElapsedMs: edgeResult.elapsedMs,
      replanAlert: ReplanAlertInfo(
        bannerEs: edgeResult.updatedItinerary.lastReplanBannerEs ?? '',
        bannerEn: edgeResult.updatedItinerary.lastReplanBannerEn ?? '',
      ),
    );
    return true;
  }

  /// Submits a verified 1..5 star rating for a confirmed reservation and updates Catalog in memory.
  Future<bool> rateConfirmedReservation({
    required String reservationId,
    required int stars,
    String? comment,
  }) async {
    try {
      final api = ref.read(terraViaApiClientProvider);
      final res = await api.rateReservation(
        reservationId,
        RateReservationRequest(stars: stars, comment: comment),
      );
      await ref
          .read(localCacheStoreProvider)
          .markReservationRated(reservationId);
      await ref.read(catalogProvider.notifier).applyPlaceRatingUpdate(
            placeId: res.placeId,
            newRatingAvg: res.newRatingAvg,
            newRatingCount: res.newRatingCount,
          );
      state = state.copyWith(
        ratedReservationIds: {...state.ratedReservationIds, reservationId},
        clearError: true,
      );
      return true;
    } on TerraViaApiException catch (e) {
      if (e.code == 'RESERVATION_ALREADY_RATED') {
        await ref
            .read(localCacheStoreProvider)
            .markReservationRated(reservationId);
        state = state.copyWith(
          ratedReservationIds: {...state.ratedReservationIds, reservationId},
          lastError: e,
        );
        return false;
      }
      state = state.copyWith(lastError: e);
      return false;
    } catch (e) {
      state = state.copyWith(
        lastError: TerraViaApiException(message: e.toString()),
      );
      return false;
    }
  }

  void dismissReplanAlert() {
    state = state.copyWith(clearReplanAlert: true);
  }

  void clearError() {
    state = state.copyWith(clearError: true);
  }

  /// Starts dual safety net: Supabase Realtime channel + 3s fallback HTTP polling while pending.
  Future<void> _startLiveTracking(String itineraryId) async {
    await ref
        .read(realtimeServiceProvider)
        .subscribeItineraryReservations(itineraryId);

    _pollingTimer?.cancel();
    _pollingTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      _pollReservations(itineraryId);
    });
  }

  void _stopLiveTracking() {
    _pollingTimer?.cancel();
    _pollingTimer = null;
    ref.read(realtimeServiceProvider).unsubscribeItineraryReservations();
  }

  Future<void> _pollReservations(String itineraryId) async {
    final active = state.itinerary;
    if (active == null || active.itineraryId != itineraryId) {
      _stopLiveTracking();
      return;
    }
    if (!state.hasPendingReservations) {
      _pollingTimer?.cancel();
      _pollingTimer = null;
      return;
    }

    try {
      final api = ref.read(terraViaApiClientProvider);
      final res = await api.getItineraryReservations(itineraryId);
      await ref
          .read(localCacheStoreProvider)
          .saveActiveReservations(res.reservations);

      final hadRejectedWithReplacement = res.reservations.any(
        (r) =>
            r.status == 'rejected' &&
            r.replacedByPlaceId != null &&
            r.replacedByPlaceId!.isNotEmpty,
      );
      final hadRejectedWithoutReplacement = res.reservations.any(
        (r) =>
            r.status == 'rejected' &&
            (r.replacedByPlaceId == null || r.replacedByPlaceId!.isEmpty),
      );

      state = state.copyWith(reservations: res.reservations);

      if (res.replanCount > active.replanCount || hadRejectedWithReplacement) {
        final rejected = res.reservations.firstWhere(
          (r) => r.status == 'rejected' && r.replacedByPlaceId != null,
          orElse: () => res.reservations.first,
        );
        await _reloadReplannedItinerary(
          itineraryId,
          replacedByPlaceId: rejected.replacedByPlaceId,
        );
      } else if (hadRejectedWithoutReplacement && state.replanAlert == null) {
        state = state.copyWith(
          replanAlert: const ReplanAlertInfo(
            bannerEs:
                'Un establecimiento reportó sin cupo y no hubo reemplazo automático. Toca "Cambiar parada" para elegir otra opción.',
            bannerEn:
                'An establishment reported no availability and no automatic replacement was found. Tap "Swap stop" to choose another option.',
            requiresManualSwap: true,
          ),
        );
      }

      if (!state.hasPendingReservations) {
        _pollingTimer?.cancel();
        _pollingTimer = null;
      }
    } catch (_) {
      // Silently tolerate transient polling failures during demo.
    }
  }

  Future<void> _mergeReservationAndReact(
    ItineraryReservationSummaryDto incoming,
    ItineraryResponse active,
  ) async {
    final updatedList = <ItineraryReservationSummaryDto>[
      for (final existing in state.reservations)
        if (existing.reservationId != incoming.reservationId) existing,
      incoming,
    ];
    await ref
        .read(localCacheStoreProvider)
        .saveActiveReservations(updatedList);
    state = state.copyWith(reservations: updatedList);

    if (incoming.status == 'rejected') {
      if (incoming.replacedByPlaceId != null &&
          incoming.replacedByPlaceId!.isNotEmpty) {
        await _reloadReplannedItinerary(
          active.itineraryId,
          replacedByPlaceId: incoming.replacedByPlaceId,
        );
      } else {
        state = state.copyWith(
          replanAlert: const ReplanAlertInfo(
            bannerEs:
                'El establecimiento reportó sin cupo y no hubo reemplazo automático. Puedes cambiar la parada manualmente.',
            bannerEn:
                'The venue reported no availability and no automatic replacement was found. You can swap the stop manually.',
            requiresManualSwap: true,
          ),
        );
      }
    }

    if (!state.hasPendingReservations) {
      _pollingTimer?.cancel();
      _pollingTimer = null;
    }
  }

  Future<void> _reloadReplannedItinerary(
    String itineraryId, {
    String? replacedByPlaceId,
  }) async {
    if (_handlingRejection) return;
    _handlingRejection = true;
    try {
      final api = ref.read(terraViaApiClientProvider);
      final refreshed = await api.getItinerary(itineraryId);
      await ref.read(localCacheStoreProvider).saveActiveItinerary(refreshed);

      ItineraryStopDto? newStop;
      if (replacedByPlaceId != null) {
        for (final s in refreshed.stops) {
          if (s.placeId == replacedByPlaceId) {
            newStop = s;
            break;
          }
        }
      }

      state = state.copyWith(
        itinerary: refreshed,
        recalculatedOfflineEdge: false,
        replanAlert: ReplanAlertInfo(
          bannerEs: refreshed.lastReplanBannerEs ??
              'Parada reorganizada automáticamente en el mismo horario sin exceder tu presupuesto.',
          bannerEn: refreshed.lastReplanBannerEn ??
              'Stop automatically reorganized in the same time slot within your budget.',
          replacementStop: newStop,
        ),
      );
    } catch (_) {
      // Polling will retry if needed.
    } finally {
      _handlingRejection = false;
    }
  }

  RouteRequest _reconstructRequestFromItinerary(ItineraryResponse it) {
    final start = it.stops.isNotEmpty ? it.stops.first.arrivalTime : '10:00';
    final end = it.returnTrip.departureTime;
    return RouteRequest(
      cityId: it.cityId,
      date: it.date,
      startTime: start,
      endTime: end,
      budgetCentavos: it.budget.limitCentavos,
      partySize: it.partySize,
      groupType: it.groupType,
      originRegion: it.originRegion,
      mobility: it.inferredMobility,
      intent: it.summaryEs.length > 220
          ? it.summaryEs.substring(0, 220)
          : it.summaryEs,
      language: ref.read(appSettingsProvider).language.code,
    );
  }

  static String _formatMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(6 * 60, 23 * 60 + 30);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }
}
