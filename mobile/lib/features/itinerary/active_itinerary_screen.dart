import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:latlong2/latlong.dart';
import '../../core/config/app_config.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_top_controls.dart';
import '../../models/itinerary_models.dart';
import '../../models/reservation_models.dart';
import '../builder/widgets/xray_comparison_sheet.dart';
import 'itinerary_controller.dart';
import 'widgets/impact_summary_card.dart';
import 'widgets/rating_modal_sheet.dart';
import 'widgets/replan_alert_banner.dart';
import 'widgets/subgroup_rotation_card.dart';

class ActiveItineraryScreen extends ConsumerWidget {
  const ActiveItineraryScreen({super.key});

  void _openXRaySheet(BuildContext context) {
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => const XRayComparisonSheet(),
    );
  }

  Future<void> _openRatingModal(
    BuildContext context,
    WidgetRef ref,
    ItineraryStopDto stop,
    ItineraryReservationSummaryDto reservation,
    AppStrings strings,
  ) async {
    final name = strings.pick(stop.nameEs, stop.nameEn);
    final rated = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => RatingModalSheet(
        placeName: name,
        strings: strings,
        onSubmit: (stars, comment) async {
          final ok = await ref
              .read(itineraryProvider.notifier)
              .rateConfirmedReservation(
                reservationId: reservation.reservationId,
                stars: stars,
                comment: comment,
              );
          if (ok) return null;
          final err = ref.read(itineraryProvider).lastError;
          return strings.errorMessageForCode(err?.code, err?.message);
        },
      ),
    );
    if (rated == true && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.ratingThanks)),
      );
    }
  }

  Future<void> _handleSwapStop(
    BuildContext context,
    WidgetRef ref,
    ItineraryStopDto stop,
    AppStrings strings,
  ) async {
    final ok = await ref.read(itineraryProvider.notifier).swapStop(stop);
    if (!ok && context.mounted) {
      final err = ref.read(itineraryProvider).lastError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.errorMessageForCode(err?.code, err?.message)),
        ),
      );
    }
  }

  Future<void> _handleConfirmAll(
    BuildContext context,
    WidgetRef ref,
    AppStrings strings,
  ) async {
    final ok = await ref.read(itineraryProvider.notifier).confirmAll();
    if (!ok && context.mounted) {
      final err = ref.read(itineraryProvider).lastError;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.errorMessageForCode(err?.code, err?.message)),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final settings = ref.watch(appSettingsProvider);
    final state = ref.watch(itineraryProvider);
    final strings = settings.strings;
    final itinerary = state.itinerary;

    if (itinerary == null) {
      return _EmptyItineraryView(
        strings: strings,
        isGenerating: state.isGenerating,
        onGoBuilder: () => ref.read(appSettingsProvider.notifier).setTab(1),
        onExpressRoute: () => ref
            .read(itineraryProvider.notifier)
            .generateExpressRoute(
              cityId: settings.selectedCityId,
              languageCode: settings.language.code,
            ),
      );
    }

    final polylinePoints = itinerary.polyline.isNotEmpty
        ? itinerary.polyline.map((p) => p.toLatLng()).toList()
        : itinerary.stops.map((s) => s.location.toLatLng()).toList();
    final mapCenter = polylinePoints.isNotEmpty
        ? polylinePoints[polylinePoints.length ~/ 2]
        : const LatLng(-21.695, -64.645);

    final disruptionWarnings = itinerary.warnings
        .where((w) => w.toUpperCase().contains('TRANSPORT_DISRUPTION'))
        .toList();

    final summaryText = strings.pick(itinerary.summaryEs, itinerary.summaryEn);
    final stopBlocks = _groupStopBlocks(itinerary.stops);

    return Scaffold(
      body: Stack(
        children: [
          CustomScrollView(
            slivers: [
              // Top compact interactive map header (styled after Choose a Ride / Confirm Ride)
              SliverToBoxAdapter(
                child: SizedBox(
                  height: 255,
                  child: Stack(
                    children: [
                      FlutterMap(
                        options: MapOptions(
                          initialCenter: mapCenter,
                          initialZoom: 12.2,
                          interactionOptions: const InteractionOptions(
                            flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
                          ),
                        ),
                        children: [
                          TileLayer(
                            urlTemplate: AppConfig.mapTileUrlPrimary,
                            fallbackUrl: AppConfig.mapTileUrlFallback,
                            subdomains: AppConfig.mapTileSubdomains,
                            userAgentPackageName:
                                AppConfig.mapUserAgentPackageName,
                          ),
                          if (polylinePoints.length >= 2)
                            PolylineLayer(
                              polylines: [
                                Polyline(
                                  points: polylinePoints,
                                  strokeWidth: 4.8,
                                  gradientColors: const [
                                    TerraViaColors.routeStart,
                                    TerraViaColors.routeMid,
                                    TerraViaColors.routeEnd,
                                  ],
                                ),
                              ],
                            ),
                          MarkerLayer(
                            markers: [
                              for (final stop in itinerary.stops)
                                Marker(
                                  point: stop.location.toLatLng(),
                                  width: 40,
                                  height: 40,
                                  child: Container(
                                    alignment: Alignment.center,
                                    decoration: BoxDecoration(
                                      color: stop.subgroupLabel == 'B'
                                          ? TerraViaColors.routeStart
                                          : TerraViaColors.obsidian,
                                      shape: BoxShape.circle,
                                      border: Border.all(
                                        color: Colors.white,
                                        width: 2.5,
                                      ),
                                      boxShadow: TerraViaTheme.floatingShadow,
                                    ),
                                    child: Text(
                                      stop.subgroupLabel != null
                                          ? '${stop.order}${stop.subgroupLabel}'
                                          : '${stop.order}',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ),
                      SafeArea(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
                          child: Row(
                            children: [
                              // Compact X-Ray trigger button
                              GestureDetector(
                                onTap: () => _openXRaySheet(context),
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 13,
                                    vertical: 8,
                                  ),
                                  decoration: BoxDecoration(
                                    gradient: const LinearGradient(
                                      colors: [
                                        TerraViaColors.obsidian,
                                        Color(0xFF312E81),
                                      ],
                                    ),
                                    borderRadius: BorderRadius.circular(999),
                                    boxShadow: TerraViaTheme.floatingShadow,
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.bolt_rounded,
                                        size: 16,
                                        color: Color(0xFFFCD34D),
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        strings.xrayButtonLabel,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w700,
                                          color: Colors.white,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                              const Spacer(),
                              const LanguageTogglePill(),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // Frosted sheet content overlapping map bottom cleanly
              SliverToBoxAdapter(
                child: Transform.translate(
                  offset: const Offset(0, -22),
                  child: Container(
                    decoration: TerraViaTheme.sheetSurfaceDecoration(),
                    padding: const EdgeInsets.fromLTRB(18, 12, 18, 160),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Center(
                          child: Container(
                            width: 42,
                            height: 4,
                            decoration: BoxDecoration(
                              color: TerraViaColors.border,
                              borderRadius: BorderRadius.circular(999),
                            ),
                          ),
                        ),
                        const SizedBox(height: 14),

                        // Status pills row (Offline / Edge / Live Sync / Group Info)
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            SoftPillBadge(
                              label:
                                  '${strings.peopleCountLabel(itinerary.partySize)} · ${strings.originRegionLabel(itinerary.originRegion)}',
                              backgroundColor: TerraViaColors.surfaceSubtle,
                              textColor: TerraViaColors.inkPrimary,
                              icon: Icons.groups_rounded,
                            ),
                            if (settings.isOffline)
                              OfflineStatusPill(strings: strings),
                            if (state.recalculatedOfflineEdge)
                              SoftPillBadge(
                                label: state.lastEdgeElapsedMs != null
                                    ? '${strings.offlineEdgeBadge} (${state.lastEdgeElapsedMs} ms)'
                                    : strings.offlineEdgeBadge,
                                backgroundColor: TerraViaColors.lavenderBg,
                                textColor: TerraViaColors.lavenderText,
                                icon: Icons.offline_bolt_rounded,
                              ),
                            if (state.hasPendingReservations)
                              SoftPillBadge(
                                label: strings.liveTrafficLight,
                                backgroundColor: TerraViaColors.warningBg,
                                textColor: TerraViaColors.warningText,
                                icon: Icons.sensors_rounded,
                              ),
                          ],
                        ),

                        // Transport disruption warning banner (if redirected around a strike)
                        if (disruptionWarnings.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Container(
                            padding: const EdgeInsets.all(13),
                            decoration: BoxDecoration(
                              color: TerraViaColors.warningBg,
                              borderRadius: BorderRadius.circular(18),
                              border:
                                  Border.all(color: const Color(0xFFF5D08A)),
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Icon(
                                  Icons.warning_amber_rounded,
                                  size: 19,
                                  color: TerraViaColors.warningText,
                                ),
                                const SizedBox(width: 9),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        strings.transportDisruptionTitle,
                                        style: const TextStyle(
                                          fontSize: 13,
                                          fontWeight: FontWeight.w700,
                                          color: TerraViaColors.warningText,
                                        ),
                                      ),
                                      const SizedBox(height: 3),
                                      Text(
                                        disruptionWarnings
                                            .map(
                                              (w) => w.replaceFirst(
                                                RegExp(
                                                  r'^TRANSPORT_DISRUPTION\s*:?\s*',
                                                  caseSensitive: false,
                                                ),
                                                '',
                                              ),
                                            )
                                            .where((w) => w.isNotEmpty)
                                            .join('\n'),
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w500,
                                          color: TerraViaColors.inkPrimary,
                                          height: 1.32,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],

                        // Live Auto-Replan Alert Banner ("El Momento WOW")
                        if (state.replanAlert != null) ...[
                          const SizedBox(height: 12),
                          ReplanAlertBanner(
                            alert: state.replanAlert!,
                            strings: strings,
                            isNotifying: state.isNotifyingReplacement,
                            onNotifyNewHost:
                                state.replanAlert!.replacementStop != null
                                    ? () => ref
                                        .read(itineraryProvider.notifier)
                                        .notifyReplacementStop(
                                          state.replanAlert!.replacementStop!,
                                        )
                                    : null,
                            onDismiss: () => ref
                                .read(itineraryProvider.notifier)
                                .dismissReplanAlert(),
                          ),
                        ],

                        if (summaryText.isNotEmpty) ...[
                          const SizedBox(height: 12),
                          Text(
                            summaryText,
                            style: Theme.of(context).textTheme.bodyMedium,
                          ),
                        ],

                        const SizedBox(height: 14),

                        // Budget Breakdown & Verified Guarantees Card
                        _BudgetAndGuaranteesCard(
                          itinerary: itinerary,
                          strings: strings,
                        ),

                        const SizedBox(height: 12),

                        // Direct Local Economic Impact Card
                        ImpactSummaryCard(
                          budget: itinerary.budget,
                          strings: strings,
                        ),

                        const SizedBox(height: 18),

                        // Timeline of Stops (Subgroup A/B blocks + Full-Group stops)
                        for (final block in stopBlocks) ...[
                          if (block.isSubgroupPair)
                            SubgroupRotationCard(
                              stopA: block.stopA!,
                              stopB: block.stopB!,
                              totalPartySize: itinerary.partySize,
                              strings: strings,
                              isOffline: settings.isOffline,
                              swappingPlaceId: state.swappingPlaceId,
                              reservationA:
                                  state.reservationForStop(block.stopA!),
                              reservationB:
                                  state.reservationForStop(block.stopB!),
                              ratedReservationIds: state.ratedReservationIds,
                              onSwapStop: (stop) => _handleSwapStop(
                                context,
                                ref,
                                stop,
                                strings,
                              ),
                              onRateStop: (stop, res) => _openRatingModal(
                                context,
                                ref,
                                stop,
                                res,
                                strings,
                              ),
                            )
                          else
                            _SingleStopCard(
                              stop: block.singleStop!,
                              totalPartySize: itinerary.partySize,
                              hasSubgroupRotation:
                                  itinerary.hasSubgroupRotation,
                              reservation:
                                  state.reservationForStop(block.singleStop!),
                              isRated: state
                                      .reservationForStop(block.singleStop!) !=
                                  null &&
                                  state.ratedReservationIds.contains(
                                    state
                                        .reservationForStop(block.singleStop!)!
                                        .reservationId,
                                  ),
                              isSwapping: state.swappingPlaceId ==
                                  block.singleStop!.placeId,
                              isOffline: settings.isOffline,
                              strings: strings,
                              onSwap: () => _handleSwapStop(
                                context,
                                ref,
                                block.singleStop!,
                                strings,
                              ),
                              onRate: () {
                                final res = state
                                    .reservationForStop(block.singleStop!);
                                if (res != null) {
                                  _openRatingModal(
                                    context,
                                    ref,
                                    block.singleStop!,
                                    res,
                                    strings,
                                  );
                                }
                              },
                            ),
                          const SizedBox(height: 12),
                        ],

                        // Guaranteed Return Card
                        _ReturnTripCard(
                          returnTrip: itinerary.returnTrip,
                          strings: strings,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),

          // Sticky bottom obsidian CTA bar ("Confirmar todo el recorrido")
          Positioned(
            left: 16,
            right: 16,
            bottom: 84,
            child: _ConfirmAllBottomBar(
              stopsCount: itinerary.stops.length,
              isConfirming: state.isConfirmingAll,
              allConfirmed: state.allConfirmed,
              hasPending: state.hasPendingReservations,
              strings: strings,
              onConfirmAll: () => _handleConfirmAll(context, ref, strings),
            ),
          ),
        ],
      ),
    );
  }

  List<_StopBlock> _groupStopBlocks(List<ItineraryStopDto> stops) {
    final result = <_StopBlock>[];
    var i = 0;
    while (i < stops.length) {
      final current = stops[i];
      if (i + 1 < stops.length) {
        final next = stops[i + 1];
        final isPair = current.arrivalTime == next.arrivalTime &&
            ((current.subgroupLabel == 'A' && next.subgroupLabel == 'B') ||
                (current.subgroupLabel == 'B' && next.subgroupLabel == 'A'));
        if (isPair) {
          final stopA = current.subgroupLabel == 'A' ? current : next;
          final stopB = current.subgroupLabel == 'B' ? current : next;
          result.add(_StopBlock.pair(stopA, stopB));
          i += 2;
          continue;
        }
      }
      result.add(_StopBlock.single(current));
      i += 1;
    }
    return result;
  }
}

class _StopBlock {
  const _StopBlock._({this.singleStop, this.stopA, this.stopB});

  factory _StopBlock.single(ItineraryStopDto stop) =>
      _StopBlock._(singleStop: stop);
  factory _StopBlock.pair(ItineraryStopDto a, ItineraryStopDto b) =>
      _StopBlock._(stopA: a, stopB: b);

  final ItineraryStopDto? singleStop;
  final ItineraryStopDto? stopA;
  final ItineraryStopDto? stopB;

  bool get isSubgroupPair => stopA != null && stopB != null;
}

class _BudgetAndGuaranteesCard extends StatelessWidget {
  const _BudgetAndGuaranteesCard({
    required this.itinerary,
    required this.strings,
  });

  final ItineraryResponse itinerary;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final b = itinerary.budget;
    final g = itinerary.guarantees;
    final ratio =
        b.limitCentavos > 0 ? (b.totalCentavos / b.limitCentavos).clamp(0.0, 1.0) : 0.0;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Text(
                '${strings.totalBudget}: ${CentavosFormatter.formatBs(b.totalCentavos)}',
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                  color: TerraViaColors.inkPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              Text(
                ' / ${CentavosFormatter.formatBs(b.limitCentavos)}',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w500,
                  color: TerraViaColors.inkSecondary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: LinearProgressIndicator(
              value: ratio,
              minHeight: 6,
              backgroundColor: TerraViaColors.surfaceSubtle,
              valueColor: const AlwaysStoppedAnimation<Color>(
                TerraViaColors.obsidian,
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _MiniMoneyStat(
                label: strings.transportCost,
                value: CentavosFormatter.formatBs(b.transportCentavos),
              ),
              _MiniMoneyStat(
                label: strings.activitiesCost,
                value: CentavosFormatter.formatBs(b.activitiesCentavos),
              ),
              _MiniMoneyStat(
                label: strings.remainingBudget,
                value: CentavosFormatter.formatBs(b.remainingCentavos),
                highlight: true,
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              if (g.capacityVerified)
                SoftPillBadge(
                  label: strings.guaranteeCapacity,
                  backgroundColor: TerraViaColors.ecoBg,
                  textColor: TerraViaColors.ecoText,
                  icon: Icons.verified_user_rounded,
                ),
              if (g.withinBudget)
                SoftPillBadge(
                  label: strings.guaranteeBudget,
                  backgroundColor: TerraViaColors.ecoBg,
                  textColor: TerraViaColors.ecoText,
                  icon: Icons.account_balance_wallet_rounded,
                ),
              if (itinerary.returnTrip.mode == 'transit' &&
                  itinerary.returnTrip.lastDepartureTime != null)
                SoftPillBadge(
                  label: strings.guaranteeLastTrufi(
                    itinerary.returnTrip.lastDepartureTime!,
                  ),
                  backgroundColor: TerraViaColors.infoBg,
                  textColor: TerraViaColors.infoText,
                  icon: Icons.directions_bus_rounded,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MiniMoneyStat extends StatelessWidget {
  const _MiniMoneyStat({
    required this.label,
    required this.value,
    this.highlight = false,
  });

  final String label;
  final String value;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: TerraViaColors.inkSecondary,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontSize: 13.5,
            fontWeight: FontWeight.w700,
            color: highlight ? TerraViaColors.ecoText : TerraViaColors.inkPrimary,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

class _SingleStopCard extends StatelessWidget {
  const _SingleStopCard({
    required this.stop,
    required this.totalPartySize,
    required this.hasSubgroupRotation,
    required this.reservation,
    required this.isRated,
    required this.isSwapping,
    required this.isOffline,
    required this.strings,
    required this.onSwap,
    required this.onRate,
  });

  final ItineraryStopDto stop;
  final int totalPartySize;
  final bool hasSubgroupRotation;
  final ItineraryReservationSummaryDto? reservation;
  final bool isRated;
  final bool isSwapping;
  final bool isOffline;
  final AppStrings strings;
  final VoidCallback onSwap;
  final VoidCallback onRate;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(stop.nameEs, stop.nameEn);
    final reason = strings.pick(stop.reasonEs, stop.reasonEn);
    final accent = categoryAccentColor(stop.category);

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: TerraViaColors.obsidian,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${stop.order}',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '${stop.arrivalTime} – ${stop.departureTime}',
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: TerraViaColors.inkPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
              const Spacer(),
              Text(
                CentavosFormatter.formatBs(stop.activityCostCentavos),
                style: const TextStyle(
                  fontSize: 15.5,
                  fontWeight: FontWeight.w800,
                  color: TerraViaColors.inkPrimary,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          if (hasSubgroupRotation && stop.subgroupLabel == null) ...[
            const SizedBox(height: 8),
            SoftPillBadge(
              label: strings.fullGroupBadge(totalPartySize),
              backgroundColor: TerraViaColors.infoBg,
              textColor: TerraViaColors.infoText,
              icon: Icons.groups_2_rounded,
            ),
          ],
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(categoryIcon(stop.category), color: accent, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      style: const TextStyle(
                        fontSize: 15.5,
                        fontWeight: FontWeight.w700,
                        color: TerraViaColors.inkPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${strings.zoneLabel(stop.zone)} · ${strings.scaleLabel(stop.scale)} · ${strings.maxCapacityLabel(stop.maxCapacity)}',
                      style: const TextStyle(
                        fontSize: 12,
                        color: TerraViaColors.inkSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 10),
            Text(
              reason,
              style: const TextStyle(
                fontSize: 13,
                color: TerraViaColors.inkSecondary,
                height: 1.35,
              ),
            ),
          ],
          if (stop.dailySpecial != null &&
              strings.pickNullable(
                    stop.dailySpecial!.specialEs,
                    stop.dailySpecial!.specialEn,
                  ) !=
                  null) ...[
            const SizedBox(height: 8),
            SoftPillBadge(
              label: strings.pickNullable(
                stop.dailySpecial!.specialEs,
                stop.dailySpecial!.specialEn,
              )!,
              backgroundColor: TerraViaColors.flashBgStart,
              textColor: TerraViaColors.flashText,
              icon: Icons.local_fire_department_rounded,
            ),
          ],
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ReservationStatusPill(
                  reservation: reservation,
                  strings: strings,
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              OutlinedButton.icon(
                onPressed: isSwapping ? null : onSwap,
                style: OutlinedButton.styleFrom(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  minimumSize: Size.zero,
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                ),
                icon: isSwapping
                    ? const SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.swap_horiz_rounded, size: 16),
                label: Text(
                  isOffline ? strings.swapStopOfflineCta : strings.swapStopCta,
                  style: const TextStyle(fontSize: 12.5),
                ),
              ),
              if (reservation?.status == 'confirmed')
                isRated
                    ? SoftPillBadge(
                        label: strings.visitRatedBadge,
                        backgroundColor: const Color(0xFFFFF7E6),
                        textColor: const Color(0xFFB45309),
                        icon: Icons.star_rounded,
                      )
                    : ElevatedButton.icon(
                        onPressed: onRate,
                        style: ElevatedButton.styleFrom(
                          backgroundColor: const Color(0xFFFFF7E6),
                          foregroundColor: const Color(0xFFB45309),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          minimumSize: Size.zero,
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        ),
                        icon: const Icon(Icons.star_rounded, size: 16),
                        label: Text(
                          strings.rateVisitCta,
                          style: const TextStyle(fontSize: 12.5),
                        ),
                      ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ReturnTripCard extends StatelessWidget {
  const _ReturnTripCard({
    required this.returnTrip,
    required this.strings,
  });

  final ReturnTripDto returnTrip;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: TerraViaTheme.glassCard(radius: 20),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: TerraViaColors.infoBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.keyboard_return_rounded,
              color: TerraViaColors.infoText,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.returnTripTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  '${strings.mobilityLabel(returnTrip.mode)} · ${returnTrip.departureTime}${returnTrip.lastDepartureTime != null ? ' (último ${returnTrip.lastDepartureTime})' : ''}',
                  style: const TextStyle(
                    fontSize: 12,
                    color: TerraViaColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          Text(
            CentavosFormatter.formatBs(returnTrip.costCentavos),
            style: const TextStyle(
              fontSize: 14.5,
              fontWeight: FontWeight.w700,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}

class _ConfirmAllBottomBar extends StatelessWidget {
  const _ConfirmAllBottomBar({
    required this.stopsCount,
    required this.isConfirming,
    required this.allConfirmed,
    required this.hasPending,
    required this.strings,
    required this.onConfirmAll,
  });

  final int stopsCount;
  final bool isConfirming;
  final bool allConfirmed;
  final bool hasPending;
  final AppStrings strings;
  final VoidCallback onConfirmAll;

  @override
  Widget build(BuildContext context) {
    if (allConfirmed) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
        decoration: BoxDecoration(
          color: TerraViaColors.ecoText,
          borderRadius: BorderRadius.circular(28),
          boxShadow: TerraViaTheme.floatingShadow,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.check_circle_rounded, color: Colors.white, size: 20),
            const SizedBox(width: 8),
            Text(
              strings.allConfirmedBanner,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      );
    }

    return ElevatedButton.icon(
      onPressed: isConfirming ? null : onConfirmAll,
      style: ElevatedButton.styleFrom(
        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
        elevation: 6,
        shadowColor: TerraViaColors.obsidian.withValues(alpha: 0.25),
      ),
      icon: isConfirming
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            )
          : Icon(
              hasPending ? Icons.sync_rounded : Icons.send_to_mobile_rounded,
              size: 19,
            ),
      label: Text(
        isConfirming
            ? strings.confirmingAll
            : strings.confirmAllCta(stopsCount),
      ),
    );
  }
}

class _EmptyItineraryView extends StatelessWidget {
  const _EmptyItineraryView({
    required this.strings,
    required this.isGenerating,
    required this.onGoBuilder,
    required this.onExpressRoute,
  });

  final AppStrings strings;
  final bool isGenerating;
  final VoidCallback onGoBuilder;
  final VoidCallback onExpressRoute;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: AmbientAuraBackdrop(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Row(
                  children: [
                    CitySelectorPill(),
                    Spacer(),
                    LanguageTogglePill(),
                  ],
                ),
                const Spacer(),
                Container(
                  width: 76,
                  height: 76,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [
                        TerraViaColors.auraPeach,
                        TerraViaColors.auraLavender,
                      ],
                    ),
                    borderRadius: BorderRadius.circular(26),
                  ),
                  child: const Icon(
                    Icons.explore_rounded,
                    size: 38,
                    color: TerraViaColors.obsidian,
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  strings.emptyItineraryTitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium,
                ),
                const SizedBox(height: 8),
                Text(
                  strings.emptyItinerarySubtitle,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                const SizedBox(height: 24),
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: onGoBuilder,
                    icon: const Icon(Icons.auto_awesome_rounded, size: 19),
                    label: Text(strings.goToBuilderCta),
                  ),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: isGenerating ? null : onExpressRoute,
                    icon: const Icon(Icons.bolt_rounded, size: 19),
                    label: Text(strings.expressRouteTitle),
                  ),
                ),
                const Spacer(flex: 2),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
