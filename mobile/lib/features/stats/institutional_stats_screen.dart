import 'dart:math' as math;
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_top_controls.dart';
import 'stats_controller.dart';

class InstitutionalStatsScreen extends ConsumerWidget {
  const InstitutionalStatsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final statsState = ref.watch(statsProvider);
    final strings = settings.strings;
    final stats = statsState.stats;

    return Scaffold(
      body: AmbientAuraBackdrop(
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: () => ref.read(statsProvider.notifier).refresh(),
            child: SingleChildScrollView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CitySelectorPill(),
                      const Spacer(),
                      const LanguageTogglePill(),
                      const SizedBox(width: 8),
                      FloatingCircleButton(
                        icon: Icons.refresh_rounded,
                        tooltip: strings.retry,
                        onTap: () => ref.read(statsProvider.notifier).refresh(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 18),
                  Text(
                    strings.statsTitle,
                    style: Theme.of(context).textTheme.headlineLarge,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    strings.statsSubtitle,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          fontSize: 15,
                        ),
                  ),
                  const SizedBox(height: 18),

                  if (statsState.isLoading && stats == null)
                    const Padding(
                      padding: EdgeInsets.symmetric(vertical: 48),
                      child: Center(child: CircularProgressIndicator()),
                    )
                  else if (stats == null)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(20),
                      decoration: TerraViaTheme.glassCard(radius: 22),
                      child: Column(
                        children: [
                          Text(
                            statsState.errorMessage ?? strings.noStatsYet,
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          const SizedBox(height: 12),
                          OutlinedButton(
                            onPressed: () =>
                                ref.read(statsProvider.notifier).refresh(),
                            child: Text(strings.retry),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    // 3 KPI Top Cards
                    Row(
                      children: [
                        Expanded(
                          child: _KpiCard(
                            icon: Icons.groups_rounded,
                            iconBg: TerraViaColors.auraSky,
                            iconColor: TerraViaColors.infoText,
                            value: '${stats.totalConfirmedVisitors}',
                            label: strings.kpiVisitors,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: _KpiCard(
                            icon: Icons.eco_rounded,
                            iconBg: TerraViaColors.ecoBg,
                            iconColor: TerraViaColors.ecoText,
                            value: CentavosFormatter.formatPercentFromBp(
                              stats.smallProducerVisitorShareBp,
                            ),
                            label: strings.kpiSmallProducers,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    _WideKpiCard(
                      icon: Icons.fact_check_rounded,
                      value: '${stats.totalConfirmedVisits}',
                      label: strings.kpiVisits,
                      pendingBadge: stats.pendingRequestsCount > 0
                          ? strings.pendingSuffix(stats.pendingRequestsCount)
                          : null,
                    ),

                    const SizedBox(height: 18),

                    // Chart 1: Where do visitors come from? (byOriginRegion)
                    _HorizontalBarSectionCard(
                      title: strings.chartOriginTitle,
                      icon: Icons.public_rounded,
                      emptyText: strings.noStatsYet,
                      barColor: TerraViaColors.obsidian,
                      items: [
                        for (final o in stats.byOriginRegion)
                          _BarRowItem(
                            label: strings.originRegionLabel(o.originRegion),
                            value: o.visitors,
                            sublabel: '${o.visits} ${strings.pick('vis.', 'vis.')}',
                          ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Chart 2: Group types (byGroupType)
                    _HorizontalBarSectionCard(
                      title: strings.chartGroupTypeTitle,
                      icon: Icons.diversity_3_rounded,
                      emptyText: strings.noStatsYet,
                      barColor: TerraViaColors.routeEnd,
                      items: [
                        for (final g in stats.byGroupType)
                          _BarRowItem(
                            label: strings.groupTypeShort(g.groupType),
                            value: g.visitors,
                            sublabel: '${g.visits} ${strings.pick('vis.', 'vis.')}',
                          ),
                      ],
                    ),

                    const SizedBox(height: 14),

                    // Chart 3: Rural zones (byZone)
                    _HorizontalBarSectionCard(
                      title: strings.chartZoneTitle,
                      icon: Icons.map_rounded,
                      emptyText: strings.noStatsYet,
                      barColor: TerraViaColors.routeStart,
                      items: [
                        for (final z in stats.byZone)
                          _BarRowItem(
                            label: strings.zoneLabel(z.zone),
                            value: z.visitors,
                            sublabel: '${z.visits} ${strings.pick('vis.', 'vis.')}',
                          ),
                      ],
                    ),

                    if (stats.topPlaces.isNotEmpty) ...[
                      const SizedBox(height: 14),
                      _HorizontalBarSectionCard(
                        title: strings.chartTopPlacesTitle,
                        icon: Icons.storefront_rounded,
                        emptyText: strings.noStatsYet,
                        barColor: TerraViaColors.ecoText,
                        items: [
                          for (final p in stats.topPlaces.take(6))
                            _BarRowItem(
                              label: strings.pick(p.nameEs, p.nameEn),
                              value: p.confirmedVisitors,
                              sublabel: strings.scaleLabel(p.scale),
                            ),
                        ],
                      ),
                    ],

                    const SizedBox(height: 18),
                    // Privacy Footer
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.85),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: TerraViaColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.privacy_tip_outlined,
                            size: 18,
                            color: TerraViaColors.inkSecondary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              strings.statsPrivacyFooter,
                              style: const TextStyle(
                                fontSize: 12,
                                color: TerraViaColors.inkSecondary,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _KpiCard extends StatelessWidget {
  const _KpiCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.value,
    required this.label,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String value;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(15),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Icon(icon, size: 20, color: iconColor),
          ),
          const SizedBox(height: 12),
          Text(
            value,
            style: const TextStyle(
              fontSize: 26,
              fontWeight: FontWeight.w800,
              letterSpacing: -0.6,
              color: TerraViaColors.inkPrimary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: TerraViaColors.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _WideKpiCard extends StatelessWidget {
  const _WideKpiCard({
    required this.icon,
    required this.value,
    required this.label,
    this.pendingBadge,
  });

  final IconData icon;
  final String value;
  final String label;
  final String? pendingBadge;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: TerraViaColors.auraLavender,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(icon, size: 20, color: TerraViaColors.lavenderText),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: TerraViaColors.inkSecondary,
                  ),
                ),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: TerraViaColors.inkPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          if (pendingBadge != null)
            SoftPillBadge(
              label: pendingBadge!,
              backgroundColor: TerraViaColors.warningBg,
              textColor: TerraViaColors.warningText,
              icon: Icons.hourglass_top_rounded,
            ),
        ],
      ),
    );
  }
}

class _BarRowItem {
  const _BarRowItem({
    required this.label,
    required this.value,
    required this.sublabel,
  });

  final String label;
  final int value;
  final String sublabel;
}

class _HorizontalBarSectionCard extends StatelessWidget {
  const _HorizontalBarSectionCard({
    required this.title,
    required this.icon,
    required this.emptyText,
    required this.barColor,
    required this.items,
  });

  final String title;
  final IconData icon;
  final String emptyText;
  final Color barColor;
  final List<_BarRowItem> items;

  @override
  Widget build(BuildContext context) {
    final maxVal = items.isEmpty
        ? 1
        : items.map((e) => e.value).reduce(math.max).clamp(1, 1000000);
    final totalVal = items.fold<int>(0, (sum, e) => sum + e.value);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: barColor),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          if (items.isEmpty)
            Text(emptyText, style: Theme.of(context).textTheme.bodySmall)
          else
            for (final item in items) ...[
              Row(
                children: [
                  Expanded(
                    child: Text(
                      item.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: TerraViaColors.inkPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${item.value} (${totalVal > 0 ? ((item.value * 100) / totalVal).round() : 0}%)',
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: TerraViaColors.inkPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 5),
              ClipRRect(
                borderRadius: BorderRadius.circular(999),
                child: LinearProgressIndicator(
                  value: (item.value / maxVal).clamp(0.04, 1.0),
                  minHeight: 8,
                  backgroundColor: TerraViaColors.surfaceSubtle,
                  valueColor: AlwaysStoppedAnimation<Color>(barColor),
                ),
              ),
              const SizedBox(height: 11),
            ],
        ],
      ),
    );
  }
}
