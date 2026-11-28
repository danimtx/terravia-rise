import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/money/centavos_formatter.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../core/widgets/terravia_svg_icons.dart';
import '../../../core/widgets/terravia_top_controls.dart';
import '../../../models/catalog_models.dart';

/// Sleek frosted bottom sheet showing full details of an establishment,
/// capacity, verified social proof (`⭐ rating` + `👥 visits`), live flash deal,
/// nearest trufi walking distance, and 1-tap CTA to include in a route.
class PlaceDetailSheet extends StatelessWidget {
  const PlaceDetailSheet({
    super.key,
    required this.place,
    required this.strings,
    required this.onIncludeInRoute,
    this.dailyUpdate,
    this.nearestStopName,
    this.nearestLine,
  });

  final PlaceDto place;
  final AppStrings strings;
  final DailyUpdateDto? dailyUpdate;
  final String? nearestStopName;
  final TransportLineDto? nearestLine;
  final VoidCallback onIncludeInRoute;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(place.nameEs, place.nameEn);
    final desc = strings.pick(place.descriptionEs, place.descriptionEn);
    final isClosedToday = dailyUpdate != null && !dailyUpdate!.isOpenToday;
    final effectiveCap = dailyUpdate?.capacityOverride ?? place.maxCapacity;
    final hasFlashDeal = dailyUpdate != null &&
        dailyUpdate!.isOpenToday &&
        (dailyUpdate!.hasSpecialText || dailyUpdate!.isFlashOffer);
    final specialText = hasFlashDeal
        ? strings.pickNullable(dailyUpdate!.specialEs, dailyUpdate!.specialEn)
        : null;
    final effectivePrice =
        (hasFlashDeal && dailyUpdate!.priceCentavos != null)
            ? dailyUpdate!.priceCentavos!
            : place.pricePerPersonCentavos;
    final hasDiscount = hasFlashDeal &&
        dailyUpdate!.priceCentavos != null &&
        dailyUpdate!.priceCentavos! < place.pricePerPersonCentavos;

    return Container(
      decoration: TerraViaTheme.sheetSurfaceDecoration(),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).padding.bottom,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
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
            const SizedBox(height: 16),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 52,
                  height: 52,
                  decoration: BoxDecoration(
                    color: categoryAccentColor(place.category)
                        .withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(16),
                  ),
                  alignment: Alignment.center,
                  child: TerraViaSvgIcon(
                    TerraViaSvgIcons.forCategory(place.category),
                    color: categoryAccentColor(place.category),
                    size: 26,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        name,
                        style: Theme.of(context).textTheme.titleLarge,
                      ),
                      const SizedBox(height: 4),
                      Text(
                        '${strings.zoneLabel(place.zone)} · ${strings.categoryLabel(place.category)}',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 10),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      effectivePrice == 0
                          ? strings.freeLabel
                          : CentavosFormatter.formatBs(effectivePrice),
                      style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: TerraViaColors.inkPrimary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    if (hasDiscount)
                      Text(
                        strings.beforePriceLabel(
                          CentavosFormatter.formatBs(
                            place.pricePerPersonCentavos,
                          ),
                        ),
                        style: const TextStyle(
                          fontSize: 11.5,
                          color: TerraViaColors.inkTertiary,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                SoftPillBadge(
                  label: strings.scaleLabel(place.scale),
                  backgroundColor: place.isSmallProducer
                      ? TerraViaColors.ecoBg
                      : TerraViaColors.surfaceSubtle,
                  textColor: place.isSmallProducer
                      ? TerraViaColors.ecoText
                      : TerraViaColors.inkSecondary,
                  icon: place.isSmallProducer
                      ? Icons.eco_rounded
                      : Icons.apartment_rounded,
                ),
                SoftPillBadge(
                  label:
                      '${place.ratingAvg.toStringAsFixed(1)} (${place.ratingCount})',
                  backgroundColor: const Color(0xFFFFF7E6),
                  textColor: const Color(0xFFB45309),
                  icon: Icons.star_rounded,
                ),
                SoftPillBadge(
                  label: strings.confirmedVisitsCount(
                    place.confirmedVisitorsCount,
                  ),
                  backgroundColor: TerraViaColors.infoBg,
                  textColor: TerraViaColors.infoText,
                  icon: Icons.verified_user_rounded,
                ),
                if (isClosedToday)
                  SoftPillBadge(
                    label: strings.closedToday,
                    backgroundColor: TerraViaColors.dangerBg,
                    textColor: TerraViaColors.dangerText,
                    icon: Icons.block_rounded,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (hasFlashDeal) ...[
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(
                    colors: [
                      TerraViaColors.flashBgStart,
                      TerraViaColors.flashBgEnd,
                    ],
                  ),
                  borderRadius: BorderRadius.circular(18),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(
                          Icons.local_fire_department_rounded,
                          size: 16,
                          color: TerraViaColors.flashText,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          strings.todayOnFarm,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: TerraViaColors.flashText,
                          ),
                        ),
                        const Spacer(),
                        if (dailyUpdate!.availableUntil != null)
                          Text(
                            strings.availableUntilLabel(
                              dailyUpdate!.availableUntil!,
                            ),
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: TerraViaColors.flashText,
                            ),
                          ),
                      ],
                    ),
                    if (specialText != null && specialText.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        specialText,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w500,
                          color: TerraViaColors.inkPrimary,
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            Container(
              padding: const EdgeInsets.all(14),
              decoration: TerraViaTheme.glassCard(radius: 18),
              child: Column(
                children: [
                  _DetailRow(
                    icon: Icons.groups_2_rounded,
                    text: strings.maxCapacityPerTurn(effectiveCap),
                  ),
                  if (place.nearestStop != null) ...[
                    const Divider(height: 18, color: TerraViaColors.border),
                    _DetailRow(
                      icon: Icons.directions_bus_rounded,
                      text: strings.walkMinToStop(
                        place.nearestStop!.walkMin,
                        nearestStopName ??
                            (nearestLine != null
                                ? strings.pick(
                                    nearestLine!.nameEs,
                                    nearestLine!.nameEn,
                                  )
                                : place.nearestStop!.lineId),
                      ),
                    ),
                  ],
                  if (place.acceptsReservations) ...[
                    const Divider(height: 18, color: TerraViaColors.border),
                    _DetailRow(
                      icon: Icons.check_circle_outline_rounded,
                      text: strings.acceptsDirectConfirm,
                    ),
                  ],
                ],
              ),
            ),
            if (desc.isNotEmpty) ...[
              const SizedBox(height: 14),
              Text(desc, style: Theme.of(context).textTheme.bodyMedium),
            ],
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isClosedToday ? null : onIncludeInRoute,
                icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                label: Text(strings.includeInRoute),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _DetailRow extends StatelessWidget {
  const _DetailRow({required this.icon, required this.text});

  final IconData icon;
  final String text;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Icon(icon, size: 18, color: TerraViaColors.inkSecondary),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            text,
            style: const TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: TerraViaColors.inkPrimary,
            ),
          ),
        ),
      ],
    );
  }
}

/// Bottom sheet displaying rural trufi line details, fare, frequency,
/// guaranteed last return time, and roadblock/strike alerts if suspended.
class TransportLineDetailSheet extends StatelessWidget {
  const TransportLineDetailSheet({
    super.key,
    required this.line,
    required this.strings,
    this.highlightedStop,
  });

  final TransportLineDto line;
  final AppStrings strings;
  final TransportStopDto? highlightedStop;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(line.nameEs, line.nameEn);
    final statusMsg = strings.pickNullable(
      line.statusMessageEs,
      line.statusMessageEn,
    );

    return Container(
      decoration: TerraViaTheme.sheetSurfaceDecoration(),
      padding: EdgeInsets.fromLTRB(
        20,
        12,
        20,
        20 + MediaQuery.of(context).padding.bottom,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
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
          const SizedBox(height: 16),
          Row(
            children: [
              Container(
                width: 48,
                height: 48,
                decoration: BoxDecoration(
                  color: line.isSuspended
                      ? TerraViaColors.dangerBg
                      : TerraViaColors.infoBg,
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Icon(
                  Icons.directions_bus_filled_rounded,
                  color: line.isSuspended
                      ? TerraViaColors.dangerText
                      : TerraViaColors.infoText,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(context).textTheme.titleLarge),
                    if (highlightedStop != null)
                      Text(
                        '${highlightedStop!.name} · ${highlightedStop!.minutesFromOrigin} min',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                  ],
                ),
              ),
              Text(
                CentavosFormatter.formatBs(line.fareCentavos),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                  fontFeatures: [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          SoftPillBadge(
            label: line.isSuspended
                ? strings.serviceSuspended
                : strings.serviceNormal,
            backgroundColor: line.isSuspended
                ? TerraViaColors.dangerBg
                : TerraViaColors.ecoBg,
            textColor: line.isSuspended
                ? TerraViaColors.dangerText
                : TerraViaColors.ecoText,
            icon: line.isSuspended
                ? Icons.warning_amber_rounded
                : Icons.check_circle_rounded,
          ),
          if (line.isSuspended && statusMsg != null) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: TerraViaColors.dangerBg,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                '${strings.strikeAlertPrefix} $statusMsg — ${strings.noTransitLineNotice}',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: TerraViaColors.dangerText,
                ),
              ),
            ),
          ],
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.all(14),
            decoration: TerraViaTheme.glassCard(radius: 18),
            child: Column(
              children: [
                _DetailRow(
                  icon: Icons.departure_board_rounded,
                  text: '${strings.originTerminal}: ${line.originName}',
                ),
                const Divider(height: 16, color: TerraViaColors.border),
                _DetailRow(
                  icon: Icons.schedule_rounded,
                  text:
                      '${strings.everyMinutes(line.frequencyMin)} · ${line.firstDeparture} – ${line.lastDeparture}',
                ),
                const Divider(height: 16, color: TerraViaColors.border),
                _DetailRow(
                  icon: Icons.shield_rounded,
                  text:
                      '${strings.lastReturnGuaranteed}: ${line.lastReturnDeparture}',
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
