import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/app_dialog.dart';
import '../common/info_box.dart';
import '../common/plain_text_button.dart';
import '../common/primary_button.dart';
import '../common/segmented_choice.dart';
import 'export_service.dart';
import 'share_copy_dialog.dart';

/// Outcome of the Print dialog (handoff 6.8b).
sealed class PrintDialogResult {
  const PrintDialogResult();
}

/// The person chose "Continue to print".
class PrintConfirm extends PrintDialogResult {
  const PrintConfirm({
    required this.version,
    required this.pageIndices,
  });

  final ExportVersion version;

  /// 0-based page indices to include (sorted, non-empty).
  final List<int> pageIndices;
}

/// The person tapped "Send a copy to the computer instead" (USB-only printer).
class PrintSwitchToShare extends PrintDialogResult {
  const PrintSwitchToShare();
}

/// Shows the "Print this document" dialog (handoff 6.8b).
///
/// Returns [PrintConfirm], [PrintSwitchToShare], or `null` when cancelled.
/// When [isImages] is false (PDF), "Which copy?" and "Which pages?" are
/// omitted because the Android print screen handles PDF pages directly.
Future<PrintDialogResult?> showPrintDialog(
  BuildContext context, {
  required bool isImages,
  required int pageCount,
}) {
  return showDialog<PrintDialogResult>(
    context: context,
    barrierColor: AppTheme.barrier,
    builder: (_) => _PrintDialog(
      isImages: isImages,
      pageCount: pageCount,
    ),
  );
}

/// Segment choice for "Which pages?": -1 means All/Both, -2 means Choose
/// pages… (for 4+ pages), and 0..2 means that single 0-based page.
const int _pagesAll = -1;
const int _pagesChoose = -2;

class _PrintDialog extends StatefulWidget {
  const _PrintDialog({
    required this.isImages,
    required this.pageCount,
  });

  final bool isImages;
  final int pageCount;

  @override
  State<_PrintDialog> createState() => _PrintDialogState();
}

class _PrintDialogState extends State<_PrintDialog> {
  late ExportVersion _version =
      widget.isImages ? ExportVersion.cleaned : ExportVersion.original;
  int _pageChoice = _pagesAll;
  late final Set<int> _chosenPages = {
    for (var i = 0; i < widget.pageCount; i++) i,
  };

  List<int> _selectedIndices() {
    if (!widget.isImages || widget.pageCount <= 1 || _pageChoice == _pagesAll) {
      return [for (var i = 0; i < widget.pageCount; i++) i];
    }
    if (_pageChoice == _pagesChoose) {
      final list = _chosenPages.toList()..sort();
      return list;
    }
    return [_pageChoice];
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final selected = _selectedIndices();
    final canPrint = selected.isNotEmpty;

    final double segmentFont = widget.pageCount == 3 ? 15 : 16;
    final double segmentHeight = math.max(
      50.0,
      scaler.scale(segmentFont) * 1.4 * 2 + 16,
    );

    return AppDialog(
      icon: Icons.print_outlined,
      iconBackground: AppColors.greenTint,
      iconColor: AppColors.greenDark,
      title: l10n.printTitle,
      content: [
        if (widget.isImages) ...[
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(l10n.whichCopy, style: AppText.bodyStrong),
              const SizedBox(height: 10),
              CopyOptionRow(
                label: l10n.cleanedCopy,
                note: l10n.cleanedCopyInk,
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
          if (widget.pageCount >= 2)
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(l10n.whichPages, style: AppText.bodyStrong),
                const SizedBox(height: 10),
                SegmentedChoice<int>(
                  options: _pageOptions(l10n),
                  selected: _pageChoice,
                  height: segmentHeight,
                  fontSize: segmentFont,
                  onChanged: (v) => setState(() => _pageChoice = v),
                ),
                if (widget.pageCount >= 4 && _pageChoice == _pagesChoose) ...[
                  const SizedBox(height: 10),
                  _PageChecklist(
                    pageCount: widget.pageCount,
                    chosen: _chosenPages,
                    onToggle: (i) => setState(() {
                      if (_chosenPages.contains(i)) {
                        _chosenPages.remove(i);
                      } else {
                        _chosenPages.add(i);
                      }
                    }),
                  ),
                ],
              ],
            ),
        ],
        Text(
          l10n.printNote,
          style: AppText.caption.copyWith(fontSize: 16),
        ),
        InfoBox(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                l10n.usbPrinterNote,
                style: AppText.caption.copyWith(
                  fontSize: 16,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(height: 4),
              Align(
                alignment: AlignmentDirectional.centerStart,
                child: PlainTextButton(
                  label: l10n.sendToComputer,
                  fontSize: 16,
                  onPressed: () =>
                      Navigator.of(context).pop(const PrintSwitchToShare()),
                ),
              ),
            ],
          ),
        ),
      ],
      actions: [
        PrimaryButton(
          label: l10n.continueToPrint,
          height: 56,
          onPressed: canPrint
              ? () => Navigator.of(context).pop(
                  PrintConfirm(version: _version, pageIndices: selected),
                )
              : null,
        ),
        DialogCancelButton(
          label: l10n.cancel,
          onPressed: () => Navigator.of(context).pop(null),
        ),
      ],
    );
  }

  Map<int, String> _pageOptions(AppLocalizations l10n) {
    if (widget.pageCount == 2) {
      return {
        _pagesAll: l10n.pagesBoth,
        0: l10n.pageN(1),
        1: l10n.pageN(2),
      };
    }
    if (widget.pageCount == 3) {
      return {
        _pagesAll: l10n.pagesAll,
        0: l10n.pageN(1),
        1: l10n.pageN(2),
        2: l10n.pageN(3),
      };
    }
    return {
      _pagesAll: l10n.pagesAll,
      _pagesChoose: l10n.choosePages,
    };
  }
}

class _PageChecklist extends StatelessWidget {
  const _PageChecklist({
    required this.pageCount,
    required this.chosen,
    required this.onToggle,
  });

  final int pageCount;
  final Set<int> chosen;
  final ValueChanged<int> onToggle;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border, width: 1.5),
      ),
      child: Column(
        children: [
          for (var i = 0; i < pageCount; i++) ...[
            if (i > 0) const Divider(height: 1, color: AppColors.border),
            _PageCheckRow(
              label: l10n.pageN(i + 1),
              checked: chosen.contains(i),
              onTap: () => onToggle(i),
            ),
          ],
        ],
      ),
    );
  }
}

class _PageCheckRow extends StatelessWidget {
  const _PageCheckRow({
    required this.label,
    required this.checked,
    required this.onTap,
  });

  final String label;
  final bool checked;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      checked: checked,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: InkWell(
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            child: Row(
              children: [
                ExcludeSemantics(
                  child: Checkbox(
                    value: checked,
                    activeColor: AppColors.green,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    visualDensity: VisualDensity.compact,
                    onChanged: (_) => onTap(),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    style: checked ? AppText.bodyStrong : AppText.body,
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
