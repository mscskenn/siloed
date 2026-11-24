import 'package:material_ui/material_ui.dart';

import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import '../common/rotate_button.dart';
import '../common/warn_box.dart';
import 'captured_photo.dart';
import 'check_corners_layout.dart';
import 'corner_handles.dart';

/// One photo taken in this capture, with the corners as the person has them
/// now (upright frame, pixels). Held in memory only until Save.
class ReviewPage {
  ReviewPage(this.photo, this.corners, {this.lowConfidence = false, this.quarterTurns = 0});

  final CapturedPhoto photo;

  /// Corners in the SHOWN frame (the upright photo turned [quarterTurns]
  /// quarters clockwise), 8 numbers in pixels, TL,TR,BR,BL as seen.
  List<double> corners;

  /// Clockwise quarter turns (0..3) the person gave this page with Rotate. They
  /// are saved with the page and baked into its cleaned copy.
  int quarterTurns;

  /// The detector gave up (or gave an unusable answer): the corners started
  /// at the whole photo and the title says "Find the corners". Cleared as soon
  /// as the person moves a circle or taps "Use whole photo".
  bool lowConfidence;

  late final ImageProvider previewImage = MemoryImage(photo.preview);
}

/// The Check corners screen of a capture (handoff section 6): the editor for
/// the current page, the pages row with "Add page" and "Use whole photo", and
/// Retake / Save document.
class CaptureReview extends StatelessWidget {
  const CaptureReview({
    super.key,
    required this.pages,
    required this.current,
    required this.busy,
    required this.notice,
    required this.onSelect,
    required this.onChanged,
    required this.onWholePhoto,
    required this.onRotate,
    required this.onAddPage,
    required this.onRetake,
    required this.onSave,
    required this.onCancel,
  });

  final List<ReviewPage> pages;
  final int current;

  /// A save is running: every button is off and Save says "Please wait…".
  final bool busy;

  /// A message above the buttons, or null.
  final String? notice;

  final ValueChanged<int> onSelect;
  final ValueChanged<List<double>> onChanged;
  final VoidCallback onWholePhoto;
  final VoidCallback onRotate;
  final VoidCallback onAddPage;
  final VoidCallback onRetake;
  final VoidCallback onSave;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final page = pages[current];
    final low = page.lowConfidence;
    return CheckCornersLayout(
      cancelLabel: l10n.cancel,
      onCancel: busy ? null : onCancel,
      caption: l10n.pageXofY(current + 1, pages.length),
      title: low ? l10n.findCorners : l10n.checkCorners,
      body: low ? l10n.findCornersBody : l10n.checkCornersBody,
      editor: CornerEditor(
        // A new editor per page, so no drag state is carried over.
        key: ValueKey('editor-${identityHashCode(page)}-${page.quarterTurns}'),
        image: page.previewImage,
        imageSize: page.photo.displaySizeFor(page.quarterTurns),
        quarterTurns: page.quarterTurns,
        corners: page.corners,
        onChanged: busy ? (_) {} : onChanged,
      ),
      belowEditor: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Align(
            alignment: AlignmentDirectional.centerEnd,
            child: RotateButton(
              onPressed: busy ? null : onRotate,
              color: AppColors.cameraLink,
            ),
          ),
          _PagesRow(
            pages: pages,
            current: current,
            busy: busy,
            onSelect: onSelect,
            onAddPage: onAddPage,
            onWholePhoto: onWholePhoto,
          ),
        ],
      ),
      notice: notice == null
          ? null
          : Semantics(
              liveRegion: true,
              child: WarnBox(showIcon: true, child: Text(notice!)),
            ),
      leftLabel: l10n.retake,
      onLeft: busy ? null : onRetake,
      rightLabel: busy ? l10n.pleaseWait : l10n.saveDocument,
      onRight: busy ? null : onSave,
    );
  }
}

class _PagesRow extends StatelessWidget {
  const _PagesRow({
    required this.pages,
    required this.current,
    required this.busy,
    required this.onSelect,
    required this.onAddPage,
    required this.onWholePhoto,
  });

  final List<ReviewPage> pages;
  final int current;
  final bool busy;
  final ValueChanged<int> onSelect;
  final VoidCallback onAddPage;
  final VoidCallback onWholePhoto;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // The thumbnails scroll when there are many; "Add page" always stays
        // in reach, right after them.
        Expanded(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Flexible(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      for (var i = 0; i < pages.length; i++) ...[
                        _Thumb(
                          page: pages[i],
                          label: l10n.pageN(i + 1),
                          selected: i == current,
                          onTap: busy ? null : () => onSelect(i),
                        ),
                        const SizedBox(width: 10),
                      ],
                    ],
                  ),
                ),
              ),
              _AddTile(label: l10n.addPage, onTap: busy ? null : onAddPage),
            ],
          ),
        ),
        const SizedBox(width: 6),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 150),
          child: PlainTextButton(
            label: l10n.useWholePhoto,
            onPressed: busy ? null : onWholePhoto,
            color: AppColors.cameraLink,
            fontSize: 16,
          ),
        ),
      ],
    );
  }
}

class _Thumb extends StatelessWidget {
  const _Thumb({
    required this.page,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final ReviewPage page;
  final String label;
  final bool selected;
  final VoidCallback? onTap;

  /// The thumbnail shows the page turned the way the person turned it.
  Widget _turned(Widget picture) => page.quarterTurns % 4 == 0
      ? picture
      : RotatedBox(quarterTurns: page.quarterTurns % 4, child: picture);

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 46,
              height: 58,
              clipBehavior: Clip.antiAlias,
              decoration: BoxDecoration(
                color: const Color(0xFFFBF8F1),
                borderRadius: BorderRadius.circular(6),
                border: Border.all(
                  color: selected
                      ? AppColors.cameraAccent
                      : const Color(0xFF5A4C3B),
                  width: selected ? 3 : 2,
                ),
              ),
              // Decoded small, in memory only.
              child: _turned(
                Image(
                  image: ResizeImage(page.previewImage, width: 92),
                  fit: BoxFit.cover,
                  gaplessPlayback: true,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: AppText.small.copyWith(
                color: selected ? Colors.white : AppColors.cameraInkMuted,
                fontWeight: selected ? FontWeight.w700 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddTile extends StatelessWidget {
  const _AddTile({required this.label, required this.onTap});

  final String label;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(10),
      child: CustomPaint(
        painter: _DashedBorder(),
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 76, maxWidth: 112, minHeight: 82),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.add_rounded, size: 20, color: AppColors.cameraInk),
                const SizedBox(height: 2),
                Text(
                  label,
                  textAlign: TextAlign.center,
                  style: AppText.small.copyWith(color: AppColors.cameraInk),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// 1.5 dp dashed border, radius 10, colour #B3A48E (handoff 6.4).
class _DashedBorder extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          const Radius.circular(10),
        ).deflate(0.75),
      );
    final paint = Paint()
      ..color = const Color(0xFFB3A48E)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5;
    for (final metric in path.computeMetrics()) {
      var d = 0.0;
      while (d < metric.length) {
        canvas.drawPath(metric.extractPath(d, d + 5), paint);
        d += 8;
      }
    }
  }

  @override
  bool shouldRepaint(_DashedBorder old) => false;
}
