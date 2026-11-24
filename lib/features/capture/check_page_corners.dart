import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

import '../../ai/cleanup_engine.dart' show Corners, UnsupportedImageException;
import '../../ai/exif_orientation.dart' show readImageSize;
import '../../ai/heic_decoder.dart';
import '../../ai/processing_queue.dart';
import '../../l10n/app_localizations.dart';
import '../unlock/session_controller.dart';
import 'corner_adjust_screen.dart';

/// How [checkPageCorners] ended.
enum CheckCornersResult {
  /// The corners were saved and the page was redone.
  saved,

  /// The person cancelled; nothing changed.
  cancelled,

  /// Something stopped it; a plain-words message was shown.
  failed,
}

/// Opens "Check the corners" for one page of a saved document and, when the
/// person saves, redoes that page with the new corners through the shared
/// processing queue. The original is never touched. The page's turn (Rotate) is
/// shown and can be changed there; it is saved with the corners.
///
/// Used by the "Needs checking" card (Task 17) and "Adjust corners" (Task 18).
///
/// The page's working image is what the queue uses: a JPEG or PNG original as
/// stored, a HEIC original through [heic] (upright JPEG). The corners start at
/// the page's stored ones, or the whole photo when it has none.
///
/// A processing failure does not throw from the queue: it is recorded in the
/// page, so the page is read again afterwards and a message is shown. A lock
/// meanwhile ([QueueClosedException]) says nothing was saved.
Future<CheckCornersResult> checkPageCorners(
  BuildContext context, {
  required SessionController session,
  required String documentId,
  required int pageIndex,
  HeicDecoder? heic,
}) async {
  final navigator = Navigator.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final l10n = AppLocalizations.of(context);

  void say(String message) =>
      messenger?.showSnackBar(SnackBar(content: Text(message)));

  final services = session.services;
  if (services == null) {
    say(l10n.notSavedLocked);
    return CheckCornersResult.failed;
  }
  // After every await the session must still be the same unlocked one; after
  // a lock nothing is read from the vault (the key is gone or going).
  bool alive() => session.isUnlocked && identical(session.services, services);

  final Uint8List working;
  final Corners start;
  final bool low;
  final int turns;
  try {
    final doc = await services.docs.get(documentId);
    if (!alive()) {
      say(l10n.notSavedLocked);
      return CheckCornersResult.failed;
    }
    if (pageIndex < 0 || pageIndex >= doc.pages.length) {
      say(l10n.documentGone);
      return CheckCornersResult.failed;
    }
    final page = doc.pages[pageIndex];
    final vault = session.vault;
    if (vault == null) {
      say(l10n.notSavedLocked);
      return CheckCornersResult.failed;
    }
    final original = await vault.blobs.get(page.originalBlobId);
    if (!alive()) {
      say(l10n.notSavedLocked);
      return CheckCornersResult.failed;
    }
    final mime = page.originalMime.toLowerCase();
    if (mime == 'image/heic' || mime == 'image/heif') {
      working = await (heic ?? AndroidHeicDecoder()).toJpeg(original);
      if (!alive()) {
        say(l10n.notSavedLocked);
        return CheckCornersResult.failed;
      }
    } else if (mime == 'image/jpeg' || mime == 'image/png') {
      working = original;
    } else {
      throw ArgumentError.value(page.originalMime, 'pageIndex', 'only image pages have corners');
    }
    final size = readImageSize(working);
    if (size == null) {
      throw const UnsupportedImageException('The page image has no readable header');
    }
    turns = page.quarterTurns;
    low = page.corners == null || page.needsCornerCheck;
    start = page.corners == null
        ? Corners.fullFrame(size.width, size.height)
        : Corners.fromNormalized(page.corners!, size.width, size.height);
  } on UnsupportedImageException {
    say(l10n.photoUnreadable);
    return CheckCornersResult.failed;
  } on StateError catch (e) {
    // Locked meanwhile, or the document is not there any more.
    debugPrint('Opening the page for its corners failed (${e.runtimeType})');
    say(alive() ? l10n.documentGone : l10n.notSavedLocked);
    return CheckCornersResult.failed;
  }

  if (!context.mounted) return CheckCornersResult.cancelled;
  final chosen = await navigator.push<CornerChoice>(
    MaterialPageRoute(
      builder: (_) => CornerAdjustScreen(
        image: working,
        initial: start,
        lowConfidence: low,
        initialQuarterTurns: turns,
      ),
    ),
  );
  if (chosen == null) return CheckCornersResult.cancelled;
  if (!alive()) {
    say(l10n.notSavedLocked);
    return CheckCornersResult.failed;
  }

  try {
    await services.queue.reprocessPage(
      documentId,
      pageIndex,
      corners: chosen.corners,
      quarterTurns: chosen.quarterTurns,
    );
    if (!alive()) {
      say(l10n.notSavedLocked);
      return CheckCornersResult.failed;
    }
    final after = (await services.docs.get(documentId)).pages[pageIndex];
    if (after.processingError != null) {
      say(l10n.couldNotProcessPage);
      return CheckCornersResult.failed;
    }
    return CheckCornersResult.saved;
  } on QueueClosedException {
    say(l10n.notSavedLocked);
    return CheckCornersResult.failed;
  } on StateError {
    say(alive() ? l10n.documentGone : l10n.notSavedLocked);
    return CheckCornersResult.failed;
  } catch (e) {
    debugPrint('Redoing the page failed (${e.runtimeType})');
    say(l10n.couldNotProcessPage);
    return CheckCornersResult.failed;
  }
}
