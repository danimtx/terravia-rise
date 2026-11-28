import 'package:material_ui/material_ui.dart';

/// Visual design tokens inspired by the reference UI/UX mockups:
/// luminous soft-pastel ambient gradients, frosted white cards,
/// crisp hairline borders, obsidian pill CTAs, and clean pastel status pills.
abstract final class TerraViaColors {
  static const Color canvas = Color(0xFFF8F8FB);
  static const Color surface = Color(0xFFFFFFFF);
  static const Color surfaceSubtle = Color(0xFFF4F4F8);
  static const Color border = Color(0xFFEAEAF0);
  static const Color borderStrong = Color(0xFF23232B);

  // Obsidian / Ink hierarchy
  static const Color obsidian = Color(0xFF17171B);
  static const Color inkPrimary = Color(0xFF141418);
  static const Color inkSecondary = Color(0xFF6E6E7A);
  static const Color inkTertiary = Color(0xFF9B9BA8);

  // Ambient pastel aura accents (from reference screens)
  static const Color auraPeach = Color(0xFFFFE1D0);
  static const Color auraSky = Color(0xFFDCEBFF);
  static const Color auraLavender = Color(0xFFECE5FF);

  // Route polyline & accent crimson-red (high contrast on OpenStreetMap)
  static const Color routeRed = Color(0xFFD93848);
  static const Color routeRedDark = Color(0xFFB32234);
  static const Color routeStart = Color(0xFFE84355);
  static const Color routeMid = Color(0xFFD93848);
  static const Color routeEnd = Color(0xFFB32234);

  // Semantic pastel badges
  static const Color flashBgStart = Color(0xFFFFEAD0);
  static const Color flashBgEnd = Color(0xFFFFD5C2);
  static const Color flashText = Color(0xFFB43F11);

  static const Color ecoBg = Color(0xFFE7F7EF);
  static const Color ecoText = Color(0xFF0E7A4B);

  static const Color infoBg = Color(0xFFEEF3FF);
  static const Color infoText = Color(0xFF2D5BFF);

  static const Color lavenderBg = Color(0xFFF4ECFF);
  static const Color lavenderText = Color(0xFF7B33C8);

  static const Color warningBg = Color(0xFFFEF3D6);
  static const Color warningText = Color(0xFFA85A00);

  static const Color dangerBg = Color(0xFFFEE4E2);
  static const Color dangerText = Color(0xFFB42318);

  static const Color starGold = Color(0xFFF59E0B);
}

abstract final class TerraViaTheme {
  static List<BoxShadow> get cardShadow => [
        BoxShadow(
          color: const Color(0xFF161822).withValues(alpha: 0.055),
          blurRadius: 22,
          offset: const Offset(0, 8),
        ),
      ];

  static List<BoxShadow> get floatingShadow => [
        BoxShadow(
          color: const Color(0xFF161822).withValues(alpha: 0.10),
          blurRadius: 18,
          offset: const Offset(0, 6),
        ),
      ];

  static BoxDecoration glassCard({
    double radius = 22,
    bool selected = false,
    Color? color,
  }) =>
      BoxDecoration(
        color: color ?? TerraViaColors.surface,
        borderRadius: BorderRadius.circular(radius),
        border: Border.all(
          color: selected ? TerraViaColors.borderStrong : TerraViaColors.border,
          width: selected ? 1.6 : 1.0,
        ),
        boxShadow: cardShadow,
      );

  static BoxDecoration ambientHeaderDecoration() => const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFFCFCFE),
            Color(0xFFFFF2EA),
            Color(0xFFF2F5FF),
          ],
          stops: [0.0, 0.55, 1.0],
        ),
      );

  static BoxDecoration sheetSurfaceDecoration() => BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0xFFFFF8F5),
            Color(0xFFFFFFFF),
            Color(0xFFF9F8FD),
          ],
          stops: [0.0, 0.18, 1.0],
        ),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF141522).withValues(alpha: 0.10),
            blurRadius: 30,
            offset: const Offset(0, -6),
          ),
        ],
      );

  static ThemeData buildTheme() {
    const colorScheme = ColorScheme(
      brightness: Brightness.light,
      primary: TerraViaColors.obsidian,
      onPrimary: Colors.white,
      secondary: TerraViaColors.routeEnd,
      onSecondary: Colors.white,
      error: TerraViaColors.dangerText,
      onError: Colors.white,
      surface: TerraViaColors.surface,
      onSurface: TerraViaColors.inkPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      colorScheme: colorScheme,
      scaffoldBackgroundColor: TerraViaColors.canvas,
      fontFamily: 'SF Pro Display',
      textTheme: const TextTheme(
        headlineLarge: TextStyle(
          fontSize: 28,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.7,
          color: TerraViaColors.inkPrimary,
          height: 1.15,
        ),
        headlineMedium: TextStyle(
          fontSize: 22,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.5,
          color: TerraViaColors.inkPrimary,
          height: 1.2,
        ),
        titleLarge: TextStyle(
          fontSize: 18,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.35,
          color: TerraViaColors.inkPrimary,
        ),
        titleMedium: TextStyle(
          fontSize: 15,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.2,
          color: TerraViaColors.inkPrimary,
        ),
        bodyMedium: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w400,
          color: TerraViaColors.inkPrimary,
          height: 1.35,
        ),
        bodySmall: TextStyle(
          fontSize: 12.5,
          fontWeight: FontWeight.w400,
          color: TerraViaColors.inkSecondary,
          height: 1.3,
        ),
        labelLarge: TextStyle(
          fontSize: 14,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          backgroundColor: TerraViaColors.obsidian,
          foregroundColor: Colors.white,
          elevation: 0,
          padding: const EdgeInsets.symmetric(horizontal: 22, vertical: 16),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(28),
          ),
          textStyle: const TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w600,
            letterSpacing: -0.2,
          ),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: TerraViaColors.inkPrimary,
          side: const BorderSide(color: TerraViaColors.border),
          backgroundColor: TerraViaColors.surface,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: TerraViaColors.surface,
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: TerraViaColors.border),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: TerraViaColors.border),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(18),
          borderSide: const BorderSide(color: TerraViaColors.borderStrong, width: 1.4),
        ),
        hintStyle: const TextStyle(
          color: TerraViaColors.inkTertiary,
          fontSize: 14,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: TerraViaColors.obsidian,
        inactiveTrackColor: TerraViaColors.border,
        thumbColor: TerraViaColors.obsidian,
        overlayColor: TerraViaColors.obsidian.withValues(alpha: 0.12),
        trackHeight: 4,
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: TerraViaColors.obsidian,
        contentTextStyle: const TextStyle(color: Colors.white, fontSize: 13.5),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      ),
    );
  }
}

/// Reusable ambient glow backdrop echoing the soft pastel gradients in the mockups.
class AmbientAuraBackdrop extends StatelessWidget {
  const AmbientAuraBackdrop({
    super.key,
    required this.child,
  });

  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        const Positioned.fill(
          child: ColoredBox(color: TerraViaColors.canvas),
        ),
        Positioned(
          top: -70,
          right: -50,
          child: IgnorePointer(
            child: Container(
              width: 240,
              height: 240,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    TerraViaColors.auraPeach.withValues(alpha: 0.72),
                    TerraViaColors.auraPeach.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          top: 30,
          left: -80,
          child: IgnorePointer(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    TerraViaColors.auraSky.withValues(alpha: 0.55),
                    TerraViaColors.auraSky.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        Positioned(
          bottom: -60,
          right: -60,
          child: IgnorePointer(
            child: Container(
              width: 220,
              height: 220,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: RadialGradient(
                  colors: [
                    TerraViaColors.auraLavender.withValues(alpha: 0.65),
                    TerraViaColors.auraLavender.withValues(alpha: 0.0),
                  ],
                ),
              ),
            ),
          ),
        ),
        child,
      ],
    );
  }
}

/// Compact pill badge used across screens (like "Faster" / "Cheaper" / "12 min").
class SoftPillBadge extends StatelessWidget {
  const SoftPillBadge({
    super.key,
    required this.label,
    required this.backgroundColor,
    required this.textColor,
    this.icon,
    this.gradient,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;
  final IconData? icon;
  final Gradient? gradient;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: gradient == null ? backgroundColor : null,
        gradient: gradient,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 13, color: textColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: textColor,
                letterSpacing: -0.1,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Circular floating button (back, refresh, recenter) matching the mockups.
class FloatingCircleButton extends StatelessWidget {
  const FloatingCircleButton({
    super.key,
    required this.icon,
    required this.onTap,
    this.tooltip,
    this.badgeDot = false,
  });

  final IconData icon;
  final VoidCallback onTap;
  final String? tooltip;
  final bool badgeDot;

  @override
  Widget build(BuildContext context) {
    final btn = Material(
      color: Colors.white.withValues(alpha: 0.94),
      shape: const CircleBorder(),
      elevation: 0,
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: Container(
          width: 42,
          height: 42,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: TerraViaColors.border),
            boxShadow: TerraViaTheme.floatingShadow,
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Icon(icon, size: 19, color: TerraViaColors.inkPrimary),
              if (badgeDot)
                Positioned(
                  top: 9,
                  right: 9,
                  child: Container(
                    width: 7,
                    height: 7,
                    decoration: const BoxDecoration(
                      color: TerraViaColors.routeStart,
                      shape: BoxShape.circle,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
    return tooltip != null ? Tooltip(message: tooltip!, child: btn) : btn;
  }
}
