import 'dart:async';
import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/money/centavos_formatter.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../models/itinerary_models.dart';
import '../../../models/reservation_models.dart';

/// Visually groups simultaneous Subgroup A & Subgroup B stops that share the
/// same arrival window so large delegations never exceed family-winery capacity.
class SubgroupRotationCard extends StatelessWidget {
  const SubgroupRotationCard({
    super.key,
    required this.stopA,
    required this.stopB,
    required this.totalPartySize,
    required this.strings,
    required this.isOffline,
    required this.swappingPlaceId,
    required this.reservationA,
    required this.reservationB,
    required this.ratedReservationIds,
    required this.onSwapStop,
    required this.onRateStop,
    this.fallbackDeadline,
  });

  final ItineraryStopDto stopA;
  final ItineraryStopDto stopB;
  final int totalPartySize;
  final AppStrings strings;
  final bool isOffline;
  final String? swappingPlaceId;
  final ItineraryReservationSummaryDto? reservationA;
  final ItineraryReservationSummaryDto? reservationB;
  final Set<String> ratedReservationIds;
  final void Function(ItineraryStopDto stop) onSwapStop;
  final void Function(ItineraryStopDto stop, ItineraryReservationSummaryDto res)
      onRateStop;
  final DateTime? fallbackDeadline;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFF6F2FF),
            Color(0xFFFFFFFF),
          ],
        ),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: const Color(0xFFDCD0FF), width: 1.2),
        boxShadow: TerraViaTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: TerraViaColors.lavenderBg,
                  borderRadius: BorderRadius.circular(11),
                ),
                child: const Icon(
                  Icons.sync_alt_rounded,
                  size: 17,
                  color: TerraViaColors.lavenderText,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  strings.simultaneousTitle(
                    stopA.arrivalTime,
                    stopA.departureTime,
                  ),
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: TerraViaColors.inkPrimary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            strings.simultaneousSubtitle(totalPartySize),
            style: const TextStyle(
              fontSize: 12,
              color: TerraViaColors.inkSecondary,
              height: 1.32,
            ),
          ),
          const SizedBox(height: 12),
          LayoutBuilder(
            builder: (context, constraints) {
              final sideBySide = constraints.maxWidth >= 320;
              final cardA = _SubgroupUnitCard(
                label: 'A',
                accentColor: TerraViaColors.routeEnd,
                accentBg: TerraViaColors.infoBg,
                stop: stopA,
                reservation: reservationA,
                fallbackDeadline: fallbackDeadline,
                isRated: reservationA != null &&
                    ratedReservationIds.contains(reservationA!.reservationId),
                isSwapping: swappingPlaceId == stopA.placeId,
                isOffline: isOffline,
                strings: strings,
                onSwap: () => onSwapStop(stopA),
                onRate: reservationA != null
                    ? () => onRateStop(stopA, reservationA!)
                    : null,
              );
              final cardB = _SubgroupUnitCard(
                label: 'B',
                accentColor: TerraViaColors.routeStart,
                accentBg: TerraViaColors.flashBgStart,
                stop: stopB,
                reservation: reservationB,
                fallbackDeadline: fallbackDeadline,
                isRated: reservationB != null &&
                    ratedReservationIds.contains(reservationB!.reservationId),
                isSwapping: swappingPlaceId == stopB.placeId,
                isOffline: isOffline,
                strings: strings,
                onSwap: () => onSwapStop(stopB),
                onRate: reservationB != null
                    ? () => onRateStop(stopB, reservationB!)
                    : null,
              );

              if (sideBySide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: cardA),
                    const SizedBox(width: 10),
                    Expanded(child: cardB),
                  ],
                );
              }
              return Column(
                children: [
                  cardA,
                  const SizedBox(height: 10),
                  cardB,
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}

class _SubgroupUnitCard extends StatelessWidget {
  const _SubgroupUnitCard({
    required this.label,
    required this.accentColor,
    required this.accentBg,
    required this.stop,
    required this.reservation,
    required this.fallbackDeadline,
    required this.isRated,
    required this.isSwapping,
    required this.isOffline,
    required this.strings,
    required this.onSwap,
    required this.onRate,
  });

  final String label;
  final Color accentColor;
  final Color accentBg;
  final ItineraryStopDto stop;
  final ItineraryReservationSummaryDto? reservation;
  final DateTime? fallbackDeadline;
  final bool isRated;
  final bool isSwapping;
  final bool isOffline;
  final AppStrings strings;
  final VoidCallback onSwap;
  final VoidCallback? onRate;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(stop.nameEs, stop.nameEn);
    final reason = strings.pick(stop.reasonEs, stop.reasonEn);
    final isExpired = reservation?.status == 'expired';
    final isManualRejected = reservation?.status == 'rejected' &&
        (reservation?.replacedByPlaceId == null ||
            reservation!.replacedByPlaceId!.isEmpty);
    final emphasizeSwap = isExpired || isManualRejected;

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: TerraViaColors.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: emphasizeSwap
              ? const Color(0xFFFCA5A5)
              : TerraViaColors.border,
          width: emphasizeSwap ? 1.4 : 1.0,
        ),
        boxShadow: TerraViaTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SoftPillBadge(
            label: strings.subgroupHeader(label, stop.assignedPartySize),
            backgroundColor: accentBg,
            textColor: accentColor,
          ),
          const SizedBox(height: 8),
          Text(
            name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: TerraViaColors.inkPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            '${strings.maxCapacityLabel(stop.maxCapacity)} · ${CentavosFormatter.formatBs(stop.activityCostCentavos)}',
            style: const TextStyle(
              fontSize: 11.5,
              color: TerraViaColors.inkSecondary,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
          if (reason.isNotEmpty) ...[
            const SizedBox(height: 6),
            Text(
              reason,
              maxLines: 3,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 11,
                color: TerraViaColors.inkSecondary,
                height: 1.25,
              ),
            ),
          ],
          if (stop.dailySpecial != null &&
              strings.pickNullable(
                    stop.dailySpecial!.specialEs,
                    stop.dailySpecial!.specialEn,
                  ) !=
                  null) ...[
            const SizedBox(height: 6),
            SoftPillBadge(
              label: strings.formatDailySpecialBanner(
                specialText: strings.pickNullable(
                  stop.dailySpecial!.specialEs,
                  stop.dailySpecial!.specialEn,
                )!,
                priceLabel: stop.dailySpecial!.priceCentavos != null
                    ? (stop.dailySpecial!.priceCentavos == 0
                        ? strings.freeLabel
                        : CentavosFormatter.formatBs(
                            stop.dailySpecial!.priceCentavos!,
                          ))
                    : null,
                availableUntil: stop.dailySpecial!.availableUntil,
              ),
              backgroundColor: TerraViaColors.flashBgStart,
              textColor: TerraViaColors.flashText,
              icon: Icons.local_fire_department_rounded,
            ),
          ],
          const SizedBox(height: 8),
          ReservationStatusPill(
            reservation: reservation,
            strings: strings,
            fallbackDeadline: fallbackDeadline,
          ),
          if (isExpired) ...[
            const SizedBox(height: 6),
            Text(
              strings.expiredActionHint,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: TerraViaColors.dangerText,
                height: 1.25,
              ),
            ),
          ],
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              _CompactActionButton(
                icon: Icons.swap_horiz_rounded,
                label: isOffline
                    ? strings.swapStopOfflineCta
                    : strings.swapStopCta,
                loading: isSwapping,
                highlighted: emphasizeSwap,
                onTap: onSwap,
              ),
              if (reservation?.status == 'confirmed' &&
                  !(reservation?.reservationId.startsWith('auto-viewpoint-') ??
                      false))
                isRated
                    ? SoftPillBadge(
                        label: strings.visitRatedBadge,
                        backgroundColor: const Color(0xFFFFF7E6),
                        textColor: const Color(0xFFB45309),
                        icon: Icons.star_rounded,
                      )
                    : _CompactActionButton(
                        icon: Icons.star_outline_rounded,
                        label: strings.rateVisitCta,
                        onTap: onRate,
                      ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Shared traffic-light pill for live reservation confirmation status,
/// covering all 5 backend statuses (`pending`, `confirmed`, `rejected`,
/// `expired`, `cancelled`) and rendering a live `mm:ss` countdown when
/// awaiting confirmation (`pending` or unbooked `Pendiente a confirmación`).
class ReservationStatusPill extends StatelessWidget {
  const ReservationStatusPill({
    super.key,
    required this.reservation,
    required this.strings,
    this.fallbackDeadline,
  });

  final ItineraryReservationSummaryDto? reservation;
  final AppStrings strings;
  final DateTime? fallbackDeadline;

  @override
  Widget build(BuildContext context) {
    final status = reservation?.status;
    final isAutoViewpoint =
        reservation?.reservationId.startsWith('auto-viewpoint-') ?? false;
    return switch (status) {
      'confirmed' => SoftPillBadge(
          label: isAutoViewpoint
              ? strings.statusConfirmedDirect
              : strings.statusConfirmed,
          backgroundColor: TerraViaColors.ecoBg,
          textColor: TerraViaColors.ecoText,
          icon: Icons.check_circle_rounded,
        ),
      'pending' => (reservation?.expiresAt ?? fallbackDeadline) != null
          ? _PendingCountdownPill(
              expiresAt: (reservation?.expiresAt ?? fallbackDeadline)!,
              label: strings.statusPending,
            )
          : SoftPillBadge(
              label: strings.statusPending,
              backgroundColor: TerraViaColors.warningBg,
              textColor: TerraViaColors.warningText,
              icon: Icons.hourglass_top_rounded,
            ),
      'rejected' => SoftPillBadge(
          label: reservation?.replacedByPlaceId != null
              ? strings.statusRejected
              : strings.statusRejectedManual,
          backgroundColor: TerraViaColors.dangerBg,
          textColor: TerraViaColors.dangerText,
          icon: Icons.cancel_rounded,
        ),
      'expired' => SoftPillBadge(
          label: strings.statusExpired,
          backgroundColor: TerraViaColors.dangerBg,
          textColor: TerraViaColors.dangerText,
          icon: Icons.hourglass_disabled_rounded,
        ),
      _ => fallbackDeadline != null
          ? _PendingCountdownPill(
              expiresAt: fallbackDeadline!,
              label: strings.statusUnbooked,
            )
          : SoftPillBadge(
              label: strings.statusUnbooked,
              backgroundColor: TerraViaColors.warningBg,
              textColor: TerraViaColors.warningText,
              icon: Icons.hourglass_top_rounded,
            ),
    };
  }
}

class _PendingCountdownPill extends StatefulWidget {
  const _PendingCountdownPill({
    required this.expiresAt,
    required this.label,
  });

  final DateTime expiresAt;
  final String label;

  @override
  State<_PendingCountdownPill> createState() => _PendingCountdownPillState();
}

class _PendingCountdownPillState extends State<_PendingCountdownPill> {
  Timer? _timer;
  late Duration _remaining;

  @override
  void initState() {
    super.initState();
    _remaining = _computeRemaining();
    _startTimerIfNeeded();
  }

  @override
  void didUpdateWidget(covariant _PendingCountdownPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.expiresAt != widget.expiresAt) {
      _remaining = _computeRemaining();
      _timer?.cancel();
      _timer = null;
      _startTimerIfNeeded();
    }
  }

  Duration _computeRemaining() {
    final diff = widget.expiresAt.toUtc().difference(DateTime.now().toUtc());
    return diff.isNegative ? Duration.zero : diff;
  }

  void _startTimerIfNeeded() {
    if (_remaining <= Duration.zero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      final next = _computeRemaining();
      if (!mounted) return;
      setState(() => _remaining = next);
      if (next <= Duration.zero) {
        _timer?.cancel();
        _timer = null;
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  String _formatMmSs(Duration d) {
    final totalSeconds = d.inSeconds.clamp(0, 99 * 60 + 59);
    final mins = (totalSeconds ~/ 60).toString().padLeft(2, '0');
    final secs = (totalSeconds % 60).toString().padLeft(2, '0');
    return '$mins:$secs';
  }

  @override
  Widget build(BuildContext context) {
    final formatted = _formatMmSs(_remaining);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: TerraViaColors.warningBg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.hourglass_top_rounded,
            size: 13.5,
            color: TerraViaColors.warningText,
          ),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              widget.label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: TerraViaColors.warningText,
                letterSpacing: -0.1,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            decoration: BoxDecoration(
              color: TerraViaColors.warningText.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              formatted,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: TerraViaColors.warningText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.loading = false,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool loading;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bgColor =
        highlighted ? TerraViaColors.routeRed : TerraViaColors.surfaceSubtle;
    final fgColor = highlighted ? Colors.white : TerraViaColors.inkPrimary;
    final borderColor =
        highlighted ? TerraViaColors.routeRed : TerraViaColors.border;

    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: bgColor,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: borderColor),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(
                  strokeWidth: 1.8,
                  color: fgColor,
                ),
              )
            else
              Icon(icon, size: 13, color: fgColor),
            const SizedBox(width: 4),
            Text(
              label,
              style: TextStyle(
                fontSize: 11,
                fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
                color: fgColor,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
