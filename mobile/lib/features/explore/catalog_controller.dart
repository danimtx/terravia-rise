import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/network/api_client.dart';
import '../../core/network/realtime_service.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/storage/local_cache_store.dart';
import '../../models/catalog_models.dart';

const List<CityDto> kDefaultCities = [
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

class CatalogState {
  const CatalogState({
    this.cities = kDefaultCities,
    this.catalog,
    this.isLoading = false,
    this.isFromCache = false,
    this.errorMessage,
    this.lastSyncedAt,
  });

  final List<CityDto> cities;
  final CatalogResponse? catalog;
  final bool isLoading;
  final bool isFromCache;
  final String? errorMessage;
  final DateTime? lastSyncedAt;

  CityDto activeCity(String cityId) {
    for (final c in cities) {
      if (c.id == cityId) return c;
    }
    return kDefaultCities.first;
  }

  CatalogState copyWith({
    List<CityDto>? cities,
    CatalogResponse? catalog,
    bool? isLoading,
    bool? isFromCache,
    String? errorMessage,
    bool clearError = false,
    DateTime? lastSyncedAt,
  }) =>
      CatalogState(
        cities: cities ?? this.cities,
        catalog: catalog ?? this.catalog,
        isLoading: isLoading ?? this.isLoading,
        isFromCache: isFromCache ?? this.isFromCache,
        errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
        lastSyncedAt: lastSyncedAt ?? this.lastSyncedAt,
      );
}

final catalogProvider = NotifierProvider<CatalogController, CatalogState>(
  CatalogController.new,
);

class CatalogController extends Notifier<CatalogState> {
  StreamSubscription<DailyUpdateDto>? _dailySub;
  String? _activeCityId;

  @override
  CatalogState build() {
    final cityId = ref.watch(
      appSettingsProvider.select((s) => s.selectedCityId),
    );
    final cache = ref.read(localCacheStoreProvider);
    final cachedCities = cache.getCities() ?? kDefaultCities;
    final cachedCatalog = cache.getCatalog(cityId);

    _activeCityId = cityId;
    _listenToDailyUpdates();

    // Schedule non-blocking remote sync right after initial frame/build.
    Future.microtask(() => _syncCity(cityId));

    ref.onDispose(() {
      _dailySub?.cancel();
    });

    return CatalogState(
      cities: cachedCities,
      catalog: cachedCatalog,
      isLoading: cachedCatalog == null,
      isFromCache: cachedCatalog != null,
    );
  }

  /// Current date in Bolivia (`America/La_Paz`, fixed UTC-4 with no DST).
  static String todayLaPazIso([DateTime? nowUtc]) {
    final laPaz = (nowUtc ?? DateTime.now().toUtc()).subtract(
      const Duration(hours: 4),
    );
    return '${laPaz.year.toString().padLeft(4, '0')}-'
        '${laPaz.month.toString().padLeft(2, '0')}-'
        '${laPaz.day.toString().padLeft(2, '0')}';
  }

  /// Applies a single Realtime `place_daily_updates` row to memory & local cache
  /// only when it belongs to the active city AND matches today in `America/La_Paz`.
  void applyRealtimeDailyUpdate(
    DailyUpdateDto update, {
    DateTime? nowUtc,
  }) {
    final current = state.catalog;
    if (current == null) return;
    final belongsToCity = current.places.any((p) => p.id == update.placeId);
    if (!belongsToCity) return;

    // Ignore updates scheduled for future/past dates (e.g. tomorrow) on today's map.
    final todayIso = todayLaPazIso(nowUtc);
    if (update.validDate.isNotEmpty && update.validDate != todayIso) return;

    final nextUpdates = [
      for (final existing in current.dailyUpdates)
        if (existing.placeId != update.placeId) existing,
      update,
    ];
    final updatedCatalog = current.copyWith(dailyUpdates: nextUpdates);
    state = state.copyWith(catalog: updatedCatalog);
    // Persist immediately so live updates survive airplane mode.
    ref.read(localCacheStoreProvider).saveCatalog(updatedCatalog);
  }

  void _listenToDailyUpdates() {
    _dailySub?.cancel();
    final realtime = ref.read(realtimeServiceProvider);
    _dailySub = realtime.dailyUpdatesStream.listen(applyRealtimeDailyUpdate);
  }

  Future<void> refresh() async {
    final cityId = ref.read(appSettingsProvider).selectedCityId;
    await _syncCity(cityId, forceRefresh: true);
  }

  Future<void> _syncCity(String cityId, {bool forceRefresh = false}) async {
    final api = ref.read(terraViaApiClientProvider);
    final cache = ref.read(localCacheStoreProvider);
    final realtime = ref.read(realtimeServiceProvider);

    state = state.copyWith(isLoading: state.catalog == null, clearError: true);

    // 1. Refresh cities list silently in parallel (do not block catalog fetch).
    unawaited(() async {
      try {
        final remoteCities = await api.getCities();
        if (!ref.mounted) return;
        if (remoteCities.isNotEmpty && _activeCityId == cityId) {
          await cache.saveCities(remoteCities);
          if (!ref.mounted) return;
          state = state.copyWith(cities: remoteCities);
        }
      } catch (_) {
        // Keep cached or default cities.
      }
    }());

    // 2. Refresh catalog with ETag conditional GET.
    try {
      final etag = forceRefresh ? null : cache.getCatalogEtag(cityId);
      final result = await api.getCityCatalog(cityId, ifNoneMatch: etag);
      if (!ref.mounted || _activeCityId != cityId) return;

      if (!result.notModified && result.catalog != null) {
        await cache.saveCatalog(result.catalog!, etag: result.etag);
        if (!ref.mounted) return;
        state = state.copyWith(
          catalog: result.catalog,
          isLoading: false,
          isFromCache: false,
          clearError: true,
          lastSyncedAt: DateTime.now(),
        );
      } else {
        state = state.copyWith(
          isLoading: false,
          isFromCache: false,
          clearError: true,
          lastSyncedAt: DateTime.now(),
        );
      }
      ref.read(appSettingsProvider.notifier).setOfflineOverride(false);
    } on TerraViaApiException catch (e) {
      if (!ref.mounted || _activeCityId != cityId) return;
      if (e.isNetworkError) {
        ref.read(appSettingsProvider.notifier).setOfflineOverride(true);
      }
      state = state.copyWith(
        isLoading: false,
        isFromCache: state.catalog != null,
        errorMessage: state.catalog == null ? e.message : null,
      );
    } catch (e) {
      if (!ref.mounted || _activeCityId != cityId) return;
      state = state.copyWith(
        isLoading: false,
        isFromCache: state.catalog != null,
        errorMessage: state.catalog == null ? e.toString() : null,
      );
    }

    // 3. Subscribe to Supabase Realtime daily updates for this city.
    await realtime.subscribeDailyUpdates(cityId);
  }

  /// Updates a place's rating in memory & disk immediately after a verified 1..5 rating.
  Future<void> applyPlaceRatingUpdate({
    required String placeId,
    required double newRatingAvg,
    required int newRatingCount,
  }) async {
    final current = state.catalog;
    if (current == null) return;
    final nextPlaces = current.places
        .map(
          (p) => p.id == placeId
              ? p.copyWith(ratingAvg: newRatingAvg, ratingCount: newRatingCount)
              : p,
        )
        .toList();
    final updated = current.copyWith(places: nextPlaces);
    state = state.copyWith(catalog: updated);
    await ref.read(localCacheStoreProvider).saveCatalog(updated);
  }
}
