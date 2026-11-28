import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terravia_mobile/core/i18n/app_strings.dart';
import 'package:terravia_mobile/core/network/api_client.dart';
import 'package:terravia_mobile/core/network/street_routing_service.dart';
import 'package:terravia_mobile/core/state/app_settings_controller.dart';
import 'package:terravia_mobile/core/storage/local_cache_store.dart';
import 'package:terravia_mobile/core/theme/terravia_theme.dart';
import 'package:terravia_mobile/features/builder/widgets/xray_comparison_sheet.dart';
import 'package:terravia_mobile/features/explore/catalog_controller.dart';
import 'package:terravia_mobile/features/itinerary/active_itinerary_screen.dart';
import 'package:terravia_mobile/features/itinerary/itinerary_controller.dart';
import 'package:terravia_mobile/features/itinerary/widgets/assistant_message_card.dart';
import 'package:terravia_mobile/features/itinerary/widgets/subgroup_rotation_card.dart';
import 'package:terravia_mobile/models/catalog_models.dart';
import 'package:terravia_mobile/models/itinerary_models.dart';
import 'package:terravia_mobile/models/reservation_models.dart';

class _FakeStreetRouting extends StreetRoutingService {
  @override
  Future<StreetRouteData> fetchRoute(
    List<LatLng> waypoints, {
    List<String>? stopNames,
  }) async =>
      StreetRouteData(
        points: waypoints,
        steps: const [],
        totalDistanceMeters: 5000,
        totalDurationSeconds: 600,
        isStreetSnapped: true,
      );
}

class _ReplanFakeApiClient extends TerraViaApiClient {
  _ReplanFakeApiClient({
    this.replanHandler,
    this.reservationsHandler,
    this.getItineraryHandler,
  }) : super(
          baseUrl: 'https://terravia-rise-api.onrender.com',
          clientSessionId: '00000000-0000-0000-0000-000000000099',
        );

  final Future<ReplanStopResponse> Function(
    String itineraryId,
    ReplanStopRequest request,
  )? replanHandler;

  final Future<ItineraryReservationsResponse> Function(String itineraryId)?
      reservationsHandler;

  final Future<ItineraryResponse> Function(String itineraryId)?
      getItineraryHandler;

  final List<ReplanStopRequest> replanCalls = [];
  int getItineraryCalls = 0;
  int getReservationsCalls = 0;

  @override
  Future<AppSessionResponse> createAuthSession() async =>
      const AppSessionResponse(realtimeEnabled: false);

  @override
  Future<List<CityDto>> getCities() async => const [];

  @override
  Future<CatalogFetchResult> getCityCatalog(
    String cityId, {
    String? ifNoneMatch,
  }) async =>
      CatalogFetchResult(
        notModified: false,
        etag: '"v1"',
        catalog: _sampleCatalog(),
      );

  @override
  Future<ReplanStopResponse> replanStop(
    String itineraryId,
    ReplanStopRequest request,
  ) async {
    replanCalls.add(request);
    if (replanHandler != null) {
      return replanHandler!(itineraryId, request);
    }
    throw const TerraViaApiException(
      statusCode: 422,
      code: 'NO_REPLACEMENT_AVAILABLE',
      message: 'No replacement configured in test.',
    );
  }

  @override
  Future<ItineraryReservationsResponse> getItineraryReservations(
    String itineraryId,
  ) async {
    getReservationsCalls++;
    if (reservationsHandler != null) {
      return reservationsHandler!(itineraryId);
    }
    return ItineraryReservationsResponse(
      itineraryId: itineraryId,
      replanCount: 0,
      reservations: const [],
    );
  }

  @override
  Future<ItineraryResponse> getItinerary(String itineraryId) async {
    getItineraryCalls++;
    if (getItineraryHandler != null) {
      return getItineraryHandler!(itineraryId);
    }
    return _sampleItinerary();
  }

  @override
  Future<ItineraryResponse> generateBaselineRoute(RouteRequest request) async =>
      _sampleItinerary(
        assistantMessageEs: 'Ruta base determinista armada sin IA.',
        assistantMessageEn: 'Deterministic baseline route built without AI.',
      );

  @override
  Future<BatchReservationsResponse> confirmAllItinerary(
    String itineraryId, {
    String? note,
  }) async {
    throw const TerraViaApiException(
      statusCode: 500,
      code: 'INTERNAL_ERROR',
      message: 'Simulated backend failure on confirm-all.',
    );
  }
}

const _placeOldId = '11111111-1111-1111-1111-111111111111';
const _placeNewId = '22222222-2222-2222-2222-222222222222';
const _itineraryId = 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa';

ItineraryStopDto _stopOld({int order = 1, String? subgroupLabel}) =>
    ItineraryStopDto(
      order: order,
      placeId: _placeOldId,
      zone: 'valle_concepcion',
      nameEs: 'Viñedo Don Benigno',
      nameEn: 'Don Benigno Vineyard',
      category: 'winery',
      scale: 'family',
      maxCapacity: 14,
      availableSpotsAtArrival: 14,
      assignedPartySize: 4,
      subgroupLabel: subgroupLabel,
      location: const LatLngDto(lat: -21.6945, lng: -64.6430),
      arrivalTime: '10:30',
      departureTime: '11:30',
      activityCostCentavos: 14000,
      transportToHere: const TransportLegDto(
        mode: 'transit',
        costCentavos: 2800,
        durationMin: 25,
        walkMin: 5,
      ),
      reasonEs: 'Bodega artesanal.',
      reasonEn: 'Artisanal winery.',
      matchedIntentTags: const ['vino_patero'],
    );

ItineraryStopDto _stopNew({int order = 1, String? subgroupLabel}) =>
    ItineraryStopDto(
      order: order,
      placeId: _placeNewId,
      zone: 'valle_concepcion',
      nameEs: 'Bodega Familiar El Molino',
      nameEn: 'El Molino Family Winery',
      category: 'winery',
      scale: 'family',
      maxCapacity: 14,
      availableSpotsAtArrival: 14,
      assignedPartySize: 4,
      subgroupLabel: subgroupLabel,
      location: const LatLngDto(lat: -21.6980, lng: -64.6410),
      arrivalTime: '10:30',
      departureTime: '11:30',
      activityCostCentavos: 12000,
      transportToHere: const TransportLegDto(
        mode: 'transit',
        costCentavos: 2800,
        durationMin: 25,
        walkMin: 5,
      ),
      reasonEs: 'Reemplazo cercano en Valle.',
      reasonEn: 'Nearby replacement in Valle.',
      matchedIntentTags: const ['vino_patero'],
    );

ItineraryResponse _sampleItinerary({
  List<ItineraryStopDto>? stops,
  int replanCount = 0,
  String? lastReplanBannerEs,
  String? lastReplanBannerEn,
  String? assistantMessageEs,
  String? assistantMessageEn,
  List<String> warnings = const [],
}) =>
    ItineraryResponse(
      itineraryId: _itineraryId,
      engine: 'ai',
      cityId: 'tarija',
      date: '2026-11-28',
      partySize: 4,
      groupType: 'independent',
      originRegion: 'tarija',
      hasSubgroupRotation: false,
      replanCount: replanCount,
      lastReplanBannerEs: lastReplanBannerEs,
      lastReplanBannerEn: lastReplanBannerEn,
      stops: stops ?? [_stopOld()],
      returnTrip: const ReturnTripDto(
        mode: 'transit',
        departureTime: '13:00',
        lastDepartureTime: '18:30',
        costCentavos: 2800,
      ),
      budget: const BudgetDto(
        limitCentavos: 40000,
        transportCentavos: 5600,
        activitiesCentavos: 14000,
        totalCentavos: 19600,
        remainingCentavos: 20400,
        localEconomyShareBp: 10000,
        taxiEstimateCentavos: 18000,
        savedVsTaxiCentavos: 12400,
      ),
      guarantees: const GuaranteesDto(
        withinBudget: true,
        allOpenAtArrival: true,
        capacityVerified: true,
        returnGuaranteed: true,
      ),
      polyline: const [
        LatLngDto(lat: -21.5355, lng: -64.7296),
        LatLngDto(lat: -21.6945, lng: -64.6430),
      ],
      summaryEs: 'Ruta enoturística.',
      summaryEn: 'Wine route.',
      assistantMessageEs: assistantMessageEs,
      assistantMessageEn: assistantMessageEn,
      metrics: const RouteMetricsDto(
        totalLatencyMs: 500,
        llmLatencyMs: 300,
        embeddingLatencyMs: 100,
        promptTokens: 500,
        outputTokens: 120,
        estimatedCostUsdMicros: 500,
        candidatesConsidered: 6,
        validationRepairs: 0,
      ),
      warnings: warnings,
    );

CatalogResponse _sampleCatalog() => const CatalogResponse(
      cityId: 'tarija',
      version: 'v1',
      generatedAt: '2026-11-28T10:00:00Z',
      places: [
        PlaceDto(
          id: _placeOldId,
          slug: 'don-benigno',
          zone: 'valle_concepcion',
          nameEs: 'Viñedo Don Benigno',
          nameEn: 'Don Benigno Vineyard',
          category: 'winery',
          scale: 'family',
          maxCapacity: 14,
          descriptionEs: '',
          descriptionEn: '',
          tags: ['vino_patero'],
          location: LatLngDto(lat: -21.6945, lng: -64.6430),
          pricePerPersonCentavos: 3500,
          avgVisitMin: 60,
          openingHours: {
            'sat': [
              ['09:00', '18:00'],
            ],
          },
          acceptsReservations: true,
          nearestStop: NearestStopDto(
            stopId: 's1',
            lineId: 'trufi-valle',
            walkMin: 5,
          ),
          similarPlaceIds: [_placeNewId],
        ),
        PlaceDto(
          id: _placeNewId,
          slug: 'el-molino',
          zone: 'valle_concepcion',
          nameEs: 'Bodega Familiar El Molino',
          nameEn: 'El Molino Family Winery',
          category: 'winery',
          scale: 'family',
          maxCapacity: 14,
          descriptionEs: '',
          descriptionEn: '',
          tags: ['vino_patero'],
          location: LatLngDto(lat: -21.6980, lng: -64.6410),
          pricePerPersonCentavos: 3000,
          avgVisitMin: 60,
          openingHours: {
            'sat': [
              ['09:00', '18:00'],
            ],
          },
          acceptsReservations: true,
          nearestStop: NearestStopDto(
            stopId: 's1',
            lineId: 'trufi-valle',
            walkMin: 6,
          ),
          similarPlaceIds: [],
        ),
      ],
      transportLines: [],
      dailyUpdates: [],
    );

void main() {
  group('Reservation expiresAt & recency matching', () {
    test('parses expiresAt from REST JSON and computes created_at + 15m in Realtime', () {
      final fromRest = ItineraryReservationSummaryDto.fromJson({
        'reservationId': 'res-1',
        'stopOrder': 1,
        'placeId': _placeOldId,
        'partySize': 4,
        'arrivalTime': '10:30',
        'departureTime': '11:30',
        'status': 'pending',
        'updatedAt': '2026-11-28T15:00:00Z',
        'expiresAt': '2026-11-28T15:15:00Z',
      });
      expect(fromRest.expiresAt, DateTime.utc(2026, 11, 28, 15, 15));

      final fromRealtimePending =
          ItineraryReservationSummaryDto.fromRealtimeRecord({
        'id': 'res-2',
        'stop_order': 1,
        'place_id': _placeOldId,
        'party_size': 4,
        'arrival_time': '10:30:00',
        'departure_time': '11:30:00',
        'status': 'pending',
        'created_at': '2026-11-28T15:02:00Z',
        'updated_at': '2026-11-28T15:02:00Z',
      });
      expect(
        fromRealtimePending.expiresAt,
        DateTime.utc(2026, 11, 28, 15, 17),
      );

      final fromRealtimeExpired =
          ItineraryReservationSummaryDto.fromRealtimeRecord({
        'id': 'res-3',
        'stop_order': 1,
        'place_id': _placeOldId,
        'party_size': 4,
        'arrival_time': '10:30:00',
        'departure_time': '11:30:00',
        'status': 'expired',
        'created_at': '2026-11-28T15:02:00Z',
        'updated_at': '2026-11-28T15:17:01Z',
      });
      expect(fromRealtimeExpired.status, 'expired');
      expect(fromRealtimeExpired.expiresAt, isNull);
    });

    test('reservationForStop prioritizes newest updatedAt and hides cancelled entries', () {
      final stop = _stopOld();
      final olderExpired = ItineraryReservationSummaryDto(
        reservationId: 'res-old',
        stopOrder: 1,
        placeId: _placeOldId,
        partySize: 4,
        arrivalTime: '10:30',
        departureTime: '11:30',
        status: 'expired',
        updatedAt: '2026-11-28T14:00:00Z',
      );
      final newerPending = ItineraryReservationSummaryDto(
        reservationId: 'res-new',
        stopOrder: 1,
        placeId: _placeOldId,
        partySize: 4,
        arrivalTime: '10:30',
        departureTime: '11:30',
        status: 'pending',
        updatedAt: '2026-11-28T14:20:00Z',
        expiresAt: DateTime.utc(2026, 11, 28, 14, 35),
      );

      final statePendingWins = ItineraryState(
        itinerary: _sampleItinerary(),
        reservations: [olderExpired, newerPending],
      );
      expect(statePendingWins.reservationForStop(stop)?.reservationId, 'res-new');
      expect(statePendingWins.hasPendingReservations, isTrue);

      final newestCancelled = ItineraryReservationSummaryDto(
        reservationId: 'res-cancel',
        stopOrder: 1,
        placeId: _placeOldId,
        partySize: 4,
        arrivalTime: '10:30',
        departureTime: '11:30',
        status: 'cancelled',
        updatedAt: '2026-11-28T14:25:00Z',
      );
      final stateCancelled = ItineraryState(
        itinerary: _sampleItinerary(),
        reservations: [newerPending, newestCancelled],
      );
      expect(stateCancelled.reservationForStop(stop), isNull);
      expect(stateCancelled.hasPendingReservations, isFalse);
    });
  });

  group('ItineraryController.swapStop integration', () {
    test('unconfirmed itinerary sends manual_change + autoDispatchNotification: false', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());

      final updatedItinerary = _sampleItinerary(
        stops: [_stopNew()],
        replanCount: 1,
      );
      final api = _ReplanFakeApiClient(
        replanHandler: (id, req) async => ReplanStopResponse(
          itineraryId: id,
          replanCount: 1,
          stopOrder: 1,
          previousPlaceId: _placeOldId,
          replacementPlaceId: _placeNewId,
          bannerEs: 'Parada cambiada a El Molino.',
          bannerEn: 'Stop swapped to El Molino.',
          newReservationId: null,
          updatedItinerary: updatedItinerary,
        ),
      );

      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(itineraryProvider.notifier)
          .swapStop(_stopOld());

      expect(ok, isTrue);
      expect(api.replanCalls, hasLength(1));
      expect(api.replanCalls.single.reason, 'manual_change');
      expect(api.replanCalls.single.autoDispatchNotification, isFalse);

      final st = container.read(itineraryProvider);
      expect(st.itinerary?.stops.single.placeId, _placeNewId);
      expect(st.replanAlert?.bannerEs, 'Parada cambiada a El Molino.');
      expect(st.replanAlert?.replacementStop, isNull);
    });

    test('expired reservation sends reason: expired + autoDispatchNotification: true and marks new stop pending', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());
      await cache.saveActiveReservations([
        const ItineraryReservationSummaryDto(
          reservationId: 'res-expired-1',
          stopOrder: 1,
          placeId: _placeOldId,
          partySize: 4,
          arrivalTime: '10:30',
          departureTime: '11:30',
          status: 'expired',
          updatedAt: '2026-11-28T15:15:00Z',
        ),
      ]);

      final serverExpiresAt =
          DateTime.now().toUtc().add(const Duration(minutes: 15));
      final updatedItinerary = _sampleItinerary(
        stops: [_stopNew()],
        replanCount: 1,
      );
      final api = _ReplanFakeApiClient(
        replanHandler: (id, req) async => ReplanStopResponse(
          itineraryId: id,
          replanCount: 1,
          stopOrder: 1,
          previousPlaceId: _placeOldId,
          replacementPlaceId: _placeNewId,
          bannerEs: 'Cambiamos tu parada expirada por El Molino y avisamos al anfitrión.',
          bannerEn: 'Swapped expired stop to El Molino and notified host.',
          newReservationId: 'res-new-99',
          updatedItinerary: updatedItinerary,
        ),
        reservationsHandler: (id) async => ItineraryReservationsResponse(
          itineraryId: id,
          replanCount: 1,
          reservations: [
            const ItineraryReservationSummaryDto(
              reservationId: 'res-expired-1',
              stopOrder: 1,
              placeId: _placeOldId,
              partySize: 4,
              arrivalTime: '10:30',
              departureTime: '11:30',
              status: 'expired',
              updatedAt: '2026-11-28T15:15:00Z',
            ),
            ItineraryReservationSummaryDto(
              reservationId: 'res-new-99',
              stopOrder: 1,
              placeId: _placeNewId,
              partySize: 4,
              arrivalTime: '10:30',
              departureTime: '11:30',
              status: 'pending',
              updatedAt: DateTime.now().toUtc().toIso8601String(),
              expiresAt: serverExpiresAt,
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(itineraryProvider.notifier)
          .swapStop(_stopOld());

      expect(ok, isTrue);
      expect(api.replanCalls.single.reason, 'expired');
      expect(api.replanCalls.single.autoDispatchNotification, isTrue);
      expect(api.getReservationsCalls, greaterThanOrEqualTo(1));

      final st = container.read(itineraryProvider);
      expect(st.itinerary?.stops.single.placeId, _placeNewId);
      final newRes = st.reservationForStop(st.itinerary!.stops.single);
      expect(newRes?.reservationId, 'res-new-99');
      expect(newRes?.status, 'pending');
      expect(newRes?.expiresAt, isNotNull);
      // Backend already dispatched notification -> no duplicate manual button
      expect(st.replanAlert?.replacementStop, isNull);
    });

    test('404 STOP_NOT_IN_ITINERARY reloads itinerary & reservations cleanly', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());

      final syncedItinerary = _sampleItinerary(
        stops: [_stopNew()],
        replanCount: 1,
        lastReplanBannerEs: 'Ya reemplazado automáticamente por El Molino.',
        lastReplanBannerEn: 'Already auto-replaced by El Molino.',
      );

      final api = _ReplanFakeApiClient(
        replanHandler: (_, _) async {
          throw const TerraViaApiException(
            statusCode: 404,
            code: 'STOP_NOT_IN_ITINERARY',
            message: 'Stop no longer in itinerary.',
          );
        },
        getItineraryHandler: (_) async => syncedItinerary,
      );

      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(itineraryProvider.notifier)
          .swapStop(_stopOld());

      expect(ok, isTrue);
      expect(api.getItineraryCalls, 1);
      final st = container.read(itineraryProvider);
      expect(st.itinerary?.stops.single.placeId, _placeNewId);
      expect(st.lastError, isNull);
      expect(
        st.replanAlert?.bannerEs,
        'Ya reemplazado automáticamente por El Molino.',
      );
    });

    test('confirmed swap with newReservationId == null exposes manual notify CTA when venue accepts reservations', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());
      await cache.saveCatalog(_sampleCatalog(), etag: '"v1"');
      await cache.saveActiveReservations(const [
        ItineraryReservationSummaryDto(
          reservationId: 'res-conf-1',
          stopOrder: 1,
          placeId: _placeOldId,
          partySize: 4,
          arrivalTime: '10:30',
          departureTime: '11:30',
          status: 'confirmed',
          updatedAt: '2026-11-28T15:00:00Z',
        ),
      ]);

      final updatedItinerary = _sampleItinerary(
        stops: [_stopNew()],
        replanCount: 1,
      );
      final api = _ReplanFakeApiClient(
        replanHandler: (id, req) async => ReplanStopResponse(
          itineraryId: id,
          replanCount: 1,
          stopOrder: 1,
          previousPlaceId: _placeOldId,
          replacementPlaceId: _placeNewId,
          bannerEs: 'Cambiamos la parada a El Molino.',
          bannerEn: 'Swapped stop to El Molino.',
          newReservationId: null,
          updatedItinerary: updatedItinerary,
        ),
        reservationsHandler: (id) async => ItineraryReservationsResponse(
          itineraryId: id,
          replanCount: 1,
          reservations: const [
            ItineraryReservationSummaryDto(
              reservationId: 'res-conf-1',
              stopOrder: 1,
              placeId: _placeOldId,
              partySize: 4,
              arrivalTime: '10:30',
              departureTime: '11:30',
              status: 'cancelled',
              replacedByPlaceId: _placeNewId,
              updatedAt: '2026-11-28T15:05:00Z',
            ),
          ],
        ),
      );

      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container
          .read(itineraryProvider.notifier)
          .swapStop(_stopOld());

      expect(ok, isTrue);
      expect(api.replanCalls.single.autoDispatchNotification, isTrue);
      expect(api.getReservationsCalls, 1);
      final st = container.read(itineraryProvider);
      expect(st.replanAlert?.replacementStop?.placeId, _placeNewId);
      expect(st.allConfirmed, isFalse);
    });

    test('offline mode executes local Edge OfflineStopReplacer (< 15 ms)', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());
      await cache.saveCatalog(_sampleCatalog(), etag: '"v1"');

      final api = _ReplanFakeApiClient();
      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      container.read(appSettingsProvider.notifier).setOfflineOverride(true);

      final ok = await container
          .read(itineraryProvider.notifier)
          .swapStop(_stopOld());

      expect(ok, isTrue);
      expect(api.replanCalls, isEmpty);
      final st = container.read(itineraryProvider);
      expect(st.recalculatedOfflineEdge, isTrue);
      expect(st.itinerary?.stops.single.placeId, _placeNewId);
    });
  });

  group('ActiveItineraryScreen countdown, expired & 422 UI', () {
    testWidgets('ReservationStatusPill shows live mm:ss countdown when pending has expiresAt', (tester) async {
      final expires = DateTime.now().toUtc().add(
        const Duration(minutes: 14, seconds: 42),
      );
      await tester.pumpWidget(
        MaterialApp(
          theme: TerraViaTheme.buildTheme(),
          home: Scaffold(
            body: Center(
              child: ReservationStatusPill(
                reservation: ItineraryReservationSummaryDto(
                  reservationId: 'r-countdown',
                  placeId: _placeOldId,
                  partySize: 2,
                  arrivalTime: '10:30',
                  departureTime: '11:30',
                  status: 'pending',
                  updatedAt: DateTime.now().toUtc().toIso8601String(),
                  expiresAt: expires,
                ),
                strings: const AppStrings(AppLanguage.es),
              ),
            ),
          ),
        ),
      );

      expect(find.text('Esperando respuesta del anfitrión'), findsOneWidget);
      expect(find.textContaining('14:'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('expired stop highlights Cambiar parada and handles 422 NO_REPLACEMENT_AVAILABLE gracefully', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());
      await cache.saveActiveReservations(const [
        ItineraryReservationSummaryDto(
          reservationId: 'res-exp-ui',
          stopOrder: 1,
          placeId: _placeOldId,
          partySize: 4,
          arrivalTime: '10:30',
          departureTime: '11:30',
          status: 'expired',
          updatedAt: '2026-11-28T15:15:00Z',
        ),
      ]);

      final api = _ReplanFakeApiClient(
        replanHandler: (_, _) async {
          throw const TerraViaApiException(
            statusCode: 422,
            code: 'NO_REPLACEMENT_AVAILABLE',
            message: 'No compatible replacement found.',
          );
        },
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
            streetRoutingServiceProvider.overrideWithValue(_FakeStreetRouting()),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const ActiveItineraryScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Sin respuesta (expirada)'), findsOneWidget);
      expect(
        find.text(
          'Pasaron 15 min sin respuesta del anfitrión. Cambia esta parada en 1 toque.',
        ),
        findsOneWidget,
      );

      final swapFinder = find.text('Cambiar parada');
      await tester.ensureVisible(swapFinder);
      await tester.drag(find.byType(CustomScrollView), const Offset(0, -180));
      await tester.pump();
      await tester.tap(swapFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(api.replanCalls, hasLength(1));
      expect(api.replanCalls.single.reason, 'expired');
      expect(api.replanCalls.single.autoDispatchNotification, isTrue);
      // Friendly SnackBar shown without crashing the screen
      expect(
        find.textContaining('No se encontró un reemplazo automático'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Route assistant conversational message (assistantMessageEs/En)', () {
    test('serializes, deserializes, and falls back safely for legacy cached JSON', () {
      final full = _sampleItinerary(
        assistantMessageEs:
            'Lo siento, no encontramos un mirador disponible al paso, pero armamos esta ruta verificada.',
        assistantMessageEn:
            "Sorry, we couldn't find an available viewpoint along the route, so we planned this verified route.",
      );
      final roundTrip = ItineraryResponse.fromJson(full.toJson());
      expect(roundTrip.assistantMessageEs, full.assistantMessageEs);
      expect(roundTrip.assistantMessageEn, full.assistantMessageEn);
      expect(roundTrip.localizedAssistantMessage('es'), full.assistantMessageEs);
      expect(roundTrip.localizedAssistantMessage('en'), full.assistantMessageEn);
      expect(
        roundTrip.isAssistantAdjustmentNote(roundTrip.assistantMessageEs!),
        isTrue,
      );

      // Legacy cached JSON without assistantMessage fields
      final legacyJson = Map<String, dynamic>.from(full.toJson())
        ..remove('assistantMessageEs')
        ..remove('assistantMessageEn');
      final legacy = ItineraryResponse.fromJson(legacyJson);
      expect(legacy.assistantMessageEs, isNull);
      expect(legacy.assistantMessageEn, isNull);
      expect(legacy.localizedAssistantMessage('es'), isNull);
      expect(legacy.localizedAssistantMessage('en'), isNull);

      // Cross-language fallback when only one language is populated
      final esOnly = _sampleItinerary(assistantMessageEs: 'Solo en español.');
      expect(esOnly.localizedAssistantMessage('en'), 'Solo en español.');
      expect(esOnly.isAssistantAdjustmentNote('Solo en español.'), isFalse);
    });

    testWidgets('ActiveItineraryScreen renders AssistantMessageCard alongside summaryEs', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      const msgEs =
          'Lo siento, no encontramos un mirador disponible al paso en este horario y presupuesto, pero te armamos esta ruta verificada con Viñedo Don Benigno.';
      await cache.saveActiveItinerary(
        _sampleItinerary(
          assistantMessageEs: msgEs,
          assistantMessageEn: 'Sorry, fallback English note.',
        ),
      );

      final api = _ReplanFakeApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
            streetRoutingServiceProvider.overrideWithValue(_FakeStreetRouting()),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const ActiveItineraryScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.byType(AssistantMessageCard), findsOneWidget);
      expect(find.text('Ajuste de ruta · Asistente TerraVia'), findsOneWidget);
      expect(find.text(msgEs), findsOneWidget);
      // summaryEs is preserved alongside the conversational note
      expect(find.text('Ruta enoturística.'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('XRayComparisonSheet displays compact AssistantMessageCard for AI and Baseline', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(
        _sampleItinerary(
          assistantMessageEs: 'Armamos tu ruta familiar con bodegas artesanales.',
          assistantMessageEn: 'We planned your family route with artisanal wineries.',
        ),
      );

      final api = _ReplanFakeApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const Scaffold(body: XRayComparisonSheet()),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Armamos tu ruta familiar con bodegas artesanales.'),
        findsOneWidget,
      );
      expect(
        find.text('Ruta base determinista armada sin IA.'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Live Guide UX, auto-completion & silent confirmAll fallback', () {
    test('LiveRouteProgressHelper auto-advances stops and completes on final arrival', () {
      final stop1 = _stopOld(order: 1);
      final stop2 = _stopNew(order: 2);
      final stops = [stop1, stop2];

      // Arriving within < 60m of stop 1 advances to stop 2 without completing yet
      final afterFirst = LiveRouteProgressHelper.evaluatePosition(
        userLocation: stop1.location.toLatLng(),
        stops: stops,
        steps: const [],
        currentStopIndex: 0,
        currentStepIndex: 0,
        currentlyCompleted: false,
      );
      expect(afterFirst.activeStopIndex, 1);
      expect(afterFirst.routeCompleted, isFalse);

      // Arriving within < 60m of final stop auto-completes the route
      final afterFinal = LiveRouteProgressHelper.evaluatePosition(
        userLocation: stop2.location.toLatLng(),
        stops: stops,
        steps: const [],
        currentStopIndex: 1,
        currentStepIndex: 0,
        currentlyCompleted: false,
      );
      expect(afterFinal.activeStopIndex, 1);
      expect(afterFinal.routeCompleted, isTrue);
    });

    test('confirmAll hides backend errors and saves simulated confirmations locally', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());

      final failingApi = _ReplanFakeApiClient(); // confirmAllItinerary throws/fails

      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(failingApi),
        ],
      );
      addTearDown(container.dispose);

      final ok = await container.read(itineraryProvider.notifier).confirmAll();
      expect(ok, isTrue);

      final st = container.read(itineraryProvider);
      expect(st.lastError, isNull);
      expect(st.allConfirmed, isTrue);
      expect(cache.getActiveReservations(), hasLength(1));
      expect(cache.getActiveReservations().single.status, 'confirmed');
    });

    testWidgets('ActiveItineraryScreen shows 50/50 switcher below map, no GPS toggle button, and Terminar recorrido CTA', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveActiveItinerary(_sampleItinerary());

      final api = _ReplanFakeApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
            streetRoutingServiceProvider.overrideWithValue(_FakeStreetRouting()),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const ActiveItineraryScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(find.text('Detalle y Reservas'), findsOneWidget);
      expect(find.text('Guía en Vivo'), findsOneWidget);

      await tester.tap(find.text('Guía en Vivo'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // No manual GPS toggle button and no "Ya llegué" button
      expect(find.text('Activar GPS en vivo'), findsNothing);
      expect(find.text('GPS activo en vivo'), findsNothing);
      expect(find.textContaining('Ya llegué'), findsNothing);

      // "Terminar recorrido" CTA is visible and finishes route cleanly
      final finishFinder = find.text('Terminar recorrido');
      expect(finishFinder, findsOneWidget);
      await tester.ensureVisible(finishFinder);
      await tester.tap(finishFinder);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Recorrido terminado. ¡Gracias por viajar con TerraVia!'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('viewpoints appear confirmed directly while wineries show Pendiente a confirmación with countdown and Avisar de mi recorrido CTA', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);

      const viewpointStop = ItineraryStopDto(
        order: 1,
        placeId: '33333333-3333-3333-3333-333333333333',
        zone: 'valle_concepcion',
        nameEs: 'Mirador del Valle',
        nameEn: 'Valley Viewpoint',
        category: 'viewpoint',
        scale: 'community',
        maxCapacity: 50,
        availableSpotsAtArrival: 50,
        assignedPartySize: 4,
        location: LatLngDto(lat: -21.6910, lng: -64.6400),
        arrivalTime: '10:00',
        departureTime: '10:30',
        activityCostCentavos: 0,
        transportToHere: TransportLegDto(
          mode: 'transit',
          costCentavos: 2800,
          durationMin: 20,
          walkMin: 5,
        ),
        reasonEs: 'Vista panorámica del valle.',
        reasonEn: 'Panoramic valley view.',
        matchedIntentTags: ['mirador'],
      );
      final wineryStop = _stopOld(order: 2);

      await cache.saveActiveItinerary(
        _sampleItinerary(stops: [viewpointStop, wineryStop]),
      );

      final api = _ReplanFakeApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
            streetRoutingServiceProvider.overrideWithValue(_FakeStreetRouting()),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const ActiveItineraryScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      // Viewpoint is auto-confirmed immediately (1 of 2 confirmed, 1 pending)
      expect(find.text('1/2'), findsOneWidget);
      expect(find.text('Confirmado · Acceso libre'), findsOneWidget);
      // Winery shows Pendiente a confirmación (never Listo para confirmar) + countdown
      expect(find.text('Pendiente a confirmación'), findsOneWidget);
      expect(find.text('Listo para confirmar'), findsNothing);
      // Bottom CTA says Avisar de mi recorrido (1 lugar)
      expect(find.text('Avisar de mi recorrido (1 lugar)'), findsOneWidget);

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });

  group('Daily Updates & Flash Offers (3 synced channels)', () {
    test('Realtime place_daily_updates applies today (America/La_Paz) and ignores tomorrow', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);
      await cache.saveCatalog(_sampleCatalog(), etag: '"v1"');

      final api = _ReplanFakeApiClient();
      final container = ProviderContainer(
        overrides: [
          localCacheStoreProvider.overrideWithValue(cache),
          terraViaApiClientProvider.overrideWithValue(api),
        ],
      );
      addTearDown(container.dispose);

      // Read provider to hydrate from cache
      container.read(catalogProvider);
      final fixedUtc = DateTime.utc(2026, 11, 28, 20, 0); // 16:00 America/La_Paz
      expect(CatalogController.todayLaPazIso(fixedUtc), '2026-11-28');

      // Tomorrow's scheduled update must be ignored on today's map
      final tomorrowUpdate = DailyUpdateDto.fromRealtimeRecord({
        'id': 'du-tomorrow',
        'place_id': _placeOldId,
        'valid_date': '2026-11-29',
        'is_open_today': true,
        'special_es': 'Novedad de mañana',
        'price_centavos': 3000,
      });
      container
          .read(catalogProvider.notifier)
          .applyRealtimeDailyUpdate(tomorrowUpdate, nowUtc: fixedUtc);
      expect(
        container.read(catalogProvider).catalog?.dailyUpdateForPlace(_placeOldId),
        isNull,
      );

      // Today's update ("Humintas artesanales") is applied live and persisted
      final todayUpdate = DailyUpdateDto.fromRealtimeRecord({
        'id': 'du-today',
        'place_id': _placeOldId,
        'valid_date': '2026-11-28',
        'is_open_today': true,
        'capacity_override': 10,
        'special_es': 'Hoy ofrecemos humintas artesanales recién hechas',
        'special_en': 'Fresh artisanal humintas today',
        'price_centavos': 0,
        'available_until': '17:00:00',
      });
      container
          .read(catalogProvider.notifier)
          .applyRealtimeDailyUpdate(todayUpdate, nowUtc: fixedUtc);

      final applied = container
          .read(catalogProvider)
          .catalog
          ?.dailyUpdateForPlace(_placeOldId);
      expect(applied, isNotNull);
      expect(applied!.specialEs, 'Hoy ofrecemos humintas artesanales recién hechas');
      expect(applied.capacityOverride, 10);
      expect(applied.priceCentavos, 0);
      expect(applied.availableUntil, '17:00');
      expect(applied.isFlashOffer, isTrue);
    });

    testWidgets('ActiveItineraryScreen renders full stop.dailySpecial with price and availableUntil', (tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = LocalCacheStore(prefs);

      const stopWithSpecial = ItineraryStopDto(
        order: 1,
        placeId: _placeOldId,
        zone: 'valle_concepcion',
        nameEs: 'Viñedo Don Benigno',
        nameEn: 'Don Benigno Vineyard',
        category: 'winery',
        scale: 'family',
        maxCapacity: 14,
        availableSpotsAtArrival: 14,
        assignedPartySize: 4,
        location: LatLngDto(lat: -21.6945, lng: -64.6430),
        arrivalTime: '10:30',
        departureTime: '11:30',
        activityCostCentavos: 10000,
        transportToHere: TransportLegDto(
          mode: 'transit',
          costCentavos: 2800,
          durationMin: 25,
          walkMin: 5,
        ),
        reasonEs: 'Bodega artesanal.',
        reasonEn: 'Artisanal winery.',
        matchedIntentTags: ['vino_patero'],
        dailySpecial: DailySpecialSummaryDto(
          specialEs: 'Humintas artesanales',
          specialEn: 'Artisanal humintas',
          priceCentavos: 2500,
          availableUntil: '17:00',
        ),
      );

      await cache.saveActiveItinerary(_sampleItinerary(stops: [stopWithSpecial]));

      final api = _ReplanFakeApiClient();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            localCacheStoreProvider.overrideWithValue(cache),
            terraViaApiClientProvider.overrideWithValue(api),
            streetRoutingServiceProvider.overrideWithValue(_FakeStreetRouting()),
          ],
          child: MaterialApp(
            theme: TerraViaTheme.buildTheme(),
            home: const ActiveItineraryScreen(),
          ),
        ),
      );

      await tester.pump();
      await tester.pump(const Duration(milliseconds: 200));

      expect(
        find.text('Especial hoy: Humintas artesanales · Bs 25 · Hasta las 17:00'),
        findsOneWidget,
      );

      await tester.pumpWidget(const SizedBox.shrink());
    });
  });
}
