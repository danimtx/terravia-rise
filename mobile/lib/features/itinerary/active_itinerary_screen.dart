import 'dart:async';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:material_ui/material_ui.dart';
import '../../core/config/app_config.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/network/street_routing_service.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_svg_icons.dart';
import '../../core/widgets/terravia_top_controls.dart';
import '../../models/itinerary_models.dart';
import '../../models/reservation_models.dart';
import '../builder/widgets/xray_comparison_sheet.dart';
import '../explore/catalog_controller.dart';
import 'itinerary_controller.dart';
import 'widgets/assistant_message_card.dart';
import 'widgets/impact_summary_card.dart';
import 'widgets/live_route_navigator_view.dart';
import 'widgets/rating_modal_sheet.dart';
import 'widgets/replan_alert_banner.dart';
import 'widgets/subgroup_rotation_card.dart';

/// Pure deterministic GPS arrival helper that auto-advances maneuvers/stops
/// and automatically completes the route when the traveler arrives at the final stop.
class LiveRouteProgressSnapshot {
  const LiveRouteProgressSnapshot({
    required this.activeStopIndex,
    required this.activeStepIndex,
    required this.routeCompleted,
  });

  final int activeStopIndex;
  final int activeStepIndex;
  final bool routeCompleted;
}

abstract final class LiveRouteProgressHelper {
  static LiveRouteProgressSnapshot evaluatePosition({
    required LatLng userLocation,
    required List<ItineraryStopDto> stops,
    required List<RouteNavStep> steps,
    required int currentStopIndex,
    required int currentStepIndex,
    required bool currentlyCompleted,
  }) {
    if (stops.isEmpty) {
      return const LiveRouteProgressSnapshot(
        activeStopIndex: 0,
        activeStepIndex: 0,
        routeCompleted: false,
      );
    }

    var nextStepIndex = currentStepIndex;
    if (steps.isNotEmpty && nextStepIndex < steps.length - 1) {
      final distToStep = StreetRoutingService.distanceMeters(
        userLocation,
        steps[nextStepIndex].location,
      );
      if (distToStep < 35) {
        nextStepIndex += 1;
      }
    }

    var nextStopIndex = currentStopIndex.clamp(0, stops.length - 1);
    var completed = currentlyCompleted;
    final distToStop = StreetRoutingService.distanceMeters(
      userLocation,
      stops[nextStopIndex].location.toLatLng(),
    );
    if (distToStop < 60) {
      if (nextStopIndex < stops.length - 1) {
        nextStopIndex += 1;
      } else {
        completed = true;
      }
    }

    return LiveRouteProgressSnapshot(
      activeStopIndex: nextStopIndex,
      activeStepIndex: nextStepIndex,
      routeCompleted: completed,
    );
  }
}

class ActiveItineraryScreen extends ConsumerStatefulWidget {
  const ActiveItineraryScreen({super.key});

  @override
  ConsumerState<ActiveItineraryScreen> createState() =>
      _ActiveItineraryScreenState();
}

class _ActiveItineraryScreenState extends ConsumerState<ActiveItineraryScreen> {
  final MapController _mapController = MapController();
  StreamSubscription<Position>? _positionSub;

  /// 0 = Detalle y Reservas, 1 = Guía en Vivo
  int _subTabIndex = 0;

  String? _loadedRouteSignature;
  String? _trackedItineraryId;
  StreetRouteData? _streetRoute;
  bool _loadingStreetRoute = false;

  LatLng? _userLocation;
  int _activeStopIndex = 0;
  int _activeStepIndex = 0;
  bool _routeCompleted = false;
  DateTime _itineraryPendingDeadline =
      DateTime.now().toUtc().add(const Duration(minutes: 15));

  @override
  void initState() {
    super.initState();
    _startAlwaysOnGps();
  }

  @override
  void dispose() {
    _positionSub?.cancel();
    super.dispose();
  }

  /// Automatically starts live GPS tracking as soon as Mi Recorrido opens so
  /// the user's current phone location is always shown on the top map without
  /// needing any manual "enable location" button.
  Future<void> _startAlwaysOnGps() async {
    try {
      final serviceEnabled = await Geolocator.isLocationServiceEnabled();
      if (!serviceEnabled) return;

      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return;
      }

      // 1. Paint last known location right away for zero-delay visual feedback
      try {
        final lastKnown = await Geolocator.getLastKnownPosition();
        if (lastKnown != null && mounted) {
          _onNewUserPosition(LatLng(lastKnown.latitude, lastKnown.longitude));
        }
      } catch (_) {}

      // 2. Fetch fresh accurate fix
      try {
        final current = await Geolocator.getCurrentPosition(
          locationSettings: const LocationSettings(
            accuracy: LocationAccuracy.high,
            timeLimit: Duration(seconds: 10),
          ),
        );
        if (mounted) {
          _onNewUserPosition(LatLng(current.latitude, current.longitude));
        }
      } catch (_) {}

      // 3. Continuous live tracking stream
      await _positionSub?.cancel();
      _positionSub = Geolocator.getPositionStream(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          distanceFilter: 5,
        ),
      ).listen(
        (pos) => _onNewUserPosition(LatLng(pos.latitude, pos.longitude)),
        onError: (_) {},
      );
    } catch (_) {
      // Safe fallback in test or desktop environments without GPS hardware.
    }
  }

  void _onNewUserPosition(LatLng loc) {
    if (!mounted) return;
    final itinerary = ref.read(itineraryProvider).itinerary;
    final stops = itinerary?.stops ?? const <ItineraryStopDto>[];
    final steps = _streetRoute?.steps ?? const <RouteNavStep>[];

    final next = LiveRouteProgressHelper.evaluatePosition(
      userLocation: loc,
      stops: stops,
      steps: steps,
      currentStopIndex: _activeStopIndex,
      currentStepIndex: _activeStepIndex,
      currentlyCompleted: _routeCompleted,
    );

    final justAutoCompleted = !_routeCompleted && next.routeCompleted;
    setState(() {
      _userLocation = loc;
      _activeStopIndex = next.activeStopIndex;
      _activeStepIndex = next.activeStepIndex;
      _routeCompleted = next.routeCompleted;
    });

    if (justAutoCompleted && mounted) {
      final strings = ref.read(appSettingsProvider).strings;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.navRouteCompleted)),
      );
    }
  }

  void _centerMapOn(LatLng target, {double zoom = 15.0}) {
    try {
      _mapController.move(target, zoom);
    } catch (_) {}
  }

  void _ensureStreetRouteLoaded(ItineraryResponse itinerary, AppStrings strings) {
    if (_trackedItineraryId != itinerary.itineraryId) {
      _trackedItineraryId = itinerary.itineraryId;
      _activeStopIndex = 0;
      _activeStepIndex = 0;
      _routeCompleted = false;
      _itineraryPendingDeadline =
          DateTime.now().toUtc().add(const Duration(minutes: 15));
    }

    final sig =
        '${itinerary.itineraryId}:${itinerary.replanCount}:${itinerary.stops.map((s) => s.placeId).join(',')}';
    if (_loadedRouteSignature == sig) return;
    _loadedRouteSignature = sig;

    final cityCenter = ref
        .read(catalogProvider)
        .activeCity(itinerary.cityId)
        .center
        .toLatLng();

    final startPoint = itinerary.polyline.isNotEmpty
        ? itinerary.polyline.first.toLatLng()
        : cityCenter;

    final waypoints = <LatLng>[
      startPoint,
      ...itinerary.stops.map((s) => s.location.toLatLng()),
    ];
    final names = <String>[
      strings.pick('Inicio', 'Start'),
      ...itinerary.stops.map((s) => strings.pick(s.nameEs, s.nameEn)),
    ];

    if (waypoints.length < 2) return;

    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      setState(() => _loadingStreetRoute = true);
      final data = await ref
          .read(streetRoutingServiceProvider)
          .fetchRoute(waypoints, stopNames: names);
      if (!mounted || _loadedRouteSignature != sig) return;
      setState(() {
        _streetRoute = data;
        _loadingStreetRoute = false;
      });
    });
  }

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
    AppStrings strings,
  ) async {
    final ok = await ref.read(itineraryProvider.notifier).confirmAll();
    if (ok && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(strings.confirmSavedBanner)),
      );
    }
  }

  void _handleFinishRoute(BuildContext context, AppStrings strings) {
    setState(() {
      _routeCompleted = true;
      _subTabIndex = 0;
    });
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(strings.navRouteFinishedSnack)),
    );
  }

  @override
  Widget build(BuildContext context) {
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

    _ensureStreetRouteLoaded(itinerary, strings);

    final confirmedCount = itinerary.stops
        .where((s) => state.reservationForStop(s)?.status == 'confirmed')
        .length;
    final pendingCount = itinerary.stops.length - confirmedCount;

    return Scaffold(
      backgroundColor: TerraViaColors.canvas,
      body: Column(
        children: [
          // 1. Persistent shared top map (same map across both tabs + always-on user GPS dot)
          SizedBox(
            height: 248,
            child: _buildSharedTopMap(
              context: context,
              itinerary: itinerary,
              strings: strings,
            ),
          ),

          // 2. Frosted lower sheet with 50/50 split switcher right below the map
          Expanded(
            child: Container(
              decoration: TerraViaTheme.sheetSurfaceDecoration(),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                    child: Column(
                      children: [
                        Container(
                          width: 42,
                          height: 4,
                          decoration: BoxDecoration(
                            color: TerraViaColors.border,
                            borderRadius: BorderRadius.circular(999),
                          ),
                        ),
                        const SizedBox(height: 10),
                        // Full-width 50% / 50% split switcher (Detalle y Reservas | Guía en Vivo)
                        Container(
                          padding: const EdgeInsets.all(4),
                          decoration: BoxDecoration(
                            color: TerraViaColors.surfaceSubtle,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: TerraViaColors.border),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: _SubTabPill(
                                  label: strings.itineraryTabDetails,
                                  icon: Icons.receipt_long_rounded,
                                  selected: _subTabIndex == 0,
                                  onTap: () => setState(() => _subTabIndex = 0),
                                ),
                              ),
                              const SizedBox(width: 4),
                              Expanded(
                                child: _SubTabPill(
                                  label: strings.itineraryTabLiveNav,
                                  icon: Icons.navigation_rounded,
                                  selected: _subTabIndex == 1,
                                  accentRed: true,
                                  onTap: () => setState(() => _subTabIndex = 1),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),

                  Expanded(
                    child: _subTabIndex == 1
                        ? LiveRouteNavigatorView(
                            itinerary: itinerary,
                            streetRoute: _streetRoute,
                            isLoadingRoute: _loadingStreetRoute,
                            strings: strings,
                            userLocation: _userLocation,
                            activeStopIndex: _activeStopIndex,
                            activeStepIndex: _activeStepIndex,
                            routeCompleted: _routeCompleted,
                            fallbackDeadline: _itineraryPendingDeadline,
                            reservationLookup: state.reservationForStop,
                            onSelectStop: (idx) {
                              setState(() => _activeStopIndex = idx);
                              if (idx >= 0 && idx < itinerary.stops.length) {
                                _centerMapOn(
                                  itinerary.stops[idx].location.toLatLng(),
                                  zoom: 15.0,
                                );
                              }
                            },
                            onSelectStep: (stepIdx) {
                              final steps =
                                  _streetRoute?.steps ?? const <RouteNavStep>[];
                              setState(() => _activeStepIndex = stepIdx);
                              if (stepIdx >= 0 && stepIdx < steps.length) {
                                _centerMapOn(
                                  steps[stepIdx].location,
                                  zoom: 15.5,
                                );
                              }
                            },
                            onFinishRoute: () =>
                                _handleFinishRoute(context, strings),
                          )
                        : _buildDetailsAndBookingsBody(
                            context: context,
                            itinerary: itinerary,
                            state: state,
                            settings: settings,
                            strings: strings,
                            confirmedCount: confirmedCount,
                            pendingCount: pendingCount,
                          ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSharedTopMap({
    required BuildContext context,
    required ItineraryResponse itinerary,
    required AppStrings strings,
  }) {
    final streetPoints = (_streetRoute != null && _streetRoute!.points.length >= 2)
        ? _streetRoute!.points
        : (itinerary.polyline.isNotEmpty
            ? itinerary.polyline.map((p) => p.toLatLng()).toList()
            : itinerary.stops.map((s) => s.location.toLatLng()).toList());

    final mapCenter = _userLocation ??
        (streetPoints.isNotEmpty
            ? streetPoints[streetPoints.length ~/ 2]
            : const LatLng(-21.695, -64.645));

    final stops = itinerary.stops;
    final clampedStopIdx =
        stops.isEmpty ? 0 : _activeStopIndex.clamp(0, stops.length - 1);
    final steps = _streetRoute?.steps ?? const <RouteNavStep>[];
    final currentStep = steps.isNotEmpty
        ? steps[_activeStepIndex.clamp(0, steps.length - 1)]
        : null;

    return Stack(
      children: [
        FlutterMap(
          mapController: _mapController,
          options: MapOptions(
            initialCenter: mapCenter,
            initialZoom: 12.6,
            minZoom: 6,
            maxZoom: 18,
            interactionOptions: const InteractionOptions(
              flags: InteractiveFlag.pinchZoom | InteractiveFlag.drag,
            ),
          ),
          children: [
            TileLayer(
              urlTemplate: AppConfig.mapTileUrlPrimary,
              fallbackUrl: AppConfig.mapTileUrlFallback,
              subdomains: AppConfig.mapTileSubdomains,
              userAgentPackageName: AppConfig.mapUserAgentPackageName,
            ),
            if (streetPoints.length >= 2)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: streetPoints,
                    strokeWidth: 7.0,
                    color: Colors.white.withValues(alpha: 0.90),
                  ),
                  Polyline(
                    points: streetPoints,
                    strokeWidth: 4.5,
                    color: TerraViaColors.routeRed,
                  ),
                ],
              ),
            if (_userLocation != null && stops.isNotEmpty)
              PolylineLayer(
                polylines: [
                  Polyline(
                    points: [
                      _userLocation!,
                      currentStep?.location ??
                          stops[clampedStopIdx].location.toLatLng(),
                    ],
                    strokeWidth: 3.0,
                    color: const Color(0xFF2563EB).withValues(alpha: 0.72),
                    pattern: const StrokePattern.dotted(spacingFactor: 1.8),
                  ),
                ],
              ),
            MarkerLayer(
              markers: [
                for (var i = 0; i < stops.length; i++)
                  Marker(
                    point: stops[i].location.toLatLng(),
                    width: _subTabIndex == 1 && i == clampedStopIdx ? 42 : 36,
                    height: _subTabIndex == 1 && i == clampedStopIdx ? 42 : 36,
                    child: GestureDetector(
                      onTap: () {
                        setState(() => _activeStopIndex = i);
                        _centerMapOn(stops[i].location.toLatLng(), zoom: 14.8);
                      },
                      child: Container(
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _routeCompleted ||
                                  (_subTabIndex == 1 && i < clampedStopIdx)
                              ? TerraViaColors.ecoText
                              : ((_subTabIndex == 1 && i == clampedStopIdx) ||
                                      stops[i].subgroupLabel == 'B'
                                  ? TerraViaColors.routeRed
                                  : TerraViaColors.obsidian),
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: Colors.white,
                            width: 2.5,
                          ),
                          boxShadow: TerraViaTheme.floatingShadow,
                        ),
                        child: Text(
                          _routeCompleted ||
                                  (_subTabIndex == 1 && i < clampedStopIdx)
                              ? '✓'
                              : (stops[i].subgroupLabel != null
                                  ? '${stops[i].order}${stops[i].subgroupLabel}'
                                  : '${stops[i].order}'),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                  ),
                // Always-on real-time User GPS Blue/White Location Puck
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

        // Top-right language toggle
        const Positioned(
          top: 0,
          right: 14,
          child: SafeArea(
            bottom: false,
            child: Padding(
              padding: EdgeInsets.only(top: 10),
              child: LanguageTogglePill(),
            ),
          ),
        ),

        // Compact X-Ray floating button at bottom-left of shared map
        Positioned(
          left: 14,
          bottom: 12,
          child: GestureDetector(
            onTap: () => _openXRaySheet(context),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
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
                    size: 15,
                    color: Color(0xFFFCD34D),
                  ),
                  const SizedBox(width: 4),
                  Text(
                    strings.xrayButtonLabel,
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Colors.white,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),

        if (_loadingStreetRoute || _streetRoute?.isStreetSnapped == true)
          Positioned(
            right: 14,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.94),
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: TerraViaColors.border),
                boxShadow: TerraViaTheme.floatingShadow,
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: const BoxDecoration(
                      color: TerraViaColors.routeRed,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    _loadingStreetRoute
                        ? strings.navCalculatingStreets
                        : strings.navFollowingStreets,
                    style: const TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: TerraViaColors.inkPrimary,
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildDetailsAndBookingsBody({
    required BuildContext context,
    required ItineraryResponse itinerary,
    required ItineraryState state,
    required AppSettingsState settings,
    required AppStrings strings,
    required int confirmedCount,
    required int pendingCount,
  }) {
    final disruptionWarnings = itinerary.warnings
        .where((w) => w.toUpperCase().contains('TRANSPORT_DISRUPTION'))
        .toList();

    final summaryText = strings.pick(itinerary.summaryEs, itinerary.summaryEn);
    final stopBlocks = _groupStopBlocks(itinerary.stops);

    return Stack(
      children: [
        CustomScrollView(
          slivers: [
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(18, 4, 18, 160),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // Clear Booking Confirmation Progress
                    _BookingProgressBanner(
                      confirmedCount: confirmedCount,
                      totalStops: itinerary.stops.length,
                      pendingCount: pendingCount,
                      strings: strings,
                    ),

                    const SizedBox(height: 12),

                    // Status pills row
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

                      // Transport disruption warning banner
                      if (disruptionWarnings.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        Container(
                          padding: const EdgeInsets.all(13),
                          decoration: BoxDecoration(
                            color: TerraViaColors.warningBg,
                            borderRadius: BorderRadius.circular(18),
                            border: Border.all(color: const Color(0xFFF5D08A)),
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
                                  crossAxisAlignment: CrossAxisAlignment.start,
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

                      // Live Auto-Replan Alert Banner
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

                      // Conversational route assistant note (warm or soft adjustment info)
                      if (itinerary.localizedAssistantMessage(
                            settings.language.code,
                          )
                          case final assistantMsg?) ...[
                        const SizedBox(height: 12),
                        AssistantMessageCard(
                          message: assistantMsg,
                          strings: strings,
                          isAdjustment:
                              itinerary.isAssistantAdjustmentNote(assistantMsg),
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

                      // Budget Breakdown & Guarantees
                      _BudgetAndGuaranteesCard(
                        itinerary: itinerary,
                        strings: strings,
                      ),

                      const SizedBox(height: 12),

                      ImpactSummaryCard(
                        budget: itinerary.budget,
                        strings: strings,
                      ),

                      const SizedBox(height: 18),

                      // Stops timeline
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
                            fallbackDeadline: _itineraryPendingDeadline,
                            ratedReservationIds: state.ratedReservationIds,
                            onSwapStop: (stop) =>
                                _handleSwapStop(context, stop, strings),
                            onRateStop: (stop, res) =>
                                _openRatingModal(context, stop, res, strings),
                          )
                        else
                          _SingleStopCard(
                            stop: block.singleStop!,
                            totalPartySize: itinerary.partySize,
                            hasSubgroupRotation: itinerary.hasSubgroupRotation,
                            reservation:
                                state.reservationForStop(block.singleStop!),
                            fallbackDeadline: _itineraryPendingDeadline,
                            isRated:
                                state.reservationForStop(block.singleStop!) !=
                                        null &&
                                    state.ratedReservationIds.contains(
                                      state
                                          .reservationForStop(
                                            block.singleStop!,
                                          )!
                                          .reservationId,
                                    ),
                            isSwapping: state.swappingPlaceId ==
                                block.singleStop!.placeId,
                            isOffline: settings.isOffline,
                            strings: strings,
                            onSwap: () => _handleSwapStop(
                              context,
                              block.singleStop!,
                              strings,
                            ),
                            onRate: () {
                              final res =
                                  state.reservationForStop(block.singleStop!);
                              if (res != null) {
                                _openRatingModal(
                                  context,
                                  block.singleStop!,
                                  res,
                                  strings,
                                );
                              }
                            },
                          ),
                        const SizedBox(height: 12),
                      ],

                      _ReturnTripCard(
                        returnTrip: itinerary.returnTrip,
                        strings: strings,
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),

        // Sticky bottom CTA
        Positioned(
          left: 16,
          right: 16,
          bottom: 84,
          child: _ConfirmAllBottomBar(
            stopsCount: pendingCount > 0 ? pendingCount : itinerary.stops.length,
            isConfirming: state.isConfirmingAll,
            allConfirmed: state.allConfirmed,
            hasPending: state.hasPendingReservations,
            strings: strings,
            onConfirmAll: () => _handleConfirmAll(context, strings),
            onOpenLiveNav: () => setState(() => _subTabIndex = 1),
          ),
        ),
      ],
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

class _SubTabPill extends StatelessWidget {
  const _SubTabPill({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.accentRed = false,
  });

  final String label;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;
  final bool accentRed;

  @override
  Widget build(BuildContext context) {
    final activeBg =
        accentRed ? TerraViaColors.routeRed : TerraViaColors.obsidian;
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        decoration: BoxDecoration(
          color: selected ? activeBg : Colors.transparent,
          borderRadius: BorderRadius.circular(14),
          boxShadow: selected ? TerraViaTheme.cardShadow : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 16,
              color: selected ? Colors.white : TerraViaColors.inkSecondary,
            ),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: selected ? Colors.white : TerraViaColors.inkSecondary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _BookingProgressBanner extends StatelessWidget {
  const _BookingProgressBanner({
    required this.confirmedCount,
    required this.totalStops,
    required this.pendingCount,
    required this.strings,
  });

  final int confirmedCount;
  final int totalStops;
  final int pendingCount;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final allDone = totalStops > 0 && pendingCount == 0;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: TerraViaTheme.glassCard(radius: 20),
      child: Row(
        children: [
          Container(
            width: 42,
            height: 42,
            decoration: BoxDecoration(
              color: allDone ? TerraViaColors.ecoBg : TerraViaColors.warningBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Icon(
              allDone ? Icons.verified_rounded : Icons.pending_actions_rounded,
              color:
                  allDone ? TerraViaColors.ecoText : TerraViaColors.warningText,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.bookingProgressSummary(confirmedCount, totalStops),
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: TerraViaColors.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  allDone
                      ? strings.allConfirmedBanner
                      : strings.pendingConfirmSummary(pendingCount),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: allDone
                        ? TerraViaColors.ecoText
                        : TerraViaColors.warningText,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            decoration: BoxDecoration(
              color: allDone ? TerraViaColors.ecoBg : TerraViaColors.warningBg,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              '$confirmedCount/$totalStops',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: allDone
                    ? TerraViaColors.ecoText
                    : TerraViaColors.warningText,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
        ],
      ),
    );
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
    final ratio = b.limitCentavos > 0
        ? (b.totalCentavos / b.limitCentavos).clamp(0.0, 1.0)
        : 0.0;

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
    this.fallbackDeadline,
  });

  final ItineraryStopDto stop;
  final int totalPartySize;
  final bool hasSubgroupRotation;
  final ItineraryReservationSummaryDto? reservation;
  final DateTime? fallbackDeadline;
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
    final isExpired = reservation?.status == 'expired';
    final isManualRejected = reservation?.status == 'rejected' &&
        (reservation?.replacedByPlaceId == null ||
            reservation!.replacedByPlaceId!.isEmpty);
    final emphasizeSwap = isExpired || isManualRejected;
    final isAutoViewpoint =
        reservation?.reservationId.startsWith('auto-viewpoint-') ?? false;

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: TerraViaColors.surface,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(
          color: emphasizeSwap
              ? const Color(0xFFFCA5A5)
              : TerraViaColors.border,
          width: emphasizeSwap ? 1.5 : 1.0,
        ),
        boxShadow: TerraViaTheme.cardShadow,
      ),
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
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: TerraViaColors.surfaceSubtle,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '${stop.arrivalTime} – ${stop.departureTime}',
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                    color: TerraViaColors.inkPrimary,
                    fontFeatures: [FontFeature.tabularFigures()],
                  ),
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
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: TerraViaSvgIcon(
                  TerraViaSvgIcons.forCategory(stop.category),
                  color: accent,
                  size: 22,
                ),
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
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: ReservationStatusPill(
                  reservation: reservation,
                  strings: strings,
                  fallbackDeadline: fallbackDeadline,
                ),
              ),
            ],
          ),
          if (isExpired) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              decoration: BoxDecoration(
                color: TerraViaColors.dangerBg,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                strings.expiredActionHint,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: TerraViaColors.dangerText,
                  height: 1.3,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              if (emphasizeSwap)
                ElevatedButton.icon(
                  onPressed: isSwapping ? null : onSwap,
                  style: ElevatedButton.styleFrom(
                    backgroundColor: TerraViaColors.routeRed,
                    foregroundColor: Colors.white,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 9,
                    ),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  icon: isSwapping
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.swap_horiz_rounded, size: 16),
                  label: Text(
                    isOffline
                        ? strings.swapStopOfflineCta
                        : strings.swapStopCta,
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else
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
                    isOffline
                        ? strings.swapStopOfflineCta
                        : strings.swapStopCta,
                    style: const TextStyle(fontSize: 12.5),
                  ),
                ),
              if (reservation?.status == 'confirmed' && !isAutoViewpoint)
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
    required this.onOpenLiveNav,
  });

  final int stopsCount;
  final bool isConfirming;
  final bool allConfirmed;
  final bool hasPending;
  final AppStrings strings;
  final VoidCallback onConfirmAll;
  final VoidCallback onOpenLiveNav;

  @override
  Widget build(BuildContext context) {
    if (allConfirmed) {
      return GestureDetector(
        onTap: onOpenLiveNav,
        child: Container(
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
              Flexible(
                child: Text(
                  '${strings.allConfirmedBanner} · ${strings.openLiveGuideCta}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(width: 4),
              const Icon(Icons.arrow_forward_rounded, color: Colors.white, size: 17),
            ],
          ),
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
                const TerraViaSvgIcon(
                  TerraViaSvgIcons.brandMark,
                  size: 76,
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
