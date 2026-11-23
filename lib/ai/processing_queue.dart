// Task 14: the sequential background processing queue.
//
// One job at a time (thumbnails, cleanup, text reading are all heavy on an
// 8-12 GB phone). A job is "process this document" or "redo this page".
//
// Per image page: read the original (never modified, never stored again) ->
// working bytes (HEIC through the Android decoder) -> corners (given, or the
// edge detector, with a safety net) -> CleanupEngine.clean -> store the cleaned
// blob -> thumbnail of the CLEANED copy -> text reading of the cleaned copy ->
// ONE repository.update that applies only this queue's own fields. PDFs get a
// page-1 thumbnail and their text, nothing else. Suggestions (a date) are only
// ever suggestions: documentDateMs, source, category and total are never
// written here.
import 'dart:async';
import 'dart:collection';

import 'package:flutter/foundation.dart' show debugPrint, kDebugMode;

import '../core/vault/vault.dart';
import '../domain/document_repository.dart';
import '../domain/models.dart';
import 'cleanup_engine.dart';
import 'date_suggester.dart';
import 'edge_detector.dart';
import 'heic_decoder.dart';
import 'ocr_service.dart';
import 'thumbnailer.dart';

/// Thrown by [ProcessingQueue.reprocessPage] when the queue is closed, or when
/// [ProcessingQueue.close] dropped the job before it ran: the work did not happen.
class QueueClosedException implements Exception {
  const QueueClosedException();
  @override
  String toString() => 'QueueClosedException: the processing queue is closed';
}

class QueueStatus {
  const QueueStatus(this.pending, this.currentDocumentId);

  /// Jobs waiting (the running one is not counted).
  final int pending;

  /// The document of the running job, or null.
  final String? currentDocumentId;

  @override
  bool operator ==(Object other) =>
      other is QueueStatus && other.pending == pending && other.currentDocumentId == currentDocumentId;

  @override
  int get hashCode => Object.hash(pending, currentDocumentId);

  @override
  String toString() => 'QueueStatus(pending: $pending, current: $currentDocumentId)';
}

/// True when [xy] (x,y for TL,TR,BR,BL) is a strictly convex, non-degenerate
/// quadrilateral in that order: every turn goes the same way (clockwise on
/// screen). Zero area, a bow-tie, a concave quad and a mirrored order fail.
bool isConvexQuadInOrder(List<double> xy) {
  if (xy.length != 8) return false;
  for (var i = 0; i < 4; i++) {
    final a = i * 2, b = ((i + 1) % 4) * 2, c = ((i + 2) % 4) * 2;
    final cross = (xy[b] - xy[a]) * (xy[c + 1] - xy[b + 1]) - (xy[b + 1] - xy[a + 1]) * (xy[c] - xy[b]);
    if (!(cross > 1e-6)) return false;
  }
  return true;
}

class _Job {
  _Job(this.documentId, {this.pageOriginalBlobId, this.corners});
  final String documentId;

  /// Null: process every page that has no thumbnail yet. Set: redo only the page
  /// with this original blob (found by id, so a reorder cannot misdirect it).
  final String? pageOriginalBlobId;
  final Corners? corners;
  final Completer<void> done = Completer<void>();
}

enum _Kind { image, heic, pdf }

_Kind? _kindOf(String mime) => switch (mime.toLowerCase()) {
      'image/jpeg' || 'image/png' => _Kind.image,
      'image/heic' || 'image/heif' => _Kind.heic,
      'application/pdf' => _Kind.pdf,
      _ => null,
    };

class _PageResult {
  _PageResult({
    required this.thumbBlobId,
    required this.ocrText,
    this.cleanedBlobId,
    this.corners,
    this.needsCornerCheck = false,
    required this.isPdf,
  });
  final String? cleanedBlobId;
  final String thumbBlobId;
  final String ocrText;
  final List<double>? corners;
  final bool needsCornerCheck;
  final bool isPdf;
}

class ProcessingQueue {
  ProcessingQueue({
    required this._vault,
    required this._docs,
    required this._edges,
    required this._cleanup,
    required this._ocr,
    HeicDecoder? heic,
    DateTime Function()? today,
  })  : _heic = heic ?? AndroidHeicDecoder(),
        _today = today ?? DateTime.now,
        _thumbs = Thumbnailer();

  final Vault _vault;
  final DocumentRepository _docs;
  final EdgeDetector _edges;
  final CleanupEngine _cleanup;
  final OcrService _ocr;
  final HeicDecoder _heic;
  final DateTime Function() _today;
  final Thumbnailer _thumbs;

  final Queue<_Job> _jobs = Queue<_Job>();
  final StreamController<QueueStatus> _status = StreamController<QueueStatus>.broadcast();
  final List<Completer<void>> _idleWaiters = [];
  _Job? _running;
  Future<void>? _loop;
  bool _closed = false;

  /// Emits on every change of [QueueStatus].
  Stream<QueueStatus> get status => _status.stream;

  /// The state right now. A screen that opens while work is already queued
  /// starts from this (the stream does not replay) and then follows [status].
  QueueStatus get currentStatus => QueueStatus(_jobs.length, _running?.documentId);

  /// Adds a "process this document" job. Ignored after [close], and when a
  /// full-document job for it is already pending. While its job is running (or
  /// only a single-page redo is queued) one new job is queued: it picks up pages
  /// added in the meantime and skips pages that already have a thumbnail.
  void enqueue(String documentId) {
    if (_closed) return;
    if (_jobs.any((j) => j.documentId == documentId && j.pageOriginalBlobId == null)) return;
    _add(_Job(documentId));
  }

  /// Completes when nothing is pending or running (and the models were freed).
  Future<void> idle() {
    if (_loop == null && _jobs.isEmpty) return Future<void>.value();
    final c = Completer<void>();
    _idleWaiters.add(c);
    return c.future;
  }

  /// Redoes one image page through the same single queue and completes when the
  /// job is done. With [corners] (working-image pixels, TL,TR,BR,BL, convex) no
  /// detection runs. Throws [ArgumentError] before anything is queued for bad
  /// corners, an out-of-range index or a page that is not an image. A failure
  /// while processing is NOT thrown: it completes normally and is recorded in
  /// [DocPage.processingError], so the caller must re-read the page. After
  /// [close], and when [close] drops the job, it throws [QueueClosedException].
  Future<void> reprocessPage(String documentId, int pageIndex, {Corners? corners}) async {
    if (_closed) throw const QueueClosedException();
    if (corners != null && !isConvexQuadInOrder(corners.xy)) {
      throw ArgumentError.value(corners.xy, 'corners', 'must be a convex quad in order TL, TR, BR, BL');
    }
    final doc = await _docs.get(documentId);
    if (pageIndex < 0 || pageIndex >= doc.pages.length) {
      throw ArgumentError.value(pageIndex, 'pageIndex', 'no such page');
    }
    final page = doc.pages[pageIndex];
    final kind = _kindOf(page.originalMime);
    if (kind != _Kind.image && kind != _Kind.heic) {
      throw ArgumentError.value(page.originalMime, 'pageIndex', 'only image pages can be redone');
    }
    if (_closed) throw const QueueClosedException();
    final job = _Job(documentId, pageOriginalBlobId: page.originalBlobId, corners: corners);
    _add(job);
    await job.done.future;
  }

  /// Stops taking jobs, drops the pending ones (a dropped reprocessPage fails with QueueClosedException; a
  /// dropped document job just completes), and waits for the running one. Call before the
  /// vault key is dropped. A second call is fine.
  Future<void> close() async {
    _closed = true;
    final dropped = _jobs.toList();
    _jobs.clear();
    for (final j in dropped) {
      if (j.done.isCompleted) continue;
      // Only a caller of reprocessPage listens; a document job has no listener.
      if (j.pageOriginalBlobId != null) {
        j.done.completeError(const QueueClosedException());
      } else {
        j.done.complete();
      }
    }
    _emit();
    await _loop;
    if (!_status.isClosed) await _status.close();
  }

  void _add(_Job job) {
    _jobs.add(job);
    _emit();
    _loop ??= Future<void>.microtask(_run);
  }

  void _emit() {
    if (_status.isClosed) return;
    _status.add(QueueStatus(_jobs.length, _running?.documentId));
  }

  Future<void> _run() async {
    while (true) {
      while (!_closed && _jobs.isNotEmpty) {
        final job = _jobs.removeFirst();
        _running = job;
        _emit();
        try {
          await _processJob(job);
        } catch (e, st) {
          // Anything that is not a page failure (for example an unreadable
          // record): nothing to record it on, so a local report only.
          debugPrint('Processing job for ${job.documentId} failed: $e\n$st');
        }
        _running = null;
        _emit();
        if (!job.done.isCompleted) job.done.complete();
      }
      // Idle: free the models (about 400 MB; also clears a broken session).
      // Both are reusable by a later job.
      await _disposeModels();
      if (_closed || _jobs.isEmpty) break;
    }
    _loop = null;
    final waiters = List.of(_idleWaiters);
    _idleWaiters.clear();
    for (final w in waiters) {
      w.complete();
    }
  }

  Future<void> _disposeModels() async {
    try {
      await _edges.dispose();
    } catch (e) {
      debugPrint('Freeing the edge model failed: $e');
    }
    try {
      await _ocr.dispose();
    } catch (e) {
      debugPrint('Freeing the text reader failed: $e');
    }
  }

  Future<void> _processJob(_Job job) async {
    final KeeperDocument doc;
    try {
      doc = await _docs.get(job.documentId);
    } on StateError {
      return; // gone
    }
    final isFullJob = job.pageOriginalBlobId == null;
    final targets = <(String, String, List<double>?)>[
      for (final p in doc.pages)
        if (_kindOf(p.originalMime) != null &&
            (!isFullJob ? p.originalBlobId == job.pageOriginalBlobId : p.thumbBlobId == null))
          // A full job honours corners the user already set (the capture flow
          // saves them with the page); a single-page redo detects unless it
          // was given corners.
          (p.originalBlobId, p.originalMime, isFullJob ? p.corners : null),
    ];
    for (final (originalId, mime, stored) in targets) {
      await _processPage(job.documentId, originalId, mime, job.corners, stored);
    }
    if (targets.isNotEmpty) await _suggestDate(job.documentId);
  }

  Future<void> _processPage(
    String docId,
    String originalId,
    String mime,
    Corners? userCorners,
    List<double>? storedCorners,
  ) async {
    final created = <String>[];
    try {
      final r = _kindOf(mime) == _Kind.pdf
          ? await _computePdf(originalId, created)
          : await _computeImage(originalId, _kindOf(mime)!, userCorners, storedCorners, created);
      final old = await _apply(docId, originalId, r);
      if (old == null) {
        // The document or the page is gone: nothing may point at what we made.
        await _deleteAll(created);
        return;
      }
      await _deleteAll(old.where((id) => !created.contains(id)));
    } catch (e, st) {
      debugPrint('Processing a page of $docId failed: $e\n$st');
      await _deleteAll(created);
      await _recordError(docId, originalId, _describe(e));
    }
  }

  Future<_PageResult> _computeImage(
    String originalId,
    _Kind kind,
    Corners? userCorners,
    List<double>? storedCorners,
    List<String> created,
  ) async {
    final clock = Stopwatch()..start();
    int lap() {
      final ms = clock.elapsedMilliseconds;
      clock.reset();
      return ms;
    }

    final original = await _vault.blobs.get(originalId);
    final working = kind == _Kind.heic ? await _heic.toJpeg(original) : original;
    final size = await _thumbs.sizeOf(working);
    final sizeMs = lap();

    var detectNote = 'skipped';
    final Corners corners;
    final bool check;
    // Corners the user set in the capture flow: used as they are, no detection.
    final saved = userCorners == null && storedCorners != null
        ? Corners.fromNormalized(storedCorners, size.width, size.height)
        : null;
    if (userCorners != null) {
      corners = userCorners;
      check = false;
    } else if (saved != null && isConvexQuadInOrder(saved.xy)) {
      corners = saved;
      check = false;
    } else {
      final det = await _edges.detect(working);
      detectNote = '${lap()}ms';
      if (isConvexQuadInOrder(det.corners.xy)) {
        corners = det.corners;
        check = det.usedFallback;
      } else {
        // Safety net: never trust a quad that cannot be a page.
        corners = Corners.fullFrame(size.width, size.height);
        check = true;
      }
    }

    lap();
    final cleaned = await _cleanup.clean(working, corners);
    final cleanedId = await _vault.blobs.put(cleaned);
    created.add(cleanedId);
    final cleanMs = lap();
    final thumb = await _thumbs.fromImage(cleaned);
    final thumbId = await _vault.blobs.put(thumb);
    created.add(thumbId);
    final thumbMs = lap();
    final text = (await _ocr.readImage(cleaned)).text;
    final ocrMs = lap();
    if (kDebugMode) {
      // For the phone session: times only, no content, a short id prefix.
      debugPrint(
        'queue timing page ${originalId.replaceAll('-', '').padRight(6, '0').substring(0, 6)}: '
        'sizeOf=${sizeMs}ms detect=$detectNote cleanup=${cleanMs}ms thumb=${thumbMs}ms ocr=${ocrMs}ms',
      );
    }
    return _PageResult(
      cleanedBlobId: cleanedId,
      thumbBlobId: thumbId,
      ocrText: text,
      corners: corners.toNormalized(size.width, size.height),
      needsCornerCheck: check,
      isPdf: false,
    );
  }

  Future<_PageResult> _computePdf(String originalId, List<String> created) async {
    final pdf = await _vault.blobs.get(originalId);
    final thumb = await _thumbs.fromPdf(pdf);
    final thumbId = await _vault.blobs.put(thumb);
    created.add(thumbId);
    final text = (await _ocr.readPdf(pdf)).text;
    return _PageResult(thumbBlobId: thumbId, ocrText: text, isPdf: true);
  }

  /// Applies only this queue's fields to the page found by its original blob.
  /// Returns the derived blobs it replaced, or null when the document or the
  /// page is gone.
  Future<List<String>?> _apply(String docId, String originalId, _PageResult r) async {
    var found = false;
    var old = <String>[];
    final saved = await _docs.update(docId, (d) {
      final i = d.pages.indexWhere((p) => p.originalBlobId == originalId);
      if (i < 0) return;
      final p = d.pages[i];
      old = [
        if (p.cleanedBlobId != null) p.cleanedBlobId!,
        if (p.thumbBlobId != null) p.thumbBlobId!,
      ];
      if (!r.isPdf) {
        p.cleanedBlobId = r.cleanedBlobId;
        p.corners = r.corners;
        p.needsCornerCheck = r.needsCornerCheck;
      }
      p.thumbBlobId = r.thumbBlobId;
      p.ocrText = r.ocrText;
      p.processingError = null;
      found = true;
    });
    return (saved == null || !found) ? null : old;
  }

  Future<void> _recordError(String docId, String originalId, String message) async {
    try {
      await _docs.update(docId, (d) {
        for (final p in d.pages) {
          if (p.originalBlobId == originalId) p.processingError = message;
        }
      });
    } catch (e) {
      debugPrint('Recording the processing error failed: $e');
    }
  }

  /// Date suggestion from the pages' text, in page order. Only a suggestion,
  /// and only while the person has not set a document date.
  Future<void> _suggestDate(String docId) async {
    try {
      final d = await _docs.get(docId);
      final text = d.pages.map((p) => p.ocrText).join('\n\n');
      final s = suggestDate(text, today: _today());
      if (s == null) return;
      final iso = '${s.date.year.toString().padLeft(4, '0')}-'
          '${s.date.month.toString().padLeft(2, '0')}-'
          '${s.date.day.toString().padLeft(2, '0')}';
      await _docs.update(docId, (x) {
        if (x.documentDateMs != null) return;
        x.suggestedDateIso = iso;
        x.suggestedDateText = s.text;
        x.suggestedDateAmbiguous = s.ambiguous;
      });
    } on StateError {
      // document gone
    } catch (e) {
      debugPrint('The date suggestion for $docId failed: $e');
    }
  }

  /// Derived blobs only: callers never pass an original or a source PDF.
  Future<void> _deleteAll(Iterable<String> ids) async {
    for (final id in ids.toList()) {
      try {
        await _vault.blobs.delete(id);
      } catch (e) {
        debugPrint('Deleting blob $id failed: $e');
      }
    }
  }

  String _describe(Object e) {
    final s = e.toString();
    final t = e.runtimeType.toString();
    final text = s.startsWith(t) ? s : '$t: $s';
    return text.length > 300 ? text.substring(0, 300) : text;
  }
}

