import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/theme/terravia_theme.dart';

/// Compact conversational note bubble rendered when the backend returns
/// `assistantMessageEs` / `assistantMessageEn` explaining how the route matched
/// (or adjusted) the traveler's request.
class AssistantMessageCard extends StatelessWidget {
  const AssistantMessageCard({
    super.key,
    required this.message,
    required this.strings,
    this.isAdjustment = false,
    this.compact = false,
  });

  final String message;
  final AppStrings strings;

  /// Switches to a soft informative tone when the assistant explains an
  /// adjustment/apology or when `itinerary.warnings` is non-empty.
  final bool isAdjustment;

  /// Slightly tighter padding & typography for narrow columns (e.g. X-Ray sheet).
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final gradientColors = isAdjustment
        ? const [Color(0xFFEEF5FF), Color(0xFFFFFAF0)]
        : const [Color(0xFFF6F2FF), Color(0xFFFFF7F0)];
    final borderColor =
        isAdjustment ? const Color(0xFFC5DBFF) : const Color(0xFFE3D8FF);
    final iconBg =
        isAdjustment ? TerraViaColors.infoBg : TerraViaColors.lavenderBg;
    final accentColor =
        isAdjustment ? TerraViaColors.infoText : TerraViaColors.lavenderText;
    final title = isAdjustment
        ? strings.assistantAdjustmentTitle
        : strings.assistantNoteTitle;

    return Container(
      width: double.infinity,
      padding: EdgeInsets.all(compact ? 10 : 13),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: gradientColors,
        ),
        borderRadius: BorderRadius.circular(compact ? 14 : 18),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: compact ? 26 : 32,
            height: compact ? 26 : 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: iconBg,
              borderRadius: BorderRadius.circular(compact ? 9 : 11),
            ),
            child: Icon(
              isAdjustment
                  ? Icons.tips_and_updates_rounded
                  : Icons.auto_awesome_rounded,
              size: compact ? 14.5 : 17,
              color: accentColor,
            ),
          ),
          SizedBox(width: compact ? 8 : 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: TextStyle(
                    fontSize: compact ? 11 : 12,
                    fontWeight: FontWeight.w700,
                    color: accentColor,
                    letterSpacing: -0.1,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  message,
                  style: TextStyle(
                    fontSize: compact ? 11.5 : 13,
                    fontWeight: FontWeight.w500,
                    color: TerraViaColors.inkPrimary,
                    height: 1.38,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
