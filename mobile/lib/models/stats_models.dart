class OriginStatDto {
  const OriginStatDto({
    required this.originRegion,
    required this.visits,
    required this.visitors,
  });

  final String originRegion;
  final int visits;
  final int visitors;

  factory OriginStatDto.fromJson(Map<String, dynamic> json) => OriginStatDto(
        originRegion: json['originRegion'] as String,
        visits: (json['visits'] as num).toInt(),
        visitors: (json['visitors'] as num).toInt(),
      );
}

class GroupTypeStatDto {
  const GroupTypeStatDto({
    required this.groupType,
    required this.visits,
    required this.visitors,
  });

  final String groupType;
  final int visits;
  final int visitors;

  factory GroupTypeStatDto.fromJson(Map<String, dynamic> json) =>
      GroupTypeStatDto(
        groupType: json['groupType'] as String,
        visits: (json['visits'] as num).toInt(),
        visitors: (json['visitors'] as num).toInt(),
      );
}

class ZoneStatDto {
  const ZoneStatDto({
    required this.zone,
    required this.visits,
    required this.visitors,
  });

  final String zone;
  final int visits;
  final int visitors;

  factory ZoneStatDto.fromJson(Map<String, dynamic> json) => ZoneStatDto(
        zone: json['zone'] as String,
        visits: (json['visits'] as num).toInt(),
        visitors: (json['visitors'] as num).toInt(),
      );
}

class TopPlaceStatDto {
  const TopPlaceStatDto({
    required this.placeId,
    required this.nameEs,
    required this.nameEn,
    required this.scale,
    required this.zone,
    required this.confirmedVisitors,
  });

  final String placeId;
  final String nameEs;
  final String nameEn;
  final String scale;
  final String zone;
  final int confirmedVisitors;

  factory TopPlaceStatDto.fromJson(Map<String, dynamic> json) =>
      TopPlaceStatDto(
        placeId: json['placeId'] as String,
        nameEs: json['nameEs'] as String,
        nameEn: json['nameEn'] as String,
        scale: json['scale'] as String,
        zone: json['zone'] as String,
        confirmedVisitors: (json['confirmedVisitors'] as num).toInt(),
      );
}

class InstitutionalStatsDto {
  const InstitutionalStatsDto({
    required this.cityId,
    required this.generatedAtUtc,
    required this.totalConfirmedVisits,
    required this.totalConfirmedVisitors,
    required this.pendingRequestsCount,
    required this.smallProducerVisitorShareBp,
    required this.byOriginRegion,
    required this.byGroupType,
    required this.byZone,
    required this.topPlaces,
  });

  final String cityId;
  final String generatedAtUtc;
  final int totalConfirmedVisits;
  final int totalConfirmedVisitors;
  final int pendingRequestsCount;
  final int smallProducerVisitorShareBp;
  final List<OriginStatDto> byOriginRegion;
  final List<GroupTypeStatDto> byGroupType;
  final List<ZoneStatDto> byZone;
  final List<TopPlaceStatDto> topPlaces;

  factory InstitutionalStatsDto.fromJson(Map<String, dynamic> json) =>
      InstitutionalStatsDto(
        cityId: json['cityId'] as String,
        generatedAtUtc: json['generatedAtUtc']?.toString() ?? '',
        totalConfirmedVisits: (json['totalConfirmedVisits'] as num?)?.toInt() ?? 0,
        totalConfirmedVisitors:
            (json['totalConfirmedVisitors'] as num?)?.toInt() ?? 0,
        pendingRequestsCount:
            (json['pendingRequestsCount'] as num?)?.toInt() ?? 0,
        smallProducerVisitorShareBp:
            (json['smallProducerVisitorShareBp'] as num?)?.toInt() ?? 0,
        byOriginRegion: (json['byOriginRegion'] as List<dynamic>? ?? const [])
            .map((e) => OriginStatDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        byGroupType: (json['byGroupType'] as List<dynamic>? ?? const [])
            .map((e) => GroupTypeStatDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        byZone: (json['byZone'] as List<dynamic>? ?? const [])
            .map((e) => ZoneStatDto.fromJson(e as Map<String, dynamic>))
            .toList(),
        topPlaces: (json['topPlaces'] as List<dynamic>? ?? const [])
            .map((e) => TopPlaceStatDto.fromJson(e as Map<String, dynamic>))
            .toList(),
      );
}
