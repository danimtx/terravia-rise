import 'package:latlong2/latlong.dart';

String? normalizeTimeHhMm(dynamic raw) {
  if (raw == null) return null;
  final s = raw.toString().trim();
  if (s.isEmpty) return null;
  final parts = s.split(':');
  if (parts.length >= 2) {
    final h = parts[0].padLeft(2, '0');
    final m = parts[1].padLeft(2, '0');
    return '$h:$m';
  }
  return s;
}

class LatLngDto {
  const LatLngDto({required this.lat, required this.lng});

  final double lat;
  final double lng;

  LatLng toLatLng() => LatLng(lat, lng);

  factory LatLngDto.fromJson(Map<String, dynamic> json) => LatLngDto(
        lat: (json['lat'] as num).toDouble(),
        lng: (json['lng'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {'lat': lat, 'lng': lng};
}

class CityDto {
  const CityDto({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.center,
    required this.defaultZoom,
    required this.timezone,
    required this.isActive,
  });

  final String id;
  final String nameEs;
  final String nameEn;
  final LatLngDto center;
  final int defaultZoom;
  final String timezone;
  final bool isActive;

  factory CityDto.fromJson(Map<String, dynamic> json) => CityDto(
        id: json['id'] as String,
        nameEs: json['nameEs'] as String,
        nameEn: json['nameEn'] as String,
        center: LatLngDto.fromJson(json['center'] as Map<String, dynamic>),
        defaultZoom: (json['defaultZoom'] as num).toInt(),
        timezone: json['timezone'] as String? ?? 'America/La_Paz',
        isActive: json['isActive'] as bool? ?? true,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameEs': nameEs,
        'nameEn': nameEn,
        'center': center.toJson(),
        'defaultZoom': defaultZoom,
        'timezone': timezone,
        'isActive': isActive,
      };
}

class NearestStopDto {
  const NearestStopDto({
    required this.stopId,
    required this.lineId,
    required this.walkMin,
  });

  final String stopId;
  final String lineId;
  final int walkMin;

  factory NearestStopDto.fromJson(Map<String, dynamic> json) => NearestStopDto(
        stopId: json['stopId'] as String,
        lineId: json['lineId'] as String,
        walkMin: (json['walkMin'] as num).toInt(),
      );

  Map<String, dynamic> toJson() => {
        'stopId': stopId,
        'lineId': lineId,
        'walkMin': walkMin,
      };
}

class PlaceDto {
  const PlaceDto({
    required this.id,
    required this.slug,
    required this.zone,
    required this.nameEs,
    required this.nameEn,
    required this.category,
    required this.scale,
    required this.maxCapacity,
    required this.descriptionEs,
    required this.descriptionEn,
    required this.tags,
    required this.location,
    required this.pricePerPersonCentavos,
    required this.avgVisitMin,
    required this.openingHours,
    required this.acceptsReservations,
    required this.nearestStop,
    required this.similarPlaceIds,
    this.ratingAvg = 4.8,
    this.ratingCount = 0,
    this.confirmedVisitorsCount = 0,
  });

  final String id;
  final String slug;
  final String zone;
  final String nameEs;
  final String nameEn;
  final String category;
  final String scale;
  final int maxCapacity;
  final String descriptionEs;
  final String descriptionEn;
  final List<String> tags;
  final LatLngDto location;
  final int pricePerPersonCentavos;
  final int avgVisitMin;
  final Map<String, List<List<String>>> openingHours;
  final bool acceptsReservations;
  final NearestStopDto? nearestStop;
  final List<String> similarPlaceIds;
  final double ratingAvg;
  final int ratingCount;
  final int confirmedVisitorsCount;

  bool get isSmallProducer => scale != 'industrial';

  PlaceDto copyWith({
    double? ratingAvg,
    int? ratingCount,
    int? confirmedVisitorsCount,
  }) =>
      PlaceDto(
        id: id,
        slug: slug,
        zone: zone,
        nameEs: nameEs,
        nameEn: nameEn,
        category: category,
        scale: scale,
        maxCapacity: maxCapacity,
        descriptionEs: descriptionEs,
        descriptionEn: descriptionEn,
        tags: tags,
        location: location,
        pricePerPersonCentavos: pricePerPersonCentavos,
        avgVisitMin: avgVisitMin,
        openingHours: openingHours,
        acceptsReservations: acceptsReservations,
        nearestStop: nearestStop,
        similarPlaceIds: similarPlaceIds,
        ratingAvg: ratingAvg ?? this.ratingAvg,
        ratingCount: ratingCount ?? this.ratingCount,
        confirmedVisitorsCount:
            confirmedVisitorsCount ?? this.confirmedVisitorsCount,
      );

  factory PlaceDto.fromJson(Map<String, dynamic> json) {
    final rawHours = json['openingHours'] as Map<String, dynamic>? ?? const {};
    final parsedHours = <String, List<List<String>>>{};
    for (final entry in rawHours.entries) {
      final ranges = (entry.value as List<dynamic>? ?? const [])
          .map(
            (r) => (r as List<dynamic>).map((v) => v.toString()).toList(),
          )
          .toList();
      parsedHours[entry.key] = ranges;
    }

    return PlaceDto(
      id: json['id'] as String,
      slug: json['slug'] as String,
      zone: json['zone'] as String,
      nameEs: json['nameEs'] as String,
      nameEn: json['nameEn'] as String,
      category: json['category'] as String,
      scale: json['scale'] as String,
      maxCapacity: (json['maxCapacity'] as num).toInt(),
      descriptionEs: json['descriptionEs'] as String? ?? '',
      descriptionEn: json['descriptionEn'] as String? ?? '',
      tags: (json['tags'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      location: LatLngDto.fromJson(json['location'] as Map<String, dynamic>),
      pricePerPersonCentavos: (json['pricePerPersonCentavos'] as num).toInt(),
      avgVisitMin: (json['avgVisitMin'] as num).toInt(),
      openingHours: parsedHours,
      acceptsReservations: json['acceptsReservations'] as bool? ?? true,
      nearestStop: json['nearestStop'] == null
          ? null
          : NearestStopDto.fromJson(
              json['nearestStop'] as Map<String, dynamic>,
            ),
      similarPlaceIds: (json['similarPlaceIds'] as List<dynamic>? ?? const [])
          .map((e) => e.toString())
          .toList(),
      ratingAvg: (json['ratingAvg'] as num?)?.toDouble() ?? 4.8,
      ratingCount: (json['ratingCount'] as num?)?.toInt() ?? 0,
      confirmedVisitorsCount:
          (json['confirmedVisitorsCount'] as num?)?.toInt() ?? 0,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'slug': slug,
        'zone': zone,
        'nameEs': nameEs,
        'nameEn': nameEn,
        'category': category,
        'scale': scale,
        'maxCapacity': maxCapacity,
        'descriptionEs': descriptionEs,
        'descriptionEn': descriptionEn,
        'tags': tags,
        'location': location.toJson(),
        'pricePerPersonCentavos': pricePerPersonCentavos,
        'avgVisitMin': avgVisitMin,
        'openingHours': openingHours,
        'acceptsReservations': acceptsReservations,
        'nearestStop': nearestStop?.toJson(),
        'similarPlaceIds': similarPlaceIds,
        'ratingAvg': ratingAvg,
        'ratingCount': ratingCount,
        'confirmedVisitorsCount': confirmedVisitorsCount,
      };
}

class TransportStopDto {
  const TransportStopDto({
    required this.id,
    required this.name,
    required this.sequence,
    required this.minutesFromOrigin,
    required this.location,
  });

  final String id;
  final String name;
  final int sequence;
  final int minutesFromOrigin;
  final LatLngDto location;

  factory TransportStopDto.fromJson(Map<String, dynamic> json) =>
      TransportStopDto(
        id: json['id'] as String,
        name: json['name'] as String,
        sequence: (json['sequence'] as num).toInt(),
        minutesFromOrigin: (json['minutesFromOrigin'] as num).toInt(),
        location: LatLngDto.fromJson(json['location'] as Map<String, dynamic>),
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'sequence': sequence,
        'minutesFromOrigin': minutesFromOrigin,
        'location': location.toJson(),
      };
}

class TransportLineDto {
  const TransportLineDto({
    required this.id,
    required this.nameEs,
    required this.nameEn,
    required this.originName,
    required this.originLocation,
    required this.fareCentavos,
    required this.frequencyMin,
    required this.firstDeparture,
    required this.lastDeparture,
    required this.lastReturnDeparture,
    required this.avgDurationMin,
    required this.path,
    required this.stops,
    this.serviceStatus = 'normal',
    this.statusMessageEs,
    this.statusMessageEn,
  });

  final String id;
  final String nameEs;
  final String nameEn;
  final String originName;
  final LatLngDto originLocation;
  final int fareCentavos;
  final int frequencyMin;
  final String firstDeparture;
  final String lastDeparture;
  final String lastReturnDeparture;
  final int avgDurationMin;
  final List<LatLngDto> path;
  final List<TransportStopDto> stops;
  final String serviceStatus;
  final String? statusMessageEs;
  final String? statusMessageEn;

  bool get isSuspended => serviceStatus == 'suspended';

  factory TransportLineDto.fromJson(Map<String, dynamic> json) =>
      TransportLineDto(
        id: json['id'] as String,
        nameEs: json['nameEs'] as String,
        nameEn: json['nameEn'] as String,
        originName: json['originName'] as String,
        originLocation: LatLngDto.fromJson(
          json['originLocation'] as Map<String, dynamic>,
        ),
        fareCentavos: (json['fareCentavos'] as num).toInt(),
        frequencyMin: (json['frequencyMin'] as num).toInt(),
        firstDeparture: normalizeTimeHhMm(json['firstDeparture']) ?? '07:00',
        lastDeparture: normalizeTimeHhMm(json['lastDeparture']) ?? '17:00',
        lastReturnDeparture:
            normalizeTimeHhMm(json['lastReturnDeparture']) ?? '18:30',
        avgDurationMin: (json['avgDurationMin'] as num).toInt(),
        path: (json['path'] as List<dynamic>? ?? const [])
            .map((e) => LatLngDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        stops: (json['stops'] as List<dynamic>? ?? const [])
            .map((e) => TransportStopDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        serviceStatus: json['serviceStatus'] as String? ?? 'normal',
        statusMessageEs: json['statusMessageEs'] as String?,
        statusMessageEn: json['statusMessageEn'] as String?,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'nameEs': nameEs,
        'nameEn': nameEn,
        'originName': originName,
        'originLocation': originLocation.toJson(),
        'fareCentavos': fareCentavos,
        'frequencyMin': frequencyMin,
        'firstDeparture': firstDeparture,
        'lastDeparture': lastDeparture,
        'lastReturnDeparture': lastReturnDeparture,
        'avgDurationMin': avgDurationMin,
        'path': path.map((e) => e.toJson()).toList(),
        'stops': stops.map((e) => e.toJson()).toList(),
        'serviceStatus': serviceStatus,
        'statusMessageEs': statusMessageEs,
        'statusMessageEn': statusMessageEn,
      };
}

class DailyUpdateDto {
  const DailyUpdateDto({
    required this.id,
    required this.placeId,
    required this.validDate,
    required this.isOpenToday,
    this.capacityOverride,
    this.specialEs,
    this.specialEn,
    this.priceCentavos,
    this.availableUntil,
    bool? isFlashOffer,
  }) : isFlashOffer =
            isFlashOffer ?? (availableUntil != null || priceCentavos != null);

  final String id;
  final String placeId;
  final String validDate;
  final bool isOpenToday;
  final int? capacityOverride;
  final String? specialEs;
  final String? specialEn;
  final int? priceCentavos;
  final String? availableUntil;
  final bool isFlashOffer;

  bool get hasSpecialText =>
      (specialEs != null && specialEs!.trim().isNotEmpty) ||
      (specialEn != null && specialEn!.trim().isNotEmpty);

  /// Parses REST `camelCase` response from .NET backend.
  factory DailyUpdateDto.fromJson(Map<String, dynamic> json) => DailyUpdateDto(
        id: json['id'] as String,
        placeId: json['placeId'] as String,
        validDate: json['validDate'] as String,
        isOpenToday: json['isOpenToday'] as bool? ?? true,
        capacityOverride: (json['capacityOverride'] as num?)?.toInt(),
        specialEs: json['specialEs'] as String?,
        specialEn: json['specialEn'] as String?,
        priceCentavos: (json['priceCentavos'] as num?)?.toInt(),
        availableUntil: normalizeTimeHhMm(json['availableUntil']),
        isFlashOffer: json['isFlashOffer'] as bool?,
      );

  /// Parses Supabase Realtime `payload.newRecord` in PostgreSQL `snake_case`.
  factory DailyUpdateDto.fromRealtimeRecord(Map<String, dynamic> record) {
    final availableUntil = normalizeTimeHhMm(record['available_until']);
    final priceCentavos = (record['price_centavos'] as num?)?.toInt();
    return DailyUpdateDto(
      id: (record['id'] ?? '').toString(),
      placeId: (record['place_id'] ?? '').toString(),
      validDate: (record['valid_date'] ?? '').toString(),
      isOpenToday: record['is_open_today'] as bool? ?? true,
      capacityOverride: (record['capacity_override'] as num?)?.toInt(),
      specialEs: record['special_es'] as String?,
      specialEn: record['special_en'] as String?,
      priceCentavos: priceCentavos,
      availableUntil: availableUntil,
      isFlashOffer: availableUntil != null || priceCentavos != null,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'placeId': placeId,
        'validDate': validDate,
        'isOpenToday': isOpenToday,
        'capacityOverride': capacityOverride,
        'specialEs': specialEs,
        'specialEn': specialEn,
        'priceCentavos': priceCentavos,
        'availableUntil': availableUntil,
        'isFlashOffer': isFlashOffer,
      };
}

class CatalogResponse {
  const CatalogResponse({
    required this.cityId,
    required this.version,
    required this.generatedAt,
    required this.places,
    required this.transportLines,
    required this.dailyUpdates,
  });

  final String cityId;
  final String version;
  final String generatedAt;
  final List<PlaceDto> places;
  final List<TransportLineDto> transportLines;
  final List<DailyUpdateDto> dailyUpdates;

  DailyUpdateDto? dailyUpdateForPlace(String placeId) {
    for (final u in dailyUpdates) {
      if (u.placeId == placeId) return u;
    }
    return null;
  }

  PlaceDto? placeById(String placeId) {
    for (final p in places) {
      if (p.id == placeId) return p;
    }
    return null;
  }

  TransportStopDto? stopById(String stopId) {
    for (final line in transportLines) {
      for (final stop in line.stops) {
        if (stop.id == stopId) return stop;
      }
    }
    return null;
  }

  TransportLineDto? lineById(String lineId) {
    for (final line in transportLines) {
      if (line.id == lineId) return line;
    }
    return null;
  }

  List<TransportLineDto> get suspendedLines =>
      transportLines.where((l) => l.isSuspended).toList();

  CatalogResponse copyWith({
    String? version,
    String? generatedAt,
    List<PlaceDto>? places,
    List<TransportLineDto>? transportLines,
    List<DailyUpdateDto>? dailyUpdates,
  }) =>
      CatalogResponse(
        cityId: cityId,
        version: version ?? this.version,
        generatedAt: generatedAt ?? this.generatedAt,
        places: places ?? this.places,
        transportLines: transportLines ?? this.transportLines,
        dailyUpdates: dailyUpdates ?? this.dailyUpdates,
      );

  factory CatalogResponse.fromJson(Map<String, dynamic> json) =>
      CatalogResponse(
        cityId: json['cityId'] as String,
        version: json['version'] as String? ?? '',
        generatedAt: json['generatedAt'] as String? ?? '',
        places: (json['places'] as List<dynamic>? ?? const [])
            .map((e) => PlaceDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        transportLines: (json['transportLines'] as List<dynamic>? ?? const [])
            .map((e) => TransportLineDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        dailyUpdates: (json['dailyUpdates'] as List<dynamic>? ?? const [])
            .map((e) => DailyUpdateDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );

  Map<String, dynamic> toJson() => {
        'cityId': cityId,
        'version': version,
        'generatedAt': generatedAt,
        'places': places.map((e) => e.toJson()).toList(),
        'transportLines': transportLines.map((e) => e.toJson()).toList(),
        'dailyUpdates': dailyUpdates.map((e) => e.toJson()).toList(),
      };
}
