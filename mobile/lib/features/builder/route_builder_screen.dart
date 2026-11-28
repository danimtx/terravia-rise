import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_svg_icons.dart';
import '../../core/widgets/terravia_top_controls.dart';
import '../../models/itinerary_models.dart';
import '../itinerary/itinerary_controller.dart';

/// Pure scheduling helper for date-aware start/end time slots (08:00 to 20:00).
/// Exposed for unit testing and reuse.
abstract final class RouteScheduleHelper {
  static const int minStartMinutes = 8 * 60; // 08:00 (8:00 AM)
  static const int maxStartMinutes = 18 * 60; // 18:00 (6:00 PM, leaves 2h min)
  static const int maxEndMinutes = 20 * 60; // 20:00 (8:00 PM max)
  static const int minWindowMinutes = 120; // 2 hours

  /// All 30-minute candidate start times from 08:00 to 18:00 (so end <= 20:00).
  static List<String> availableStartTimes({
    required DateTime selectedDate,
    required DateTime now,
  }) {
    final isToday = isSameDay(selectedDate, now);
    int minAllowed = minStartMinutes;
    if (isToday) {
      final nowMinutes = now.hour * 60 + now.minute;
      // Round up strictly past current time to next 30-min slot (e.g. 15:01 -> 15:30, 15:00 -> 15:00).
      final roundedUp = ((nowMinutes + 29) ~/ 30) * 30;
      if (roundedUp > minAllowed) {
        minAllowed = roundedUp;
      }
    }

    final result = <String>[];
    for (var m = minAllowed; m <= maxStartMinutes; m += 30) {
      if (m + minWindowMinutes <= maxEndMinutes) {
        result.add(formatMinutes(m));
      }
    }
    return result;
  }

  /// Valid end times strictly >= startTime + 120 min up to 20:00 (8:00 PM).
  static List<String> availableEndTimes(String startHhMm) {
    final startMin = parseMinutes(startHhMm);
    final firstEnd = startMin + minWindowMinutes;
    final result = <String>[];
    for (var m = firstEnd; m <= maxEndMinutes; m += 30) {
      result.add(formatMinutes(m));
    }
    return result;
  }

  /// Formats `HH:mm` into clear 12-hour display (e.g. `20:00` -> `8:00 PM`).
  static String formatDisplayTime(String hhmm) {
    final total = parseMinutes(hhmm);
    final hour24 = total ~/ 60;
    final min = (total % 60).toString().padLeft(2, '0');
    final suffix = hour24 >= 12 ? 'PM' : 'AM';
    final hour12 = hour24 == 0 ? 12 : (hour24 > 12 ? hour24 - 12 : hour24);
    return '$hour12:$min $suffix';
  }

  /// Formats elapsed trip window between `startHhMm` and `endHhMm` (e.g. `5h 30m`).
  static String formatWindowDuration(String startHhMm, String endHhMm) {
    final diff = (parseMinutes(endHhMm) - parseMinutes(startHhMm)).clamp(0, 24 * 60);
    final hours = diff ~/ 60;
    final mins = diff % 60;
    if (mins == 0) return '${hours}h';
    return '${hours}h ${mins}m';
  }

  /// Maps all 9 separate Bolivian UI departments to the deployed backend enum safely.
  static String toBackendOriginRegion(String uiDepartment) => switch (uiDepartment) {
        'oruro' || 'potosi' => 'oruro_potosi',
        'beni' || 'pando' => 'beni_pando',
        _ => uiDepartment,
      };

  /// Maps UI mobility (`transit` | `car`) + `partySize` (`1..15`) to backend-accepted mobility.
  static String toBackendMobility({
    required String uiMobility,
    required int partySize,
  }) {
    if (uiMobility == 'transit' && partySize > 8) return 'charter';
    if (uiMobility == 'car' && partySize > 10) return 'charter';
    return uiMobility;
  }

  static bool isSameDay(DateTime a, DateTime b) =>
      a.year == b.year && a.month == b.month && a.day == b.day;

  static int parseMinutes(String hhmm) {
    final parts = hhmm.split(':');
    if (parts.length < 2) return 10 * 60;
    return (int.tryParse(parts[0]) ?? 10) * 60 + (int.tryParse(parts[1]) ?? 0);
  }

  static String formatMinutes(int totalMinutes) {
    final clamped = totalMinutes.clamp(0, maxEndMinutes);
    final h = (clamped ~/ 60).toString().padLeft(2, '0');
    final m = (clamped % 60).toString().padLeft(2, '0');
    return '$h:$m';
  }

  static String formatIsoDate(DateTime d) =>
      '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
}

class RouteBuilderScreen extends ConsumerStatefulWidget {
  const RouteBuilderScreen({super.key});

  @override
  ConsumerState<RouteBuilderScreen> createState() => _RouteBuilderScreenState();
}

class _RouteBuilderScreenState extends ConsumerState<RouteBuilderScreen> {
  static const int _maxPartySize = 15;
  static const List<int> _quickPartySizes = [2, 4, 6, 10, 15];

  /// All 9 Bolivian departments individually + international.
  static const List<String> _departments = [
    'tarija',
    'santa_cruz',
    'la_paz',
    'cochabamba',
    'chuquisaca',
    'oruro',
    'potosi',
    'beni',
    'pando',
    'international',
  ];

  int _partySize = 2;
  String _originDepartment = 'tarija';
  String _mobility = 'transit'; // Only 'transit' or 'car' in UI
  int _budgetBs = 240;

  late DateTime _selectedDate;
  late String _startTime;
  late String _endTime;
  bool _shiftedToTomorrowAutomatically = false;

  final TextEditingController _intentController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _initializeDateAndSchedule();
  }

  void _initializeDateAndSchedule() {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final todayStarts = RouteScheduleHelper.availableStartTimes(
      selectedDate: today,
      now: now,
    );

    if (todayStarts.isEmpty) {
      _selectedDate = today.add(const Duration(days: 1));
      _shiftedToTomorrowAutomatically = true;
      final tomorrowStarts = RouteScheduleHelper.availableStartTimes(
        selectedDate: _selectedDate,
        now: now,
      );
      _startTime = tomorrowStarts.contains('10:00')
          ? '10:00'
          : tomorrowStarts.first;
    } else {
      _selectedDate = today;
      _shiftedToTomorrowAutomatically = false;
      _startTime = todayStarts.contains('10:00') ? '10:00' : todayStarts.first;
    }

    final ends = RouteScheduleHelper.availableEndTimes(_startTime);
    _endTime = ends.contains('17:30')
        ? '17:30'
        : (ends.length > 4 ? ends[4] : ends.last);
  }

  @override
  void dispose() {
    _intentController.dispose();
    super.dispose();
  }

  int get _minBudgetBs => (_partySize * 50).clamp(50, 1500);
  int get _maxBudgetBs {
    if (_partySize <= 4) return 1000;
    if (_partySize <= 10) return 3000;
    return 5000;
  }

  bool get _needsGroupUnitCoordination =>
      (_mobility == 'transit' && _partySize > 8) ||
      (_mobility == 'car' && _partySize > 10);

  void _selectDate(DateTime date) {
    final now = DateTime.now();
    final cleanDate = DateTime(date.year, date.month, date.day);
    final starts = RouteScheduleHelper.availableStartTimes(
      selectedDate: cleanDate,
      now: now,
    );
    if (starts.isEmpty) {
      final tomorrow = DateTime(now.year, now.month, now.day).add(
        const Duration(days: 1),
      );
      final tomorrowStarts = RouteScheduleHelper.availableStartTimes(
        selectedDate: tomorrow,
        now: now,
      );
      final nextStart = tomorrowStarts.contains('10:00')
          ? '10:00'
          : tomorrowStarts.first;
      final nextEnds = RouteScheduleHelper.availableEndTimes(nextStart);
      setState(() {
        _selectedDate = tomorrow;
        _shiftedToTomorrowAutomatically = true;
        _startTime = nextStart;
        _endTime = nextEnds.contains('17:30') ? '17:30' : nextEnds.last;
      });
      return;
    }

    final nextStart = starts.contains(_startTime) ? _startTime : starts.first;
    final nextEnds = RouteScheduleHelper.availableEndTimes(nextStart);
    final nextEnd = nextEnds.contains(_endTime)
        ? _endTime
        : (nextEnds.length > 4 ? nextEnds[4] : nextEnds.last);

    setState(() {
      _selectedDate = cleanDate;
      _shiftedToTomorrowAutomatically = false;
      _startTime = nextStart;
      _endTime = nextEnd;
    });
  }

  Future<void> _openDatePicker() async {
    final now = DateTime.now();
    final firstDate = DateTime(now.year, now.month, now.day);
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate.isBefore(firstDate) ? firstDate : _selectedDate,
      firstDate: firstDate,
      lastDate: firstDate.add(const Duration(days: 180)),
    );
    if (picked != null) {
      _selectDate(picked);
    }
  }

  void _updatePartySize(int nextSize) {
    final clamped = nextSize.clamp(1, _maxPartySize);
    setState(() {
      _partySize = clamped;
      _budgetBs = _budgetBs.clamp(_minBudgetBs, _maxBudgetBs);
    });
  }

  Future<void> _submit({String? overrideBackendMobility}) async {
    final settings = ref.read(appSettingsProvider);
    final strings = settings.strings;

    final now = DateTime.now();
    final validStarts = RouteScheduleHelper.availableStartTimes(
      selectedDate: _selectedDate,
      now: now,
    );
    final effectiveStart = validStarts.contains(_startTime)
        ? _startTime
        : (validStarts.isNotEmpty ? validStarts.first : _startTime);
    final validEnds = RouteScheduleHelper.availableEndTimes(effectiveStart);
    final effectiveEnd = validEnds.contains(_endTime)
        ? _endTime
        : (validEnds.isNotEmpty ? validEnds.last : _endTime);

    final backendMobility = overrideBackendMobility ??
        RouteScheduleHelper.toBackendMobility(
          uiMobility: _mobility,
          partySize: _partySize,
        );

    final request = RouteRequest(
      cityId: settings.selectedCityId,
      date: RouteScheduleHelper.formatIsoDate(_selectedDate),
      startTime: effectiveStart,
      endTime: effectiveEnd,
      budgetCentavos: _budgetBs * 100,
      partySize: _partySize,
      groupType: _partySize <= 6 ? 'independent' : 'delegation',
      originRegion: RouteScheduleHelper.toBackendOriginRegion(_originDepartment),
      mobility: backendMobility,
      intent: _intentController.text.trim(),
      language: settings.language.code,
    );

    final ok = await ref.read(itineraryProvider.notifier).generateAiRoute(request);
    if (!ok && mounted) {
      final err = ref.read(itineraryProvider).lastError;
      if (err != null) {
        _showActionableError(err.code, err.message, strings);
      }
    }
  }

  void _showActionableError(String? code, String? rawDetail, AppStrings strings) {
    final friendly = strings.errorMessageForCode(code, rawDetail);

    if (code == 'TRANSIT_SUSPENDED') {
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
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                setState(() => _mobility = 'car');
                final fallbackMobility = RouteScheduleHelper.toBackendMobility(
                  uiMobility: 'car',
                  partySize: _partySize,
                );
                _submit(overrideBackendMobility: fallbackMobility);
              },
              child: Text(strings.switchToCarCta),
            ),
          ],
        ),
      );
      return;
    }

    if (code == 'TRANSIT_GROUP_TOO_LARGE' || code == 'CAR_GROUP_TOO_LARGE') {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          duration: const Duration(seconds: 6),
          content: Text(friendly),
          action: SnackBarAction(
            label: strings.switchToCharterCta,
            textColor: TerraViaColors.auraPeach,
            onPressed: () => _submit(overrideBackendMobility: 'charter'),
          ),
        ),
      );
      return;
    }

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: Text(friendly),
      ),
    );
  }

  String _formatDateLabel(DateTime d, AppStrings strings) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    if (RouteScheduleHelper.isSameDay(d, today)) return strings.todayLabel;
    if (RouteScheduleHelper.isSameDay(d, tomorrow)) return strings.tomorrowLabel;
    final day = d.day.toString().padLeft(2, '0');
    final month = d.month.toString().padLeft(2, '0');
    return '$day/$month/${d.year}';
  }

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final itineraryState = ref.watch(itineraryProvider);
    final strings = settings.strings;

    if (settings.builderPrefillIntent != null) {
      final prefill = settings.builderPrefillIntent!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _intentController.text = prefill;
        ref.read(appSettingsProvider.notifier).consumeBuilderPrefillIntent();
      });
    }

    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final tomorrow = today.add(const Duration(days: 1));
    final isTodaySelected = RouteScheduleHelper.isSameDay(_selectedDate, today);
    final isTomorrowSelected =
        RouteScheduleHelper.isSameDay(_selectedDate, tomorrow);

    final startOptions = RouteScheduleHelper.availableStartTimes(
      selectedDate: _selectedDate,
      now: now,
    );
    final effectiveStart = startOptions.contains(_startTime)
        ? _startTime
        : (startOptions.isNotEmpty ? startOptions.first : '09:00');
    final endOptions = RouteScheduleHelper.availableEndTimes(effectiveStart);
    final effectiveEnd = endOptions.contains(_endTime)
        ? _endTime
        : (endOptions.isNotEmpty ? endOptions.last : '17:30');

    final perPersonCentavos = (_budgetBs * 100) ~/ _partySize;

    return Scaffold(
      body: AmbientAuraBackdrop(
        child: SafeArea(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(18, 12, 18, 110),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top controls row
                const Row(
                  children: [
                    CitySelectorPill(),
                    Spacer(),
                    LanguageTogglePill(),
                  ],
                ),
                if (settings.isOffline) ...[
                  const SizedBox(height: 10),
                  OfflineStatusPill(strings: strings),
                ],
                const SizedBox(height: 18),

                // Hero Header with bespoke TerraVia emblem
                Row(
                  children: [
                    const TerraViaSvgIcon(
                      TerraViaSvgIcons.brandMark,
                      size: 40,
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            strings.builderTitle,
                            style: Theme.of(context).textTheme.headlineMedium,
                          ),
                          Text(
                            strings.builderSubtitle,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 18),

                // Card 1: Party Size (standardized max 15, quick chips 2 / 4 / 6 / 10 / 15)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TerraViaTheme.glassCard(radius: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.groupProfileLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (final size in _quickPartySizes)
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: GestureDetector(
                                  onTap: () => _updatePartySize(size),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 9,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _partySize == size
                                          ? TerraViaColors.obsidian
                                          : TerraViaColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    alignment: Alignment.center,
                                    child: Text(
                                      '$size',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: _partySize == size
                                            ? Colors.white
                                            : TerraViaColors.inkPrimary,
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Text(
                            strings.peopleCountLabel(_partySize),
                            style: const TextStyle(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
                          _StepperBtn(
                            icon: Icons.remove_rounded,
                            onTap: _partySize > 1
                                ? () => _updatePartySize(_partySize - 1)
                                : null,
                          ),
                          const SizedBox(width: 8),
                          _StepperBtn(
                            icon: Icons.add_rounded,
                            onTap: _partySize < _maxPartySize
                                ? () => _updatePartySize(_partySize + 1)
                                : null,
                          ),
                        ],
                      ),
                      Slider(
                        value: _partySize.toDouble(),
                        min: 1,
                        max: _maxPartySize.toDouble(),
                        divisions: _maxPartySize - 1,
                        onChanged: (v) => _updatePartySize(v.round()),
                      ),
                      if (_needsGroupUnitCoordination)
                        Container(
                          margin: const EdgeInsets.only(top: 6),
                          padding: const EdgeInsets.all(11),
                          decoration: BoxDecoration(
                            color: TerraViaColors.infoBg,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Icon(
                                Icons.info_outline_rounded,
                                size: 17,
                                color: TerraViaColors.infoText,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  strings.autoCharterNote,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    color: TerraViaColors.infoText,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Card 2: Department (all 9 separated!) + Budget
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TerraViaTheme.glassCard(radius: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.originQuestion,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      DropdownButtonFormField<String>(
                        key: ValueKey('origin_$_originDepartment'),
                        initialValue: _originDepartment,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                        ),
                        items: [
                          for (final dept in _departments)
                            DropdownMenuItem(
                              value: dept,
                              child: Text(strings.originRegionLabel(dept)),
                            ),
                        ],
                        onChanged: (val) {
                          if (val != null) {
                            setState(() => _originDepartment = val);
                          }
                        },
                      ),
                      const SizedBox(height: 18),
                      Row(
                        children: [
                          Text(
                            strings.budgetTotalLabel,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          Text(
                            CentavosFormatter.formatBs(_budgetBs * 100),
                            style: const TextStyle(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 2),
                      Text(
                        strings.perPersonEquivalent(
                          CentavosFormatter.formatBs(perPersonCentavos),
                        ),
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                      Slider(
                        value: _budgetBs
                            .clamp(_minBudgetBs, _maxBudgetBs)
                            .toDouble(),
                        min: _minBudgetBs.toDouble(),
                        max: _maxBudgetBs.toDouble(),
                        divisions: ((_maxBudgetBs - _minBudgetBs) ~/ 25)
                            .clamp(10, 160),
                        onChanged: (v) {
                          final rounded = ((v / 25).round() * 25)
                              .clamp(_minBudgetBs, _maxBudgetBs);
                          setState(() => _budgetBs = rounded);
                        },
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Card 3: Date + Smart Time Window + 2 Mobility Options ONLY
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TerraViaTheme.glassCard(radius: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Text(
                            strings.scheduleLabel,
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const Spacer(),
                          SoftPillBadge(
                            label: RouteScheduleHelper.formatWindowDuration(
                              effectiveStart,
                              effectiveEnd,
                            ),
                            backgroundColor: TerraViaColors.surfaceSubtle,
                            textColor: TerraViaColors.inkPrimary,
                            icon: Icons.schedule_rounded,
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),

                      // Date chips: Hoy | Mañana | Otra fecha
                      Row(
                        children: [
                          Expanded(
                            child: _DateChip(
                              label: strings.todayLabel,
                              selected: isTodaySelected,
                              onTap: () => _selectDate(today),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DateChip(
                              label: strings.tomorrowLabel,
                              selected: isTomorrowSelected,
                              onTap: () => _selectDate(tomorrow),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: _DateChip(
                              label: (!isTodaySelected && !isTomorrowSelected)
                                  ? _formatDateLabel(_selectedDate, strings)
                                  : strings.pickDateLabel,
                              icon: Icons.calendar_today_rounded,
                              selected:
                                  !isTodaySelected && !isTomorrowSelected,
                              onTap: _openDatePicker,
                            ),
                          ),
                        ],
                      ),
                      if (isTodaySelected || _shiftedToTomorrowAutomatically) ...[
                        const SizedBox(height: 8),
                        Text(
                          _shiftedToTomorrowAutomatically
                              ? strings.tooLateTodayNotice
                              : strings.todayMinTimeNotice,
                          style: const TextStyle(
                            fontSize: 11.5,
                            color: TerraViaColors.inkSecondary,
                          ),
                        ),
                      ],
                      const SizedBox(height: 12),

                      // Dynamic Start & End Time dropdowns (up to 8:00 PM max)
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('start_${effectiveStart}_${startOptions.length}'),
                              initialValue: effectiveStart,
                              menuMaxHeight: 280,
                              decoration: InputDecoration(
                                labelText: strings.startLabel,
                              ),
                              items: [
                                for (final t in startOptions)
                                  DropdownMenuItem(
                                    value: t,
                                    child: Text(
                                      RouteScheduleHelper.formatDisplayTime(t),
                                    ),
                                  ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  final nextEnds =
                                      RouteScheduleHelper.availableEndTimes(val);
                                  setState(() {
                                    _startTime = val;
                                    if (!nextEnds.contains(_endTime)) {
                                      _endTime = nextEnds.length > 4
                                          ? nextEnds[4]
                                          : nextEnds.last;
                                    }
                                  });
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('end_${effectiveEnd}_${endOptions.length}'),
                              initialValue: effectiveEnd,
                              menuMaxHeight: 280,
                              decoration: InputDecoration(
                                labelText: strings.endLabel,
                              ),
                              items: [
                                for (final t in endOptions)
                                  DropdownMenuItem(
                                    value: t,
                                    child: Text(
                                      RouteScheduleHelper.formatDisplayTime(t),
                                    ),
                                  ),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _endTime = val);
                                }
                              },
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 18),

                      // Mobility: ONLY Public Transport & Taxi / Own Car
                      Text(
                        strings.mobilitySectionLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      for (final mode in ['transit', 'car']) ...[
                        _MobilityOptionCard(
                          mode: mode,
                          selected: _mobility == mode,
                          title: strings.mobilityLabel(mode),
                          subtitle: strings.mobilitySubtitle(mode),
                          onTap: () => setState(() => _mobility = mode),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Natural language intent prompt (kept clean & intact!)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TerraViaTheme.glassCard(radius: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.intentLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: _intentController,
                        maxLength: 240,
                        maxLines: 2,
                        decoration: InputDecoration(
                          hintText: strings.intentHint,
                          prefixIcon: const Padding(
                            padding: EdgeInsets.only(bottom: 20),
                            child: Icon(
                              Icons.auto_awesome_rounded,
                              size: 20,
                              color: TerraViaColors.routeRed,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 18),

                // Primary Obsidian Pill CTA
                SizedBox(
                  width: double.infinity,
                  child: ElevatedButton.icon(
                    onPressed: itineraryState.isGenerating ? null : () => _submit(),
                    icon: itineraryState.isGenerating
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2.2,
                              color: Colors.white,
                            ),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 19),
                    label: Text(
                      itineraryState.isGenerating
                          ? strings.generatingRoute
                          : strings.generateRouteCta,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DateChip extends StatelessWidget {
  const _DateChip({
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
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 10),
        decoration: BoxDecoration(
          color: selected
              ? TerraViaColors.obsidian
              : TerraViaColors.surfaceSubtle,
          borderRadius: BorderRadius.circular(14),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            if (icon != null) ...[
              Icon(
                icon,
                size: 13,
                color: selected ? Colors.white : TerraViaColors.inkSecondary,
              ),
              const SizedBox(width: 5),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: selected ? Colors.white : TerraViaColors.inkPrimary,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _StepperBtn extends StatelessWidget {
  const _StepperBtn({required this.icon, this.onTap});

  final IconData icon;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: TerraViaColors.surfaceSubtle,
      shape: const CircleBorder(),
      child: InkWell(
        onTap: onTap,
        customBorder: const CircleBorder(),
        child: SizedBox(
          width: 36,
          height: 36,
          child: Icon(
            icon,
            size: 18,
            color: onTap != null
                ? TerraViaColors.inkPrimary
                : TerraViaColors.inkTertiary,
          ),
        ),
      ),
    );
  }
}

class _MobilityOptionCard extends StatelessWidget {
  const _MobilityOptionCard({
    required this.mode,
    required this.selected,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final String mode;
  final bool selected;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  String get _svg =>
      mode == 'car' ? TerraViaSvgIcons.car : TerraViaSvgIcons.transit;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 160),
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
        decoration: TerraViaTheme.glassCard(radius: 18, selected: selected),
        child: Row(
          children: [
            Container(
              width: 42,
              height: 42,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: selected
                    ? TerraViaColors.obsidian
                    : TerraViaColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(13),
              ),
              child: TerraViaSvgIcon(
                _svg,
                size: 22,
                color: selected ? Colors.white : TerraViaColors.inkPrimary,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: TerraViaColors.inkPrimary,
                    ),
                  ),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      fontSize: 12,
                      color: TerraViaColors.inkSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Icon(
              selected
                  ? Icons.radio_button_checked_rounded
                  : Icons.radio_button_off_rounded,
              size: 20,
              color: selected
                  ? TerraViaColors.obsidian
                  : TerraViaColors.inkTertiary,
            ),
          ],
        ),
      ),
    );
  }
}
