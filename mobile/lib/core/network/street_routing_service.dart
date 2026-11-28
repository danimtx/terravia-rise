import 'dart:math' as math;
import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../i18n/app_strings.dart';

class RouteNavStep {
  const RouteNavStep({
    required this.legIndex,
    required this.maneuverType,
    this.modifier,
    required this.roadName,
    required this.distanceMeters,
    required this.durationSeconds,
    required this.location,
  });

  final int legIndex;
  final String maneuverType; // depart | turn | continue | roundabout | arrive | merge
  final String? modifier; // left | right | slight left | slight right | straight | uturn
  final String roadName;
  final double distanceMeters;
  final double durationSeconds;
  final LatLng location;

  String formattedDistance() {
    if (distanceMeters < 1000) {
      final rounded = (distanceMeters / 10).round() * 10;
      return '${math.max(10, rounded)} m';
    }
    return '${(distanceMeters / 1000.0).toStringAsFixed(1)} km';
  }

  String instruction(AppStrings strings, {String? destinationName}) {
    final t = maneuverType.toLowerCase();
    final m = (modifier ?? '').toLowerCase();
    final hasRoad = roadName.trim().isNotEmpty;

    if (t == 'arrive') {
      final target = destinationName ?? strings.pick('tu destino', 'your destination');
      return strings.pick('Llegaste a $target', 'Arrived at $target');
    }

    if (t == 'depart') {
      return hasRoad
          ? strings.pick('Inicia por $roadName', 'Start on $roadName')
          : strings.pick('Inicia el recorrido siguiendo la ruta roja', 'Start following the red route');
    }

    if (t.contains('roundabout') || t.contains('rotary')) {
      return hasRoad
          ? strings.pick('En la rotonda toma la salida hacia $roadName', 'At the roundabout, exit onto $roadName')
          : strings.pick('Toma la salida en la rotonda', 'Take the roundabout exit');
    }

    final action = switch (m) {
      'left' || 'sharp left' => strings.pick('Gira a la izquierda', 'Turn left'),
      'slight left' => strings.pick('Mantente ligeramente a la izquierda', 'Keep slightly left'),
      'right' || 'sharp right' => strings.pick('Gira a la derecha', 'Turn right'),
      'slight right' => strings.pick('Mantente ligeramente a la derecha', 'Keep slightly right'),
      'uturn' => strings.pick('Haz giro en U', 'Make a U-turn'),
      _ => strings.pick('Continúa recto', 'Continue straight'),
    };

    if (hasRoad) {
      return strings.pick('$action hacia $roadName', '$action onto $roadName');
    }
    return action;
  }
}

class StreetRouteData {
  const StreetRouteData({
    required this.points,
    required this.steps,
    required this.totalDistanceMeters,
    required this.totalDurationSeconds,
    required this.isStreetSnapped,
  });

  final List<LatLng> points;
  final List<RouteNavStep> steps;
  final double totalDistanceMeters;
  final double totalDurationSeconds;
  final bool isStreetSnapped;

  int get totalDurationMinutes => (totalDurationSeconds / 60.0).round().clamp(1, 999);
}

final streetRoutingServiceProvider = Provider<StreetRoutingService>(
  (ref) => StreetRoutingService(),
);

/// Fetches real street-following route geometry and turn-by-turn steps via keyless OSRM.
/// Caches routes in memory and falls back cleanly to compass waypoints when offline.
class StreetRoutingService {
  StreetRoutingService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 7),
                receiveTimeout: const Duration(seconds: 10),
              ),
            );

  final Dio _dio;
  final Map<String, StreetRouteData> _cache = {};

  Future<StreetRouteData> fetchRoute(
    List<LatLng> waypoints, {
    List<String>? stopNames,
  }) async {
    if (waypoints.length < 2) {
      return StreetRouteData(
        points: waypoints,
        steps: const [],
        totalDistanceMeters: 0,
        totalDurationSeconds: 0,
        isStreetSnapped: false,
      );
    }

    final cacheKey = waypoints
        .map((p) => '${p.latitude.toStringAsFixed(4)},${p.longitude.toStringAsFixed(4)}')
        .join(';');
    final cached = _cache[cacheKey];
    if (cached != null) return cached;

    try {
      final coordStr = waypoints
          .map((p) => '${p.longitude.toStringAsFixed(6)},${p.latitude.toStringAsFixed(6)}')
          .join(';');
      final url =
          'https://router.project-osrm.org/route/v1/driving/$coordStr?overview=full&geometries=geojson&steps=true';

      final res = await _dio.get<Map<String, dynamic>>(url);
      final data = res.data;
      final routes = data?['routes'] as List<dynamic>?;
      if (routes != null && routes.isNotEmpty) {
        final route = routes.first as Map<String, dynamic>;
        final geometry = route['geometry'] as Map<String, dynamic>?;
        final rawCoords = geometry?['coordinates'] as List<dynamic>? ?? const [];
        final points = rawCoords
            .map((c) {
              final pair = c as List<dynamic>;
              return LatLng(
                (pair[1] as num).toDouble(),
                (pair[0] as num).toDouble(),
              );
            })
            .toList();

        final steps = <RouteNavStep>[];
        final legs = route['legs'] as List<dynamic>? ?? const [];
        for (var legIdx = 0; legIdx < legs.length; legIdx++) {
          final leg = legs[legIdx] as Map<String, dynamic>;
          final rawSteps = leg['steps'] as List<dynamic>? ?? const [];
          for (final rs in rawSteps) {
            final s = rs as Map<String, dynamic>;
            final maneuver = s['maneuver'] as Map<String, dynamic>? ?? const {};
            final loc = maneuver['location'] as List<dynamic>?;
            final pt = (loc != null && loc.length >= 2)
                ? LatLng((loc[1] as num).toDouble(), (loc[0] as num).toDouble())
                : waypoints[math.min(legIdx + 1, waypoints.length - 1)];
            steps.add(
              RouteNavStep(
                legIndex: legIdx,
                maneuverType: (maneuver['type'] ?? 'continue').toString(),
                modifier: maneuver['modifier']?.toString(),
                roadName: (s['name'] ?? '').toString(),
                distanceMeters: (s['distance'] as num?)?.toDouble() ?? 0,
                durationSeconds: (s['duration'] as num?)?.toDouble() ?? 0,
                location: pt,
              ),
            );
          }
        }

        if (points.length >= 2) {
          final parsed = StreetRouteData(
            points: points,
            steps: steps,
            totalDistanceMeters: (route['distance'] as num?)?.toDouble() ?? 0,
            totalDurationSeconds: (route['duration'] as num?)?.toDouble() ?? 0,
            isStreetSnapped: true,
          );
          _cache[cacheKey] = parsed;
          return parsed;
        }
      }
    } catch (_) {
      // Fall back gracefully when offline or OSRM unavailable.
    }

    return _buildFallbackRoute(waypoints, stopNames: stopNames);
  }

  StreetRouteData _buildFallbackRoute(
    List<LatLng> waypoints, {
    List<String>? stopNames,
  }) {
    var totalDist = 0.0;
    final steps = <RouteNavStep>[];
    for (var i = 0; i < waypoints.length - 1; i++) {
      final a = waypoints[i];
      final b = waypoints[i + 1];
      final dist = distanceMeters(a, b);
      totalDist += dist;
      final label = (stopNames != null && i + 1 < stopNames.length)
          ? stopNames[i + 1]
          : '';
      steps.add(
        RouteNavStep(
          legIndex: i,
          maneuverType: i == waypoints.length - 2 ? 'arrive' : 'continue',
          modifier: 'straight',
          roadName: label,
          distanceMeters: dist,
          durationSeconds: (dist / 9.0),
          location: b,
        ),
      );
    }

    return StreetRouteData(
      points: waypoints,
      steps: steps,
      totalDistanceMeters: totalDist,
      totalDurationSeconds: totalDist / 9.0,
      isStreetSnapped: false,
    );
  }

  static double distanceMeters(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = _rad(b.latitude - a.latitude);
    final dLng = _rad(b.longitude - a.longitude);
    final sinLat = math.sin(dLat / 2);
    final sinLng = math.sin(dLng / 2);
    final h = sinLat * sinLat +
        math.cos(_rad(a.latitude)) * math.cos(_rad(b.latitude)) * sinLng * sinLng;
    return 2 * r * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  /// Cardinal compass direction from point `from` to `to` (e.g., "Sureste" / "Southeast").
  static String cardinalDirection(LatLng from, LatLng to, AppStrings strings) {
    final y = math.sin(_rad(to.longitude - from.longitude)) *
        math.cos(_rad(to.latitude));
    final x = math.cos(_rad(from.latitude)) * math.sin(_rad(to.latitude)) -
        math.sin(_rad(from.latitude)) *
            math.cos(_rad(to.latitude)) *
            math.cos(_rad(to.longitude - from.longitude));
    final bearing = (math.atan2(y, x) * 180 / math.pi + 360) % 360;
    if (bearing >= 337.5 || bearing < 22.5) return strings.pick('Norte', 'North');
    if (bearing < 67.5) return strings.pick('Noreste', 'Northeast');
    if (bearing < 112.5) return strings.pick('Este', 'East');
    if (bearing < 157.5) return strings.pick('Sureste', 'Southeast');
    if (bearing < 202.5) return strings.pick('Sur', 'South');
    if (bearing < 247.5) return strings.pick('Suroeste', 'Southwest');
    if (bearing < 292.5) return strings.pick('Oeste', 'West');
    return strings.pick('Noroeste', 'Northwest');
  }

  static double _rad(double d) => d * math.pi / 180.0;
}
