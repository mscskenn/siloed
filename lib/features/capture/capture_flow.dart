import 'dart:async';
import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../ai/cleanup_engine.dart' show Corners, UnsupportedImageException;
import '../../ai/edge_detector.dart';
import '../../ai/processing_queue.dart' show isConvexQuadInOrder;
import '../../l10n/app_localizations.dart';
import '../../theme/app_theme.dart';
import '../common/primary_button.dart';
import '../common/secondary_button.dart';
import '../import/import_service.dart';
import '../unlock/session_controller.dart';
import 'camera_port.dart';
import 'capture_review.dart';
import 'capture_screen.dart';
import 'captured_photo.dart';

enum _Phase { camera, working, review, saving }

/// Which plain-words message sits on the next screen.
enum _Notice { unreadable, saveFailed, locked, gone }

/// Take photos, check their corners, save them as ONE document.
///
/// Photos live in memory only until "Save document"; a lock, Cancel or Throw
/// away drops them and nothing was ever written. The camera's temporary file
/// is deleted right after each shot (deviation D1). One edge detector serves
/// the whole flow and is disposed when it ends.
///
/// Pops with the new document's id after a save, or with nothing. With
/// [appendToDocumentId] the photos become new last pages of that document
/// instead ("Add page" on the Pages screen) and it pops with that id.
class CaptureFlowScreen extends StatefulWidget {
  const CaptureFlowScreen({
    super.key,
    required this.session,
    required this.cameraFactory,
    this.appendToDocumentId,
  });

  final SessionController session;
  final CameraPortFactory cameraFactory;

  /// When set, "Save document" adds the photos to this document.
  final String? appendToDocumentId;

  @override
  State<CaptureFlowScreen> createState() => _CaptureFlowScreenState();
}

class _CaptureFlowScreenState extends State<CaptureFlowScreen> {
  final List<ReviewPage> _pages = [];
  EdgeDetector? _detector;
  _Phase _phase = _Phase.camera;

  /// Where the next photo goes (the end for "Add page", a given position for
  /// "Retake").
  int _insertAt = 0;
  int _current = 0;
  _Notice? _notice;

  @override
  void initState() {
    super.initState();
    final services = widget.session.services;
    if (services == null) {
      // Locked meanwhile: nothing to capture into.
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) Navigator.of(context).pop();
      });
      return;
    }
    _detector = services.newEdgeDetector();
  }

  @override
  void dispose() {
    final d = _detector;
    _detector = null;
    if (d != null) {
      unawaited(
        d.dispose().catchError(
          (Object e) => debugPrint('Freeing the edge model failed: $e'),
        ),
      );
    }
    super.dispose();
  }

  String? _noticeText(AppLocalizations l10n) => switch (_notice) {
    _Notice.unreadable => l10n.photoUnreadable,
    _Notice.saveFailed => l10n.importFailed,
    _Notice.locked => l10n.notSavedLocked,
    _Notice.gone => l10n.documentGone,
    null => null,
  };

  // ---- camera -----------------------------------------------------------

  Future<void> _onPhoto(Uint8List bytes) async {
    setState(() => _phase = _Phase.working);
    final detector = _detector;
    try {
      final photo = await CapturedPhoto.open(bytes);
      final det = await detector!.detect(bytes);
      if (!mounted) return;
      // A quad that cannot be a page is never trusted (the same safety net as
      // the processing queue).
      final usable = isConvexQuadInOrder(det.corners.xy);
      final stored = usable
          ? det.corners
          : Corners.fullFrame(photo.storedWidth, photo.storedHeight);
      final page = ReviewPage(
        photo,
        photo.storedToUpright(stored.xy),
        lowConfidence: det.usedFallback || !usable,
      );
      setState(() {
        final at = _insertAt.clamp(0, _pages.length);
        _pages.insert(at, page);
        _current = at;
        _notice = null;
        _phase = _Phase.review;
      });
    } on UnsupportedImageException catch (e) {
      debugPrint('A photo could not be read: ${e.message}');
      _backAfterUnreadable(_Notice.unreadable);
    } catch (e) {
      debugPrint('Preparing a photo failed (${e.runtimeType})');
      _backAfterUnreadable(_Notice.unreadable);
    }
  }

  void _backAfterUnreadable(_Notice notice) {
    if (!mounted) return;
    // The shot is discarded: the camera opens again for the same page, with
    // the message on it.
    setState(() {
      _notice = notice;
      _phase = _Phase.camera;
    });
  }

  void _cameraCancelled() {
    if (_pages.isEmpty) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _notice = null;
      _current = (_insertAt).clamp(0, _pages.length - 1);
      _phase = _Phase.review;
    });
  }

  // ---- review -----------------------------------------------------------

  void _addPage() => setState(() {
    _notice = null;
    _insertAt = _pages.length;
    _phase = _Phase.camera;
  });

  void _retake() => setState(() {
    _notice = null;
    _pages.removeAt(_current);
    _insertAt = _current;
    _phase = _Phase.camera;
  });

  void _moved(List<double> corners) => setState(() {
    final page = _pages[_current];
    page.corners = corners;
    page.lowConfidence = false;
  });

  void _wholePhoto() => setState(() {
    final page = _pages[_current];
    page.corners = page.photo.fullFrameFor(page.quarterTurns);
    page.lowConfidence = false;
  });

  /// One more quarter turn to the right. The circles stay on the same paper
  /// points: the corners go back to the stored frame (where they never change)
  /// and out again in the new turn. The photo's bytes are not touched.
  void _rotate() => setState(() {
    final page = _pages[_current];
    final next = (page.quarterTurns + 1) % 4;
    page.corners = page.photo.storedToShown(
      page.photo.shownToStored(page.corners, page.quarterTurns),
      next,
    );
    page.quarterTurns = next;
  });

  Future<void> _cancel() async {
    final l10n = AppLocalizations.of(context);
    final throwAway = await showDialog<bool>(
      context: context,
      builder: (_) => _DiscardDialog(count: _pages.length, l10n: l10n),
    );
    if (throwAway == true && mounted) Navigator.of(context).pop();
  }

  Future<void> _save() async {
    final services = widget.session.services;
    if (services == null) {
      setState(() => _notice = _Notice.locked);
      return;
    }
    setState(() {
      _notice = null;
      _phase = _Phase.saving;
    });
    try {
      final files = [
        for (var i = 0; i < _pages.length; i++)
          PickedFile(
            name: 'photo${i + 1}.jpg',
            bytes: _pages[i].photo.bytes,
            corners: _pages[i].photo.shownToNormalizedStored(
              _pages[i].corners,
              _pages[i].quarterTurns,
            ),
            quarterTurns: _pages[i].quarterTurns,
          ),
      ];
      final String? resultId;
      final appendTo = widget.appendToDocumentId;
      if (appendTo != null) {
        await services.importer.appendPages(appendTo, files);
        resultId = appendTo;
      } else {
        final ids = await services.importer.importFiles(
          files,
          asOneDocument: true,
        );
        resultId = ids.isEmpty ? null : ids.first;
      }
      if (!mounted) return;
      Navigator.of(context).pop(resultId);
    } on ImportClosedException {
      _saveFailed(_Notice.locked);
    } on StateError catch (e) {
      // Appending: the document is gone or in the trash.
      debugPrint('Saving the photos failed (${e.runtimeType})');
      _saveFailed(
        widget.appendToDocumentId != null ? _Notice.gone : _Notice.saveFailed,
      );
    } catch (e) {
      debugPrint('Saving the photos failed (${e.runtimeType})');
      _saveFailed(_Notice.saveFailed);
    }
  }

  void _saveFailed(_Notice notice) {
    if (!mounted) return;
    setState(() {
      _notice = notice;
      _phase = _Phase.review;
    });
  }

  // ---- build ------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    switch (_phase) {
      case _Phase.camera:
        return CaptureScreen(
          // A new viewfinder (and camera) for every visit.
          key: ValueKey('camera-$_insertAt-${_pages.length}'),
          session: widget.session,
          cameraFactory: widget.cameraFactory,
          pageNumber: _insertAt + 1,
          notice: _noticeText(l10n),
          onPhoto: _onPhoto,
          onCancel: _cameraCancelled,
        );
      case _Phase.working:
        return const _Working();
      case _Phase.review:
      case _Phase.saving:
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop && _phase == _Phase.review) unawaited(_cancel());
          },
          child: CaptureReview(
            pages: _pages,
            current: _current,
            busy: _phase == _Phase.saving,
            notice: _noticeText(l10n),
            onSelect: (i) => setState(() => _current = i),
            onChanged: _moved,
            onWholePhoto: _wholePhoto,
            onRotate: _rotate,
            onAddPage: _addPage,
            onRetake: _retake,
            onSave: () => unawaited(_save()),
            onCancel: () => unawaited(_cancel()),
          ),
        );
    }
  }
}

/// Shown while a photo is opened and its corners are looked for.
class _Working extends StatelessWidget {
  const _Working();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return PopScope(
      canPop: false,
      child: Scaffold(
        backgroundColor: AppColors.cameraBg,
        body: Center(
          child: Semantics(
            liveRegion: true,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const CircularProgressIndicator(color: AppColors.cameraAccent),
                const SizedBox(height: 16),
                Text(
                  l10n.pleaseWait,
                  style: AppText.body.copyWith(color: AppColors.cameraInkMuted),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// "Throw away these photos?" (handoff section 4, AppDialog pattern): a round
/// icon, the title, then "Keep the photos" (primary) and "Throw away".
class _DiscardDialog extends StatelessWidget {
  const _DiscardDialog({required this.count, required this.l10n});

  final int count;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Dialog(
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: Container(
                width: 52,
                height: 52,
                decoration: const BoxDecoration(
                  color: AppColors.warnBg,
                  shape: BoxShape.circle,
                ),
                child: const ExcludeSemantics(
                  child: Icon(
                    Icons.photo_camera_outlined,
                    size: 26,
                    color: AppColors.warnInk,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 16),
            Text(
              l10n.discardPhotosTitle(count),
              style: AppText.pageTitle.copyWith(fontSize: 25),
            ),
            const SizedBox(height: 8),
            Text(l10n.discardPhotosBody, style: AppText.body),
            const SizedBox(height: 16),
            PrimaryButton(
              label: l10n.keepPhotos,
              height: 56,
              onPressed: () => Navigator.of(context).pop(false),
            ),
            const SizedBox(height: 10),
            SecondaryButton(
              label: l10n.throwAway,
              height: 56,
              onPressed: () => Navigator.of(context).pop(true),
            ),
          ],
        ),
      ),
    );
  }
}
