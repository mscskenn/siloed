import 'package:material_ui/material_ui.dart';

import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';

/// The dark "Check corners" screen frame (handoff section 6): the top row, the
/// title block, the scrolling middle and the two equal buttons pinned at the
/// bottom. Shared by the capture review and the single-page screen.
class CheckCornersLayout extends StatelessWidget {
  const CheckCornersLayout({
    super.key,
    required this.cancelLabel,
    required this.onCancel,
    this.caption,
    required this.title,
    required this.body,
    required this.editor,
    this.belowEditor,
    this.notice,
    required this.leftLabel,
    required this.onLeft,
    required this.rightLabel,
    required this.onRight,
  });

  /// Top-left text button ("Cancel"); null [onCancel] disables it.
  final String cancelLabel;
  final VoidCallback? onCancel;

  /// Top right, for example "Page 2 of 2".
  final String? caption;
  final String title;
  final String body;
  final Widget editor;

  /// The pages row, or the "Use whole photo" button.
  final Widget? belowEditor;

  /// A message (a failed save, for example) shown above the buttons.
  final Widget? notice;

  /// The left bottom button (outlined) and the right one (green).
  final String leftLabel;
  final VoidCallback? onLeft;
  final String rightLabel;
  final VoidCallback? onRight;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.cameraBg,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Flexible(
                    child: PlainTextButton(
                      label: cancelLabel,
                      onPressed: onCancel,
                      color: AppColors.cameraLink,
                    ),
                  ),
                  const SizedBox(width: 8),
                  const Spacer(),
                  if (caption != null)
                    Flexible(
                      child: Text(
                        caption!,
                        textAlign: TextAlign.end,
                        style: AppText.body.copyWith(
                          fontSize: 16,
                          color: AppColors.cameraInkMuted,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 12),
              Expanded(
                child: SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Text(
                        title,
                        style: AppText.pageTitle.copyWith(
                          fontSize: 26,
                          color: AppColors.cameraInk,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        body,
                        style: AppText.body.copyWith(
                          fontSize: 16,
                          color: AppColors.cameraInkMuted,
                        ),
                      ),
                      const SizedBox(height: 12),
                      editor,
                      if (belowEditor != null) ...[
                        const SizedBox(height: 12),
                        belowEditor!,
                      ],
                    ],
                  ),
                ),
              ),
              if (notice != null) ...[const SizedBox(height: 12), notice!],
              const SizedBox(height: 12),
              IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: DarkOutlineButton(
                        label: leftLabel,
                        onPressed: onLeft,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: PrimaryButton(
                        label: rightLabel,
                        onPressed: onRight,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// "Retake" / "Cancel" on the dark screen: transparent, 1.5 dp
/// [AppColors.cameraInkMuted] border, [AppColors.cameraInk] text, 58 dp tall,
/// radius 14.
class DarkOutlineButton extends StatelessWidget {
  const DarkOutlineButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton(
      onPressed: onPressed,
      style: OutlinedButton.styleFrom(
        foregroundColor: AppColors.cameraInk,
        disabledForegroundColor: AppColors.cameraInkMuted,
        minimumSize: const Size(64, 58),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        side: const BorderSide(color: AppColors.cameraInkMuted, width: 1.5),
        textStyle: AppText.button.copyWith(fontSize: 18),
      ),
      child: Text(label, textAlign: TextAlign.center),
    );
  }
}
