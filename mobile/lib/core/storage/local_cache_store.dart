import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../models/catalog_models.dart';
import '../../models/itinerary_models.dart';
import '../../models/reservation_models.dart';

final sharedPreferencesProvider = Provider<SharedPreferences>(
  (ref) => throw UnimplementedError('SharedPreferences must be overridden in main()'),
);

final localCacheStoreProvider = Provider<LocalCacheStore>(
  (ref) => LocalCacheStore(ref.watch(sharedPreferencesProvider)),
);

/// Offline-first JSON persistence backed by SharedPreferences (works identically on Android, iOS, and Web).
class LocalCacheStore {
  LocalCacheStore(this._prefs);

  final SharedPreferences _prefs;

  static const _keySessionId = 'terravia_client_session_id';
  static const _keyLanguage = 'terravia_language';
  static const _keyCityId = 'terravia_city_id';
  static const _keyCities = 'terravia_cities_cache';
  static const _keyActiveItinerary = 'terravia_active_itinerary';
  static const _keyActiveRequest = 'terravia_active_route_request';
  static const _keyActiveReservations = 'terravia_active_reservations';
  static const _keyRatedReservations = 'terravia_rated_reservations';

  String? getSessionId() => _prefs.getString(_keySessionId);

  Future<void> saveSessionId(String id) => _prefs.setString(_keySessionId, id);

  String? getLanguageCode() => _prefs.getString(_keyLanguage);

  Future<void> saveLanguageCode(String code) =>
      _prefs.setString(_keyLanguage, code);

  String? getSelectedCityId() => _prefs.getString(_keyCityId);

  Future<void> saveSelectedCityId(String cityId) =>
      _prefs.setString(_keyCityId, cityId);

  List<CityDto>? getCities() {
    final raw = _prefs.getString(_keyCities);
    if (raw == null || raw.isEmpty) return null;
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => CityDto.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> saveCities(List<CityDto> cities) => _prefs.setString(
        _keyCities,
        jsonEncode(cities.map((c) => c.toJson()).toList()),
      );

  String _catalogKey(String cityId) => 'catalog_$cityId';
  String _etagKey(String cityId) => 'catalog_etag_$cityId';

  CatalogResponse? getCatalog(String cityId) {
    final raw = _prefs.getString(_catalogKey(cityId));
    if (raw == null || raw.isEmpty) return null;
    try {
      return CatalogResponse.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  String? getCatalogEtag(String cityId) => _prefs.getString(_etagKey(cityId));

  Future<void> saveCatalog(CatalogResponse catalog, {String? etag}) async {
    await _prefs.setString(
      _catalogKey(catalog.cityId),
      jsonEncode(catalog.toJson()),
    );
    if (etag != null && etag.isNotEmpty) {
      await _prefs.setString(_etagKey(catalog.cityId), etag);
    }
  }

  ItineraryResponse? getActiveItinerary() {
    final raw = _prefs.getString(_keyActiveItinerary);
    if (raw == null || raw.isEmpty) return null;
    try {
      return ItineraryResponse.fromJson(
        jsonDecode(raw) as Map<String, dynamic>,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActiveItinerary(ItineraryResponse itinerary) =>
      _prefs.setString(_keyActiveItinerary, jsonEncode(itinerary.toJson()));

  RouteRequest? getActiveRouteRequest() {
    final raw = _prefs.getString(_keyActiveRequest);
    if (raw == null || raw.isEmpty) return null;
    try {
      return RouteRequest.fromJson(jsonDecode(raw) as Map<String, dynamic>);
    } catch (_) {
      return null;
    }
  }

  Future<void> saveActiveRouteRequest(RouteRequest request) =>
      _prefs.setString(_keyActiveRequest, jsonEncode(request.toJson()));

  List<ItineraryReservationSummaryDto> getActiveReservations() {
    final raw = _prefs.getString(_keyActiveReservations);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map(
            (e) => ItineraryReservationSummaryDto.fromJson(
              e as Map<String, dynamic>,
            ),
          )
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveActiveReservations(
    List<ItineraryReservationSummaryDto> reservations,
  ) =>
      _prefs.setString(
        _keyActiveReservations,
        jsonEncode(reservations.map((r) => r.toJson()).toList()),
      );

  Set<String> getRatedReservationIds() =>
      (_prefs.getStringList(_keyRatedReservations) ?? const []).toSet();

  Future<void> markReservationRated(String reservationId) async {
    final current = getRatedReservationIds()..add(reservationId);
    await _prefs.setStringList(_keyRatedReservations, current.toList());
  }
}
