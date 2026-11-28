import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terravia_mobile/app.dart';
import 'package:terravia_mobile/core/network/api_client.dart';
import 'package:terravia_mobile/core/network/street_routing_service.dart';
import 'package:terravia_mobile/core/storage/local_cache_store.dart';
import 'package:terravia_mobile/features/explore/catalog_controller.dart';
import 'package:terravia_mobile/models/catalog_models.dart';
import 'package:terravia_mobile/models/itinerary_models.dart';
import 'package:terravia_mobile/models/reservation_models.dart';
import 'package:terravia_mobile/models/stats_models.dart';

class _FakeStreetRoutingService extends StreetRoutingService {
  @override
  Future<StreetRouteData> fetchRoute(
    List<LatLng> waypoints, {
    List<String>? stopNames,
  }) async =>
      StreetRouteData(
        points: waypoints.length >= 2
            ? waypoints
            : const [LatLng(-21.5355, -64.7296), LatLng(-21.6945, -64.6430)],
        steps: const [
          RouteNavStep(
            legIndex: 0,
            maneuverType: 'turn',
            modifier: 'right',
            roadName: 'Ruta al Valle de la Concepción',
            distanceMeters: 450,
            durationSeconds: 60,
            location: LatLng(-21.6945, -64.6430),
          ),
        ],
        totalDistanceMeters: 18400,
        totalDurationSeconds: 1500,
        isStreetSnapped: true,
      );
}

class _CambiosFakeApiClient extends TerraViaApiClient {
  _CambiosFakeApiClient({
    this.suspendTransitOnGenerate = false,
  }) : super(
          baseUrl: 'http://localhost:5000',
          clientSessionId: '00000000-0000-0000-0000-000000000002',
        );

  final bool suspendTransitOnGenerate;
  String? lastGeneratedMobility;
  int? lastRatedStars;

  static const _placeId = '11111111-1111-1111-1111-111111111111';
  static const _reservationId = '99999999-9999-9999-9999-999999999999';

  @override
  Future<AppSessionResponse> createAuthSession() async =>
      const AppSessionResponse(realtimeEnabled: false);

  @override
  Future<List<CityDto>> getCities() async => kDefaultCities;

  @override
  Future<CatalogFetchResult> getCityCatalog(
    String cityId, {
    String? ifNoneMatch,
  }) async =>
      CatalogFetchResult(
        notModified: false,
        etag: '"cambios-v1"',
        catalog: CatalogResponse(
          cityId: cityId,
          version: 'cambios-v1',
          generatedAt: '2026-11-28T10:00:00Z',
          places: const [
            PlaceDto(
              id: _placeId,
              slug: 'vinedo-don-benigno',
              zone: 'valle_concepcion',
              nameEs: 'Viñedo Familiar Don Benigno',
              nameEn: 'Don Benigno Family Vineyard',
              category: 'winery',
              scale: 'family',
              maxCapacity: 14,
              descriptionEs: 'Bodega familiar.',
              descriptionEn: 'Family winery.',
              tags: ['vino_patero'],
              location: LatLngDto(lat: -21.6945, lng: -64.6430),
              pricePerPersonCentavos: 3500,
              avgVisitMin: 60,
              openingHours: {},
              acceptsReservations: true,
              nearestStop: null,
              similarPlaceIds: [],
              ratingAvg: 4.8,
              ratingCount: 10,
              confirmedVisitorsCount: 42,
            ),
          ],
          transportLines: const [
            TransportLineDto(
              id: 'trufi-valle',
              nameEs: 'Trufi Valle de la Concepción',
              nameEn: 'Valle de la Concepción Trufi',
              originName: 'Mercado Campesino',
              originLocation: LatLngDto(lat: -21.5355, lng: -64.7296),
              fareCentavos: 700,
              frequencyMin: 20,
              firstDeparture: '07:00',
              lastDeparture: '17:30',
              lastReturnDeparture: '18:30',
              avgDurationMin: 30,
              path: [
                LatLngDto(lat: -21.5355, lng: -64.7296),
                LatLngDto(lat: -21.6945, lng: -64.6430),
              ],
              stops: [],
              serviceStatus: 'suspended',
              statusMessageEs: 'Bloqueo en puente San Jacinto',
              statusMessageEn: 'Roadblock at San Jacinto bridge',
            ),
          ],
          dailyUpdates: const [
            DailyUpdateDto(
              id: 'du-flash-1',
              placeId: _placeId,
              validDate: '2026-11-28',
              isOpenToday: true,
              specialEs: 'Degustación de vino patero + empanadas',
              specialEn: 'Patero wine tasting + empanadas',
              priceCentavos: 2500,
              availableUntil: '15:00',
            ),
          ],
        ),
      );

  @override
  Future<ItineraryResponse> generateAiRoute(RouteRequest request) async {
    lastGeneratedMobility = request.mobility;
    if (suspendTransitOnGenerate && request.mobility == 'transit') {
      throw const TerraViaApiException(
        statusCode: 422,
        code: 'TRANSIT_SUSPENDED',
        message: 'Public transit corridors are currently suspended.',
      );
    }

    return ItineraryResponse(
      itineraryId: 'aaaaaaaa-aaaa-aaaa-aaaa-aaaaaaaaaaaa',
      engine: 'ai',
      cityId: request.cityId,
      date: request.date,
      partySize: request.partySize,
      groupType: request.groupType ?? 'independent',
      originRegion: request.originRegion ?? 'tarija',
      hasSubgroupRotation: false,
      replanCount: 0,
      stops: const [
        ItineraryStopDto(
          order: 1,
          placeId: _placeId,
          zone: 'valle_concepcion',
          nameEs: 'Viñedo Familiar Don Benigno',
          nameEn: 'Don Benigno Family Vineyard',
          category: 'winery',
          scale: 'family',
          maxCapacity: 14,
          availableSpotsAtArrival: 14,
          assignedPartySize: 2,
          location: LatLngDto(lat: -21.6945, lng: -64.6430),
          arrivalTime: '10:30',
          departureTime: '11:30',
          activityCostCentavos: 5000,
          transportToHere: TransportLegDto(
            mode: 'car',
            costCentavos: 3000,
            durationMin: 25,
            walkMin: 0,
          ),
          reasonEs: 'Bodega artesanal destacada.',
          reasonEn: 'Top artisanal winery.',
          matchedIntentTags: ['vino_patero'],
        ),
      ],
      returnTrip: const ReturnTripDto(
        mode: 'car',
        departureTime: '12:45',
        costCentavos: 3000,
      ),
      budget: const BudgetDto(
        limitCentavos: 24000,
        transportCentavos: 6000,
        activitiesCentavos: 5000,
        totalCentavos: 11000,
        remainingCentavos: 13000,
        localEconomyShareBp: 10000,
        taxiEstimateCentavos: 12000,
        savedVsTaxiCentavos: 6000,
      ),
      guarantees: const GuaranteesDto(
        withinBudget: true,
        allOpenAtArrival: true,
        capacityVerified: true,
        returnGuaranteed: true,
      ),
      polyline: const [],
      summaryEs: 'Ruta express generada.',
      summaryEn: 'Express route generated.',
      metrics: const RouteMetricsDto(
        totalLatencyMs: 650,
        llmLatencyMs: 420,
        embeddingLatencyMs: 90,
        promptTokens: 800,
        outputTokens: 150,
        estimatedCostUsdMicros: 700,
        candidatesConsidered: 8,
        validationRepairs: 0,
      ),
      warnings: const [
        'TRANSPORT_DISRUPTION: Redirigido por corredor alterno habilitado.',
      ],
    );
  }

  @override
  Future<BatchReservationsResponse> confirmAllItinerary(
    String itineraryId, {
    String? note,
  }) async =>
      BatchReservationsResponse(
        itineraryId: itineraryId,
        createdCount: 1,
        skippedNonReservableCount: 0,
        reservations: const [
          BatchReservationItemDto(
            reservationId: _reservationId,
            stopOrder: 1,
            placeId: _placeId,
            partySize: 2,
            arrivalTime: '10:30',
            departureTime: '11:30',
            status: 'confirmed',
            notificationSent: true,
          ),
        ],
        warnings: const [],
      );

  @override
  Future<RateReservationResponse> rateReservation(
    String reservationId,
    RateReservationRequest request,
  ) async {
    lastRatedStars = request.stars;
    return RateReservationResponse(
      reservationId: reservationId,
      placeId: _placeId,
      stars: request.stars,
      newRatingAvg: 4.9,
      newRatingCount: 11,
    );
  }

  @override
  Future<InstitutionalStatsDto> getCityStats(String cityId) async =>
      InstitutionalStatsDto(
        cityId: cityId,
        generatedAtUtc: '2026-11-28T10:00:00Z',
        totalConfirmedVisits: 1,
        totalConfirmedVisitors: 42,
        pendingRequestsCount: 0,
        smallProducerVisitorShareBp: 10000,
        byOriginRegion: const [],
        byGroupType: const [],
        byZone: const [],
        topPlaces: const [],
      );
}

void main() {
  testWidgets(
    'docs/cambios/mobile: discovery social proof, flash deal savings, strike alert, TRANSIT_SUSPENDED dialog, and verified 1-5 star rating',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final fakeApi = _CambiosFakeApiClient(suspendTransitOnGenerate: true);

      late ProviderContainer container;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            terraViaApiClientProvider.overrideWithValue(fakeApi),
            streetRoutingServiceProvider
                .overrideWithValue(_FakeStreetRoutingService()),
          ],
          child: Consumer(
            builder: (context, ref, _) {
              container = ProviderScope.containerOf(context);
              return const TerraViaApp();
            },
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Strike alert floating banner visible on Explore
      expect(
        find.textContaining('Bloqueo en puente San Jacinto'),
        findsOneWidget,
      );

      // 2. Flash deal shows savings badge, time limit, and regular price strikethrough
      expect(find.text('Hasta las 15:00'), findsWidgets);
      expect(find.text('Bs 25'), findsWidgets);
      expect(find.text('antes Bs 35'), findsWidgets);
      expect(find.text('Ahorras Bs 10'), findsOneWidget);

      // 3. Scroll bottom sheet to bring Discovery card into view and verify social proof
      await tester.drag(
        find.byType(ListView).first,
        const Offset(0, -260),
      );
      await tester.pumpAndSettle();
      expect(find.text('4.8 (10)'), findsOneWidget);
      expect(find.text('42 visitas confirmadas'), findsOneWidget);
      expect(find.text('Confirmación directa'), findsOneWidget);

      // Scroll back up to tap 1-tap Express Route bar
      await tester.drag(
        find.byType(ListView).first,
        const Offset(0, 260),
      );
      await tester.pumpAndSettle();

      // 4. Tapping Express Route while transit is suspended opens TRANSIT_SUSPENDED dialog
      await tester.tap(find.text('2.5 h'));
      await tester.pumpAndSettle();
      expect(find.text('Servicio suspendido hoy'), findsOneWidget);
      expect(find.text('Recalcular en Taxi / Auto'), findsOneWidget);

      // 5. 1-tap recalculation switches to car and navigates to ActiveItineraryScreen with TRANSPORT_DISRUPTION banner
      await tester.tap(find.text('Recalcular en Taxi / Auto'));
      await tester.pumpAndSettle();
      expect(fakeApi.lastGeneratedMobility, 'car');
      expect(find.text('Detalle y Reservas'), findsOneWidget);
      expect(find.text('Guía en Vivo'), findsWidgets);
      expect(
        find.text('Desvío preventivo por paro de transporte'),
        findsOneWidget,
      );

      // 6. Confirm itinerary -> confirmed stop exposes "Calificar visita" -> submits 5 stars -> updates catalog rating in memory
      await tester.tap(find.textContaining('Confirmar todo el recorrido'));
      await tester.pumpAndSettle();

      await tester.drag(
        find.byType(CustomScrollView),
        const Offset(0, -720),
      );
      await tester.pumpAndSettle();

      expect(find.text('Calificar visita'), findsOneWidget);
      await tester.tap(find.text('Calificar visita'));
      await tester.pumpAndSettle();

      expect(find.text('Califica tu visita confirmada'), findsOneWidget);
      await tester.tap(find.text('Enviar calificación'));
      await tester.pumpAndSettle();

      expect(fakeApi.lastRatedStars, 5);
      final updatedPlace = container.read(catalogProvider).catalog!.places.first;
      expect(updatedPlace.ratingAvg, 4.9);
      expect(updatedPlace.ratingCount, 11);

      // 7. Switch to Live Guide tab (pinned top switcher) and verify turn-by-turn street instruction
      await tester.tap(find.text('Guía en Vivo').last);
      await tester.pumpAndSettle();
      expect(
        find.text('Gira a la derecha hacia Ruta al Valle de la Concepción'),
        findsOneWidget,
      );
    },
  );
}
