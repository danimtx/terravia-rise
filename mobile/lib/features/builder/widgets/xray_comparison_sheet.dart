import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../core/config/app_config.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/money/centavos_formatter.dart';
import '../../../core/state/app_settings_controller.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../models/itinerary_models.dart';
import '../../itinerary/itinerary_controller.dart';
import '../../itinerary/widgets/assistant_message_card.dart';

/// Live side-by-side X-Ray Comparator modal comparing Hybrid RAG AI vs. Baseline
/// executed on the exact same `RouteRequest`.
class XRayComparisonSheet extends ConsumerStatefulWidget {
  const XRayComparisonSheet({super.key});

  @override
  ConsumerState<XRayComparisonSheet> createState() =>
      _XRayComparisonSheetState();
}

class _XRayComparisonSheetState extends ConsumerState<XRayComparisonSheet> {
  @override
  void initState() {
    super.initState();
    Future.microtask(() {
      ref.read(itineraryProvider.notifier).loadBaselineForXRay();
    });
  }

  @override
  Widget build(BuildContext context) {
    final strings = ref.watch(appSettingsProvider).strings;
    final state = ref.watch(itineraryProvider);
    final ai = state.itinerary;
    final baseline = state.baselineComparison;

    if (ai == null) return const SizedBox.shrink();

    return Container(
      decoration: TerraViaTheme.sheetSurfaceDecoration(),
      constraints: BoxConstraints(
        maxHeight: MediaQuery.of(context).size.height * 0.88,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const SizedBox(height: 10),
          Container(
            width: 42,
            height: 4,
            decoration: BoxDecoration(
              color: TerraViaColors.border,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        TerraViaColors.flashBgStart,
                        TerraViaColors.auraLavender,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.bolt_rounded,
                    color: TerraViaColors.inkPrimary,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.xrayTitle,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      Text(
                        strings.xraySubtitle,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                IconButton(
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: TerraViaColors.border),
          Expanded(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                16,
                14,
                16,
                20 + MediaQuery.of(context).padding.bottom,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (state.isLoadingBaseline)
                    Container(
                      padding: const EdgeInsets.all(20),
                      decoration: TerraViaTheme.glassCard(radius: 18),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2.2),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              strings.xrayLoadingBaseline,
                              style: Theme.of(context).textTheme.bodyMedium,
                            ),
                          ),
                        ],
                      ),
                    )
                  else ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(
                          child: _EngineColumnCard(
                            title: strings.xrayAiCol,
                            isAi: true,
                            itinerary: ai,
                            strings: strings,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: baseline != null
                              ? _EngineColumnCard(
                                  title: strings.xrayBaseCol,
                                  isAi: false,
                                  itinerary: baseline,
                                  strings: strings,
                                )
                              : Container(
                                  padding: const EdgeInsets.all(14),
                                  decoration:
                                      TerraViaTheme.glassCard(radius: 18),
                                  child: Column(
                                    children: [
                                      Text(
                                        strings.xrayBaseCol,
                                        style: Theme.of(context)
                                            .textTheme
                                            .titleMedium,
                                      ),
                                      const SizedBox(height: 10),
                                      OutlinedButton(
                                        onPressed: () => ref
                                            .read(itineraryProvider.notifier)
                                            .loadBaselineForXRay(),
                                        child: Text(strings.retry),
                                      ),
                                    ],
                                  ),
                                ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Jury explainer footer
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        gradient: const LinearGradient(
                          colors: [
                            Color(0xFFF3F6FF),
                            Color(0xFFFFF5EE),
                          ],
                        ),
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: TerraViaColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Icon(
                            Icons.verified_rounded,
                            size: 18,
                            color: TerraViaColors.routeEnd,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              strings.xrayJuryNote,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: TerraViaColors.inkPrimary,
                                height: 1.38,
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
        ],
      ),
    );
  }
}

class _EngineColumnCard extends StatelessWidget {
  const _EngineColumnCard({
    required this.title,
    required this.isAi,
    required this.itinerary,
    required this.strings,
  });

  final String title;
  final bool isAi;
  final ItineraryResponse itinerary;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final sharePct = CentavosFormatter.formatPercentFromBp(
      itinerary.budget.localEconomyShareBp,
    );
    final allTags = <String>{};
    for (final s in itinerary.stops) {
      allTags.addAll(s.matchedIntentTags);
    }

    final m = itinerary.metrics;
    final costUsd = CentavosFormatter.formatUsdMicros(m.estimatedCostUsdMicros);
    final costBob = CentavosFormatter.formatBobFromUsdMicros(
      m.estimatedCostUsdMicros,
      rate: AppConfig.bobPerUsdEstimate,
    );

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: TerraViaTheme.glassCard(radius: 20, selected: isAi),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftPillBadge(
            label: title,
            backgroundColor:
                isAi ? TerraViaColors.obsidian : TerraViaColors.surfaceSubtle,
            textColor: isAi ? Colors.white : TerraViaColors.inkSecondary,
            icon: isAi ? Icons.auto_awesome_rounded : Icons.memory_rounded,
          ),
          if (itinerary.localizedAssistantMessage(strings.lang.code)
              case final assistantMsg?) ...[
            const SizedBox(height: 10),
            AssistantMessageCard(
              message: assistantMsg,
              strings: strings,
              isAdjustment: itinerary.isAssistantAdjustmentNote(assistantMsg),
              compact: true,
            ),
          ],
          const SizedBox(height: 12),

          // 1. Stops & distribution
          _MetricSectionLabel(strings.xrayStopsLabel),
          const SizedBox(height: 6),
          for (final stop in itinerary.stops) ...[
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 6),
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: TerraViaColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      if (stop.subgroupLabel != null)
                        Container(
                          margin: const EdgeInsets.only(right: 5),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: TerraViaColors.lavenderBg,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            stop.subgroupLabel!,
                            style: const TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: TerraViaColors.lavenderText,
                            ),
                          ),
                        ),
                      Expanded(
                        child: Text(
                          strings.pick(stop.nameEs, stop.nameEn),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 3),
                  Text(
                    strings.pick(stop.reasonEs, stop.reasonEn),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 11,
                      color: TerraViaColors.inkSecondary,
                      height: 1.25,
                    ),
                  ),
                ],
              ),
            ),
          ],

          const SizedBox(height: 8),
          // 2. Intent tags
          _MetricSectionLabel(strings.xrayIntentLabel),
          const SizedBox(height: 5),
          if (allTags.isEmpty)
            Text(
              '—',
              style: Theme.of(context).textTheme.bodySmall,
            )
          else
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final tag in allTags.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isAi
                          ? TerraViaColors.infoBg
                          : TerraViaColors.surfaceSubtle,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tag.replaceAll('_', ' '),
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w600,
                        color: isAi
                            ? TerraViaColors.infoText
                            : TerraViaColors.inkSecondary,
                      ),
                    ),
                  ),
              ],
            ),

          const SizedBox(height: 10),
          // 3. Small producer share
          _MetricSectionLabel(strings.xraySmallProdLabel),
          const SizedBox(height: 4),
          Text(
            sharePct,
            style: const TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: TerraViaColors.ecoText,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),

          const SizedBox(height: 10),
          // 4. Deterministic guarantees
          _MetricSectionLabel(strings.xrayGuaranteesLabel),
          const SizedBox(height: 5),
          _GuaranteeLine(
            ok: itinerary.guarantees.capacityVerified,
            label: strings.guaranteeCapacity,
          ),
          _GuaranteeLine(
            ok: itinerary.guarantees.withinBudget,
            label: strings.guaranteeBudget,
          ),
          _GuaranteeLine(
            ok: itinerary.guarantees.returnGuaranteed,
            label: strings.returnTripTitle,
          ),

          const SizedBox(height: 10),
          // 5. Latency & Cost
          _MetricSectionLabel(strings.xrayLatencyCostLabel),
          const SizedBox(height: 5),
          Text(
            '${m.totalLatencyMs} ms',
            style: const TextStyle(
              fontSize: 14,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          Text(
            '${m.promptTokens} in / ${m.outputTokens} out tok',
            style: const TextStyle(
              fontSize: 11,
              color: TerraViaColors.inkSecondary,
            ),
          ),
          Text(
            '$costUsd ($costBob)',
            style: const TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: TerraViaColors.inkPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

class _MetricSectionLabel extends StatelessWidget {
  const _MetricSectionLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontSize: 11,
        fontWeight: FontWeight.w700,
        color: TerraViaColors.inkTertiary,
        letterSpacing: 0.2,
      ),
    );
  }
}

class _GuaranteeLine extends StatelessWidget {
  const _GuaranteeLine({required this.ok, required this.label});

  final bool ok;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 3),
      child: Row(
        children: [
          Icon(
            ok ? Icons.check_circle_rounded : Icons.cancel_rounded,
            size: 13,
            color: ok ? TerraViaColors.ecoText : TerraViaColors.dangerText,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                color: TerraViaColors.inkPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
