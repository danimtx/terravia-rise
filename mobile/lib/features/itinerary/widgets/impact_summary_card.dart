import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/money/centavos_formatter.dart';
import '../../../core/theme/terravia_theme.dart';
import '../../../models/itinerary_models.dart';

/// Displays direct local economic impact (% going to family/artisanal producers + local transport)
/// and savings compared to individual taxis.
class ImpactSummaryCard extends StatelessWidget {
  const ImpactSummaryCard({
    super.key,
    required this.budget,
    required this.strings,
  });

  final BudgetDto budget;
  final AppStrings strings;

  @override
  Widget build(BuildContext context) {
    final sharePct = CentavosFormatter.formatPercentFromBp(
      budget.localEconomyShareBp,
    );
    final savedText = CentavosFormatter.formatBs(budget.savedVsTaxiCentavos);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: const LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color(0xFFEAF9F1),
            Color(0xFFF6FBF9),
          ],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: const Color(0xFFBCEAD3)),
      ),
      child: Row(
        children: [
          Container(
            width: 52,
            height: 52,
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: const Color(0xFFBCEAD3)),
            ),
            alignment: Alignment.center,
            child: Text(
              sharePct,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: TerraViaColors.ecoText,
                fontFeatures: [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  strings.localImpactTitle,
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: TerraViaColors.inkPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  strings.localImpactSubtitle(sharePct),
                  style: const TextStyle(
                    fontSize: 12,
                    color: TerraViaColors.inkSecondary,
                  ),
                ),
                if (budget.savedVsTaxiCentavos > 0) ...[
                  const SizedBox(height: 6),
                  SoftPillBadge(
                    label: strings.savedVsTaxiLabel(savedText),
                    backgroundColor: Colors.white,
                    textColor: TerraViaColors.ecoText,
                    icon: Icons.savings_rounded,
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
