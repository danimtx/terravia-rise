import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../../core/config/app_config.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/network/street_routing_service.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../core/widgets/terravia_svg_icons.dart';
import '../../../models/itinerary_models.dart';
import '../../../models/reservation_models.dart';
import 'subgroup_rotation_card.dart';

/// Intuitive real-time turn-by-turn guidance view with street-following crimson-red
/// polyline (OSRM), live GPS user tracking, directional maneuver banner, and step/stop controls.
class LiveRouteNavigatorView extends StatefulWidget {
  const LiveRouteNavigatorView({
    super.key,
    required this.itinerary,
    required this.streetRoute,
    required this.isLoadingRoute,
    required this.strings,
    required this.reservationLookup,
    required this.onSwitchToDetails,
  });

  final ItineraryResponse itinerary;
  final StreetRouteData? streetRoute;
  final bool isLoadingRoute;
  final AppStrings strings;
  final ItineraryReservationSummaryDto? Function(ItineraryStopDto stop)
      reservationLookup;
  final VoidCallback onSwitchToDetails;

  @override
  State<LiveRouteNavigatorView> createState() => _LiveRouteNavigatorViewState();
}

class _LiveRouteNavigatorViewState extends State<LiveRouteNavigatorView> {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionSub;

  LatLng? _userLocation;
  bool _gpsEnabled = false;
  bool _gpsRequesting = false;
  int _activeStopIndex = 0;
  int _activeStepIndex = 0;

  @override
  void initState() {
    super.initState();
    _tryStartGpsSilently();
  }

  @override
  void didUpdateWidget(covariant LiveRouteNavigatorView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itinerary.itineraryId != widget.itinerary.itineraryId) {
      setState(() {
        _activeStopIndex = 0;
        _activeStepIndex = 0;
      });
    }
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }

  Future<void> _tryStartGpsSilently() async {
    try {
      final perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.always ||
          perm == LocationPermission.whileInUse) {
        await _startLocationStream();
      }
    } catch (_) {
      // Safe fallback in test or desktop environments without GPS hardware.
    }
  }

  Future<void> _enableGps() async {
    if (_gpsRequesting) return;
    setState(() => _gpsRequesting = true);
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) {
        if (mounted) setState(() => _gpsRequesting = false);
        return;
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.always ||
          permission == LocationPermission.whileInUse) {
        await _startLocationStream();
      }
    } catch (_) {
      // Ignore gracefully on platforms without location services.
    } finally {
      if (mounted) setState(() => _gpsRequesting = false);
    }
  }

  Future<void> _startLocationStream() async {
    await _positionSub?.cancel();
    try {
      final current = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 8),
        ),
      );
      if (mounted) {
        _onNewUserPosition(LatLng(current.latitude, current.longitude));
      }
    } catch (_) {}

    _positionSub = Geolocator.getPositionStream(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        distanceFilter: 8,
      ),
    ).listen(
      (pos) => _onNewUserPosition(LatLng(pos.latitude, pos.longitude)),
      onError: (_) {},
    );

    if (mounted) setState(() => _gpsEnabled = true);
  }

  void _onNewUserPosition(LatLng loc) {
    if (!mounted) return;
    setState(() {
      _userLocation = loc;
      _gpsEnabled = true;

      // Auto-advance step when within 35 meters of the current maneuver point
      final steps = widget.streetRoute?.steps ?? const <RouteNavStep>[];
      if (steps.isNotEmpty && _activeStepIndex < steps.length - 1) {
        final distToStep = StreetRoutingService.distanceMeters(
          loc,
          steps[_activeStepIndex].location,
        );
        if (distToStep < 35) {
          _activeStepIndex += 1;
        }
      }

      // Auto-advance target stop when within 60 meters of the active stop
      final stops = widget.itinerary.stops;
      if (_activeStopIndex < stops.length - 1) {
        final distToStop = StreetRoutingService.distanceMeters(
          loc,
          stops[_activeStopIndex].location.toLatLng(),
        );
        if (distToStop < 60) {
          _activeStopIndex += 1;
        }
      }
    });
  }

  void _centerOn(LatLng target, {double zoom = 15.0}) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    final stops = widget.itinerary.stops;
    if (stops.isEmpty) return const SizedBox.shrink();

    final clampedStopIdx = _activeStopIndex.clamp(0, stops.length - 1);
    final activeStop = stops[clampedStopIdx];
    final activeStopName = strings.pick(activeStop.nameEs, activeStop.nameEn);
    final activeReservation = widget.reservationLookup(activeStop);

    final routePoints = (widget.streetRoute != null &&
            widget.streetRoute!.points.length >= 2)
        ? widget.streetRoute!.points
        : (widget.itinerary.polyline.length >= 2
            ? widget.itinerary.polyline.map((p) => p.toLatLng()).toList()
            : stops.map((s) => s.location.toLatLng()).toList());

    final steps = widget.streetRoute?.steps ?? const <RouteNavStep>[];
    final hasSteps = steps.isNotEmpty;
    final clampedStepIdx = hasSteps ? _activeStepIndex.clamp(0, steps.length - 1) : 0;
    final currentStep = hasSteps ? steps[clampedStepIdx] : null;

    // Live distance & directional guidance
    final refPoint = _userLocation ??
        (routePoints.isNotEmpty ? routePoints.first : activeStop.location.toLatLng());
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
      stepDistanceText = _userLocation != null
          ? _formatMeters(
              StreetRoutingService.distanceMeters(
                _userLocation!,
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

    final initialCenter = _userLocation ?? activeStop.location.toLatLng();

    return Stack(
      children: [
        // 1. Full-screen live guidance OpenStreetMap with bold crimson-red road route
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: initialCenter,
            initialZoom: 13.8,
            minZoom: 6,
            maxZoom: 18,
          ),
          children: [
            TileLayer(
              urlTemplate: AppConfig.mapTileUrlPrimary,
              fallbackUrl: AppConfig.mapTileUrlFallback,
              subdomains: AppConfig.mapTileSubdomains,
              userAgentPackageName: AppConfig.mapUserAgentPackageName,
            ),
            if (routePoints.length >= 2)
              PolylineLayer(
                polylines: [
                  // White outer casing for crisp street contrast
                  Polyline(
                    points: routePoints,
                    strokeWidth: 7.5,
                    color: Colors.white.withValues(alpha: 0.92),
                  ),
                  // Vibrant crimson-red street-following route
                  Polyline(
                    points: routePoints,
                    strokeWidth: 4.8,
                    color: TerraViaColors.routeRed,
                  ),
                ],
              ),
            // Live dashed connector from user GPS to next step/stop if off-route
            if (_userLocation != null)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [
                      _userLocation!,
                      currentStep?.location ?? activeStop.location.toLatLng(),
                    ],
                    strokeWidth: 3.2,
                    color: const Color(0xFF2563EB).withValues(alpha: 0.75),
                    pattern: const StrokePattern.dotted(spacingFactor: 1.8),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                // Stop markers with highlighted active destination
                for (var i = 0; i < stops.length; i++)
                  Marker(
                    point: stops[i].location.toLatLng(),
                    width: i == clampedStopIdx ? 46 : 34,
                    height: i == clampedStopIdx ? 46 : 34,
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _activeStopIndex = i);
                        _centerOn(stops[i].location.toLatLng(), zoom: 15.0);
                      },
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 180),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: i == clampedStopIdx
                              ? TerraViaColors.routeRed
                              : (i < clampedStopIdx
                                  ? TerraViaColors.ecoText
                                  : TerraViaColors.obsidian),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: i == clampedStopIdx ? 3.2 : 2.2,
                          ),
                          boxShadow: TerraViaTheme.floatingShadow,
                        ),
                        child: Text(
                          i < clampedStopIdx ? '✓' : '${stops[i].order}',
                          style: TextStyle(
                            color: Colors.white,
                            fontSize: i == clampedStopIdx ? 14 : 11.5,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ),
                  ),
                // Real-time User GPS Blue/White Directional Puck
                if (_userLocation != null)
                  Marker(
                    point: _userLocation!,
                    width: 40,
                    height: 40,
                    child: Container(
                      decoration: BoxDecoration(
                        color: const Color(0xFF2563EB).withValues(alpha: 0.22),
                        shape: BoxShape.circle,
                      ),
                      alignment: Alignment.center,
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: const Color(0xFF2563EB),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 3),
                          boxShadow: TerraViaTheme.floatingShadow,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ),

        // 2. Top Big Turn-by-Turn Directional Banner (positioned cleanly below the 2-tab pill)
        Positioned(
          left: 14,
          right: 14,
          top: 72,
          child: SafeArea(
            bottom: false,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: TerraViaColors.obsidian.withValues(alpha: 0.96),
                borderRadius: BorderRadius.circular(22),
                boxShadow: TerraViaTheme.floatingShadow,
              ),
              child: Row(
                children: [
                  Container(
                    width: 50,
                    height: 50,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: TerraViaColors.routeRed,
                      borderRadius: BorderRadius.circular(15),
                    ),
                    child: TerraViaSvgIcon(
                      maneuverSvg,
                      size: 28,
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
                            if (widget.isLoadingRoute)
                              const SizedBox(
                                width: 12,
                                height: 12,
                                child: CircularProgressIndicator(
                                  strokeWidth: 1.8,
                                  color: Colors.white,
                                ),
                              )
                            else if (widget.streetRoute?.isStreetSnapped == true)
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
                            fontSize: 15,
                            fontWeight: FontWeight.w700,
                            height: 1.2,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        // 3. Floating GPS Recenter Button on Right
        Positioned(
          right: 14,
          bottom: 265,
          child: FloatingCircleButton(
            icon: _gpsEnabled
                ? Icons.my_location_rounded
                : Icons.location_searching_rounded,
            tooltip: strings.navCenterGps,
            badgeDot: _gpsEnabled,
            onTap: () async {
              if (_userLocation != null) {
                _centerOn(_userLocation!, zoom: 16.0);
              } else {
                await _enableGps();
                if (_userLocation != null) {
                  _centerOn(_userLocation!, zoom: 16.0);
                }
              }
            },
          ),
        ),

        // 4. Bottom Intuitive Active-Stop Guidance Deck
        Positioned(
          left: 14,
          right: 14,
          bottom: 84,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: TerraViaTheme.glassCard(radius: 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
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
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Step-by-step navigation strip + GPS toggle
                Row(
                  children: [
                    if (hasSteps) ...[
                      _MiniNavControl(
                        icon: Icons.chevron_left_rounded,
                        label: strings.navPrevStep,
                        enabled: clampedStepIdx > 0,
                        onTap: () {
                          final prev = clampedStepIdx - 1;
                          setState(() => _activeStepIndex = prev);
                          _centerOn(steps[prev].location, zoom: 15.5);
                        },
                      ),
                      const SizedBox(width: 6),
                      Text(
                        '${clampedStepIdx + 1}/${steps.length}',
                        style: const TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: TerraViaColors.inkSecondary,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                      const SizedBox(width: 6),
                      _MiniNavControl(
                        icon: Icons.chevron_right_rounded,
                        label: strings.navNextStep,
                        enabled: clampedStepIdx < steps.length - 1,
                        onTap: () {
                          final next = clampedStepIdx + 1;
                          setState(() => _activeStepIndex = next);
                          _centerOn(steps[next].location, zoom: 15.5);
                        },
                      ),
                    ],
                    const Spacer(),
                    GestureDetector(
                      onTap: _gpsRequesting ? null : _enableGps,
                      child: SoftPillBadge(
                        label: _gpsEnabled ? strings.navGpsActive : strings.navGpsOff,
                        backgroundColor: _gpsEnabled
                            ? TerraViaColors.ecoBg
                            : TerraViaColors.infoBg,
                        textColor: _gpsEnabled
                            ? TerraViaColors.ecoText
                            : TerraViaColors.infoText,
                        icon: _gpsEnabled
                            ? Icons.gps_fixed_rounded
                            : Icons.gps_not_fixed_rounded,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),

                // Advance to next stop button
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: () {
                      if (clampedStopIdx < stops.length - 1) {
                        final nextStopIdx = clampedStopIdx + 1;
                        setState(() => _activeStopIndex = nextStopIdx);
                        _centerOn(
                          stops[nextStopIdx].location.toLatLng(),
                          zoom: 14.5,
                        );
                      } else {
                        widget.onSwitchToDetails();
                      }
                    },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: clampedStopIdx < stops.length - 1
                          ? TerraViaColors.routeRed
                          : TerraViaColors.ecoText,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                    ),
                    icon: Icon(
                      clampedStopIdx < stops.length - 1
                          ? Icons.navigation_rounded
                          : Icons.check_circle_rounded,
                      size: 18,
                    ),
                    label: Text(
                      clampedStopIdx < stops.length - 1
                          ? strings.navArrivedStop
                          : strings.navRouteCompleted,
                      style: const TextStyle(fontSize: 13.5),
                    ),
                  ),
                ),
              ],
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
