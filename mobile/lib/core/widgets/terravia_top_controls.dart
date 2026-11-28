import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../i18n/app_strings.dart';
import '../state/app_settings_controller.dart';
import '../theme/terravia_theme.dart';
import '../../features/explore/catalog_controller.dart';

/// Compact floating city selector (`Tarija / Santa Cruz`) styled as a frosted pill.
class CitySelectorPill extends ConsumerWidget {
  const CitySelectorPill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final cities = ref.watch(catalogProvider.select((s) => s.cities));
    final strings = settings.strings;

    final orderedCities = [...cities]
      ..sort((a, b) {
        if (a.id == 'tarija') return -1;
        if (b.id == 'tarija') return 1;
        return a.id.compareTo(b.id);
      });

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: TerraViaColors.border),
        boxShadow: TerraViaTheme.floatingShadow,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (final city in orderedCities.take(2))
            _CityPillSegment(
              label: strings.cityShortName(city.id),
              selected: settings.selectedCityId == city.id,
              onTap: () =>
                  ref.read(appSettingsProvider.notifier).selectCity(city.id),
            ),
        ],
      ),
    );
  }
}

class _CityPillSegment extends StatelessWidget {
  const _CityPillSegment({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        curve: Curves.easeOut,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        decoration: BoxDecoration(
          color: selected ? TerraViaColors.obsidian : Colors.transparent,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 12.5,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : TerraViaColors.inkSecondary,
          ),
        ),
      ),
    );
  }
}

/// Instant 0ms bilingual `ES | EN` toggle pill.
class LanguageTogglePill extends ConsumerWidget {
  const LanguageTogglePill({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final lang = ref.watch(appSettingsProvider.select((s) => s.language));

    return GestureDetector(
      onTap: () => ref.read(appSettingsProvider.notifier).toggleLanguage(),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: TerraViaColors.border),
          boxShadow: TerraViaTheme.floatingShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            _LangChip(label: 'ES', active: lang == AppLanguage.es),
            const SizedBox(width: 4),
            const Text(
              '|',
              style: TextStyle(color: TerraViaColors.border, fontSize: 12),
            ),
            const SizedBox(width: 4),
            _LangChip(label: 'EN', active: lang == AppLanguage.en),
          ],
        ),
      ),
    );
  }
}

class _LangChip extends StatelessWidget {
  const _LangChip({required this.label, required this.active});

  final String label;
  final bool active;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: TextStyle(
        fontSize: 12,
        fontWeight: active ? FontWeight.w700 : FontWeight.w500,
        color: active ? TerraViaColors.inkPrimary : TerraViaColors.inkTertiary,
      ),
    );
  }
}

/// Visible indicator when running in Rural Offline / Airplane Mode.
class OfflineStatusPill extends StatelessWidget {
  const OfflineStatusPill({
    super.key,
    required this.strings,
  });

  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: TerraViaColors.warningBg,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: const Color(0xFFF5D08A)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.wifi_off_rounded,
            size: 14,
            color: TerraViaColors.warningText,
          ),
          const SizedBox(width: 6),
          Text(
            strings.offlineBadge,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: TerraViaColors.warningText,
            ),
          ),
        ],
      ),
    );
  }
}

IconData categoryIcon(String category) => switch (category) {
      'winery' => Icons.wine_bar_rounded,
      'farm' => Icons.agriculture_rounded,
      'restaurant' => Icons.restaurant_rounded,
      'viewpoint' => Icons.landscape_rounded,
      'lodging' => Icons.cabin_rounded,
      'experience' => Icons.auto_awesome_rounded,
      _ => Icons.place_rounded,
    };

Color categoryAccentColor(String category) => switch (category) {
      'winery' => const Color(0xFF7B2D5F),
      'farm' => const Color(0xFF15803D),
      'restaurant' => const Color(0xFFC2410C),
      'viewpoint' => const Color(0xFF2563EB),
      'lodging' => const Color(0xFF6D28D9),
      'experience' => const Color(0xFF0F766E),
      _ => TerraViaColors.obsidian,
    };
