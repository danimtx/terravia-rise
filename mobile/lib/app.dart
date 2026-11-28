import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/network/realtime_service.dart';
import 'core/state/app_settings_controller.dart';
import 'core/theme/terravia_theme.dart';
import 'features/builder/route_builder_screen.dart';
import 'features/explore/explore_map_screen.dart';
import 'features/itinerary/active_itinerary_screen.dart';
import 'features/itinerary/itinerary_controller.dart';
import 'features/stats/institutional_stats_screen.dart';

class TerraViaApp extends ConsumerStatefulWidget {
  const TerraViaApp({super.key});

  @override
  ConsumerState<TerraViaApp> createState() => _TerraViaAppState();
}

class _TerraViaAppState extends ConsumerState<TerraViaApp> {
  @override
  void initState() {
    super.initState();
    // Non-blocking background Realtime initialization & shared token fetch.
    Future.microtask(() {
      ref.read(realtimeServiceProvider).initializeAndAuthenticate();
    });
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TerraVia',
      debugShowCheckedModeBanner: false,
      theme: TerraViaTheme.buildTheme(),
      home: const _MainShell(),
    );
  }
}

class _MainShell extends ConsumerWidget {
  const _MainShell();

  static const _screens = <Widget>[
    ExploreMapScreen(),
    RouteBuilderScreen(),
    ActiveItineraryScreen(),
    InstitutionalStatsScreen(),
  ];

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final hasActiveItinerary = ref.watch(
      itineraryProvider.select((s) => s.itinerary != null),
    );
    final hasReplanAlert = ref.watch(
      itineraryProvider.select((s) => s.replanAlert != null),
    );
    final strings = settings.strings;

    return Scaffold(
      extendBody: true,
      body: IndexedStack(
        index: settings.activeTabIndex,
        children: _screens,
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Container(
            height: 62,
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.94),
              borderRadius: BorderRadius.circular(32),
              border: Border.all(color: TerraViaColors.border),
              boxShadow: TerraViaTheme.floatingShadow,
            ),
            child: Row(
              children: [
                _NavPillItem(
                  icon: Icons.map_outlined,
                  activeIcon: Icons.map_rounded,
                  label: strings.navExplore,
                  selected: settings.activeTabIndex == 0,
                  onTap: () => ref.read(appSettingsProvider.notifier).setTab(0),
                ),
                _NavPillItem(
                  icon: Icons.auto_awesome_outlined,
                  activeIcon: Icons.auto_awesome_rounded,
                  label: strings.navBuilder,
                  selected: settings.activeTabIndex == 1,
                  onTap: () => ref.read(appSettingsProvider.notifier).setTab(1),
                ),
                _NavPillItem(
                  icon: Icons.explore_outlined,
                  activeIcon: Icons.explore_rounded,
                  label: strings.navItinerary,
                  selected: settings.activeTabIndex == 2,
                  showDot: hasReplanAlert || hasActiveItinerary,
                  dotColor: hasReplanAlert
                      ? TerraViaColors.routeStart
                      : TerraViaColors.ecoText,
                  onTap: () => ref.read(appSettingsProvider.notifier).setTab(2),
                ),
                _NavPillItem(
                  icon: Icons.bar_chart_outlined,
                  activeIcon: Icons.bar_chart_rounded,
                  label: strings.navStats,
                  selected: settings.activeTabIndex == 3,
                  onTap: () => ref.read(appSettingsProvider.notifier).setTab(3),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _NavPillItem extends StatelessWidget {
  const _NavPillItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
    this.showDot = false,
    this.dotColor = TerraViaColors.ecoText,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final bool showDot;
  final Color dotColor;

  @override
  Widget build(BuildContext context) {
    return Expanded(
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          curve: Curves.easeOut,
          decoration: BoxDecoration(
            color: selected ? TerraViaColors.obsidian : Colors.transparent,
            borderRadius: BorderRadius.circular(26),
          ),
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Icon(
                    selected ? activeIcon : icon,
                    size: 20,
                    color: selected ? Colors.white : TerraViaColors.inkSecondary,
                  ),
                  if (showDot && !selected)
                    Positioned(
                      top: -2,
                      right: -4,
                      child: Container(
                        width: 7,
                        height: 7,
                        decoration: BoxDecoration(
                          color: dotColor,
                          shape: BoxShape.circle,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 10.5,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? Colors.white : TerraViaColors.inkSecondary,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
