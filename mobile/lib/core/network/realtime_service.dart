import 'dart:async';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import '../../models/catalog_models.dart';
import '../../models/reservation_models.dart';
import '../config/app_config.dart';
import 'api_client.dart';

final realtimeServiceProvider = Provider<RealtimeSyncService>((ref) {
  final api = ref.watch(terraViaApiClientProvider);
  final service = RealtimeSyncService(api);
  ref.onDispose(service.dispose);
  return service;
});

/// Manages Supabase Realtime WebSocket authentication via the Backend token broker
/// (`POST /api/v1/auth/session`) and subscriptions to `place_daily_updates` & `reservations`.
/// Gracefully degrades when offline or when Supabase config is omitted.
class RealtimeSyncService {
  RealtimeSyncService(this._api);

  final TerraViaApiClient _api;
  bool _supabaseInitialized = false;
  bool _realtimeReady = false;
  Timer? _renewalTimer;

  RealtimeChannel? _dailyUpdatesChannel;
  RealtimeChannel? _reservationsChannel;

  final _dailyUpdateController = StreamController<DailyUpdateDto>.broadcast();
  final _reservationController =
      StreamController<ItineraryReservationSummaryDto>.broadcast();

  Stream<DailyUpdateDto> get dailyUpdatesStream =>
      _dailyUpdateController.stream;

  Stream<ItineraryReservationSummaryDto> get reservationsStream =>
      _reservationController.stream;

  bool get isReady => _realtimeReady;

  /// Non-blocking bootstrap: initializes Supabase client (using publishable key)
  /// and fetches the cached technical JWT from `/api/v1/auth/session`.
  Future<void> initializeAndAuthenticate() async {
    if (!AppConfig.hasSupabaseConfig) {
      debugPrint('[Realtime] Supabase config absent; using REST + polling.');
      return;
    }

    try {
      if (!_supabaseInitialized) {
        await Supabase.initialize(
          url: AppConfig.supabaseUrl,
          publishableKey: AppConfig.supabasePublishableKey,
        );
        _supabaseInitialized = true;
      }
      await _refreshSessionToken();
    } catch (e) {
      // Never block UI or show raw error when offline / airplane mode.
      debugPrint('[Realtime] Init skipped (offline or unavailable): $e');
    }
  }

  Future<void> _refreshSessionToken() async {
    try {
      final session = await _api.createAuthSession();
      if (session.realtimeEnabled &&
          session.accessToken != null &&
          session.accessToken!.isNotEmpty &&
          _supabaseInitialized) {
        await Supabase.instance.client.realtime.setAuth(session.accessToken!);
        _realtimeReady = true;
        _scheduleRenewal(session.expiresAtUtc);
      } else {
        _realtimeReady = false;
      }
    } catch (e) {
      _realtimeReady = false;
      debugPrint('[Realtime] Auth session skipped: $e');
    }
  }

  void _scheduleRenewal(DateTime? expiresAtUtc) {
    _renewalTimer?.cancel();
    if (expiresAtUtc == null) return;
    final renewAt = expiresAtUtc.subtract(const Duration(minutes: 3));
    final delay = renewAt.difference(DateTime.now().toUtc());
    final effectiveDelay =
        delay.isNegative ? const Duration(minutes: 10) : delay;
    _renewalTimer = Timer(effectiveDelay, () {
      _refreshSessionToken();
    });
  }

  /// Subscribes to live `"🔥 Hoy en la finca"` updates for the active city.
  Future<void> subscribeDailyUpdates(String cityId) async {
    if (!_supabaseInitialized) return;
    await unsubscribeDailyUpdates();

    try {
      final client = Supabase.instance.client;
      _dailyUpdatesChannel = client
          .channel('public:place_daily_updates:$cityId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'place_daily_updates',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'city_id',
              value: cityId,
            ),
            callback: (payload) {
              final record = payload.newRecord;
              if (record.isNotEmpty) {
                try {
                  final dto = DailyUpdateDto.fromRealtimeRecord(record);
                  if (dto.placeId.isNotEmpty) {
                    _dailyUpdateController.add(dto);
                  }
                } catch (e) {
                  debugPrint('[Realtime] Failed to parse daily update: $e');
                }
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('[Realtime] Daily updates subscribe error: $e');
    }
  }

  Future<void> unsubscribeDailyUpdates() async {
    final ch = _dailyUpdatesChannel;
    _dailyUpdatesChannel = null;
    if (ch != null && _supabaseInitialized) {
      try {
        await Supabase.instance.client.removeChannel(ch);
      } catch (_) {}
    }
  }

  /// Subscribes to live reservation status updates for a specific itinerary.
  Future<void> subscribeItineraryReservations(String itineraryId) async {
    if (!_supabaseInitialized) return;
    await unsubscribeItineraryReservations();

    try {
      final client = Supabase.instance.client;
      _reservationsChannel = client
          .channel('public:reservations:$itineraryId')
          .onPostgresChanges(
            event: PostgresChangeEvent.all,
            schema: 'public',
            table: 'reservations',
            filter: PostgresChangeFilter(
              type: PostgresChangeFilterType.eq,
              column: 'itinerary_id',
              value: itineraryId,
            ),
            callback: (payload) {
              final record = payload.newRecord;
              if (record.isNotEmpty) {
                try {
                  final dto =
                      ItineraryReservationSummaryDto.fromRealtimeRecord(record);
                  if (dto.reservationId.isNotEmpty) {
                    _reservationController.add(dto);
                  }
                } catch (e) {
                  debugPrint('[Realtime] Failed to parse reservation: $e');
                }
              }
            },
          )
          .subscribe();
    } catch (e) {
      debugPrint('[Realtime] Reservations subscribe error: $e');
    }
  }

  Future<void> unsubscribeItineraryReservations() async {
    final ch = _reservationsChannel;
    _reservationsChannel = null;
    if (ch != null && _supabaseInitialized) {
      try {
        await Supabase.instance.client.removeChannel(ch);
      } catch (_) {}
    }
  }

  void dispose() {
    _renewalTimer?.cancel();
    unsubscribeDailyUpdates();
    unsubscribeItineraryReservations();
    _dailyUpdateController.close();
    _reservationController.close();
  }
}
