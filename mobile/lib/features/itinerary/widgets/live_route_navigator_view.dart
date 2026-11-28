import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/network/street_routing_service.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../core/widgets/terravia_svg_icons.dart';
import '../../../models/itinerary_models.dart';
import '../../../models/reservation_models.dart';
import 'subgroup_rotation_card.dart';

/// Live turn-by-turn guidance panel rendered beneath the persistent shared map
/// and 50/50 tab switcher in `ActiveItineraryScreen`.
///
/// User GPS tracking runs automatically in `ActiveItineraryScreen`, stops and
/// steps auto-advance & auto-complete upon GPS arrival, and the primary CTA
/// lets the traveler finish the route (`Terminar recorrido`).
class LiveRouteNavigatorView extends StatelessWidget {
  const LiveRouteNavigatorView({
    super.key,
    required this.itinerary,
    required this.streetRoute,
    required this.isLoadingRoute,
    required this.strings,
    required this.userLocation,
    required this.activeStopIndex,
    required this.activeStepIndex,
    required this.routeCompleted,
    required this.reservationLookup,
    required this.onSelectStop,
    required this.onSelectStep,
    required this.onFinishRoute,
    this.fallbackDeadline,
  });

  final ItineraryResponse itinerary;
  final StreetRouteData? streetRoute;
  final bool isLoadingRoute;
  final AppStrings strings;
  final LatLng? userLocation;
  final int activeStopIndex;
  final int activeStepIndex;
  final bool routeCompleted;
  final ItineraryReservationSummaryDto? Function(ItineraryStopDto stop)
      reservationLookup;
  final void Function(int stopIndex) onSelectStop;
  final void Function(int stepIndex) onSelectStep;
  final VoidCallback onFinishRoute;
  final DateTime? fallbackDeadline;

  @override
  Widget build(BuildContext context) {
    final stops = itinerary.stops;
    if (stops.isEmpty) return const SizedBox.shrink();

    final clampedStopIdx = activeStopIndex.clamp(0, stops.length - 1);
    final activeStop = stops[clampedStopIdx];
    final activeStopName = strings.pick(activeStop.nameEs, activeStop.nameEn);
    final activeReservation = reservationLookup(activeStop);

    final routePoints =
        (streetRoute != null && streetRoute!.points.length >= 2)
            ? streetRoute!.points
            : (itinerary.polyline.length >= 2
                ? itinerary.polyline.map((p) => p.toLatLng()).toList()
                : stops.map((s) => s.location.toLatLng()).toList());

    final steps = streetRoute?.steps ?? const <RouteNavStep>[];
    final hasSteps = steps.isNotEmpty;
    final clampedStepIdx =
        hasSteps ? activeStepIndex.clamp(0, steps.length - 1) : 0;
    final currentStep = hasSteps ? steps[clampedStepIdx] : null;

    final refPoint = userLocation ??
        (routePoints.isNotEmpty
            ? routePoints.first
            : activeStop.location.toLatLng());
    final distToTargetMeters = StreetRoutingService.distanceMeters(
      refPoint,
      activeStop.location.toLatLng(),
    );
    final etaMin = (distToTargetMeters / 450.0).ceil().clamp(1, 180);

    final String primaryInstruction;
    final String stepDistanceText;
    final String maneuverSvg;

    if (currentStep != null) {
      primaryInstruction = currentStep.instruction(
        strings,
        destinationName: activeStopName,
      );
      stepDistanceText = userLocation != null
          ? _formatMeters(
              StreetRoutingService.distanceMeters(
                userLocation!,
                currentStep.location,
              ),
            )
          : currentStep.formattedDistance();
      maneuverSvg = TerraViaSvgIcons.forManeuver(
        currentStep.maneuverType,
        currentStep.modifier,
      );
    } else {
      final dir = StreetRoutingService.cardinalDirection(
        refPoint,
        activeStop.location.toLatLng(),
        strings,
      );
      primaryInstruction = strings.headDirectionToward(dir, activeStopName);
      stepDistanceText = _formatMeters(distToTargetMeters);
      maneuverSvg = TerraViaSvgIcons.turnStraight;
    }

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 110),
      children: [
        if (routeCompleted) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: TerraViaColors.ecoBg,
              borderRadius: BorderRadius.circular(20),
              border: Border.all(
                color: TerraViaColors.ecoText.withValues(alpha: 0.3),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.verified_rounded,
                  color: TerraViaColors.ecoText,
                  size: 26,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.navRouteCompleted,
                        style: const TextStyle(
                          fontSize: 14.5,
                          fontWeight: FontWeight.w800,
                          color: TerraViaColors.ecoText,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strings.navAutoCompletedSubtitle,
                        style: const TextStyle(
                          fontSize: 12,
                          color: TerraViaColors.inkPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
        ],

        // Turn-by-turn directional banner
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: TerraViaColors.obsidian,
            borderRadius: BorderRadius.circular(22),
            boxShadow: TerraViaTheme.floatingShadow,
          ),
          child: Row(
            children: [
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: TerraViaColors.routeRed,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TerraViaSvgIcon(
                  maneuverSvg,
                  size: 26,
                  color: Colors.white,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Text(
                          stepDistanceText,
                          style: const TextStyle(
                            color: Color(0xFFFFB4A2),
                            fontSize: 13,
                            fontWeight: FontWeight.w800,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                        const SizedBox(width: 8),
                        Text(
                          '· ~$etaMin min',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.72),
                            fontSize: 12,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        const Spacer(),
                        if (isLoadingRoute)
                          const SizedBox(
                            width: 12,
                            height: 12,
                            child: CircularProgressIndicator(
                              strokeWidth: 1.8,
                              color: Colors.white,
                            ),
                          )
                        else if (streetRoute?.isStreetSnapped == true)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              strings.navFollowingStreets,
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      primaryInstruction,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14.5,
                        fontWeight: FontWeight.w700,
                        height: 1.22,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Active destination card with step controls (no manual GPS button)
        Container(
          padding: const EdgeInsets.all(14),
          decoration: TerraViaTheme.glassCard(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 38,
                    height: 38,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: TerraViaColors.routeRed.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: TerraViaSvgIcon(
                      TerraViaSvgIcons.forCategory(activeStop.category),
                      size: 20,
                      color: TerraViaColors.routeRed,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${strings.navNextDestination} (${clampedStopIdx + 1}/${stops.length}) · ${activeStop.arrivalTime}–${activeStop.departureTime}',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: TerraViaColors.inkSecondary,
                          ),
                        ),
                        Text(
                          activeStopName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            color: TerraViaColors.inkPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 6),
                  ReservationStatusPill(
                    reservation: activeReservation,
                    strings: strings,
                    fallbackDeadline: fallbackDeadline,
                  ),
                ],
              ),
              if (hasSteps) ...[
                const SizedBox(height: 10),
                Row(
                  children: [
                    _MiniNavControl(
                      icon: Icons.chevron_left_rounded,
                      label: strings.navPrevStep,
                      enabled: clampedStepIdx > 0,
                      onTap: () => onSelectStep(clampedStepIdx - 1),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${clampedStepIdx + 1}/${steps.length}',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                        color: TerraViaColors.inkSecondary,
                        fontFeatures: [FontFeature.tabularFigures()],
                      ),
                    ),
                    const SizedBox(width: 8),
                    _MiniNavControl(
                      icon: Icons.chevron_right_rounded,
                      label: strings.navNextStep,
                      enabled: clampedStepIdx < steps.length - 1,
                      onTap: () => onSelectStep(clampedStepIdx + 1),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: 12),

        // Quick stop progress strip (tap any stop to focus on shared map)
        if (stops.length > 1) ...[
          Container(
            padding: const EdgeInsets.all(12),
            decoration: TerraViaTheme.glassCard(radius: 20),
            child: Column(
              children: [
                for (var i = 0; i < stops.length; i++)
                  InkWell(
                    onTap: () => onSelectStop(i),
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: routeCompleted || i < clampedStopIdx
                                  ? TerraViaColors.ecoText
                                  : (i == clampedStopIdx
                                      ? TerraViaColors.routeRed
                                      : TerraViaColors.surfaceSubtle),
                              shape: BoxShape.circle,
                            ),
                            child: Text(
                              routeCompleted || i < clampedStopIdx
                                  ? '✓'
                                  : '${stops[i].order}',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: routeCompleted || i <= clampedStopIdx
                                    ? Colors.white
                                    : TerraViaColors.inkSecondary,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              strings.pick(stops[i].nameEs, stops[i].nameEn),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: i == clampedStopIdx
                                    ? FontWeight.w700
                                    : FontWeight.w500,
                                color: TerraViaColors.inkPrimary,
                              ),
                            ),
                          ),
                          Text(
                            stops[i].arrivalTime,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: TerraViaColors.inkSecondary,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 14),
        ],

        // Primary Finish Route button (replaces "Ya llegué")
        SizedBox(
          width: double.infinity,
          child: ElevatedButton.icon(
            onPressed: onFinishRoute,
            style: ElevatedButton.styleFrom(
              backgroundColor: routeCompleted
                  ? TerraViaColors.ecoText
                  : TerraViaColors.routeRed,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(vertical: 14),
            ),
            icon: Icon(
              routeCompleted
                  ? Icons.check_circle_rounded
                  : Icons.flag_rounded,
              size: 19,
            ),
            label: Text(
              strings.navFinishRoute,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      ],
    );
  }

  static String _formatMeters(double meters) {
    if (meters < 1000) {
      final rounded = (meters / 10).round() * 10;
      return '${rounded < 10 ? 10 : rounded} m';
    }
    return '${(meters / 1000.0).toStringAsFixed(1)} km';
  }
}

class _MiniNavControl extends StatelessWidget {
  const _MiniNavControl({
    required this.icon,
    required this.label,
    required this.enabled,
    required this.onTap,
  });

  final IconData icon;
  final String label;
  final bool enabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: enabled ? onTap : null,
      child: Opacity(
        opacity: enabled ? 1.0 : 0.35,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: TerraViaColors.surfaceSubtle,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: TerraViaColors.border),
          ),
          child: Icon(icon, size: 17, color: TerraViaColors.inkPrimary),
        ),
      ),
    );
  }
}
