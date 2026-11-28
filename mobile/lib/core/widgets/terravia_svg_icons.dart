import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

/// Bespoke geometric SVG icon set designed specifically for TerraVia
/// (consistent rounded strokes + subtle duotone accents, scalable at any DPI).
class TerraViaSvgIcon extends StatelessWidget {
  const TerraViaSvgIcon(
    this.svgData, {
    super.key,
    this.size = 20,
    this.color,
  });

  final String svgData;
  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final resolved = color != null
        ? svgData.replaceAll('currentColor', _toHex(color!))
        : svgData;
    return SvgPicture.string(
      resolved,
      width: size,
      height: size,
      fit: BoxFit.contain,
    );
  }

  static String _toHex(Color c) {
    final r = (c.r * 255).round().toRadixString(16).padLeft(2, '0');
    final g = (c.g * 255).round().toRadixString(16).padLeft(2, '0');
    final b = (c.b * 255).round().toRadixString(16).padLeft(2, '0');
    return '#$r$g$b';
  }
}

abstract final class TerraViaSvgIcons {
  /// Compact TerraVia brand mark emblem (full color).
  static const String brandMark = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 64 64">
  <defs>
    <linearGradient id="bm-pin" x1="15%" y1="10%" x2="85%" y2="92%">
      <stop offset="0%" stop-color="#FF7A59"/>
      <stop offset="55%" stop-color="#E23B4E"/>
      <stop offset="100%" stop-color="#A61D3A"/>
    </linearGradient>
    <linearGradient id="bm-leaf" x1="0%" y1="0%" x2="100%" y2="100%">
      <stop offset="0%" stop-color="#34D399"/>
      <stop offset="100%" stop-color="#0E8C5B"/>
    </linearGradient>
  </defs>
  <rect width="64" height="64" rx="16" fill="#17171B"/>
  <path d="M32 12 C21.5 12 14 19.6 14 29.8 C14 40.8 25.1 49.4 30.8 54.6 C31.5 55.2 32.5 55.2 33.2 54.6 C38.9 49.4 50 40.8 50 29.8 C50 19.6 42.5 12 32 12 Z" fill="url(#bm-pin)"/>
  <path d="M32 50 C31.4 45 27 42.4 27.6 37.8 C28.2 33.2 36.2 31.8 36.2 27.2 C36.2 23.8 34 22 32 22" fill="none" stroke="#FFF8F5" stroke-width="3.2" stroke-linecap="round"/>
  <circle cx="32" cy="22.5" r="3.8" fill="#17171B"/>
  <circle cx="32" cy="22.5" r="1.8" fill="#FFF8F5"/>
  <path d="M39 16 C42.8 13.2 47 13.8 48 17.2 C45.2 20.4 41.2 20.4 39 16 Z" fill="url(#bm-leaf)"/>
</svg>
''';

  /// Winery: sleek stemmed glass with wine meniscus & grape accent.
  static const String winery = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M7.5 3.5H16.5L15.7 9.8C15.4 12.1 13.9 13.7 12 13.7C10.1 13.7 8.6 12.1 8.3 9.8L7.5 3.5Z" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M8.4 8.5C9.7 7.8 11 8.3 12 8.7C13.1 9.1 14.3 9.2 15.6 8.4L15.2 10.2C14.9 11.8 13.6 12.9 12 12.9C10.4 12.9 9.1 11.8 8.8 10.2L8.4 8.5Z" fill="currentColor" fill-opacity="0.24"/>
  <path d="M12 13.7V20.5M8.5 20.5H15.5" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
</svg>
''';

  /// Farm: terraced valley hills with sun & vineyard leaf.
  static const String farm = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="17" cy="6.5" r="2.3" fill="currentColor" fill-opacity="0.25" stroke="currentColor" stroke-width="1.7"/>
  <path d="M3 17.5C5.8 13.5 9.2 11.8 12.5 13.2C15.3 14.4 18 13.2 21 10.5V19C21 19.8 20.3 20.5 19.5 20.5H4.5C3.7 20.5 3 19.8 3 19V17.5Z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
  <path d="M6.5 17.2C9.2 16 12.2 16 15.8 17.6" stroke="currentColor" stroke-width="1.7" stroke-linecap="round"/>
</svg>
''';

  /// Restaurant: refined serving dome cloche with warm aroma lines.
  static const String restaurant = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M4 17H20" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
  <path d="M5.5 17C5.5 12.6 8.4 9.2 12 9.2C15.6 9.2 18.5 12.6 18.5 17" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
  <circle cx="12" cy="7.4" r="1.4" stroke="currentColor" stroke-width="1.8"/>
  <path d="M3 19.8H21" stroke="currentColor" stroke-width="1.8" stroke-linecap="round"/>
</svg>
''';

  /// Viewpoint: Andean twin peaks & valley horizon.
  static const String viewpoint = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3 18.5L9.2 8.2L13.6 14.6L16.5 10.8L21 18.5H3Z" fill="currentColor" fill-opacity="0.16" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round"/>
  <circle cx="17.2" cy="6.2" r="1.8" fill="currentColor" fill-opacity="0.35"/>
</svg>
''';

  /// Lodging: cozy rural cabin roofline.
  static const String lodging = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.5 11.2L12 4.5L20.5 11.2" stroke="currentColor" stroke-width="1.9" stroke-linecap="round" stroke-linejoin="round"/>
  <path d="M6 10V19.5H18V10" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round"/>
  <rect x="10" y="13.5" width="4" height="6" rx="1" stroke="currentColor" stroke-width="1.7"/>
</svg>
''';

  /// Experience: compass four-point star.
  static const String experience = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 3.2L14.4 9.6L20.8 12L14.4 14.4L12 20.8L9.6 14.4L3.2 12L9.6 9.6L12 3.2Z" fill="currentColor" fill-opacity="0.18" stroke="currentColor" stroke-width="1.8" stroke-linejoin="round"/>
</svg>
''';

  /// Public transport / Trufi minibus.
  static const String transit = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="4.5" y="4" width="15" height="14" rx="3.5" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.9"/>
  <path d="M4.5 11.5H19.5" stroke="currentColor" stroke-width="1.8"/>
  <circle cx="8" cy="14.8" r="1.1" fill="currentColor"/>
  <circle cx="16" cy="14.8" r="1.1" fill="currentColor"/>
  <path d="M7 18V20M17 18V20M9 7H15" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
</svg>
''';

  /// Car / Taxi silhouette.
  static const String car = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M5 13L6.8 7.8C7.2 6.7 8.2 6 9.4 6H14.6C15.8 6 16.8 6.7 17.2 7.8L19 13" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round"/>
  <rect x="3.5" y="12.5" width="17" height="5.5" rx="2.2" fill="currentColor" fill-opacity="0.15" stroke="currentColor" stroke-width="1.9"/>
  <circle cx="7.5" cy="15.3" r="1.1" fill="currentColor"/>
  <circle cx="16.5" cy="15.3" r="1.1" fill="currentColor"/>
  <path d="M6.5 18V20M17.5 18V20" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
</svg>
''';

  /// Bottom nav icons
  static const String navExplore = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M3.5 6.5L9 4.5L15 6.8L20.5 4.8V17.5L15 19.5L9 17.2L3.5 19.2V6.5Z" fill="currentColor" fill-opacity="0.14" stroke="currentColor" stroke-width="1.9" stroke-linejoin="round"/>
  <path d="M9 4.5V17.2M15 6.8V19.5" stroke="currentColor" stroke-width="1.7"/>
</svg>
''';

  static const String navBuilder = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="6" cy="18" r="2.5" stroke="currentColor" stroke-width="1.9"/>
  <circle cx="18" cy="6" r="2.5" fill="currentColor" fill-opacity="0.25" stroke="currentColor" stroke-width="1.9"/>
  <path d="M8.2 16.5C11 14 9 10 12 8.5C13.6 7.7 14.7 7.2 15.7 6.8" stroke="currentColor" stroke-width="1.9" stroke-linecap="round"/>
</svg>
''';

  static const String navItinerary = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="12" r="8.5" fill="currentColor" fill-opacity="0.12" stroke="currentColor" stroke-width="1.9"/>
  <path d="M15.6 8.4L13.5 13.5L8.4 15.6L10.5 10.5L15.6 8.4Z" fill="currentColor" fill-opacity="0.32" stroke="currentColor" stroke-width="1.7" stroke-linejoin="round"/>
</svg>
''';

  static const String navStats = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <rect x="4" y="13" width="3.8" height="7" rx="1.4" fill="currentColor" fill-opacity="0.2" stroke="currentColor" stroke-width="1.8"/>
  <rect x="10.1" y="9" width="3.8" height="11" rx="1.4" fill="currentColor" fill-opacity="0.2" stroke="currentColor" stroke-width="1.8"/>
  <rect x="16.2" y="4.5" width="3.8" height="15.5" rx="1.4" fill="currentColor" fill-opacity="0.28" stroke="currentColor" stroke-width="1.8"/>
</svg>
''';

  /// Live Navigation Maneuver Icons
  static const String turnStraight = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M12 20V5M12 5L6.5 10.5M12 5L17.5 10.5" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

  static const String turnRight = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M7 20V12.5C7 10.3 8.8 8.5 11 8.5H18M18 8.5L13.5 4M18 8.5L13.5 13" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

  static const String turnLeft = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M17 20V12.5C17 10.3 15.2 8.5 13 8.5H6M6 8.5L10.5 4M6 8.5L10.5 13" stroke="currentColor" stroke-width="2.4" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

  static const String roundabout = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <circle cx="12" cy="11" r="4" stroke="currentColor" stroke-width="2.2"/>
  <path d="M12 20V15M15.5 8.5L19 5M19 5H15M19 5V9" stroke="currentColor" stroke-width="2.2" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

  static const String arriveFlag = '''
<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 24 24" fill="none">
  <path d="M6 20V4.5M6 5H17.5L15 9.2L17.5 13.5H6" fill="currentColor" fill-opacity="0.22" stroke="currentColor" stroke-width="2.1" stroke-linecap="round" stroke-linejoin="round"/>
</svg>
''';

  static String forCategory(String category) => switch (category) {
        'winery' => winery,
        'farm' => farm,
        'restaurant' => restaurant,
        'viewpoint' => viewpoint,
        'lodging' => lodging,
        'experience' => experience,
        _ => experience,
      };

  static String forManeuver(String maneuverType, String? modifier) {
    final t = maneuverType.toLowerCase();
    final m = (modifier ?? '').toLowerCase();
    if (t == 'arrive') return arriveFlag;
    if (t.contains('roundabout') || t.contains('rotary')) return roundabout;
    if (m.contains('left')) return turnLeft;
    if (m.contains('right')) return turnRight;
    return turnStraight;
  }
}
