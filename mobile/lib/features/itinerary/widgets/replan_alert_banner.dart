import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/theme/terravia_theme.dart';
import '../itinerary_controller.dart';

/// Highlighted live banner shown when a producer rejects a reservation and
/// the backend (or Edge offline engine) automatically reorganizes the stop.
class ReplanAlertBanner extends StatelessWidget {
  const ReplanAlertBanner({
    super.key,
    required this.alert,
    required this.strings,
    required this.isNotifying,
    required this.onNotifyNewHost,
    required this.onDismiss,
  });

  final ReplanAlertInfo alert;
  final AppStrings strings;
  final bool isNotifying;
  final VoidCallback? onNotifyNewHost;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    final message = strings.pick(alert.bannerEs, alert.bannerEn);
    final isManualOnly = alert.requiresManualSwap;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: isManualOnly
              ? [TerraViaColors.dangerBg, const Color(0xFFFFF1F1)]
              : [TerraViaColors.flashBgStart, const Color(0xFFFFF4EA)],
        ),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: isManualOnly
              ? const Color(0xFFFCA5A5)
              : const Color(0xFFFFC59E),
        ),
        boxShadow: TerraViaTheme.cardShadow,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                isManualOnly
                    ? Icons.error_outline_rounded
                    : Icons.bolt_rounded,
                size: 19,
                color: isManualOnly
                    ? TerraViaColors.dangerText
                    : TerraViaColors.flashText,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  strings.replanBannerTitle,
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: isManualOnly
                        ? TerraViaColors.dangerText
                        : TerraViaColors.flashText,
                  ),
                ),
              ),
              GestureDetector(
                onTap: onDismiss,
                child: const Icon(
                  Icons.close_rounded,
                  size: 18,
                  color: TerraViaColors.inkSecondary,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              color: TerraViaColors.inkPrimary,
              height: 1.35,
            ),
          ),
          if (alert.replacementStop != null && onNotifyNewHost != null) ...[
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: isNotifying ? null : onNotifyNewHost,
                icon: isNotifying
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.send_rounded, size: 16),
                label: Text(
                  isNotifying
                      ? strings.notifyingNewHost
                      : strings.notifyNewHostCta,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
