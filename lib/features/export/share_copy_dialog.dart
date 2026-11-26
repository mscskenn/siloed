import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import 'export_service.dart';

/// Where the unprotected copy from [showShareCopyDialog] should go.
enum ShareCopyDestination { share, saveToDevice }

/// Result returned by [showShareCopyDialog] when the user confirms.
class ShareCopyChoice {
  const ShareCopyChoice({required this.version, required this.destination});

  final ExportVersion version;
  final ShareCopyDestination destination;
}

/// Shows the "Share a copy without the lock?" warning dialog (handoff 6.8).
///
/// Always requires a confirm tap ("Share copy" or "Save to phone or USB").
/// Returns the chosen [ShareCopyChoice], or `null` when cancelled/dismissed.
///
/// When [isImages] is false (PDF or other file), the "Which copy?" picker is
/// omitted because only the original file exists; confirming returns
/// [ExportVersion.original].
Future<ShareCopyChoice?> showShareCopyDialog(
  BuildContext context, {
  required bool isImages,
  required int pageCount,
}) {
  return showDialog<ShareCopyChoice>(
    context: context,
    barrierColor: AppTheme.barrier,
    builder: (_) => _ShareCopyDialog(
      isImages: isImages,
      pageCount: pageCount,
    ),
  );
}

class _ShareCopyDialog extends StatefulWidget {
  const _ShareCopyDialog({
    required this.isImages,
    required this.pageCount,
  });

  final bool isImages;
  final int pageCount;

  @override
  State<_ShareCopyDialog> createState() => _ShareCopyDialogState();
}

class _ShareCopyDialogState extends State<_ShareCopyDialog> {
  late ExportVersion _version =
      widget.isImages ? ExportVersion.cleaned : ExportVersion.original;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return AppDialog(
      icon: Icons.warning_amber_rounded,
      iconBackground: AppColors.warnBg,
      iconColor: AppColors.warnInk,
      title: l10n.shareTitle,
      content: [
        Text(l10n.shareBody, style: AppText.body),
        if (widget.isImages) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.whichCopy, style: AppText.bodyStrong),
              const SizedBox(height: 10),
              CopyOptionRow(
                label: l10n.cleanedCopyPages(widget.pageCount),
                selected: _version == ExportVersion.cleaned,
                onTap: () => setState(() => _version = ExportVersion.cleaned),
              ),
              const SizedBox(height: 10),
              CopyOptionRow(
                label: l10n.originalPhotos,
                selected: _version == ExportVersion.original,
                onTap: () => setState(() => _version = ExportVersion.original),
              ),
            ],
          ),
        ],
      ],
      actions: [
        PrimaryButton(
          label: l10n.shareCopyBtn,
          height: 56,
          onPressed: () => Navigator.of(context).pop(
            ShareCopyChoice(
              version: _version,
              destination: ShareCopyDestination.share,
            ),
          ),
        ),
        SecondaryButton(
          label: l10n.saveCopyBtn,
          height: 56,
          radius: 14,
          onPressed: () => Navigator.of(context).pop(
            ShareCopyChoice(
              version: _version,
              destination: ShareCopyDestination.saveToDevice,
            ),
          ),
        ),
        DialogCancelButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ],
    );
  }
}

/// One radio option row in the Share a copy and Print dialogs (handoff 6.8).
/// 54 dp minimum height, surface fill, radius 12, 1.5 dp green border when
/// selected (or soft border when unselected).
class CopyOptionRow extends StatelessWidget {
  const CopyOptionRow({
    super.key,
    required this.label,
    this.note,
    required this.selected,
    required this.onTap,
  });

  final String label;

  /// Optional muted note shown inline after [label] (e.g. "(clearer, uses less ink)").
  final String? note;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final spoken = note == null ? label : '$label $note';
    return Semantics(
      button: true,
      selected: selected,
      inMutuallyExclusiveGroup: true,
      excludeSemantics: true,
      label: spoken,
      onTap: onTap,
      child: Material(
        color: selected ? AppColors.greenTintLight : AppColors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: selected ? AppColors.green : AppColors.border,
            width: 1.5,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 54),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  ExcludeSemantics(
                    child: Container(
                      width: 24,
                      height: 24,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: selected
                              ? AppColors.green
                              : AppColors.borderStrong,
                          width: 2,
                        ),
                      ),
                      alignment: Alignment.center,
                      child: selected
                          ? Container(
                              width: 12,
                              height: 12,
                              decoration: const BoxDecoration(
                                color: AppColors.green,
                                shape: BoxShape.circle,
                              ),
                            )
                          : null,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text.rich(
                      TextSpan(
                        text: label,
                        style: selected ? AppText.bodyStrong : AppText.body,
                        children: [
                          if (note != null)
                            TextSpan(
                              text: ' $note',
                              style: AppText.body.copyWith(
                                color: AppColors.inkMuted,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Outlined full-width Cancel button matching [showConfirmDialog] (handoff 6.8).
class DialogCancelButton extends StatelessWidget {
  const DialogCancelButton({
    super.key,
    required this.label,
    required this.onPressed,
  });

  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton(
        onPressed: onPressed,
        style: OutlinedButton.styleFrom(
          backgroundColor: AppColors.surface,
          foregroundColor: AppColors.ink,
          minimumSize: const Size(64, 56),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
          ),
          side: const BorderSide(color: AppColors.borderStrong, width: 1.5),
          textStyle: AppText.button.copyWith(fontSize: 18),
        ),
        child: Text(label, textAlign: TextAlign.center),
      ),
    );
  }
}
