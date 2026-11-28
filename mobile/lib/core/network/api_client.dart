import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../models/catalog_models.dart';
import '../../models/itinerary_models.dart';
import '../../models/reservation_models.dart';
import '../../models/stats_models.dart';
import '../config/app_config.dart';
import 'session_id_provider.dart';

class TerraViaApiException implements Exception {
  const TerraViaApiException({
    required this.message,
    this.statusCode,
    this.code,
    this.title,
    this.isNetworkError = false,
  });

  final String message;
  final int? statusCode;
  final String? code;
  final String? title;
  final bool isNetworkError;

  @override
  String toString() =>
      'TerraViaApiException(status=$statusCode, code=$code, message=$message)';
}

class CatalogFetchResult {
  const CatalogFetchResult({
    required this.notModified,
    this.catalog,
    this.etag,
  });

  final bool notModified;
  final CatalogResponse? catalog;
  final String? etag;
}

final terraViaApiClientProvider = Provider<TerraViaApiClient>((ref) {
  final sessionId = ref.watch(clientSessionIdProvider);
  return TerraViaApiClient(
    baseUrl: AppConfig.apiBaseUrl,
    clientSessionId: sessionId,
  );
});

class TerraViaApiClient {
  TerraViaApiClient({
    required String baseUrl,
    required this.clientSessionId,
    Dio? dio,
  }) : _dio = dio ??
            Dio(
              BaseOptions(
                baseUrl: baseUrl,
                connectTimeout: const Duration(seconds: 15),
                receiveTimeout: const Duration(seconds: 35),
                sendTimeout: const Duration(seconds: 15),
                headers: {
                  'Accept': 'application/json',
                  'Content-Type': 'application/json',
                },
              ),
            ) {
    _dio.interceptors.add(
      InterceptorsWrapper(
        onRequest: (options, handler) {
          options.headers['X-Client-Session-Id'] = clientSessionId;
          handler.next(options);
        },
      ),
    );
  }

  final Dio _dio;
  final String clientSessionId;

  Future<AppSessionResponse> createAuthSession() async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>('/api/v1/auth/session');
      return AppSessionResponse.fromJson(res.data ?? const {});
    });
  }

  Future<List<CityDto>> getCities() async {
    return _guard(() async {
      final res = await _dio.get<List<dynamic>>('/api/v1/cities');
      return (res.data ?? const [])
          .map((e) => CityDto.fromJson(e as Map<String, dynamic>))
          .toList();
    });
  }

  Future<CatalogFetchResult> getCityCatalog(
    String cityId, {
    String? ifNoneMatch,
  }) async {
    return _guard(() async {
      final res = await _dio.get<dynamic>(
        '/api/v1/cities/$cityId/catalog',
        options: Options(
          headers: {
            if (ifNoneMatch != null && ifNoneMatch.isNotEmpty)
              'If-None-Match': ifNoneMatch,
          },
          validateStatus: (status) =>
              status != null && (status == 200 || status == 304),
        ),
      );
      if (res.statusCode == 304) {
        return const CatalogFetchResult(notModified: true);
      }
      final etag = res.headers.value('etag');
      final catalog = CatalogResponse.fromJson(
        res.data as Map<String, dynamic>,
      );
      return CatalogFetchResult(
        notModified: false,
        catalog: catalog,
        etag: etag,
      );
    });
  }

  Future<ItineraryResponse> generateAiRoute(RouteRequest request) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/routes/generate-ai',
        data: request.toJson(),
      );
      return ItineraryResponse.fromJson(res.data!);
    });
  }

  Future<ItineraryResponse> generateBaselineRoute(RouteRequest request) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/routes/generate-baseline',
        data: request.toJson(),
      );
      return ItineraryResponse.fromJson(res.data!);
    });
  }

  Future<ItineraryResponse> getItinerary(String itineraryId) async {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/v1/itineraries/$itineraryId',
      );
      return ItineraryResponse.fromJson(res.data!);
    });
  }

  Future<BatchReservationsResponse> confirmAllItinerary(
    String itineraryId, {
    String? note,
  }) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/itineraries/$itineraryId/confirm-all',
        data: note != null ? {'note': note} : const <String, dynamic>{},
      );
      return BatchReservationsResponse.fromJson(res.data!);
    });
  }

  Future<ItineraryReservationsResponse> getItineraryReservations(
    String itineraryId,
  ) async {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/v1/itineraries/$itineraryId/reservations',
      );
      return ItineraryReservationsResponse.fromJson(res.data!);
    });
  }

  Future<ReservationDto> getReservation(String reservationId) async {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/v1/reservations/$reservationId',
      );
      return ReservationDto.fromJson(res.data!);
    });
  }

  Future<ReservationDto> createReservation(
    CreateReservationRequest request,
  ) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/reservations',
        data: request.toJson(),
      );
      return ReservationDto.fromJson(res.data!);
    });
  }

  Future<ReplanStopResponse> replanStop(
    String itineraryId,
    ReplanStopRequest request,
  ) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/itineraries/$itineraryId/replan-stop',
        data: request.toJson(),
      );
      return ReplanStopResponse.fromJson(res.data!);
    });
  }

  Future<RateReservationResponse> rateReservation(
    String reservationId,
    RateReservationRequest request,
  ) async {
    return _guard(() async {
      final res = await _dio.post<Map<String, dynamic>>(
        '/api/v1/reservations/$reservationId/rating',
        data: request.toJson(),
      );
      return RateReservationResponse.fromJson(res.data!);
    });
  }

  Future<InstitutionalStatsDto> getCityStats(String cityId) async {
    return _guard(() async {
      final res = await _dio.get<Map<String, dynamic>>(
        '/api/v1/cities/$cityId/stats',
      );
      return InstitutionalStatsDto.fromJson(res.data!);
    });
  }

  Future<T> _guard<T>(Future<T> Function() action) async {
    try {
      return await action();
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      final data = e.response?.data;
      if (data is Map<String, dynamic>) {
        final code = data['code']?.toString();
        final title = data['title']?.toString();
        final detail = data['detail']?.toString() ?? title ?? e.message ?? '';
        throw TerraViaApiException(
          message: detail,
          statusCode: status,
          code: code,
          title: title,
          isNetworkError: false,
        );
      }
      final isNet = e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.receiveTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          status == null;
      throw TerraViaApiException(
        message: e.message ?? 'Network error',
        statusCode: status,
        isNetworkError: isNet,
      );
    }
  }
}
