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

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: TerraViaTheme.glassCard(radius: 18),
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
          const SizedBox(height: 8),
          ReservationStatusPill(
            reservation: reservation,
            strings: strings,
          ),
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
                onTap: onSwap,
              ),
              if (reservation?.status == 'confirmed')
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

/// Shared traffic-light pill for live reservation confirmation status.
class ReservationStatusPill extends StatelessWidget {
  const ReservationStatusPill({
    super.key,
    required this.reservation,
    required this.strings,
  });

  final ItineraryReservationSummaryDto? reservation;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final status = reservation?.status;
    return switch (status) {
      'confirmed' => SoftPillBadge(
          label: strings.statusConfirmed,
          backgroundColor: TerraViaColors.ecoBg,
          textColor: TerraViaColors.ecoText,
          icon: Icons.check_circle_rounded,
        ),
      'pending' => SoftPillBadge(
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
      _ => SoftPillBadge(
          label: strings.statusUnbooked,
          backgroundColor: TerraViaColors.surfaceSubtle,
          textColor: TerraViaColors.inkSecondary,
          icon: Icons.schedule_rounded,
        ),
    };
  }
}

class _CompactActionButton extends StatelessWidget {
  const _CompactActionButton({
    required this.icon,
    required this.label,
    required this.onTap,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onTap;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: loading ? null : onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
        decoration: BoxDecoration(
          color: TerraViaColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: TerraViaColors.border),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (loading)
              const SizedBox(
                width: 12,
                height: 12,
                child: CircularProgressIndicator(strokeWidth: 1.8),
              )
            else
              Icon(icon, size: 13, color: TerraViaColors.inkPrimary),
            const SizedBox(width: 4),
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: TerraViaColors.inkPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
