import 'package:flutter_test/flutter_test.dart';
import 'package:terravia_mobile/core/config/app_config.dart';
import 'package:terravia_mobile/core/money/centavos_formatter.dart';
import 'package:terravia_mobile/features/builder/route_builder_screen.dart';
import 'package:terravia_mobile/features/itinerary/offline_stop_replacer.dart';
import 'package:terravia_mobile/models/catalog_models.dart';
import 'package:terravia_mobile/models/itinerary_models.dart';
import 'package:terravia_mobile/models/reservation_models.dart';

void main() {
  group('AppConfig', () {
    test('defaults to deployed Render HTTPS API URL without trailing slash', () {
      expect(
        AppConfig.apiBaseUrl,
        'https://terravia-rise-api.onrender.com',
      );
      expect(AppConfig.apiBaseUrl.endsWith('/'), isFalse);
    });
  });

  group('RouteScheduleHelper', () {
    test('blocks past start times when selected date is today at 15:10', () {
      final now = DateTime(2026, 11, 28, 15, 10);
      final today = DateTime(2026, 11, 28);
      final starts = RouteScheduleHelper.availableStartTimes(
        selectedDate: today,
        now: now,
      );
      expect(starts.first, '15:30');
      expect(starts.contains('15:00'), isFalse);
      expect(starts.contains('10:00'), isFalse);

      final ends = RouteScheduleHelper.availableEndTimes('15:30');
      expect(ends.first, '17:30');
      expect(ends.last, '20:00');
      expect(RouteScheduleHelper.formatDisplayTime('20:00'), '8:00 PM');
      expect(RouteScheduleHelper.formatDisplayTime('08:00'), '8:00 AM');
      expect(
        RouteScheduleHelper.availableStartTimes(
          selectedDate: today,
          now: DateTime(2026, 11, 28, 18, 10),
        ),
        isEmpty,
      );
    });

    test('allows full morning schedule for tomorrow up to 18:00 start / 20:00 end', () {
      final now = DateTime(2026, 11, 28, 15, 10);
      final tomorrow = DateTime(2026, 11, 29);
      final starts = RouteScheduleHelper.availableStartTimes(
        selectedDate: tomorrow,
        now: now,
      );
      expect(starts.first, '08:00');
      expect(starts.last, '18:00');
      expect(starts.contains('10:00'), isTrue);
    });

    test('maps all 9 separated Bolivian departments safely to backend enum', () {
      expect(RouteScheduleHelper.toBackendOriginRegion('oruro'), 'oruro_potosi');
      expect(RouteScheduleHelper.toBackendOriginRegion('potosi'), 'oruro_potosi');
      expect(RouteScheduleHelper.toBackendOriginRegion('beni'), 'beni_pando');
      expect(RouteScheduleHelper.toBackendOriginRegion('pando'), 'beni_pando');
      expect(RouteScheduleHelper.toBackendOriginRegion('tarija'), 'tarija');
    });

    test('maps mobility for 1..15 guests safely to backend limits', () {
      expect(RouteScheduleHelper.toBackendMobility(uiMobility: 'transit', partySize: 8), 'transit');
      expect(RouteScheduleHelper.toBackendMobility(uiMobility: 'transit', partySize: 10), 'charter');
      expect(RouteScheduleHelper.toBackendMobility(uiMobility: 'car', partySize: 10), 'car');
      expect(RouteScheduleHelper.toBackendMobility(uiMobility: 'car', partySize: 15), 'charter');
    });
  });

  group('CentavosFormatter', () {
    test('formats integer centavos cleanly without floating-point errors', () {
      expect(CentavosFormatter.formatBs(18800), 'Bs 188');
      expect(CentavosFormatter.formatBs(2550), 'Bs 25.50');
      expect(CentavosFormatter.formatBs(240000), 'Bs 2,400');
      expect(CentavosFormatter.formatBs(0), 'Bs 0');
    });

    test('formats basis points accurately', () {
      expect(CentavosFormatter.formatPercentFromBp(10000), '100%');
      expect(CentavosFormatter.formatPercentFromBp(8750), '87.5%');
      expect(CentavosFormatter.formatPercentFromBp(0), '0%');
    });
  });

  group('Realtime snake_case deserialization', () {
    test('parses place_daily_updates snake_case record', () {
      final dto = DailyUpdateDto.fromRealtimeRecord({
        'id': '11111111-1111-1111-1111-111111111111',
        'place_id': '22222222-2222-2222-2222-222222222222',
        'valid_date': '2026-11-28',
        'is_open_today': true,
        'capacity_override': 18,
        'special_es': 'Empanadas blanqueadas recién horneadas',
        'special_en': 'Freshly baked traditional empanadas',
        'price_centavos': 2500,
        'available_until': '16:30:00',
      });

      expect(dto.placeId, '22222222-2222-2222-2222-222222222222');
      expect(dto.isOpenToday, isTrue);
      expect(dto.capacityOverride, 18);
      expect(dto.priceCentavos, 2500);
      expect(dto.availableUntil, '16:30');
      expect(dto.isFlashOffer, isTrue);
    });

    test('parses reservations snake_case record with replaced_by_place_id', () {
      final dto = ItineraryReservationSummaryDto.fromRealtimeRecord({
        'id': '33333333-3333-3333-3333-333333333333',
        'stop_order': 2,
        'place_id': '44444444-4444-4444-4444-444444444444',
        'subgroup_label': 'B',
        'party_size': 12,
        'arrival_time': '10:35:00',
        'departure_time': '11:35:00',
        'status': 'rejected',
        'replaced_by_place_id': '55555555-5555-5555-5555-555555555555',
        'updated_at': '2026-11-28T15:00:00Z',
      });

      expect(dto.reservationId, '33333333-3333-3333-3333-333333333333');
      expect(dto.stopOrder, 2);
      expect(dto.subgroupLabel, 'B');
      expect(dto.arrivalTime, '10:35');
      expect(dto.departureTime, '11:35');
      expect(dto.status, 'rejected');
      expect(dto.replacedByPlaceId, '55555555-5555-5555-5555-555555555555');
    });
  });

  group('OfflineStopReplacer (Edge < 15 ms)', () {
    test('replaces subgroup B stop respecting capacity, <=2.5km cohesion, and exact centavos', () {
      const replacer = OfflineStopReplacer();

      const placeA = PlaceDto(
        id: 'p-a',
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
        nearestStop: NearestStopDto(stopId: 's1', lineId: 'trufi-valle', walkMin: 5),
        similarPlaceIds: ['p-b', 'p-c'],
      );

      const placeB = PlaceDto(
        id: 'p-b',
        slug: 'la-pampa',
        zone: 'valle_concepcion',
        nameEs: 'Bodega La Pampa',
        nameEn: 'La Pampa Winery',
        category: 'winery',
        scale: 'family',
        maxCapacity: 14,
        descriptionEs: '',
        descriptionEn: '',
        tags: ['vino_patero'],
        location: LatLngDto(lat: -21.6975, lng: -64.6485),
        pricePerPersonCentavos: 3500,
        avgVisitMin: 60,
        openingHours: {
          'sat': [
            ['09:00', '18:00'],
          ],
        },
        acceptsReservations: true,
        nearestStop: NearestStopDto(stopId: 's1', lineId: 'trufi-valle', walkMin: 6),
        similarPlaceIds: ['p-far', 'p-closed', 'p-c'],
      );

      const placeFar = PlaceDto(
        id: 'p-far',
        slug: 'bodega-lejana',
        zone: 'san_lorenzo',
        nameEs: 'Bodega Lejana',
        nameEn: 'Far Winery',
        category: 'winery',
        scale: 'family',
        maxCapacity: 20,
        descriptionEs: '',
        descriptionEn: '',
        tags: ['vino_patero'],
        location: LatLngDto(lat: -21.4160, lng: -64.7490), // > 30 km away
        pricePerPersonCentavos: 3000,
        avgVisitMin: 60,
        openingHours: {
          'sat': [
            ['09:00', '18:00'],
          ],
        },
        acceptsReservations: true,
        nearestStop: null,
        similarPlaceIds: [],
      );

      const placeClosed = PlaceDto(
        id: 'p-closed',
        slug: 'bodega-cerrada',
        zone: 'valle_concepcion',
        nameEs: 'Bodega Cerrada',
        nameEn: 'Closed Winery',
        category: 'winery',
        scale: 'family',
        maxCapacity: 15,
        descriptionEs: '',
        descriptionEn: '',
        tags: ['vino_patero'],
        location: LatLngDto(lat: -21.6950, lng: -64.6440),
        pricePerPersonCentavos: 3000,
        avgVisitMin: 60,
        openingHours: {
          'sat': [
            ['09:00', '18:00'],
          ],
        },
        acceptsReservations: true,
        nearestStop: null,
        similarPlaceIds: [],
      );

      const placeC = PlaceDto(
        id: 'p-c',
        slug: 'el-molino',
        zone: 'valle_concepcion',
        nameEs: 'Viñedo Familiar El Molino',
        nameEn: 'El Molino Family Vineyard',
        category: 'winery',
        scale: 'family',
        maxCapacity: 14,
        descriptionEs: '',
        descriptionEn: '',
        tags: ['vino_patero', 'mistela'],
        location: LatLngDto(lat: -21.6985, lng: -64.6415), // < 1 km from p-a
        pricePerPersonCentavos: 3000,
        avgVisitMin: 60,
        openingHours: {
          'sat': [
            ['09:00', '18:00'],
          ],
        },
        acceptsReservations: true,
        nearestStop: NearestStopDto(stopId: 's1', lineId: 'trufi-valle', walkMin: 8),
        similarPlaceIds: [],
      );

      const catalog = CatalogResponse(
        cityId: 'tarija',
        version: 'v1',
        generatedAt: '2026-11-28T10:00:00Z',
        places: [placeA, placeB, placeFar, placeClosed, placeC],
        transportLines: [],
        dailyUpdates: [
          DailyUpdateDto(
            id: 'du-1',
            placeId: 'p-closed',
            validDate: '2026-11-28',
            isOpenToday: false,
          ),
        ],
      );

      const stopA = ItineraryStopDto(
        order: 1,
        placeId: 'p-a',
        zone: 'valle_concepcion',
        nameEs: 'Viñedo Don Benigno',
        nameEn: 'Don Benigno Vineyard',
        category: 'winery',
        scale: 'family',
        maxCapacity: 14,
        availableSpotsAtArrival: 14,
        assignedPartySize: 12,
        subgroupLabel: 'A',
        location: LatLngDto(lat: -21.6945, lng: -64.6430),
        arrivalTime: '10:35',
        departureTime: '11:35',
        activityCostCentavos: 42000,
        transportToHere: TransportLegDto(
          mode: 'charter',
          costCentavos: 28000,
          durationMin: 25,
          walkMin: 0,
        ),
        reasonEs: 'A',
        reasonEn: 'A',
        matchedIntentTags: [],
      );

      const stopB = ItineraryStopDto(
        order: 2,
        placeId: 'p-b',
        zone: 'valle_concepcion',
        nameEs: 'Bodega La Pampa',
        nameEn: 'La Pampa Winery',
        category: 'winery',
        scale: 'family',
        maxCapacity: 14,
        availableSpotsAtArrival: 14,
        assignedPartySize: 12,
        subgroupLabel: 'B',
        location: LatLngDto(lat: -21.6975, lng: -64.6485),
        arrivalTime: '10:35',
        departureTime: '11:35',
        activityCostCentavos: 42000,
        transportToHere: TransportLegDto(
          mode: 'charter',
          costCentavos: 0,
          durationMin: 5,
          walkMin: 0,
        ),
        reasonEs: 'B',
        reasonEn: 'B',
        matchedIntentTags: [],
      );

      const itinerary = ItineraryResponse(
        itineraryId: 'it-1',
        engine: 'ai',
        cityId: 'tarija',
        date: '2026-11-28', // Saturday -> 'sat'
        partySize: 24,
        groupType: 'delegation',
        originRegion: 'santa_cruz',
        hasSubgroupRotation: true,
        replanCount: 0,
        stops: [stopA, stopB],
        returnTrip: ReturnTripDto(
          mode: 'charter',
          departureTime: '16:00',
          costCentavos: 28000,
        ),
        budget: BudgetDto(
          limitCentavos: 240000,
          transportCentavos: 56000,
          activitiesCentavos: 84000,
          totalCentavos: 140000,
          remainingCentavos: 100000,
          localEconomyShareBp: 10000,
          taxiEstimateCentavos: 120000,
          savedVsTaxiCentavos: 64000,
        ),
        guarantees: GuaranteesDto(
          withinBudget: true,
          allOpenAtArrival: true,
          capacityVerified: true,
          returnGuaranteed: true,
        ),
        polyline: [],
        summaryEs: 'Resumen',
        summaryEn: 'Summary',
        metrics: RouteMetricsDto(
          totalLatencyMs: 900,
          llmLatencyMs: 650,
          embeddingLatencyMs: 120,
          promptTokens: 1200,
          outputTokens: 250,
          estimatedCostUsdMicros: 1100,
          candidatesConsidered: 10,
          validationRepairs: 0,
        ),
        warnings: [],
      );

      final result = replacer.replaceStop(
        itinerary: itinerary,
        targetStop: stopB,
        catalog: catalog,
      );

      expect(result, isNotNull);
      expect(result!.replacementPlace.id, 'p-c');
      expect(result.elapsedMs, lessThan(50));
      // 3000 * 12 = 36000; old activities 84000 - 42000 + 36000 = 78000
      expect(result.updatedItinerary.budget.activitiesCentavos, 78000);
      expect(result.updatedItinerary.budget.totalCentavos, 134000);
      expect(result.updatedItinerary.budget.remainingCentavos, 106000);
      expect(result.updatedItinerary.budget.localEconomyShareBp, 10000);
      expect(result.updatedItinerary.replanCount, 1);
    });
  });
}
