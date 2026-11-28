import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/config/app_config.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_svg_icons.dart';
import '../../core/widgets/terravia_top_controls.dart';
import '../../models/catalog_models.dart';
import '../itinerary/itinerary_controller.dart';
import 'catalog_controller.dart';
import 'widgets/place_detail_sheet.dart';

enum ExploreFilter { all, wineries, restaurants, trufis, flash }

class ExploreMapScreen extends ConsumerStatefulWidget {
  const ExploreMapScreen({super.key});

  @override
  ConsumerState<ExploreMapScreen> createState() => _ExploreMapScreenState();
}

class _ExploreMapScreenState extends ConsumerState<ExploreMapScreen> {
  final MapController _mapController = MapController();
  ExploreFilter _filter = ExploreFilter.all;
  String? _lastCenteredCityId;

  static const List<Color> _linePalette = [
    TerraViaColors.routeEnd,
    TerraViaColors.routeStart,
    Color(0xFF0E7A4B),
    Color(0xFF7B33C8),
  ];

  void _moveCameraToCity(CityDto city) {
    if (_lastCenteredCityId == city.id) return;
    _lastCenteredCityId = city.id;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      try {
        _mapController.move(
          city.center.toLatLng(),
          city.defaultZoom.toDouble(),
        );
      } catch (_) {
        // Ignore if map isn't attached yet.
      }
    });
  }

  List<PlaceDto> _filteredPlaces(CatalogResponse catalog) {
    return catalog.places.where((place) {
      final update = catalog.dailyUpdateForPlace(place.id);
      return switch (_filter) {
        ExploreFilter.all => true,
        ExploreFilter.wineries =>
          place.category == 'winery' || place.category == 'farm',
        ExploreFilter.restaurants => place.category == 'restaurant',
        ExploreFilter.trufis => place.nearestStop != null,
        ExploreFilter.flash =>
          update != null &&
              update.isOpenToday &&
              (update.hasSpecialText || update.isFlashOffer),
      };
    }).toList();
  }

  List<PlaceDto> _recommendedPlaces(CatalogResponse catalog) {
    final candidates = _filteredPlaces(catalog)
        .where((p) => p.isSmallProducer)
        .toList();
    final list = candidates.isNotEmpty ? candidates : _filteredPlaces(catalog);

    list.sort((a, b) {
      final ua = catalog.dailyUpdateForPlace(a.id);
      final ub = catalog.dailyUpdateForPlace(b.id);
      final aOpen = (ua == null || ua.isOpenToday) ? 1 : 0;
      final bOpen = (ub == null || ub.isOpenToday) ? 1 : 0;
      if (bOpen != aOpen) return bOpen.compareTo(aOpen);
      final aFlash = (ua != null && ua.isOpenToday && (ua.hasSpecialText || ua.isFlashOffer)) ? 1 : 0;
      final bFlash = (ub != null && ub.isOpenToday && (ub.hasSpecialText || ub.isFlashOffer)) ? 1 : 0;
      if (bFlash != aFlash) return bFlash.compareTo(aFlash);
      final ratingCmp = b.ratingAvg.compareTo(a.ratingAvg);
      if (ratingCmp != 0) return ratingCmp;
      return b.confirmedVisitorsCount.compareTo(a.confirmedVisitorsCount);
    });
    return list;
  }

  List<(PlaceDto, DailyUpdateDto)> _activeFlashDeals(CatalogResponse catalog) {
    final deals = <(PlaceDto, DailyUpdateDto)>[];
    for (final update in catalog.dailyUpdates) {
      if (!update.isOpenToday) continue;
      if (!update.hasSpecialText && !update.isFlashOffer) continue;
      final place = catalog.placeById(update.placeId);
      if (place != null) {
        deals.add((place, update));
      }
    }
    return deals;
  }

  void _openPlaceSheet(PlaceDto place, CatalogResponse catalog, AppStrings strings) {
    final update = catalog.dailyUpdateForPlace(place.id);
    final nearestStop = place.nearestStop != null
        ? catalog.stopById(place.nearestStop!.stopId)
        : null;
    final nearestLine = place.nearestStop != null
        ? catalog.lineById(place.nearestStop!.lineId)
        : null;

    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => PlaceDetailSheet(
        place: place,
        strings: strings,
        dailyUpdate: update,
        nearestStopName: nearestStop?.name,
        nearestLine: nearestLine,
        onIncludeInRoute: () {
          Navigator.of(context).pop();
          final placeName = strings.pick(place.nameEs, place.nameEn);
          final intent = strings.isEs
              ? 'Quiero incluir $placeName (${strings.zoneLabel(place.zone)}) en el recorrido'
              : 'Please include $placeName (${strings.zoneLabel(place.zone)}) in the route';
          ref.read(appSettingsProvider.notifier).openBuilderWithPlaceIntent(intent);
        },
      ),
    );
  }

  void _openTransportSheet(
    TransportLineDto line,
    AppStrings strings, {
    TransportStopDto? stop,
  }) {
    showModalBottomSheet<void>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (_) => TransportLineDetailSheet(
        line: line,
        strings: strings,
        highlightedStop: stop,
      ),
    );
  }

  Future<void> _triggerExpressRoute(
    AppStrings strings, {
    String mobility = 'transit',
  }) async {
    final settings = ref.read(appSettingsProvider);
    final ok = await ref.read(itineraryProvider.notifier).generateExpressRoute(
          cityId: settings.selectedCityId,
          languageCode: settings.language.code,
          mobility: mobility,
        );
    if (!ok && mounted) {
      final err = ref.read(itineraryProvider).lastError;
      if (err?.code == 'TRANSIT_SUSPENDED') {
        _showTransitSuspendedDialog(strings, err?.message);
        return;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(strings.errorMessageForCode(err?.code, err?.message)),
        ),
      );
    }
  }

  void _showTransitSuspendedDialog(AppStrings strings, String? rawDetail) {
    final friendly = strings.errorMessageForCode('TRANSIT_SUSPENDED', rawDetail);
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        title: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              color: TerraViaColors.dangerText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                strings.serviceSuspended,
                style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        content: Text(friendly),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: Text(strings.pick('Cerrar', 'Close')),
          ),
          OutlinedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _triggerExpressRoute(strings, mobility: 'charter');
            },
            child: Text(strings.mobilityLabel('charter')),
          ),
          ElevatedButton(
            onPressed: () {
              Navigator.of(ctx).pop();
              _triggerExpressRoute(strings, mobility: 'car');
            },
            child: Text(strings.switchToCarCta),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final catalogState = ref.watch(catalogProvider);
    final itineraryState = ref.watch(itineraryProvider);
    final strings = settings.strings;
    final activeCity = catalogState.activeCity(settings.selectedCityId);
    final catalog = catalogState.catalog;

    _moveCameraToCity(activeCity);

    final places = catalog != null ? _filteredPlaces(catalog) : <PlaceDto>[];
    final recommended =
        catalog != null ? _recommendedPlaces(catalog) : <PlaceDto>[];
    final flashDeals = catalog != null
        ? _activeFlashDeals(catalog)
        : <(PlaceDto, DailyUpdateDto)>[];
    final suspendedLines = catalog?.suspendedLines ?? const <TransportLineDto>[];
    final showTransitLayer = _filter == ExploreFilter.trufis;

    return Scaffold(
      body: Stack(
        children: [
          // 1. Full interactive keyless flutter_map (Carto Voyager)
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: activeCity.center.toLatLng(),
              initialZoom: activeCity.defaultZoom.toDouble(),
              minZoom: 5,
              maxZoom: 18,
            ),
            children: [
              TileLayer(
                urlTemplate: AppConfig.mapTileUrlPrimary,
                fallbackUrl: AppConfig.mapTileUrlFallback,
                subdomains: AppConfig.mapTileSubdomains,
                userAgentPackageName: AppConfig.mapUserAgentPackageName,
              ),
              if (catalog != null && showTransitLayer)
                PolylineLayer(
                  polylines: [
                    for (var i = 0; i < catalog.transportLines.length; i++)
                      if (catalog.transportLines[i].path.length >= 2)
                        Polyline(
                          points: catalog.transportLines[i].path
                              .map((p) => p.toLatLng())
                              .toList(),
                          strokeWidth:
                              catalog.transportLines[i].isSuspended ? 4.0 : 4.2,
                          color: catalog.transportLines[i].isSuspended
                              ? TerraViaColors.dangerText.withValues(alpha: 0.78)
                              : _linePalette[i % _linePalette.length]
                                  .withValues(alpha: 0.78),
                          pattern: catalog.transportLines[i].isSuspended
                              ? const StrokePattern.dotted(spacingFactor: 2.0)
                              : const StrokePattern.solid(),
                        ),
                  ],
                ),
              if (catalog != null && showTransitLayer)
                MarkerLayer(
                  markers: [
                    for (var i = 0; i < catalog.transportLines.length; i++)
                      for (final stop in catalog.transportLines[i].stops)
                        Marker(
                          point: stop.location.toLatLng(),
                          width: 28,
                          height: 28,
                          child: GestureDetector(
                            onTap: () => _openTransportSheet(
                              catalog.transportLines[i],
                              strings,
                              stop: stop,
                            ),
                            child: Container(
                              decoration: BoxDecoration(
                                color: catalog.transportLines[i].isSuspended
                                    ? TerraViaColors.dangerBg
                                    : Colors.white,
                                shape: BoxShape.circle,
                                border: Border.all(
                                  color: catalog.transportLines[i].isSuspended
                                      ? TerraViaColors.dangerText
                                      : _linePalette[i % _linePalette.length],
                                  width: 2.2,
                                ),
                                boxShadow: TerraViaTheme.floatingShadow,
                              ),
                              child: Icon(
                                Icons.directions_bus_rounded,
                                size: 14,
                                color: catalog.transportLines[i].isSuspended
                                    ? TerraViaColors.dangerText
                                    : _linePalette[i % _linePalette.length],
                              ),
                            ),
                          ),
                        ),
                  ],
                ),
              if (catalog != null)
                MarkerLayer(
                  markers: [
                    for (final place in places)
                      _buildPlaceMarker(place, catalog, strings),
                  ],
                ),
            ],
          ),

          // 2. Floating top bar (City switcher + ES/EN + Refresh + Offline/Strike Alerts + Filter chips)
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 0),
              child: Column(
                mainAxisSize: MainAxisSize.min,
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
                        onTap: () => ref.read(catalogProvider.notifier).refresh(),
                      ),
                    ],
                  ),
                  if (settings.isOffline || catalogState.isFromCache) ...[
                    const SizedBox(height: 8),
                    OfflineStatusPill(strings: strings),
                  ],
                  if (suspendedLines.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    _StrikeAlertFloatingBanner(
                      line: suspendedLines.first,
                      extraSuspendedCount: suspendedLines.length - 1,
                      strings: strings,
                      onTap: () =>
                          _openTransportSheet(suspendedLines.first, strings),
                    ),
                  ],
                  const SizedBox(height: 10),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        _FilterChipPill(
                          label: strings.filterAll,
                          selected: _filter == ExploreFilter.all,
                          onTap: () => setState(() => _filter = ExploreFilter.all),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipPill(
                          label: strings.filterWineries,
                          icon: Icons.wine_bar_rounded,
                          selected: _filter == ExploreFilter.wineries,
                          onTap: () =>
                              setState(() => _filter = ExploreFilter.wineries),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipPill(
                          label: strings.filterRestaurants,
                          icon: Icons.restaurant_rounded,
                          selected: _filter == ExploreFilter.restaurants,
                          onTap: () => setState(
                            () => _filter = ExploreFilter.restaurants,
                          ),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipPill(
                          label: strings.filterTrufis,
                          icon: Icons.directions_bus_rounded,
                          selected: _filter == ExploreFilter.trufis,
                          onTap: () =>
                              setState(() => _filter = ExploreFilter.trufis),
                        ),
                        const SizedBox(width: 8),
                        _FilterChipPill(
                          label: strings.filterFlash,
                          icon: Icons.local_fire_department_rounded,
                          selected: _filter == ExploreFilter.flash,
                          onTap: () =>
                              setState(() => _filter = ExploreFilter.flash),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),

          // 3. Frosted Draggable Bottom Sheet (inspired by mockups: Express bar + Flash Deals + Recommended)
          DraggableScrollableSheet(
            initialChildSize: 0.42,
            minChildSize: 0.22,
            maxChildSize: 0.84,
            snap: true,
            snapSizes: const [0.22, 0.42, 0.84],
            builder: (context, scrollController) {
              return Container(
                decoration: TerraViaTheme.sheetSurfaceDecoration(),
                child: ListView(
                  controller: scrollController,
                  padding: const EdgeInsets.fromLTRB(18, 10, 18, 96),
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

                    // 1-tap Express Route quick bar (modeled after `Book a ride · 12 min` bar)
                    _ExpressRouteQuickBar(
                      strings: strings,
                      isLoading: itineraryState.isGenerating,
                      onTap: () => _triggerExpressRoute(strings),
                    ),

                    // Flash deals horizontal strip ("⚡ Hoy en la finca")
                    if (flashDeals.isNotEmpty) ...[
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          const Icon(
                            Icons.bolt_rounded,
                            size: 18,
                            color: TerraViaColors.flashText,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            strings.flashDealsTitle,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 148,
                        child: ListView.separated(
                          scrollDirection: Axis.horizontal,
                          itemCount: flashDeals.length,
                          separatorBuilder: (_, _) => const SizedBox(width: 12),
                          itemBuilder: (_, index) {
                            final (place, update) = flashDeals[index];
                            return _FlashDealCard(
                              place: place,
                              update: update,
                              strings: strings,
                              onTap: () =>
                                  _openPlaceSheet(place, catalog!, strings),
                            );
                          },
                        ),
                      ),
                    ],

                    const SizedBox(height: 18),
                    Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                strings.recommendedTitle,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                strings.recommendedSubtitle,
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                        if (catalogState.isLoading)
                          const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),

                    if (catalog == null && catalogState.isLoading)
                      const Padding(
                        padding: EdgeInsets.symmetric(vertical: 28),
                        child: Center(
                          child: CircularProgressIndicator(strokeWidth: 2.2),
                        ),
                      )
                    else if (catalog == null && catalogState.errorMessage != null)
                      _EmptyErrorCard(
                        message: catalogState.errorMessage!,
                        retryLabel: strings.retry,
                        onRetry: () =>
                            ref.read(catalogProvider.notifier).refresh(),
                      )
                    else if (recommended.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            strings.noPlacesFound,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ),
                      )
                    else
                      for (final place in recommended) ...[
                        _PlaceDiscoveryCard(
                          place: place,
                          dailyUpdate: catalog!.dailyUpdateForPlace(place.id),
                          strings: strings,
                          onTap: () {
                            _mapController.move(place.location.toLatLng(), 14.0);
                            _openPlaceSheet(place, catalog, strings);
                          },
                        ),
                        const SizedBox(height: 10),
                      ],
                  ],
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Marker _buildPlaceMarker(
    PlaceDto place,
    CatalogResponse catalog,
    AppStrings strings,
  ) {
    final update = catalog.dailyUpdateForPlace(place.id);
    final isClosed = update != null && !update.isOpenToday;
    final hasLiveFire =
        update != null && update.isOpenToday && (update.hasSpecialText || update.isFlashOffer);
    final accent = categoryAccentColor(place.category);

    return Marker(
      point: place.location.toLatLng(),
      width: 38,
      height: 42,
      child: GestureDetector(
        onTap: () => _openPlaceSheet(place, catalog, strings),
        child: Opacity(
          opacity: isClosed ? 0.45 : 1.0,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  Container(
                    width: 32,
                    height: 32,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: isClosed
                          ? Colors.white
                          : (hasLiveFire ? TerraViaColors.routeRed : Colors.white),
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: hasLiveFire
                            ? Colors.white
                            : (place.isSmallProducer
                                ? accent
                                : TerraViaColors.inkTertiary),
                        width: 2.0,
                      ),
                      boxShadow: TerraViaTheme.floatingShadow,
                    ),
                    child: TerraViaSvgIcon(
                      TerraViaSvgIcons.forCategory(place.category),
                      size: 16,
                      color: hasLiveFire ? Colors.white : accent,
                    ),
                  ),
                  if (hasLiveFire)
                    Positioned(
                      top: -3,
                      right: -3,
                      child: Container(
                        width: 11,
                        height: 11,
                        decoration: BoxDecoration(
                          color: const Color(0xFFFFA000),
                          shape: BoxShape.circle,
                          border: Border.all(color: Colors.white, width: 1.5),
                        ),
                      ),
                    ),
                ],
              ),
              Container(
                width: 5,
                height: 5,
                margin: const EdgeInsets.only(top: 2),
                decoration: BoxDecoration(
                  color: hasLiveFire ? TerraViaColors.routeRed : accent,
                  shape: BoxShape.circle,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FilterChipPill extends StatelessWidget {
  const _FilterChipPill({
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
        decoration: BoxDecoration(
          color: selected
              ? TerraViaColors.obsidian
              : Colors.white.withValues(alpha: 0.94),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: selected ? TerraViaColors.obsidian : TerraViaColors.border,
          ),
          boxShadow: TerraViaTheme.floatingShadow,
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 14,
                color: selected ? Colors.white : TerraViaColors.inkPrimary,
              ),
              const SizedBox(width: 5),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
                color: selected ? Colors.white : TerraViaColors.inkPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StrikeAlertFloatingBanner extends StatelessWidget {
  const _StrikeAlertFloatingBanner({
    required this.line,
    required this.extraSuspendedCount,
    required this.strings,
    required this.onTap,
  });

  final TransportLineDto line;
  final int extraSuspendedCount;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final msg = strings.pickNullable(line.statusMessageEs, line.statusMessageEn) ??
        strings.noTransitLineNotice;
    final extraSuffix = extraSuspendedCount > 0
        ? ' (${strings.moreSuspendedLines(extraSuspendedCount)})'
        : '';
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        decoration: BoxDecoration(
          color: TerraViaColors.dangerBg.withValues(alpha: 0.96),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: const Color(0xFFFCA5A5)),
          boxShadow: TerraViaTheme.floatingShadow,
        ),
        child: Row(
          children: [
            const Icon(
              Icons.warning_amber_rounded,
              size: 18,
              color: TerraViaColors.dangerText,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                '${strings.strikeAlertPrefix} $msg — ${strings.noTransitLineNotice}$extraSuffix',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: TerraViaColors.dangerText,
                ),
              ),
            ),
            const Icon(
              Icons.chevron_right_rounded,
              size: 18,
              color: TerraViaColors.dangerText,
            ),
          ],
        ),
      ),
    );
  }
}

class _ExpressRouteQuickBar extends StatelessWidget {
  const _ExpressRouteQuickBar({
    required this.strings,
    required this.isLoading,
    required this.onTap,
  });

  final AppStrings strings;
  final bool isLoading;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: TerraViaTheme.glassCard(radius: 22),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [TerraViaColors.auraPeach, TerraViaColors.auraSky],
              ),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(
              Icons.bolt_rounded,
              color: TerraViaColors.inkPrimary,
              size: 22,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.expressRouteTitle,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: TerraViaColors.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  strings.expressRouteSubtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    color: TerraViaColors.inkSecondary,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          ElevatedButton(
            onPressed: isLoading ? null : onTap,
            style: ElevatedButton.styleFrom(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            child: isLoading
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(Icons.play_arrow_rounded, size: 15),
                      const SizedBox(width: 2),
                      Text(
                        strings.expressRoutePill,
                        style: const TextStyle(fontSize: 12.5),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _FlashDealCard extends StatelessWidget {
  const _FlashDealCard({
    required this.place,
    required this.update,
    required this.strings,
    required this.onTap,
  });

  final PlaceDto place;
  final DailyUpdateDto update;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(place.nameEs, place.nameEn);
    final special =
        strings.pickNullable(update.specialEs, update.specialEn) ?? '';
    final effectivePrice = update.priceCentavos ?? place.pricePerPersonCentavos;
    final hasDiscount = update.priceCentavos != null &&
        update.priceCentavos! < place.pricePerPersonCentavos;
    final savedCentavos =
        hasDiscount ? (place.pricePerPersonCentavos - effectivePrice) : 0;

    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 268,
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          gradient: const LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color(0xFFFFF5EC),
              Color(0xFFFFFFFF),
            ],
          ),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: const Color(0xFFFFD8C2)),
          boxShadow: TerraViaTheme.cardShadow,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: SoftPillBadge(
                      label: update.availableUntil != null
                          ? strings.availableUntilLabel(update.availableUntil!)
                          : strings.todayOnFarm,
                      backgroundColor: TerraViaColors.flashBgStart,
                      textColor: TerraViaColors.flashText,
                      icon: Icons.local_fire_department_rounded,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      effectivePrice == 0
                          ? strings.freeLabel
                          : CentavosFormatter.formatBs(effectivePrice),
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w800,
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
                          fontSize: 10.5,
                          color: TerraViaColors.inkTertiary,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: TerraViaColors.inkPrimary,
              ),
            ),
            const SizedBox(height: 3),
            Expanded(
              child: Text(
                special.isNotEmpty
                    ? special
                    : (update.availableUntil != null
                        ? strings.flashAvailableWindow(
                            update.availableUntil!,
                            effectivePrice == 0
                                ? strings.freeLabel
                                : CentavosFormatter.formatBs(effectivePrice),
                            hasDiscount
                                ? CentavosFormatter.formatBs(
                                    place.pricePerPersonCentavos,
                                  )
                                : null,
                          )
                        : strings.zoneLabel(place.zone)),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: TerraViaColors.inkSecondary,
                  height: 1.25,
                ),
              ),
            ),
            if (hasDiscount) ...[
              const SizedBox(height: 4),
              SoftPillBadge(
                label: strings.saveAmountLabel(
                  CentavosFormatter.formatBs(savedCentavos),
                ),
                backgroundColor: TerraViaColors.ecoBg,
                textColor: TerraViaColors.ecoText,
                icon: Icons.local_offer_rounded,
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PlaceDiscoveryCard extends StatelessWidget {
  const _PlaceDiscoveryCard({
    required this.place,
    required this.strings,
    required this.onTap,
    this.dailyUpdate,
  });

  final PlaceDto place;
  final DailyUpdateDto? dailyUpdate;
  final AppStrings strings;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final name = strings.pick(place.nameEs, place.nameEn);
    final isClosed = dailyUpdate != null && !dailyUpdate!.isOpenToday;
    final hasFlash = dailyUpdate != null &&
        dailyUpdate!.isOpenToday &&
        (dailyUpdate!.hasSpecialText || dailyUpdate!.isFlashOffer);
    final specialText = hasFlash
        ? strings.pickNullable(dailyUpdate!.specialEs, dailyUpdate!.specialEn)
        : null;
    final effectivePrice =
        (hasFlash && dailyUpdate!.priceCentavos != null)
            ? dailyUpdate!.priceCentavos!
            : place.pricePerPersonCentavos;
    final hasDiscount = hasFlash &&
        dailyUpdate!.priceCentavos != null &&
        dailyUpdate!.priceCentavos! < place.pricePerPersonCentavos;
    final effectiveCap = dailyUpdate?.capacityOverride ?? place.maxCapacity;
    final accent = categoryAccentColor(place.category);

    return GestureDetector(
      onTap: onTap,
      child: Opacity(
        opacity: isClosed ? 0.55 : 1.0,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: TerraViaTheme.glassCard(radius: 20, selected: hasFlash),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.11),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: TerraViaSvgIcon(
                  TerraViaSvgIcons.forCategory(place.category),
                  color: accent,
                  size: 25,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                        color: TerraViaColors.inkPrimary,
                        letterSpacing: -0.2,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      '${strings.zoneLabel(place.zone)} · ${strings.categoryLabel(place.category)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12,
                        color: TerraViaColors.inkSecondary,
                      ),
                    ),
                    if (specialText != null && specialText.trim().isNotEmpty) ...[
                      const SizedBox(height: 5),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: TerraViaColors.flashBgStart,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.local_fire_department_rounded,
                              size: 13,
                              color: TerraViaColors.flashText,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                specialText,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: TerraViaColors.flashText,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                    const SizedBox(height: 5),
                    Row(
                      children: [
                        const Icon(
                          Icons.star_rounded,
                          size: 14,
                          color: TerraViaColors.starGold,
                        ),
                        const SizedBox(width: 3),
                        Text(
                          '${place.ratingAvg.toStringAsFixed(1)} (${place.ratingCount})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: TerraViaColors.inkPrimary,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Icon(
                          Icons.people_alt_rounded,
                          size: 13,
                          color: TerraViaColors.inkSecondary,
                        ),
                        const SizedBox(width: 3),
                        Expanded(
                          child: Text(
                            strings.confirmedVisitsCount(
                              place.confirmedVisitorsCount,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              color: TerraViaColors.inkSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 5),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          strings.maxCapacityLabel(effectiveCap),
                          style: const TextStyle(
                            fontSize: 11,
                            color: TerraViaColors.inkTertiary,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        if (place.acceptsReservations)
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(
                                Icons.verified_rounded,
                                size: 12,
                                color: TerraViaColors.ecoText,
                              ),
                              const SizedBox(width: 3),
                              Text(
                                strings.directConfirmShort,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: TerraViaColors.ecoText,
                                ),
                              ),
                            ],
                          ),
                      ],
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
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: TerraViaColors.inkPrimary,
                      fontFeatures: [FontFeature.tabularFigures()],
                    ),
                  ),
                  if (hasDiscount)
                    Text(
                      strings.beforePriceLabel(
                        CentavosFormatter.formatBs(place.pricePerPersonCentavos),
                      ),
                      style: const TextStyle(
                        fontSize: 10.5,
                        color: TerraViaColors.inkTertiary,
                        decoration: TextDecoration.lineThrough,
                      ),
                    ),
                  const SizedBox(height: 6),
                  if (isClosed)
                    SoftPillBadge(
                      label: strings.closedToday,
                      backgroundColor: TerraViaColors.dangerBg,
                      textColor: TerraViaColors.dangerText,
                    )
                  else if (hasFlash)
                    SoftPillBadge(
                      label: dailyUpdate!.availableUntil != null
                          ? strings.availableUntilLabel(
                              dailyUpdate!.availableUntil!,
                            )
                          : strings.todayOnFarm,
                      backgroundColor: TerraViaColors.flashBgStart,
                      textColor: TerraViaColors.flashText,
                      gradient: const LinearGradient(
                        colors: [
                          TerraViaColors.flashBgStart,
                          TerraViaColors.flashBgEnd,
                        ],
                      ),
                    )
                  else
                    SoftPillBadge(
                      label: strings.scaleLabel(place.scale),
                      backgroundColor: place.isSmallProducer
                          ? TerraViaColors.lavenderBg
                          : TerraViaColors.surfaceSubtle,
                      textColor: place.isSmallProducer
                          ? TerraViaColors.lavenderText
                          : TerraViaColors.inkSecondary,
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EmptyErrorCard extends StatelessWidget {
  const _EmptyErrorCard({
    required this.message,
    required this.retryLabel,
    required this.onRetry,
  });

  final String message;
  final String retryLabel;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: TerraViaTheme.glassCard(radius: 18),
      child: Column(
        children: [
          Text(
            message,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 10),
          OutlinedButton(onPressed: onRetry, child: Text(retryLabel)),
        ],
      ),
    );
  }
}
