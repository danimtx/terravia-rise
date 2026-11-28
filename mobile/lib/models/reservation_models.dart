import 'catalog_models.dart';

DateTime? _parseIsoDateTime(dynamic raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  return DateTime.tryParse(s)?.toUtc();
}

class AppSessionResponse {
  const AppSessionResponse({
    this.accessToken,
    this.authUserId,
    this.expiresAtUtc,
    required this.realtimeEnabled,
  });

  final String? accessToken;
  final String? authUserId;
  final DateTime? expiresAtUtc;
  final bool realtimeEnabled;

  factory AppSessionResponse.fromJson(Map<String, dynamic> json) =>
      AppSessionResponse(
        accessToken: json['accessToken'] as String?,
        authUserId: json['authUserId'] as String?,
        expiresAtUtc: _parseIsoDateTime(json['expiresAtUtc']),
        realtimeEnabled: json['realtimeEnabled'] as bool? ?? false,
      );
}

class ReservationDto {
  const ReservationDto({
    required this.reservationId,
    this.itineraryId,
    this.stopOrder,
    required this.placeId,
    this.subgroupLabel,
    required this.visitDate,
    required this.arrivalTime,
    required this.departureTime,
    required this.partySize,
    required this.groupType,
    required this.originRegion,
    required this.touristLanguage,
    required this.status,
    this.replacedByPlaceId,
    this.notificationSent,
    this.producerRespondedAt,
    required this.updatedAt,
    this.expiresAt,
  });

  final String reservationId;
  final String? itineraryId;
  final int? stopOrder;
  final String placeId;
  final String? subgroupLabel;
  final String visitDate;
  final String arrivalTime;
  final String departureTime;
  final int partySize;
  final String groupType;
  final String originRegion;
  final String touristLanguage;
  final String status;
  final String? replacedByPlaceId;
  final bool? notificationSent;
  final String? producerRespondedAt;
  final String updatedAt;
  final DateTime? expiresAt;

  ItineraryReservationSummaryDto toSummary() => ItineraryReservationSummaryDto(
        reservationId: reservationId,
        stopOrder: stopOrder,
        placeId: placeId,
        subgroupLabel: subgroupLabel,
        partySize: partySize,
        arrivalTime: arrivalTime,
        departureTime: departureTime,
        status: status,
        replacedByPlaceId: replacedByPlaceId,
        updatedAt: updatedAt,
        expiresAt: expiresAt,
      );

  factory ReservationDto.fromJson(Map<String, dynamic> json) => ReservationDto(
        reservationId: json['reservationId'] as String,
        itineraryId: json['itineraryId'] as String?,
        stopOrder: (json['stopOrder'] as num?)?.toInt(),
        placeId: json['placeId'] as String,
        subgroupLabel: json['subgroupLabel'] as String?,
        visitDate: json['visitDate'] as String,
        arrivalTime: normalizeTimeHhMm(json['arrivalTime']) ?? '10:00',
        departureTime: normalizeTimeHhMm(json['departureTime']) ?? '11:00',
        partySize: (json['partySize'] as num).toInt(),
        groupType: json['groupType'] as String? ?? 'independent',
        originRegion: json['originRegion'] as String? ?? 'tarija',
        touristLanguage: json['touristLanguage'] as String? ?? 'es',
        status: json['status'] as String? ?? 'pending',
        replacedByPlaceId: json['replacedByPlaceId'] as String?,
        notificationSent: json['notificationSent'] as bool?,
        producerRespondedAt: json['producerRespondedAt']?.toString(),
        updatedAt: json['updatedAt']?.toString() ?? '',
        expiresAt: _parseIsoDateTime(json['expiresAt']),
      );
}

class ItineraryReservationSummaryDto {
  const ItineraryReservationSummaryDto({
    required this.reservationId,
    this.stopOrder,
    required this.placeId,
    this.subgroupLabel,
    required this.partySize,
    required this.arrivalTime,
    required this.departureTime,
    required this.status,
    this.replacedByPlaceId,
    required this.updatedAt,
    this.expiresAt,
  });

  final String reservationId;
  final int? stopOrder;
  final String placeId;
  final String? subgroupLabel;
  final int partySize;
  final String arrivalTime;
  final String departureTime;
  final String status; // pending | confirmed | rejected | cancelled | expired
  final String? replacedByPlaceId;
  final String updatedAt;
  final DateTime? expiresAt;

  DateTime get updatedAtDateTime =>
      _parseIsoDateTime(updatedAt) ??
      DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);

  factory ItineraryReservationSummaryDto.fromJson(Map<String, dynamic> json) =>
      ItineraryReservationSummaryDto(
        reservationId: json['reservationId'] as String,
        stopOrder: (json['stopOrder'] as num?)?.toInt(),
        placeId: json['placeId'] as String,
        subgroupLabel: json['subgroupLabel'] as String?,
        partySize: (json['partySize'] as num).toInt(),
        arrivalTime: normalizeTimeHhMm(json['arrivalTime']) ?? '10:00',
        departureTime: normalizeTimeHhMm(json['departureTime']) ?? '11:00',
        status: json['status'] as String? ?? 'pending',
        replacedByPlaceId: json['replacedByPlaceId'] as String?,
        updatedAt: json['updatedAt']?.toString() ?? '',
        expiresAt: _parseIsoDateTime(json['expiresAt']),
      );

  /// Parses Supabase Realtime `payload.newRecord` on table `reservations` (`snake_case`).
  /// Computes `created_at + 15 min` for `expiresAt` when `status == 'pending'` and `expires_at` is absent.
  factory ItineraryReservationSummaryDto.fromRealtimeRecord(
    Map<String, dynamic> record,
  ) {
    final status = (record['status'] ?? 'pending').toString();
    DateTime? expiresAt = _parseIsoDateTime(record['expires_at']);
    if (expiresAt == null && status == 'pending') {
      final createdAt = _parseIsoDateTime(record['created_at']);
      if (createdAt != null) {
        expiresAt = createdAt.add(const Duration(minutes: 15));
      }
    }

    return ItineraryReservationSummaryDto(
      reservationId: (record['id'] ?? '').toString(),
      stopOrder: (record['stop_order'] as num?)?.toInt(),
      placeId: (record['place_id'] ?? '').toString(),
      subgroupLabel: record['subgroup_label'] as String?,
      partySize: (record['party_size'] as num?)?.toInt() ?? 1,
      arrivalTime: normalizeTimeHhMm(record['arrival_time']) ?? '10:00',
      departureTime: normalizeTimeHhMm(record['departure_time']) ?? '11:00',
      status: status,
      replacedByPlaceId: record['replaced_by_place_id']?.toString(),
      updatedAt: (record['updated_at'] ?? '').toString(),
      expiresAt: status == 'pending' ? expiresAt : null,
    );
  }

  Map<String, dynamic> toJson() => {
        'reservationId': reservationId,
        'stopOrder': stopOrder,
        'placeId': placeId,
        'subgroupLabel': subgroupLabel,
        'partySize': partySize,
        'arrivalTime': arrivalTime,
        'departureTime': departureTime,
        'status': status,
        'replacedByPlaceId': replacedByPlaceId,
        'updatedAt': updatedAt,
        if (expiresAt != null) 'expiresAt': expiresAt!.toUtc().toIso8601String(),
      };
}

class ItineraryReservationsResponse {
  const ItineraryReservationsResponse({
    required this.itineraryId,
    required this.replanCount,
    required this.reservations,
  });

  final String itineraryId;
  final int replanCount;
  final List<ItineraryReservationSummaryDto> reservations;

  factory ItineraryReservationsResponse.fromJson(Map<String, dynamic> json) =>
      ItineraryReservationsResponse(
        itineraryId: json['itineraryId'] as String,
        replanCount: (json['replanCount'] as num?)?.toInt() ?? 0,
        reservations: (json['reservations'] as List<dynamic>? ?? const [])
            .map(
              (e) => ItineraryReservationSummaryDto.fromJson(
                e as Map<String, dynamic>,
              ),
            )
            .toList(),
      );
}

class CreateReservationRequest {
  const CreateReservationRequest({
    required this.placeId,
    this.itineraryId,
    this.stopOrder,
    this.subgroupLabel,
    required this.visitDate,
    required this.arrivalTime,
    required this.partySize,
    this.groupType,
    this.originRegion,
    required this.touristLanguage,
    this.note,
  });

  final String placeId;
  final String? itineraryId;
  final int? stopOrder;
  final String? subgroupLabel;
  final String visitDate;
  final String arrivalTime;
  final int partySize;
  final String? groupType;
  final String? originRegion;
  final String touristLanguage;
  final String? note;

  Map<String, dynamic> toJson() => {
        'placeId': placeId,
        if (itineraryId != null) 'itineraryId': itineraryId,
        if (stopOrder != null) 'stopOrder': stopOrder,
        if (subgroupLabel != null) 'subgroupLabel': subgroupLabel,
        'visitDate': visitDate,
        'arrivalTime': arrivalTime,
        'partySize': partySize,
        if (groupType != null) 'groupType': groupType,
        if (originRegion != null) 'originRegion': originRegion,
        'touristLanguage': touristLanguage,
        if (note != null && note!.trim().isNotEmpty) 'note': note!.trim(),
      };
}

class BatchReservationItemDto {
  const BatchReservationItemDto({
    required this.reservationId,
    this.stopOrder,
    required this.placeId,
    this.subgroupLabel,
    required this.partySize,
    required this.arrivalTime,
    required this.departureTime,
    required this.status,
    required this.notificationSent,
    this.expiresAt,
  });

  final String reservationId;
  final int? stopOrder;
  final String placeId;
  final String? subgroupLabel;
  final int partySize;
  final String arrivalTime;
  final String departureTime;
  final String status;
  final bool notificationSent;
  final DateTime? expiresAt;

  ItineraryReservationSummaryDto toSummary() => ItineraryReservationSummaryDto(
        reservationId: reservationId,
        stopOrder: stopOrder,
        placeId: placeId,
        subgroupLabel: subgroupLabel,
        partySize: partySize,
        arrivalTime: arrivalTime,
        departureTime: departureTime,
        status: status,
        updatedAt: DateTime.now().toUtc().toIso8601String(),
        expiresAt: expiresAt ??
            (status == 'pending'
                ? DateTime.now().toUtc().add(const Duration(minutes: 15))
                : null),
      );

  factory BatchReservationItemDto.fromJson(Map<String, dynamic> json) =>
      BatchReservationItemDto(
        reservationId: json['reservationId'] as String,
        stopOrder: (json['stopOrder'] as num?)?.toInt(),
        placeId: json['placeId'] as String,
        subgroupLabel: json['subgroupLabel'] as String?,
        partySize: (json['partySize'] as num).toInt(),
        arrivalTime: normalizeTimeHhMm(json['arrivalTime']) ?? '10:00',
        departureTime: normalizeTimeHhMm(json['departureTime']) ?? '11:00',
        status: json['status'] as String? ?? 'pending',
        notificationSent: json['notificationSent'] as bool? ?? false,
        expiresAt: _parseIsoDateTime(json['expiresAt']),
      );
}

class BatchReservationsResponse {
  const BatchReservationsResponse({
    required this.itineraryId,
    required this.createdCount,
    required this.skippedNonReservableCount,
    required this.reservations,
    required this.warnings,
  });

  final String itineraryId;
  final int createdCount;
  final int skippedNonReservableCount;
  final List<BatchReservationItemDto> reservations;
  final List<String> warnings;

  factory BatchReservationsResponse.fromJson(Map<String, dynamic> json) =>
      BatchReservationsResponse(
        itineraryId: json['itineraryId'] as String,
        createdCount: (json['createdCount'] as num?)?.toInt() ?? 0,
        skippedNonReservableCount:
            (json['skippedNonReservableCount'] as num?)?.toInt() ?? 0,
        reservations: (json['reservations'] as List<dynamic>? ?? const [])
            .map(
              (e) =>
                  BatchReservationItemDto.fromJson(e as Map<String, dynamic>),
            )
            .toList(),
        warnings: (json['warnings'] as List<dynamic>? ?? const [])
            .map((e) => e.toString())
            .toList(),
      );
}

class RateReservationRequest {
  const RateReservationRequest({
    required this.stars,
    this.comment,
  });

  final int stars;
  final String? comment;

  Map<String, dynamic> toJson() => {
        'stars': stars,
        if (comment != null && comment!.trim().isNotEmpty)
          'comment': comment!.trim(),
      };
}

class RateReservationResponse {
  const RateReservationResponse({
    required this.reservationId,
    required this.placeId,
    required this.stars,
    required this.newRatingAvg,
    required this.newRatingCount,
  });

  final String reservationId;
  final String placeId;
  final int stars;
  final double newRatingAvg;
  final int newRatingCount;

  factory RateReservationResponse.fromJson(Map<String, dynamic> json) =>
      RateReservationResponse(
        reservationId: json['reservationId'] as String,
        placeId: json['placeId'] as String,
        stars: (json['stars'] as num).toInt(),
        newRatingAvg: (json['newRatingAvg'] as num).toDouble(),
        newRatingCount: (json['newRatingCount'] as num).toInt(),
      );
}
