import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';

/// The big fingerprint button and the "or" divider below it (handoff 6.3
/// items 2 and 3). The whole card is one button. [onPressed] null shows it
/// dimmed and does nothing (a prompt is already open).
class FingerprintSection extends StatelessWidget {
  const FingerprintSection({super.key, required this.onPressed});

  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final enabled = onPressed != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          button: true,
          enabled: enabled,
          label: '${l10n.useFingerprint}. ${l10n.touchSensor}',
          onTap: onPressed,
          excludeSemantics: true,
          child: Opacity(
            opacity: enabled ? 1 : 0.5,
            child: Material(
              color: AppColors.surface,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
                side: const BorderSide(color: AppColors.border, width: 1.5),
              ),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: onPressed,
                child: ConstrainedBox(
                  constraints: const BoxConstraints(minHeight: 48),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 22,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.fingerprint_rounded,
                          size: 56,
                          color: AppColors.green,
                        ),
                        const SizedBox(height: 6),
                        Text(
                          l10n.useFingerprint,
                          style: AppText.bodyStrong.copyWith(
                            fontSize: 19,
                            color: AppColors.green,
                          ),
                          textAlign: TextAlign.center,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          l10n.touchSensor,
                          style: AppText.caption,
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            const Expanded(child: Divider(color: AppColors.border, height: 1)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(l10n.or, style: AppText.caption),
            ),
            const Expanded(child: Divider(color: AppColors.border, height: 1)),
          ],
        ),
      ],
    );
  }
}
