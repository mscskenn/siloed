import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../ai/cleanup_engine.dart';
import '../../ai/processing_queue.dart' show isConvexQuadInOrder;
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/plain_text_button.dart';
import 'captured_photo.dart';
import 'check_corners_layout.dart';
import 'corner_handles.dart';

/// "Check the corners" for ONE existing page (a "Needs checking" document, or
/// "Adjust corners" later): the same editor as the capture review, without the
/// pages row. Takes the page's working image ([image]: a JPEG or PNG, upright
/// for HEIC) and the corners to start from ([initial], in pixels of the
/// image's STORED frame), and pops with the final [Corners] (same frame), or
/// null on Cancel.
///
/// It changes nothing itself: the caller redoes the page with the result.
class CornerAdjustScreen extends StatefulWidget {
  const CornerAdjustScreen({
    super.key,
    required this.image,
    required this.initial,
    this.lowConfidence = false,
  });

  final Uint8List image;
  final Corners initial;

  /// Show "Find the corners" (the edges were never found) instead of "Check
  /// the corners".
  final bool lowConfidence;

  @override
  State<CornerAdjustScreen> createState() => _CornerAdjustScreenState();
}

class _CornerAdjustScreenState extends State<CornerAdjustScreen> {
  CapturedPhoto? _photo;
  ImageProvider? _preview;
  List<double>? _corners;
  late bool _low = widget.lowConfidence;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final photo = await CapturedPhoto.open(widget.image);
      if (!mounted) return;
      // A start that is not a quad in order cannot be edited: use the photo.
      final start = isConvexQuadInOrder(widget.initial.xy)
          ? photo.storedToUpright(widget.initial.xy)
          : photo.fullFrameUpright;
      setState(() {
        _photo = photo;
        _preview = MemoryImage(photo.preview);
        _corners = start;
        if (!isConvexQuadInOrder(widget.initial.xy)) _low = true;
      });
    } catch (e) {
      debugPrint('The page image could not be opened (${e.runtimeType})');
      if (mounted) setState(() => _failed = true);
    }
  }

  void _cancel() => Navigator.of(context).pop();

  void _save() {
    final photo = _photo!;
    Navigator.of(context).pop(photo.uprightToStoredCorners(_corners!));
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final photo = _photo;
    if (photo == null) {
      return Scaffold(
        backgroundColor: AppColors.cameraBg,
        body: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 20, 22),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: PlainTextButton(
                    label: l10n.cancel,
                    onPressed: _cancel,
                    color: AppColors.cameraLink,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: _failed
                        ? Text(
                            l10n.photoUnreadable,
                            textAlign: TextAlign.center,
                            style: AppText.body.copyWith(
                              color: AppColors.cameraInk,
                            ),
                          )
                        : const CircularProgressIndicator(
                            color: AppColors.cameraAccent,
                          ),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    return CheckCornersLayout(
      cancelLabel: l10n.cancel,
      onCancel: _cancel,
      title: _low ? l10n.findCorners : l10n.checkCorners,
      body: _low ? l10n.findCornersBody : l10n.checkCornersBody,
      editor: CornerEditor(
        image: _preview!,
        imageSize: photo.displaySize,
        corners: _corners!,
        onChanged: (c) => setState(() {
          _corners = c;
          _low = false;
        }),
      ),
      belowEditor: Align(
        alignment: AlignmentDirectional.centerEnd,
        child: PlainTextButton(
          label: l10n.useWholePhoto,
          onPressed: () => setState(() {
            _corners = photo.fullFrameUpright;
            _low = false;
          }),
          color: AppColors.cameraLink,
          fontSize: 16,
        ),
      ),
      leftLabel: l10n.cancel,
      onLeft: _cancel,
      rightLabel: l10n.saveCorners,
      onRight: _save,
    );
  }
}
