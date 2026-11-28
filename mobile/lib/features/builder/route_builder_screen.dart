import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/i18n/app_strings.dart';
import '../../core/money/centavos_formatter.dart';
import '../../core/state/app_settings_controller.dart';
import '../../core/theme/terravia_theme.dart';
import '../../core/widgets/terravia_top_controls.dart';
import '../../models/itinerary_models.dart';
import '../itinerary/itinerary_controller.dart';

class RouteBuilderScreen extends ConsumerStatefulWidget {
  const RouteBuilderScreen({super.key});

  @override
  ConsumerState<RouteBuilderScreen> createState() => _RouteBuilderScreenState();
}

class _RouteBuilderScreenState extends ConsumerState<RouteBuilderScreen> {
  String _groupType = 'independent';
  int _partySize = 2;
  String _originRegion = 'tarija';
  String _mobility = 'transit';
  int _budgetBs = 240;
  String _startTime = '10:00';
  String _endTime = '17:30';
  bool _showAutoCharterNote = false;

  final TextEditingController _intentController = TextEditingController();

  static const List<String> _originRegions = [
    'santa_cruz',
    'la_paz',
    'tarija',
    'cochabamba',
    'chuquisaca',
    'oruro_potosi',
    'beni_pando',
    'international',
  ];

  static const List<String> _startTimeOptions = [
    '08:00',
    '09:00',
    '09:30',
    '10:00',
    '10:30',
    '11:00',
    '12:00',
    '14:00',
    '15:00',
  ];

  static const List<String> _endTimeOptions = [
    '12:30',
    '12:45',
    '13:00',
    '14:30',
    '15:30',
    '16:30',
    '17:30',
    '18:00',
    '19:00',
    '20:00',
  ];

  @override
  void dispose() {
    _intentController.dispose();
    super.dispose();
  }

  int get _minBudgetBs => (_partySize * 50).clamp(50, 3000);
  int get _maxBudgetBs {
    if (_partySize <= 4) return 1000;
    if (_partySize <= 10) return 3000;
    if (_partySize <= 25) return 7500;
    return 15000;
  }

  void _updatePartySize(int nextSize) {
    final clamped = nextSize.clamp(1, 60);
    var nextMobility = _mobility;
    var showNote = _showAutoCharterNote;
    var nextGroupType = _groupType;

    if (clamped > 8 && nextMobility == 'transit') {
      nextMobility = 'charter';
      showNote = true;
    } else if (clamped > 10 && nextMobility == 'car') {
      nextMobility = 'charter';
      showNote = true;
    } else if (clamped <= 8 && nextMobility != 'charter') {
      showNote = false;
    }

    if (clamped <= 6 && nextGroupType == 'delegation') {
      nextGroupType = 'independent';
    } else if (clamped >= 7 && nextGroupType == 'independent') {
      nextGroupType = 'delegation';
    }

    setState(() {
      _partySize = clamped;
      _mobility = nextMobility;
      _groupType = nextGroupType;
      _showAutoCharterNote = showNote;
      _budgetBs = _budgetBs.clamp(_minBudgetBs, _maxBudgetBs);
    });
  }

  void _selectGroupType(String type) {
    setState(() {
      _groupType = type;
      if (type == 'independent' && _partySize > 6) {
        _partySize = 2;
        _mobility = 'transit';
        _showAutoCharterNote = false;
        _budgetBs = 240;
      } else if (type == 'delegation' && _partySize < 7) {
        _partySize = 24;
        _mobility = 'charter';
        _showAutoCharterNote = true;
        _budgetBs = 2400;
      } else if (type == 'operator' && _partySize < 7) {
        _partySize = 15;
        _mobility = 'charter';
        _showAutoCharterNote = true;
        _budgetBs = 1800;
      }
      _budgetBs = _budgetBs.clamp(_minBudgetBs, _maxBudgetBs);
    });
  }

  void _applyDelegationPreset() {
    setState(() {
      _partySize = 24;
      _groupType = 'delegation';
      _originRegion = 'santa_cruz';
      _mobility = 'charter';
      _budgetBs = 2400;
      _startTime = '10:00';
      _endTime = '16:30';
      _showAutoCharterNote = true;
      _intentController.text =
          'Delegación universitaria interesada en viñedos familiares de vino patero y almuerzo de chancho a la cruz';
    });
  }

  void _applyCoupleTrufiPreset() {
    setState(() {
      _partySize = 2;
      _groupType = 'independent';
      _originRegion = 'la_paz';
      _mobility = 'transit';
      _budgetBs = 200;
      _startTime = '10:00';
      _endTime = '17:30';
      _showAutoCharterNote = false;
      _intentController.text =
          'Viñedo artesanal tranquilo atendido por sus dueños y comida típica cerca de parada de trufi';
    });
  }

  void _applyForeignPreset() {
    ref.read(appSettingsProvider.notifier).setLanguage(AppLanguage.en);
    setState(() {
      _partySize = 4;
      _groupType = 'independent';
      _originRegion = 'international';
      _mobility = 'transit';
      _budgetBs = 450;
      _startTime = '10:00';
      _endTime = '17:30';
      _showAutoCharterNote = false;
      _intentController.text =
          'Authentic small family winery, artisanal singani tasting and countryside view';
    });
  }

  void _applyExpressPreset(AppStrings strings) {
    setState(() {
      _partySize = 2;
      _groupType = 'independent';
      _originRegion = 'tarija';
      _mobility = 'transit';
      _budgetBs = 240;
      _startTime = '10:00';
      _endTime = '12:45';
      _showAutoCharterNote = false;
      _intentController.text = strings.isEs
          ? 'Ruta express de 2.5 horas: 1 bodega artesanal familiar y 1 comedor de comida casera cercano'
          : 'Express 2.5h trip: 1 artisanal family winery and 1 nearby homemade food kitchen';
    });
  }

  Future<void> _submit({String? overrideMobility}) async {
    final settings = ref.read(appSettingsProvider);
    final strings = settings.strings;
    final now = DateTime.now();
    final isoDate =
        '${now.year.toString().padLeft(4, '0')}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';

    final mobilityToUse = overrideMobility ?? _mobility;
    final request = RouteRequest(
      cityId: settings.selectedCityId,
      date: isoDate,
      startTime: _startTime,
      endTime: _endTime,
      budgetCentavos: _budgetBs * 100,
      partySize: _partySize,
      groupType: _groupType,
      originRegion: _originRegion,
      mobility: mobilityToUse,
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
            if (_partySize <= 10)
              OutlinedButton(
                onPressed: () {
                  Navigator.of(ctx).pop();
                  setState(() => _mobility = 'charter');
                  _submit(overrideMobility: 'charter');
                },
                child: Text(strings.mobilityLabel('charter')),
              ),
            ElevatedButton(
              onPressed: () {
                Navigator.of(ctx).pop();
                final fallbackMobility = _partySize > 10 ? 'charter' : 'car';
                setState(() => _mobility = fallbackMobility);
                _submit(overrideMobility: fallbackMobility);
              },
              child: Text(
                _partySize > 10
                    ? strings.switchToCharterCta
                    : strings.switchToCarCta,
              ),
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
            onPressed: () {
              setState(() {
                _mobility = 'charter';
                _showAutoCharterNote = true;
              });
              _submit(overrideMobility: 'charter');
            },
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

  @override
  Widget build(BuildContext context) {
    final settings = ref.watch(appSettingsProvider);
    final itineraryState = ref.watch(itineraryProvider);
    final strings = settings.strings;

    // Pick up intent handed off from Explore ("Incluir / Armar ruta aquí")
    if (settings.builderPrefillIntent != null) {
      final prefill = settings.builderPrefillIntent!;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _intentController.text = prefill;
        ref.read(appSettingsProvider.notifier).consumeBuilderPrefillIntent();
      });
    }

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
                Row(
                  children: [
                    const CitySelectorPill(),
                    const Spacer(),
                    const LanguageTogglePill(),
                  ],
                ),
                if (settings.isOffline) ...[
                  const SizedBox(height: 10),
                  OfflineStatusPill(strings: strings),
                ],
                const SizedBox(height: 20),

                // Hero Greeting (inspired by "Hey Jane / Welcome back!")
                Text(
                  strings.builderTitle,
                  style: Theme.of(context).textTheme.headlineLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  strings.builderSubtitle,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                        color: TerraViaColors.inkSecondary,
                        fontWeight: FontWeight.w500,
                        fontSize: 17,
                      ),
                ),
                const SizedBox(height: 20),

                // 2x2 Quick Preset Grid (inspired by image_2.png 2x2 cards!)
                Text(
                  strings.quickPresetsTitle,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 10),
                GridView.count(
                  crossAxisCount: 2,
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  mainAxisSpacing: 12,
                  crossAxisSpacing: 12,
                  childAspectRatio: 1.32,
                  children: [
                    _PresetGridCard(
                      icon: Icons.school_rounded,
                      iconColor: const Color(0xFF4F46E5),
                      iconBg: TerraViaColors.auraSky,
                      title: strings.presetDelegationTitle,
                      subtitle: strings.presetDelegationSub,
                      onTap: _applyDelegationPreset,
                    ),
                    _PresetGridCard(
                      icon: Icons.directions_bus_rounded,
                      iconColor: const Color(0xFFC2410C),
                      iconBg: TerraViaColors.auraPeach,
                      title: strings.presetCoupleTitle,
                      subtitle: strings.presetCoupleSub,
                      onTap: _applyCoupleTrufiPreset,
                    ),
                    _PresetGridCard(
                      icon: Icons.public_rounded,
                      iconColor: const Color(0xFF0E7A4B),
                      iconBg: TerraViaColors.ecoBg,
                      title: strings.presetForeignTitle,
                      subtitle: strings.presetForeignSub,
                      onTap: _applyForeignPreset,
                    ),
                    _PresetGridCard(
                      icon: Icons.bolt_rounded,
                      iconColor: const Color(0xFF7B33C8),
                      iconBg: TerraViaColors.auraLavender,
                      title: strings.presetExpressTitle,
                      subtitle: strings.presetExpressSub,
                      onTap: () => _applyExpressPreset(strings),
                    ),
                  ],
                ),

                const SizedBox(height: 22),

                // Card 1: Group Profile & Party Size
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
                          for (final type in [
                            'independent',
                            'delegation',
                            'operator',
                          ])
                            Expanded(
                              child: Padding(
                                padding: const EdgeInsets.symmetric(horizontal: 3),
                                child: GestureDetector(
                                  onTap: () => _selectGroupType(type),
                                  child: AnimatedContainer(
                                    duration: const Duration(milliseconds: 160),
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 10,
                                      horizontal: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      color: _groupType == type
                                          ? TerraViaColors.obsidian
                                          : TerraViaColors.surfaceSubtle,
                                      borderRadius: BorderRadius.circular(14),
                                    ),
                                    child: Text(
                                      strings.groupTypeLabel(type),
                                      textAlign: TextAlign.center,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                        color: _groupType == type
                                            ? Colors.white
                                            : TerraViaColors.inkSecondary,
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
                            onTap: _partySize < 60
                                ? () => _updatePartySize(_partySize + 1)
                                : null,
                          ),
                        ],
                      ),
                      Slider(
                        value: _partySize.toDouble(),
                        min: 1,
                        max: 60,
                        divisions: 59,
                        onChanged: (v) => _updatePartySize(v.round()),
                      ),
                      if (_showAutoCharterNote)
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

                // Card 2: Origin Region + Budget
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
                        key: ValueKey('origin_$_originRegion'),
                        initialValue: _originRegion,
                        decoration: const InputDecoration(
                          prefixIcon: Icon(Icons.location_on_outlined, size: 20),
                        ),
                        items: [
                          for (final region in _originRegions)
                            DropdownMenuItem(
                              value: region,
                              child: Text(strings.originRegionLabel(region)),
                            ),
                        ],
                        onChanged: (val) {
                          if (val != null) setState(() => _originRegion = val);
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
                            .clamp(10, 200),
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

                // Card 3: Time Window & Mobility Options (styled like Choose a Ride cards)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: TerraViaTheme.glassCard(radius: 22),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        strings.scheduleLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('start_$_startTime'),
                              initialValue: _startTimeOptions.contains(_startTime)
                                  ? _startTime
                                  : _startTimeOptions[3],
                              decoration: InputDecoration(
                                labelText: strings.startLabel,
                              ),
                              items: [
                                for (final t in _startTimeOptions)
                                  DropdownMenuItem(value: t, child: Text(t)),
                              ],
                              onChanged: (val) {
                                if (val != null) {
                                  setState(() => _startTime = val);
                                }
                              },
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: DropdownButtonFormField<String>(
                              key: ValueKey('end_$_endTime'),
                              initialValue: _endTimeOptions.contains(_endTime)
                                  ? _endTime
                                  : _endTimeOptions[6],
                              decoration: InputDecoration(
                                labelText: strings.endLabel,
                              ),
                              items: [
                                for (final t in _endTimeOptions)
                                  DropdownMenuItem(value: t, child: Text(t)),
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
                      Text(
                        strings.mobilitySectionLabel,
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                      const SizedBox(height: 10),
                      for (final mode in ['transit', 'charter', 'car']) ...[
                        _MobilityOptionCard(
                          mode: mode,
                          selected: _mobility == mode,
                          title: strings.mobilityLabel(mode),
                          subtitle: strings.mobilitySubtitle(mode),
                          onTap: () => setState(() {
                            _mobility = mode;
                            _showAutoCharterNote = mode == 'charter' && _partySize > 8;
                          }),
                        ),
                        const SizedBox(height: 8),
                      ],
                    ],
                  ),
                ),

                const SizedBox(height: 14),

                // Natural language intent prompt pill (inspired by "Tap to type" at bottom of mockup!)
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
                              color: TerraViaColors.routeStart,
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

class _PresetGridCard extends StatelessWidget {
  const _PresetGridCard({
    required this.icon,
    required this.iconColor,
    required this.iconBg,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final Color iconBg;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(22),
        child: Ink(
          padding: const EdgeInsets.all(14),
          decoration: TerraViaTheme.glassCard(radius: 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: iconBg,
                  borderRadius: BorderRadius.circular(13),
                ),
                child: Icon(icon, size: 21, color: iconColor),
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: TerraViaColors.inkPrimary,
                  letterSpacing: -0.2,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                subtitle,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 11,
                  color: TerraViaColors.inkSecondary,
                  height: 1.2,
                ),
              ),
            ],
          ),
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

  IconData get _icon => switch (mode) {
        'transit' => Icons.directions_bus_rounded,
        'charter' => Icons.airport_shuttle_rounded,
        'car' => Icons.directions_car_rounded,
        _ => Icons.commute_rounded,
      };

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
              width: 40,
              height: 40,
              decoration: BoxDecoration(
                color: selected
                    ? TerraViaColors.obsidian
                    : TerraViaColors.surfaceSubtle,
                borderRadius: BorderRadius.circular(13),
              ),
              child: Icon(
                _icon,
                size: 20,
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
