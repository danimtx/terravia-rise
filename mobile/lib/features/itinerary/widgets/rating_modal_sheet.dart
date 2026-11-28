import 'package:material_ui/material_ui.dart';
import '../../../core/i18n/app_strings.dart';
import '../../../core/theme/terravia_theme.dart';

/// Clean 1..5 star verified visit rating modal (anti-fraud: only enabled for confirmed reservations).
class RatingModalSheet extends StatefulWidget {
  const RatingModalSheet({
    super.key,
    required this.placeName,
    required this.strings,
    required this.onSubmit,
  });

  final String placeName;
  final AppStrings strings;
  /// Returns `null` on success, or a localized error message string on failure.
  final Future<String?> Function(int stars, String? comment) onSubmit;

  @override
  State<RatingModalSheet> createState() => _RatingModalSheetState();
}

class _RatingModalSheetState extends State<RatingModalSheet> {
  int _stars = 5;
  bool _submitting = false;
  String? _errorText;
  final _commentController = TextEditingController();

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  Future<void> _handleSubmit() async {
    setState(() {
      _submitting = true;
      _errorText = null;
    });
    final error = await widget.onSubmit(_stars, _commentController.text.trim());
    if (!mounted) return;
    setState(() {
      _submitting = false;
      _errorText = error;
    });
    if (error == null) {
      Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final strings = widget.strings;
    return Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
      child: Container(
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
            Text(
              strings.rateModalTitle,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 4),
            Text(
              widget.placeName,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                for (var s = 1; s <= 5; s++)
                  IconButton(
                    iconSize: 38,
                    onPressed: () => setState(() => _stars = s),
                    icon: Icon(
                      s <= _stars
                          ? Icons.star_rounded
                          : Icons.star_outline_rounded,
                      color: s <= _stars
                          ? TerraViaColors.starGold
                          : TerraViaColors.inkTertiary,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _commentController,
              maxLength: 160,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: strings.rateCommentHint,
              ),
            ),
            if (_errorText != null) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
                decoration: BoxDecoration(
                  color: TerraViaColors.dangerBg,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  _errorText!,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: TerraViaColors.dangerText,
                  ),
                ),
              ),
            ],
            const SizedBox(height: 14),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submitting ? null : _handleSubmit,
                icon: _submitting
                    ? const SizedBox(
                        width: 17,
                        height: 17,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: Colors.white,
                        ),
                      )
                    : const Icon(Icons.star_rounded, size: 18),
                label: Text(strings.submitRatingCta),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
