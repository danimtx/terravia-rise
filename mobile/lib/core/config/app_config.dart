import 'package:flutter/foundation.dart';

/// Build-time configuration injected via `--dart-define`.
/// Never embeds passwords or `SUPABASE_SECRET_KEY`.
abstract final class AppConfig {
  /// Default deployed backend URL on Render (HTTPS avoids mixed-content & POST redirect drops;
  /// override anytime via `--dart-define=API_BASE_URL=...`).
  static const String defaultDeployedApiBaseUrl =
      'https://terravia-rise-api.onrender.com';

  static const String _rawApiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: defaultDeployedApiBaseUrl,
  );

  static String get apiBaseUrl {
    final trimmed = _rawApiBaseUrl.trim();
    if (trimmed.isNotEmpty) {
      return trimmed.endsWith('/')
          ? trimmed.substring(0, trimmed.length - 1)
          : trimmed;
    }
    if (kIsWeb) {
      return 'http://localhost:5000';
    }
    return defaultTargetPlatform == TargetPlatform.android
        ? 'http://10.0.2.2:5000'
        : 'http://localhost:5000';
  }

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabasePublishableKey = String.fromEnvironment(
    'SUPABASE_PUBLISHABLE_KEY',
    defaultValue: '',
  );

  static bool get hasSupabaseConfig {
    final url = supabaseUrl.trim();
    final key = supabasePublishableKey.trim();
    return url.isNotEmpty &&
        key.isNotEmpty &&
        !url.contains('<') &&
        !key.contains('<') &&
        url.startsWith('http');
  }

  /// Primary map tiles (Carto Voyager / light clean aesthetic, zero API keys).
  static const String mapTileUrlPrimary =
      'https://{s}.basemaps.cartocdn.com/rastertiles/voyager/{z}/{x}/{y}.png';

  /// Fallback OSM tiles if Carto CDN is unreachable.
  static const String mapTileUrlFallback =
      'https://tile.openstreetmap.org/{z}/{x}/{y}.png';

  static const List<String> mapTileSubdomains = ['a', 'b', 'c', 'd'];

  static const String mapUserAgentPackageName = 'bo.terravia.app';

  /// Approximate BOB/USD rate used strictly to display compute cost in Bs
  /// inside the X-Ray comparator (reference only; never for trip totals).
  static const double bobPerUsdEstimate = 6.96;
}
