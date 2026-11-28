import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:terravia_mobile/app.dart';
import 'package:terravia_mobile/core/network/api_client.dart';
import 'package:terravia_mobile/core/storage/local_cache_store.dart';
import 'package:terravia_mobile/models/catalog_models.dart';
import 'package:terravia_mobile/models/reservation_models.dart';
import 'package:terravia_mobile/models/stats_models.dart';

class _FakeApiClient extends TerraViaApiClient {
  _FakeApiClient()
      : super(
          baseUrl: 'http://localhost:5000',
          clientSessionId: '00000000-0000-0000-0000-000000000001',
        );

  @override
  Future<AppSessionResponse> createAuthSession() async =>
      const AppSessionResponse(realtimeEnabled: false);

  @override
  Future<List<CityDto>> getCities() async => const [
        CityDto(
          id: 'tarija',
          nameEs: 'Tarija — Valle Central',
          nameEn: 'Tarija — Central Valley',
          center: LatLngDto(lat: -21.5355, lng: -64.7296),
          defaultZoom: 11,
          timezone: 'America/La_Paz',
          isActive: true,
        ),
        CityDto(
          id: 'santa-cruz',
          nameEs: 'Santa Cruz — Samaipata',
          nameEn: 'Santa Cruz — Samaipata',
          center: LatLngDto(lat: -18.1795, lng: -63.8755),
          defaultZoom: 12,
          timezone: 'America/La_Paz',
          isActive: true,
        ),
      ];

  @override
  Future<CatalogFetchResult> getCityCatalog(
    String cityId, {
    String? ifNoneMatch,
  }) async =>
      CatalogFetchResult(
        notModified: false,
        etag: '"test-v1"',
        catalog: CatalogResponse(
          cityId: cityId,
          version: 'test-v1',
          generatedAt: '2026-11-28T10:00:00Z',
          places: const [
            PlaceDto(
              id: '11111111-1111-1111-1111-111111111111',
              slug: 'vinedo-don-benigno',
              zone: 'valle_concepcion',
              nameEs: 'Viñedo Familiar Don Benigno',
              nameEn: 'Don Benigno Family Vineyard',
              category: 'winery',
              scale: 'family',
              maxCapacity: 14,
              descriptionEs: 'Bodega familiar de vino patero.',
              descriptionEn: 'Family-run patero winery.',
              tags: ['vino_patero', 'familiar'],
              location: LatLngDto(lat: -21.6945, lng: -64.6430),
              pricePerPersonCentavos: 3500,
              avgVisitMin: 60,
              openingHours: {},
              acceptsReservations: true,
              nearestStop: null,
              similarPlaceIds: [],
              ratingAvg: 4.9,
              ratingCount: 18,
              confirmedVisitorsCount: 42,
            ),
          ],
          transportLines: const [],
          dailyUpdates: const [],
        ),
      );

  @override
  Future<InstitutionalStatsDto> getCityStats(String cityId) async =>
      InstitutionalStatsDto(
        cityId: cityId,
        generatedAtUtc: '2026-11-28T10:00:00Z',
        totalConfirmedVisits: 12,
        totalConfirmedVisitors: 124,
        pendingRequestsCount: 2,
        smallProducerVisitorShareBp: 9200,
        byOriginRegion: const [
          OriginStatDto(originRegion: 'santa_cruz', visits: 5, visitors: 68),
          OriginStatDto(originRegion: 'la_paz', visits: 4, visitors: 32),
        ],
        byGroupType: const [
          GroupTypeStatDto(groupType: 'delegation', visits: 4, visitors: 84),
        ],
        byZone: const [
          ZoneStatDto(zone: 'valle_concepcion', visits: 9, visitors: 98),
        ],
        topPlaces: const [],
      );
}

void main() {
  testWidgets(
    'TerraViaApp boots without login, switches ES/EN instantly, and navigates tabs',
    (WidgetTester tester) async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            sharedPreferencesProvider.overrideWithValue(prefs),
            terraViaApiClientProvider.overrideWithValue(_FakeApiClient()),
          ],
          child: const TerraViaApp(),
        ),
      );
      await tester.pumpAndSettle();

      // 4 clean tabs visible in Spanish by default, zero login screen
      expect(find.text('Explorar'), findsOneWidget);
      expect(find.text('Armar Ruta'), findsOneWidget);
      expect(find.text('Mi Recorrido'), findsOneWidget);
      expect(find.text('Pulso'), findsOneWidget);

      // Recommended place card loaded with social proof
      expect(find.text('Viñedo Familiar Don Benigno'), findsOneWidget);

      // Toggle to English instantaneously (0 ms)
      await tester.tap(find.text('EN').first);
      await tester.pumpAndSettle();

      expect(find.text('Explore'), findsOneWidget);
      expect(find.text('Build Route'), findsOneWidget);
      expect(find.text('My Route'), findsOneWidget);
      expect(find.text('Pulse'), findsOneWidget);
      expect(find.text('Don Benigno Family Vineyard'), findsOneWidget);

      // Navigate to Build Route tab and verify updated clean controls (no 1-tap presets, max 15 pax, 2 mobility options)
      await tester.tap(find.text('Build Route'));
      await tester.pumpAndSettle();
      expect(find.text('Group size (max 15)'), findsOneWidget);
      expect(find.text('24 pax Delegation'), findsNothing);
      expect(find.text('Public Transport'), findsOneWidget);
      expect(find.text('Taxi / Own Car'), findsOneWidget);

      // Navigate to Pulse institutional stats tab
      await tester.tap(find.text('Pulse'));
      await tester.pumpAndSettle();
      expect(find.text('124'), findsOneWidget);
      expect(find.text('92%'), findsOneWidget);
    },
  );
}
