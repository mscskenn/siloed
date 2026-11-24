// Task 14: the sequential processing queue. Real Vault in a temp dir, real
// CleanupEngine/Thumbnailer/pdfrx, fake EdgeDetector, OcrService and
// HeicDecoder (ML Kit and ONNX are Android only). Synthetic images only.
import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:dockeeper/ai/heic_decoder.dart';
import 'package:dockeeper/ai/ocr_service.dart';
import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:flutter/foundation.dart' show DebugPrintCallback, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../domain/helpers.dart';
import 'package:dockeeper/features/import/import_service.dart';

/// Records how many fakes are inside a job step at the same time.
class Tracker {
  int running = 0;
  int max = 0;
  Future<T> run<T>(Future<T> Function() body) async {
    running++;
    if (running > max) max = running;
    try {
      return await body();
    } finally {
      running--;
    }
  }
}

/// 600x400 white page with a dark block (valid JPEG).
Uint8List pageJpeg({int w = 600, int h = 400}) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(255, 255, 255, 0));
  cv.rectangle(m, cv.Rect(w ~/ 10, h ~/ 10, w ~/ 2, h ~/ 4), cv.Scalar(40, 40, 40, 0), thickness: -1);
  final (ok, out) = cv.imencode('.jpg', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

(int, int) sizeOfJpeg(Uint8List b) {
  final m = cv.imdecode(b, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  final r = (m.cols, m.rows);
  m.dispose();
  return r;
}

class FakeEdges implements EdgeDetector {
  FakeEdges(this.tracker);
  final Tracker tracker;
  int calls = 0, disposed = 0;
  EdgeDetection Function(Uint8List bytes) result = (_) => EdgeDetection(
      Corners([60, 40, 540, 40, 540, 360, 60, 360]), 0.9, false);
  Future<void> Function()? onDetect;
  final seen = <Uint8List>[];

  @override
  Future<EdgeDetection> detect(Uint8List imageBytes) => tracker.run(() async {
        calls++;
        seen.add(imageBytes);
        await Future<void>.delayed(const Duration(milliseconds: 2));
        await onDetect?.call();
        return result(imageBytes);
      });

  @override
  Future<void> dispose() async => disposed++;
}

/// The real engine, with call recording, a gate and an injectable failure.
class TrackedCleanup extends CleanupEngine {
  TrackedCleanup(this.tracker);
  final Tracker tracker;
  final calls = <(Uint8List, Corners)>[];

  /// The quarterTurns of each call, in the same order as [calls].
  final turns = <int>[];
  Future<void> Function(int callNo)? gate;
  bool Function(int callNo)? failOn;

  @override
  Future<Uint8List> clean(Uint8List sourceImageBytes, Corners corners,
      {GlobalAdjust adjust = GlobalAdjust.gentle, int quarterTurns = 0}) {
    return tracker.run(() async {
      calls.add((sourceImageBytes, corners));
      turns.add(quarterTurns);
      final n = calls.length;
      await gate?.call(n);
      if (failOn?.call(n) ?? false) throw StateError('cleanup failed #$n');
      return super.clean(sourceImageBytes, corners, adjust: adjust, quarterTurns: quarterTurns);
    });
  }
}

class FakeOcr implements OcrService {
  FakeOcr(this.tracker);
  final Tracker tracker;
  int imageCalls = 0, pdfCalls = 0, disposed = 0;
  String Function(int n) text = (n) => 'text $n';
  String pdfText = 'pdf words';

  @override
  Future<OcrResult> readImage(Uint8List imageBytes) => tracker.run(() async {
        imageCalls++;
        await Future<void>.delayed(const Duration(milliseconds: 2));
        return OcrResult(text: text(imageCalls));
      });

  @override
  Future<OcrResult> readPdf(Uint8List pdfBytes) => tracker.run(() async {
        pdfCalls++;
        return OcrResult(text: pdfText);
      });

  @override
  Future<void> dispose() async => disposed++;
}

class FakeHeic implements HeicDecoder {
  FakeHeic(this.out);
  final Uint8List out;
  final inputs = <Uint8List>[];
  @override
  Future<Uint8List> toJpeg(Uint8List heic) async {
    inputs.add(heic);
    return out;
  }
}

Future<String> sha(Uint8List b) async =>
    (await Sha256().hash(b)).bytes.map((x) => x.toRadixString(16).padLeft(2, '0')).join();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory dir;
  late Vault vault;
  late DocumentRepository repo;
  late Tracker tracker;
  late FakeEdges edges;
  late TrackedCleanup cleanup;
  late FakeOcr ocr;
  late ProcessingQueue queue;
  late FakeHeic heic;
  late Directory fakeTemp;
  late DebugPrintCallback originalDebugPrint;

  setUpAll(() async {
    // pdfrxFlutterInitialize asks path_provider for the temp dir; no plugin on the host.
    fakeTemp = await Directory.systemTemp.createTemp('queue_test_temp');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async => fakeTemp.path);
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null);
    if (fakeTemp.existsSync()) await fakeTemp.delete(recursive: true);
  });

  ProcessingQueue newQueue() => ProcessingQueue(
        vault: vault,
        docs: repo,
        edges: edges,
        cleanup: cleanup,
        ocr: ocr,
        heic: heic,
        today: () => DateTime(2026, 11, 23),
      );

  setUp(() async {
    originalDebugPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {};
    dir = await Directory.systemTemp.createTemp('queue_');
    vault = await openTestVault(dir);
    repo = DocumentRepository(vault);
    tracker = Tracker();
    edges = FakeEdges(tracker);
    cleanup = TrackedCleanup(tracker);
    ocr = FakeOcr(tracker);
    heic = FakeHeic(pageJpeg());
    queue = newQueue();
  });

  tearDown(() async {
    await queue.close();
    debugPrint = originalDebugPrint;
    await dir.delete(recursive: true);
  });

  /// Stores [bytes] as the original and saves a one-page document.
  Future<KeeperDocument> addDoc(String id, {Uint8List? bytes, String mime = 'image/jpeg'}) async {
    final blob = await vault.blobs.put(bytes ?? pageJpeg());
    final d = sampleDoc(id, pages: [DocPage(originalBlobId: blob, originalMime: mime)]);
    await repo.save(d);
    return d;
  }

  Future<Set<String>> referenced() async =>
      {for (final d in await repo.loadAll()) ...referencedBlobIds(d)};

  Future<void> expectNoOrphans() async =>
      expect((await vault.blobs.listIds()).toSet(), await referenced());

  group('processing one page', () {
    test('a processed page gets cleaned, thumb and ocr text; the original is untouched', () async {
      final original = pageJpeg();
      final d = await addDoc('d1', bytes: original);
      final originalId = d.pages.single.originalBlobId;
      final before = await sha(await vault.blobs.get(originalId));

      queue.enqueue('d1');
      await queue.idle();

      final p = (await repo.get('d1')).pages.single;
      expect(p.originalBlobId, originalId);
      expect(await sha(await vault.blobs.get(originalId)), before);
      expect(await sha(original), before);
      expect(p.cleanedBlobId, isNotNull);
      expect(p.thumbBlobId, isNotNull);
      expect(p.ocrText, 'text 1');
      expect(p.processingError, isNull);
      expect(p.needsCornerCheck, isFalse);
      // corners are stored normalised against the stored frame (600x400)
      expect(p.corners, [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]);
      final cleaned = await vault.blobs.get(p.cleanedBlobId!);
      expect(sizeOfJpeg(cleaned), (480, 320));
      // the thumbnail is made from the CLEANED copy: long edge 400, JPEG
      final thumb = await vault.blobs.get(p.thumbBlobId!);
      expect(thumb[0], 0xFF);
      expect(thumb[1], 0xD8);
      expect(sizeOfJpeg(thumb), (400, 267));
      expect(ocr.imageCalls, 1);
      await expectNoOrphans();
    });

    test('a small page is never upscaled to 400', () async {
      await addDoc('d1', bytes: pageJpeg(w: 200, h: 100));
      edges.result = (_) => EdgeDetection(Corners.fullFrame(200, 100), 0.9, false);
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(sizeOfJpeg(await vault.blobs.get(p.thumbBlobId!)), (200, 100));
    });

    test('documentDateMs stays null; suggestedDateIso is set, flagged when ambiguous', () async {
      await addDoc('d1');
      ocr.text = (_) => 'Receipt\nDate: 14 March 2026\nTotal 10';
      queue.enqueue('d1');
      await queue.idle();
      var d = await repo.get('d1');
      expect(d.documentDateMs, isNull);
      expect(d.suggestedDateIso, '2026-03-14');
      expect(d.suggestedDateText, '14 March 2026');
      expect(d.suggestedDateAmbiguous, isFalse);
      expect(d.source, 'camera');
      expect(d.category, 'receipt');
      expect(d.total, '12.50');

      await addDoc('d2');
      ocr.text = (_) => 'Date 03/04/2026';
      queue.enqueue('d2');
      await queue.idle();
      d = await repo.get('d2');
      expect(d.suggestedDateIso, '2026-03-04');
      expect(d.suggestedDateText, '03/04/2026');
      expect(d.suggestedDateAmbiguous, isTrue);
      expect(d.documentDateMs, isNull);
    });

    test('no date in the text leaves an existing suggestion untouched', () async {
      final d = await addDoc('d1');
      await repo.update(d.id, (x) {
        x.suggestedDateIso = '2026-01-02';
        x.suggestedDateText = '1/2/26';
        x.suggestedDateAmbiguous = true;
      });
      ocr.text = (_) => 'nothing to see';
      queue.enqueue('d1');
      await queue.idle();
      final back = await repo.get('d1');
      expect(back.suggestedDateIso, '2026-01-02');
      expect(back.suggestedDateText, '1/2/26');
      expect(back.suggestedDateAmbiguous, isTrue);
    });

    test('a document date the user already set is never replaced by a suggestion', () async {
      final d = await addDoc('d1');
      await repo.update(d.id, (x) => x.documentDateMs = 12345);
      ocr.text = (_) => 'Date: 14 March 2026';
      queue.enqueue('d1');
      await queue.idle();
      final back = await repo.get('d1');
      expect(back.documentDateMs, 12345);
      expect(back.suggestedDateIso, isNull);
      expect(back.suggestedDateText, isNull);
    });

    test('a fallback detection sets needsCornerCheck', () async {
      await addDoc('d1');
      edges.result = (_) => EdgeDetection(Corners.fullFrame(600, 400), 0.3, true);
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.needsCornerCheck, isTrue);
      expect(p.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
      expect(p.cleanedBlobId, isNotNull);
    });

    test('a detected quad that is not convex in order becomes the full frame with needsCornerCheck', () async {
      for (final bad in <List<double>>[
        [60, 40, 540, 360, 540, 40, 60, 360], // bow-tie
        [60, 40, 540, 40, 300, 100, 60, 360], // concave
        [10, 10, 10, 10, 10, 10, 10, 10], // zero area
        [540, 40, 60, 40, 60, 360, 540, 360], // wrong order (mirrored)
      ]) {
        final id = 'd${bad.hashCode}';
        await addDoc(id);
        edges.result = (_) => EdgeDetection(Corners(bad), 0.95, false);
        cleanup.calls.clear();
        queue.enqueue(id);
        await queue.idle();
        final p = (await repo.get(id)).pages.single;
        expect(p.needsCornerCheck, isTrue, reason: '$bad');
        expect(cleanup.calls.single.$2.xy, Corners.fullFrame(600, 400).xy, reason: '$bad');
        expect(p.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
        expect(p.cleanedBlobId, isNotNull);
      }
    });

    test('an unsupported mime is left alone: no thumb, no error', () async {
      final d = await addDoc('d1', mime: 'text/plain');
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.thumbBlobId, isNull);
      expect(p.cleanedBlobId, isNull);
      expect(p.processingError, isNull);
      expect(p.originalBlobId, d.pages.single.originalBlobId);
      expect(edges.calls, 0);
    });

    test('a page that is already processed is not processed again by enqueue', () async {
      await addDoc('d1');
      queue.enqueue('d1');
      await queue.idle();
      queue.enqueue('d1');
      await queue.idle();
      expect(cleanup.calls, hasLength(1));
    });

    test('every page of a document is processed, in order', () async {
      final b1 = await vault.blobs.put(pageJpeg());
      final b2 = await vault.blobs.put(pageJpeg(w: 300, h: 200));
      await repo.save(sampleDoc('d1', pages: [
        DocPage(originalBlobId: b1, originalMime: 'image/jpeg'),
        DocPage(originalBlobId: b2, originalMime: 'image/jpeg'),
      ]));
      edges.result = (bytes) {
        final (w, h) = sizeOfJpeg(bytes);
        return EdgeDetection(Corners.fullFrame(w, h), 0.9, false);
      };
      ocr.text = (n) => n == 1 ? 'first 14 March 2026' : 'second';
      queue.enqueue('d1');
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.pages.map((p) => p.ocrText), ['first 14 March 2026', 'second']);
      expect(d.pages.every((p) => p.thumbBlobId != null && p.cleanedBlobId != null), isTrue);
      expect(d.suggestedDateIso, '2026-03-14');
    });
  });

  group('queue behaviour', () {
    test('never more than one job at a time with 5 enqueued', () async {
      for (var i = 1; i <= 5; i++) {
        await addDoc('d$i');
      }
      final statuses = <QueueStatus>[];
      final sub = queue.status.listen(statuses.add);
      for (var i = 1; i <= 5; i++) {
        queue.enqueue('d$i');
      }
      await queue.idle();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();

      expect(tracker.max, 1);
      for (var i = 1; i <= 5; i++) {
        final p = (await repo.get('d$i')).pages.single;
        expect(p.thumbBlobId, isNotNull, reason: 'd$i');
      }
      expect(statuses.any((s) => s.pending == 4 && s.currentDocumentId == 'd1'), isTrue);
      expect(statuses.map((s) => s.currentDocumentId).whereType<String>().toSet(),
          {'d1', 'd2', 'd3', 'd4', 'd5'});
      expect(statuses.last.pending, 0);
      expect(statuses.last.currentDocumentId, isNull);
    });

    test('a page added while the document runs is processed by a follow-up enqueue', () async {
      await addDoc('d1');
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d1');
      await entered.future;
      final extra = await vault.blobs.put(pageJpeg());
      await repo.update('d1', (d) => d.pages.add(DocPage(originalBlobId: extra, originalMime: 'image/jpeg')));
      queue.enqueue('d1'); // the first job is running: one follow-up job is queued
      queue.enqueue('d1'); // a full job is now pending: ignored
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.pages, hasLength(2));
      expect(d.pages.every((p) => p.cleanedBlobId != null && p.thumbBlobId != null), isTrue);
      expect(cleanup.calls, hasLength(2), reason: 'the follow-up skips the page that already has a thumbnail');
      await expectNoOrphans();
    });

    test('18a: appendPages while the document job runs: new pages are processed, old ones not redone, no orphans', () async {
      await addDoc('d1');
      final importer = ImportService(vault, repo, queue, nowMs: () => 1700000000000);
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d1');
      await entered.future; // the first page is being cleaned
      await importer.appendPages('d1', [
        PickedFile(name: 'b.jpg', bytes: pageJpeg()),
        PickedFile(name: 'c.jpg', bytes: pageJpeg(), corners: const [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]),
      ]);
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.pages, hasLength(3));
      expect(d.pages.every((p) => p.cleanedBlobId != null && p.thumbBlobId != null && p.processingError == null), isTrue);
      expect(cleanup.calls, hasLength(3), reason: 'one cleanup per page: the old page is not redone');
      expect(d.pages[2].corners, const [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9], reason: 'corners the person set are kept');
      expect(edges.calls, 2, reason: 'no detector run for the page that has corners');
      await expectNoOrphans();
    });

    test('18a: a page removed while the queue is redoing it leaves no orphan and no dangling id', () async {
      final a = await addDoc('d1');
      final secondOriginal = await vault.blobs.put(pageJpeg());
      await repo.update('d1', (d) => d.pages.add(DocPage(originalBlobId: secondOriginal, originalMime: 'image/jpeg')));
      final firstOriginal = a.pages.single.originalBlobId;
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d1');
      await entered.future; // page 1 is being cleaned right now
      await repo.removePage('d1', firstOriginal);
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.pages.map((p) => p.originalBlobId), [secondOriginal]);
      expect(d.pages.single.cleanedBlobId, isNotNull);
      expect(d.pages.single.thumbBlobId, isNotNull);
      expect(d.pages.single.processingError, isNull);
      await expectNoOrphans();
      for (final id in referencedBlobIds(d)) {
        await vault.blobs.get(id); // no dangling id: every blob opens
      }
    });

    test('18a: a page removed before the queue reaches it leaves no orphan', () async {
      final a = await addDoc('d1');
      final secondOriginal = await vault.blobs.put(pageJpeg());
      await repo.update('d1', (d) => d.pages.add(DocPage(originalBlobId: secondOriginal, originalMime: 'image/jpeg')));
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d1');
      await entered.future; // page 1 is busy; page 2 is waiting its turn
      await repo.removePage('d1', secondOriginal);
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.pages.map((p) => p.originalBlobId), [a.pages.single.originalBlobId]);
      expect(d.pages.single.thumbBlobId, isNotNull);
      expect(d.pages.single.processingError, isNull);
      await expectNoOrphans();
    });

    test('a pending reprocess job does not swallow a full-document enqueue', () async {
      await addDoc('d1');
      await addDoc('d2');
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      final seen = <QueueStatus>[];
      final sub = queue.status.listen(seen.add);
      queue.enqueue('d2');
      await entered.future;
      final redo = queue.reprocessPage('d1', 0);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      queue.enqueue('d1');
      await Future<void>.delayed(const Duration(milliseconds: 5));
      release.complete();
      await redo;
      await queue.idle();
      await Future<void>.delayed(Duration.zero);
      await sub.cancel();
      expect(seen.any((s) => s.pending == 2), isTrue, reason: 'reprocess job and full job both queued');
      expect(seen.last.pending, 0);
      expect((await repo.get('d1')).pages.single.thumbBlobId, isNotNull);
    });

    test('enqueueing a document that is already pending or running is ignored', () async {
      await addDoc('d1');
      await addDoc('d2');
      queue.enqueue('d1');
      queue.enqueue('d1');
      queue.enqueue('d2');
      queue.enqueue('d2');
      await queue.idle();
      expect(cleanup.calls, hasLength(2));
    });

    test('idle() completes at once when nothing was enqueued', () async {
      await queue.idle().timeout(const Duration(seconds: 2));
    });

    test('a failure in one document is recorded on its page and the queue continues', () async {
      for (var i = 1; i <= 3; i++) {
        await addDoc('d$i');
      }
      cleanup.failOn = (n) => n == 2;
      for (var i = 1; i <= 3; i++) {
        queue.enqueue('d$i');
      }
      await queue.idle();
      final p1 = (await repo.get('d1')).pages.single;
      final p2 = (await repo.get('d2')).pages.single;
      final p3 = (await repo.get('d3')).pages.single;
      expect(p1.thumbBlobId, isNotNull);
      expect(p2.thumbBlobId, isNull);
      expect(p2.cleanedBlobId, isNull);
      expect(p2.processingError, contains('cleanup failed #2'));
      expect(p3.thumbBlobId, isNotNull);
      expect(p3.processingError, isNull);
      await expectNoOrphans();
    });

    test('a failure after blobs were stored (ocr step) deletes them: no orphans', () async {
      await addDoc('d1');
      final failing = _ThrowingOcr(tracker);
      queue = ProcessingQueue(
          vault: vault, docs: repo, edges: edges, cleanup: cleanup, ocr: failing, heic: heic);
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.cleanedBlobId, isNull);
      expect(p.thumbBlobId, isNull);
      expect(p.processingError, contains('ocr broke'));
      await expectNoOrphans();
      expect((await vault.blobs.listIds()), hasLength(1)); // only the original
    });

    test('a missing original blob is recorded as a page failure', () async {
      await addDoc('d1');
      final d = await repo.get('d1');
      await vault.blobs.delete(d.pages.single.originalBlobId);
      queue.enqueue('d1');
      await queue.idle();
      expect((await repo.get('d1')).pages.single.processingError, isNotNull);
    });

    test('an undecodable original is recorded as a page failure', () async {
      await addDoc('d1', bytes: Uint8List.fromList([1, 2, 3, 4]));
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.processingError, contains('UnsupportedImageException'));
      expect(p.thumbBlobId, isNull);
      await expectNoOrphans();
    });

    test('a document deleted while it is processed leaves no orphan blobs', () async {
      await addDoc('d1');
      cleanup.gate = (_) async {
        await vault.records.tombstone('d1', nowMs: 5, deviceId: 'dev-test');
      };
      queue.enqueue('d1');
      await queue.idle();
      // the original is not referenced by any document any more (purge's job),
      // the job's own blobs must be gone.
      expect((await vault.blobs.listIds()), hasLength(1));
    });

    test('a page removed from the document while processing: the new blobs are deleted', () async {
      final d = await addDoc('d1');
      cleanup.gate = (_) async {
        final other = await vault.blobs.put(pageJpeg());
        await repo.update('d1', (x) => x.pages = [DocPage(originalBlobId: other, originalMime: 'image/jpeg')]);
      };
      queue.enqueue('d1');
      await queue.idle();
      final now = await repo.get('d1');
      expect(now.pages.single.originalBlobId, isNot(d.pages.single.originalBlobId));
      expect(now.pages.single.thumbBlobId, isNull);
      // old original (still stored) + the replacement original; nothing else
      expect((await vault.blobs.listIds()), hasLength(2));
    });

    test('a user edit made while the queue works is kept (no lost update)', () async {
      await addDoc('d1');
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (_) async {
        entered.complete();
        await release.future;
      };
      ocr.text = (_) => 'Date: 14 March 2026';
      queue.enqueue('d1');
      await entered.future;
      await repo.update('d1', (d) {
        d.source = 'import';
        d.category = 'bill';
        d.total = '99';
      });
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.source, 'import');
      expect(d.category, 'bill');
      expect(d.total, '99');
      expect(d.pages.single.thumbBlobId, isNotNull);
      expect(d.suggestedDateIso, '2026-03-14');
    });

    test('a document date entered while the queue works is not replaced by a suggestion', () async {
      await addDoc('d1');
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (_) async {
        entered.complete();
        await release.future;
      };
      ocr.text = (_) => 'Date: 14 March 2026';
      queue.enqueue('d1');
      await entered.future;
      await repo.update('d1', (d) => d.documentDateMs = 777);
      release.complete();
      await queue.idle();
      final d = await repo.get('d1');
      expect(d.documentDateMs, 777);
      expect(d.suggestedDateIso, isNull);
    });

    test('edges and ocr are disposed when the queue becomes idle; a later job still works', () async {
      await addDoc('d1');
      await addDoc('d2');
      queue.enqueue('d1');
      queue.enqueue('d2');
      await queue.idle();
      expect(edges.disposed, 1);
      expect(ocr.disposed, 1);
      await addDoc('d3');
      queue.enqueue('d3');
      await queue.idle();
      expect(edges.disposed, 2);
      expect(ocr.disposed, 2);
      expect((await repo.get('d3')).pages.single.thumbBlobId, isNotNull);
    });

    test('close() drops pending jobs, waits for the running one, and later enqueues do nothing', () async {
      for (var i = 1; i <= 3; i++) {
        await addDoc('d$i');
      }
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      for (var i = 1; i <= 3; i++) {
        queue.enqueue('d$i');
      }
      await entered.future;
      var closed = false;
      final closing = queue.close().then((_) => closed = true);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(closed, isFalse, reason: 'must wait for the running job');
      release.complete();
      await closing;
      expect((await repo.get('d1')).pages.single.thumbBlobId, isNotNull);
      expect((await repo.get('d2')).pages.single.thumbBlobId, isNull);
      expect((await repo.get('d3')).pages.single.thumbBlobId, isNull);
      queue.enqueue('d2');
      await queue.idle();
      expect((await repo.get('d2')).pages.single.thumbBlobId, isNull);
      await queue.close(); // twice is fine
    });
  });

  group('reprocessPage', () {
    test('new corners replace the cleaned and thumb blobs and delete the old ones', () async {
      await addDoc('d1');
      queue.enqueue('d1');
      await queue.idle();
      final first = (await repo.get('d1')).pages.single;
      final oldCleaned = first.cleanedBlobId!, oldThumb = first.thumbBlobId!;
      final detectCalls = edges.calls;
      final original = await sha(await vault.blobs.get(first.originalBlobId));

      await queue.reprocessPage('d1', 0, corners: Corners([100, 50, 500, 50, 500, 350, 100, 350]));

      final p = (await repo.get('d1')).pages.single;
      expect(p.originalBlobId, first.originalBlobId);
      expect(await sha(await vault.blobs.get(p.originalBlobId)), original);
      expect(p.cleanedBlobId, isNot(oldCleaned));
      expect(p.thumbBlobId, isNot(oldThumb));
      expect(await vault.blobs.listIds(), isNot(contains(oldCleaned)));
      expect(await vault.blobs.listIds(), isNot(contains(oldThumb)));
      expect(sizeOfJpeg(await vault.blobs.get(p.cleanedBlobId!)), (400, 300));
      expect(edges.calls, detectCalls, reason: 'no detection when corners are given');
      expect(p.corners!.map((v) => double.parse(v.toStringAsFixed(4))).toList(),
          [0.1667, 0.125, 0.8333, 0.125, 0.8333, 0.875, 0.1667, 0.875]);
      expect(p.needsCornerCheck, isFalse);
      await expectNoOrphans();
    });

    test('without corners it detects again and clears needsCornerCheck when found', () async {
      await addDoc('d1');
      edges.result = (_) => EdgeDetection(Corners.fullFrame(600, 400), 0.2, true);
      queue.enqueue('d1');
      await queue.idle();
      expect((await repo.get('d1')).pages.single.needsCornerCheck, isTrue);
      edges.result = (_) => EdgeDetection(Corners([60, 40, 540, 40, 540, 360, 60, 360]), 0.9, false);
      await queue.reprocessPage('d1', 0);
      expect((await repo.get('d1')).pages.single.needsCornerCheck, isFalse);
    });

    test('runs through the same single queue, never next to another job', () async {
      await addDoc('d1');
      await addDoc('d2');
      queue.enqueue('d1');
      queue.enqueue('d2');
      queue.enqueue('d1'); // ignored
      await queue.reprocessPage('d1', 0, corners: Corners([0, 0, 600, 0, 600, 400, 0, 400]));
      expect(tracker.max, 1);
    });

    test('a failing reprocess keeps the old derived files, records the error, then a success clears it', () async {
      await addDoc('d1');
      queue.enqueue('d1');
      await queue.idle();
      final first = (await repo.get('d1')).pages.single;
      cleanup.failOn = (n) => n == 2;
      await queue.reprocessPage('d1', 0, corners: Corners([100, 50, 500, 50, 500, 350, 100, 350]));
      var p = (await repo.get('d1')).pages.single;
      expect(p.cleanedBlobId, first.cleanedBlobId);
      expect(p.thumbBlobId, first.thumbBlobId);
      expect(p.processingError, contains('cleanup failed #2'));
      await expectNoOrphans();

      cleanup.failOn = null;
      await queue.reprocessPage('d1', 0, corners: Corners([100, 50, 500, 50, 500, 350, 100, 350]));
      p = (await repo.get('d1')).pages.single;
      expect(p.processingError, isNull);
      expect(p.cleanedBlobId, isNot(first.cleanedBlobId));
      await expectNoOrphans();
    });

    test('bad arguments throw ArgumentError before anything is queued', () async {
      await addDoc('d1');
      await addDoc('d2', mime: 'text/plain');
      final bad = Corners([10, 10, 10, 10, 10, 10, 10, 10]);
      await expectLater(queue.reprocessPage('d1', 1), throwsArgumentError);
      await expectLater(queue.reprocessPage('d1', -1), throwsArgumentError);
      await expectLater(queue.reprocessPage('d2', 0), throwsArgumentError);
      await expectLater(queue.reprocessPage('d1', 0, corners: bad), throwsArgumentError);
      await expectLater(
          queue.reprocessPage('d1', 0, corners: Corners([60, 40, 540, 360, 540, 40, 60, 360])), throwsArgumentError);
      await queue.idle();
      expect(cleanup.calls, isEmpty);
    });

    test('after close it throws QueueClosedException and never reads the repository', () async {
      await addDoc('d1');
      final gone = _GoneRepo(vault);
      queue = ProcessingQueue(
          vault: vault, docs: gone, edges: edges, cleanup: cleanup, ocr: ocr, heic: heic);
      await queue.close();
      await expectLater(queue.reprocessPage('d1', 0), throwsA(isA<QueueClosedException>()));
      await expectLater(
          queue.reprocessPage('d1', 0, corners: Corners([100, 50, 500, 50, 500, 350, 100, 350])),
          throwsA(isA<QueueClosedException>()));
      expect(gone.reads, 0);
      expect(cleanup.calls, isEmpty);
    });

    test('a reprocess job dropped by close() completes with QueueClosedException', () async {
      await addDoc('d1');
      await addDoc('d2');
      final entered = Completer<void>();
      final release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d2');
      await entered.future;
      final redo = queue.reprocessPage('d1', 0);
      final outcome = redo.then<Object?>((_) => 'completed', onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final closing = queue.close();
      release.complete();
      await closing;
      expect(await outcome, isA<QueueClosedException>());
      expect((await repo.get('d1')).pages.single.thumbBlobId, isNull);
    });
  });

  group('HEIC', () {
    test('a HEIC page is decoded through the decoder; the stored original stays as it was', () async {
      final fakeHeic = Uint8List.fromList(List.generate(64, (i) => i));
      final d = await addDoc('d1', bytes: fakeHeic, mime: 'image/heic');
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(heic.inputs.single, fakeHeic);
      expect(await vault.blobs.get(d.pages.single.originalBlobId), fakeHeic);
      expect(cleanup.calls.single.$1, heic.out);
      expect(p.cleanedBlobId, isNotNull);
      expect(p.thumbBlobId, isNotNull);
      await expectNoOrphans();
    });

    test('a HEIC that cannot be decoded is recorded as a page failure', () async {
      final failing = _FailingHeic();
      queue = ProcessingQueue(
          vault: vault, docs: repo, edges: edges, cleanup: cleanup, ocr: ocr, heic: failing);
      await addDoc('d1', bytes: Uint8List.fromList([9, 9, 9]), mime: 'image/heif');
      queue.enqueue('d1');
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.processingError, contains('UnsupportedImageException'));
      expect(p.thumbBlobId, isNull);
    });
  });

  group('PDF', () {
    late pw.Font font;
    setUpAll(() {
      font = pw.Font.ttf(ByteData.sublistView(File('assets/fonts/AtkinsonHyperlegible-Regular.ttf').readAsBytesSync()));
    });

    Future<Uint8List> pdf() async {
      final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
      doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          build: (_) => pw.Text('Hello', style: const pw.TextStyle(fontSize: 40))));
      return doc.save();
    }

    test('thumbnail of page 1 and text only: no cleanup, no corners, no cleaned blob', () async {
      final bytes = await pdf();
      final blob = await vault.blobs.put(bytes);
      await repo.save(KeeperDocument(
        id: 'p1',
        pages: [DocPage(originalBlobId: blob, originalMime: 'application/pdf')],
        sourcePdfBlobId: blob,
        source: 'import',
        category: 'other',
        total: '',
        addedAtMs: 1,
      ));
      ocr.pdfText = 'Invoice 14 March 2026';
      queue.enqueue('p1');
      await queue.idle();
      final d = await repo.get('p1');
      final p = d.pages.single;
      expect(p.cleanedBlobId, isNull);
      expect(p.corners, isNull);
      expect(p.needsCornerCheck, isFalse);
      expect(p.ocrText, 'Invoice 14 March 2026');
      final (w, h) = sizeOfJpeg(await vault.blobs.get(p.thumbBlobId!));
      expect(w > h ? w : h, 400);
      expect(w < h, isTrue, reason: 'A4 portrait');
      expect(d.suggestedDateIso, '2026-03-14');
      expect(edges.calls, 0);
      expect(cleanup.calls, isEmpty);
      expect(ocr.imageCalls, 0);
      expect(await sha(await vault.blobs.get(blob)), await sha(bytes));
      await expectNoOrphans();
    });

    test('a PDF that cannot be rendered is recorded on its page', () async {
      final blob = await vault.blobs.put(Uint8List.fromList([1, 2, 3]));
      await repo.save(KeeperDocument(
        id: 'p1',
        pages: [DocPage(originalBlobId: blob, originalMime: 'application/pdf')],
        sourcePdfBlobId: blob,
        source: 'import',
        category: 'other',
        total: '',
        addedAtMs: 1,
      ));
      queue.enqueue('p1');
      await queue.idle();
      final p = (await repo.get('p1')).pages.single;
      expect(p.processingError, isNotNull);
      expect(p.thumbBlobId, isNull);
      await expectNoOrphans();
    });

    test('reprocessPage on a PDF page is rejected', () async {
      final blob = await vault.blobs.put(await pdf());
      await repo.save(KeeperDocument(
        id: 'p1',
        pages: [DocPage(originalBlobId: blob, originalMime: 'application/pdf')],
        sourcePdfBlobId: blob,
        source: 'import',
        category: 'other',
        total: '',
        addedAtMs: 1,
      ));
      await expectLater(queue.reprocessPage('p1', 0), throwsArgumentError);
    });
  });

  group('corners the user already set (Task 16)', () {
    /// A document with one page that has stored corners and no thumbnail yet,
    /// as the capture flow saves it.
    Future<KeeperDocument> addDocWithCorners(String id, List<double> corners) async {
      final blob = await vault.blobs.put(pageJpeg());
      final d = sampleDoc(id, pages: [
        DocPage(originalBlobId: blob, originalMime: 'image/jpeg', corners: corners),
      ]);
      await repo.save(d);
      return d;
    }

    test('stored corners are used and the detector is never called', () async {
      await addDocWithCorners('d1', [0.2, 0.1, 0.8, 0.15, 0.75, 0.9, 0.1, 0.85]);
      queue.enqueue('d1');
      await queue.idle();

      expect(edges.calls, 0);
      expect(cleanup.calls.single.$2.xy, [120, 40, 480, 60, 450, 360, 60, 340]);
      final p = (await repo.get('d1')).pages.single;
      expect(p.needsCornerCheck, isFalse);
      expect(p.corners, [0.2, 0.1, 0.8, 0.15, 0.75, 0.9, 0.1, 0.85]);
      expect(p.cleanedBlobId, isNotNull);
      expect(p.thumbBlobId, isNotNull);
    });

    test('stored corners that cannot be a page fall back to the detector', () async {
      await addDocWithCorners('d1', [0.1, 0.1, 0.9, 0.9, 0.9, 0.1, 0.1, 0.9]);
      queue.enqueue('d1');
      await queue.idle();
      expect(edges.calls, 1);
      expect((await repo.get('d1')).pages.single.cleanedBlobId, isNotNull);
    });

    test('a single-page redo without corners still detects', () async {
      await addDocWithCorners('d1', [0.2, 0.1, 0.8, 0.15, 0.75, 0.9, 0.1, 0.85]);
      queue.enqueue('d1');
      await queue.idle();
      expect(edges.calls, 0);
      await queue.reprocessPage('d1', 0);
      expect(edges.calls, 1);
    });

    test('a page without stored corners is detected as before', () async {
      await addDoc('d1');
      queue.enqueue('d1');
      await queue.idle();
      expect(edges.calls, 1);
    });
  });

  group('rotatePage and turns (Task 18d-2)', () {
    Future<DocPage> processed(String id, {Uint8List? bytes}) async {
      await addDoc(id, bytes: bytes);
      queue.enqueue(id);
      await queue.idle();
      return (await repo.get(id)).pages.single;
    }

    test('one turn: 0 -> 1, new blobs, old ones gone, corners and flag kept, no detection, original untouched',
        () async {
      edges.result = (_) => EdgeDetection(Corners.fullFrame(600, 400), 0.2, true);
      final first = await processed('d1');
      expect(first.needsCornerCheck, isTrue);
      final detects = edges.calls, ocrCalls = ocr.imageCalls;
      final original = await sha(await vault.blobs.get(first.originalBlobId));

      await queue.rotatePage('d1', first.originalBlobId);

      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 1);
      expect(cleanup.turns.last, 1);
      expect(p.cleanedBlobId, isNot(first.cleanedBlobId));
      expect(p.thumbBlobId, isNot(first.thumbBlobId));
      final ids = await vault.blobs.listIds();
      expect(ids, isNot(contains(first.cleanedBlobId)));
      expect(ids, isNot(contains(first.thumbBlobId)));
      expect(p.corners, first.corners);
      expect(edges.calls, detects, reason: 'stored corners: no detection');
      expect(p.needsCornerCheck, isTrue, reason: 'nobody has checked the corners');
      expect(ocr.imageCalls, ocrCalls + 1, reason: 'the words are read again');
      expect(p.ocrText, 'text ${ocrCalls + 1}');
      expect(sizeOfJpeg(await vault.blobs.get(p.cleanedBlobId!)), (400, 600));
      expect(await sha(await vault.blobs.get(p.originalBlobId)), original);
      expect(p.processingError, isNull);
      await expectNoOrphans();
    });

    test('a page that was checked stays unflagged; the original bytes are identical after many turns', () async {
      final first = await processed('d1');
      expect(first.needsCornerCheck, isFalse);
      final before = await vault.blobs.get(first.originalBlobId);
      for (var i = 0; i < 5; i++) {
        await queue.rotatePage('d1', first.originalBlobId);
      }
      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 1);
      expect(p.needsCornerCheck, isFalse);
      expect(await vault.blobs.get(p.originalBlobId), before);
      expect(p.originalMime, first.originalMime);
      await expectNoOrphans();
    });

    test('turns compose: two queued back to back give 2, four give 0', () async {
      final first = await processed('d1');
      await Future.wait([
        queue.rotatePage('d1', first.originalBlobId),
        queue.rotatePage('d1', first.originalBlobId),
      ]);
      var p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 2);
      expect(cleanup.turns.sublist(cleanup.turns.length - 2), [1, 2]);
      await queue.rotatePage('d1', first.originalBlobId);
      await queue.rotatePage('d1', first.originalBlobId);
      p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 0);
      await expectNoOrphans();
    });

    test('a rotate queued while the full job runs: both done, turn 1, no orphans', () async {
      final d = await addDoc('d1');
      final entered = Completer<void>(), release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == 1) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d1');
      await entered.future;
      final rot = queue.rotatePage('d1', d.pages.single.originalBlobId);
      release.complete();
      await rot;
      await queue.idle();
      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 1);
      expect(cleanup.turns, [0, 1]);
      expect(p.thumbBlobId, isNotNull);
      await expectNoOrphans();
    });

    test('rotate without usable stored corners detects like a full job, with the detector\'s flag', () async {
      final blob = await vault.blobs.put(pageJpeg());
      await repo.save(sampleDoc('d1', pages: [
        DocPage(
            originalBlobId: blob,
            originalMime: 'image/jpeg',
            corners: [0.1, 0.1, 0.9, 0.9, 0.9, 0.1, 0.1, 0.9],
            needsCornerCheck: false),
      ]));
      edges.result = (_) => EdgeDetection(Corners.fullFrame(600, 400), 0.2, true);
      await queue.rotatePage('d1', blob);
      expect(edges.calls, 1);
      final p = (await repo.get('d1')).pages.single;
      expect(p.needsCornerCheck, isTrue);
      expect(p.quarterTurns, 1);
      expect(p.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
    });

    test('a rotate reads the date again but never replaces a date the person set', () async {
      final first = await processed('d1');
      ocr.text = (_) => 'Date: 14 March 2026';
      await repo.update('d1', (d) => d.documentDateMs = 777);
      await queue.rotatePage('d1', first.originalBlobId);
      var d = await repo.get('d1');
      expect(d.documentDateMs, 777);
      expect(d.suggestedDateIso, isNull);
      await repo.update('d1', (x) => x.documentDateMs = null);
      await queue.rotatePage('d1', first.originalBlobId);
      d = await repo.get('d1');
      expect(d.suggestedDateIso, '2026-03-14');
    });

    test('close() while a rotate is pending: QueueClosedException, turn and copy unchanged, no orphans', () async {
      final first = await processed('d1');
      await addDoc('d2');
      final entered = Completer<void>(), release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == cleanup.calls.length && !entered.isCompleted) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d2');
      await entered.future;
      final rot = queue.rotatePage('d1', first.originalBlobId);
      final outcome = rot.then<Object?>((_) => 'completed', onError: (Object e) => e);
      await Future<void>.delayed(const Duration(milliseconds: 5));
      final closing = queue.close();
      release.complete();
      await closing;
      expect(await outcome, isA<QueueClosedException>());
      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 0);
      expect(p.cleanedBlobId, first.cleanedBlobId);
      expect(p.thumbBlobId, first.thumbBlobId);
      await expectNoOrphans();
    });

    test('a cleanup failure leaves the turn, records processingError, no orphans', () async {
      final first = await processed('d1');
      final failing = cleanup.calls.length + 1;
      cleanup.failOn = (n) => n == failing;
      await queue.rotatePage('d1', first.originalBlobId);
      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 0);
      expect(p.processingError, contains('cleanup failed'));
      expect(p.cleanedBlobId, first.cleanedBlobId);
      await expectNoOrphans();
      // a later good turn clears the error and turns
      cleanup.failOn = null;
      await queue.rotatePage('d1', first.originalBlobId);
      final q = (await repo.get('d1')).pages.single;
      expect(q.quarterTurns, 1);
      expect(q.processingError, isNull);
    });

    Future<(String, String)> twoPageDoc() async {
      final b1 = await vault.blobs.put(pageJpeg()), b2 = await vault.blobs.put(pageJpeg());
      await repo.save(sampleDoc('d1', pages: [
        DocPage(originalBlobId: b1, originalMime: 'image/jpeg'),
        DocPage(originalBlobId: b2, originalMime: 'image/jpeg'),
      ]));
      queue.enqueue('d1');
      await queue.idle();
      return (b1, b2);
    }

    test('the page removed before the job runs: nothing applied', () async {
      final (b1, b2) = await twoPageDoc();
      await addDoc('d2');
      final entered = Completer<void>(), release = Completer<void>();
      cleanup.gate = (n) async {
        if (n == cleanup.calls.length && !entered.isCompleted) {
          entered.complete();
          await release.future;
        }
      };
      queue.enqueue('d2');
      await entered.future;
      final callsBefore = cleanup.calls.length;
      final rot = queue.rotatePage('d1', b2);
      await repo.removePage('d1', b2);
      release.complete();
      await rot;
      await queue.idle();
      expect(cleanup.calls.length, callsBefore, reason: 'the job found no page');
      final d = await repo.get('d1');
      expect(d.pages.single.originalBlobId, b1);
      expect(d.pages.single.quarterTurns, 0);
      await expectNoOrphans();
    });

    test('the page removed while the job runs: the made blobs are deleted', () async {
      final (b1, b2) = await twoPageDoc();
      final target = cleanup.calls.length + 1;
      cleanup.gate = (n) async {
        if (n == target) await repo.removePage('d1', b2);
      };
      await queue.rotatePage('d1', b2);
      final d = await repo.get('d1');
      expect(d.pages.map((p) => p.originalBlobId), [b1]);
      expect(d.pages.single.quarterTurns, 0);
      await expectNoOrphans();
    });

    test('a PDF page, an unknown blob, a missing document and a closed queue are refused, nothing queued', () async {
      await addDoc('p1', bytes: Uint8List.fromList([1, 2, 3]), mime: 'application/pdf');
      final first = await processed('d1');
      await expectLater(
          queue.rotatePage('p1', (await repo.get('p1')).pages.single.originalBlobId), throwsArgumentError);
      await expectLater(queue.rotatePage('d1', 'no-such-blob'), throwsArgumentError);
      await expectLater(queue.rotatePage('nope', first.originalBlobId), throwsStateError);
      expect(queue.currentStatus.pending, 0);
      final calls = cleanup.calls.length;
      await queue.close();
      await expectLater(queue.rotatePage('d1', first.originalBlobId), throwsA(isA<QueueClosedException>()));
      expect(cleanup.calls.length, calls);
    });

    test('reprocessPage with an absolute turn stores it; without one it keeps the stored turn', () async {
      final first = await processed('d1');
      await queue.reprocessPage('d1', 0, quarterTurns: 2);
      expect((await repo.get('d1')).pages.single.quarterTurns, 2);
      expect(cleanup.turns.last, 2);
      await repo.update('d1', (d) => d.pages.single.quarterTurns = 3);
      await queue.reprocessPage('d1', 0, corners: Corners([100, 50, 500, 50, 500, 350, 100, 350]));
      expect(cleanup.turns.last, 3);
      expect((await repo.get('d1')).pages.single.quarterTurns, 3);
      await queue.reprocessPage('d1', 0);
      expect(cleanup.turns.last, 3);
      expect((await repo.get('d1')).pages.single.quarterTurns, 3);
      await queue.reprocessPage('d1', 0, quarterTurns: 0);
      expect((await repo.get('d1')).pages.single.quarterTurns, 0);
      expect((await repo.get('d1')).pages.single.originalBlobId, first.originalBlobId);
      await expectNoOrphans();
    });

    test('reprocessPage with a turn outside 0..3 is an ArgumentError and queues nothing', () async {
      await processed('d1');
      final calls = cleanup.calls.length;
      await expectLater(queue.reprocessPage('d1', 0, quarterTurns: 4), throwsArgumentError);
      await expectLater(queue.reprocessPage('d1', 0, quarterTurns: -1), throwsArgumentError);
      expect(cleanup.calls.length, calls);
      expect(queue.currentStatus.pending, 0);
    });

    test('a full job for a page created with turn 3 cleans with 3 and keeps 3', () async {
      final blob = await vault.blobs.put(pageJpeg());
      await repo.save(sampleDoc('d1', pages: [
        DocPage(
            originalBlobId: blob,
            originalMime: 'image/jpeg',
            corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9],
            quarterTurns: 3),
      ]));
      queue.enqueue('d1');
      await queue.idle();
      expect(cleanup.turns, [3]);
      final p = (await repo.get('d1')).pages.single;
      expect(p.quarterTurns, 3);
      expect(sizeOfJpeg(await vault.blobs.get(p.cleanedBlobId!)), (320, 480));
      expect(edges.calls, 0);
    });
  });

  group('timing lines (debug builds)', () {
    test('one line per page with the five step times and no content', () async {
      final lines = <String>[];
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      await addDoc('d1');
      queue.enqueue('d1');
      await queue.idle();
      final timing = lines.where((l) => l.startsWith('queue timing')).toList();
      expect(timing, hasLength(1));
      expect(
        timing.single,
        matches(RegExp(r'^queue timing page [0-9a-f]{6}: sizeOf=\d+ms detect=\d+ms cleanup=\d+ms thumb=\d+ms ocr=\d+ms$')),
      );
      expect(timing.single, isNot(contains('text 1')));
    });

    test('a page with stored corners says the detector was skipped', () async {
      final lines = <String>[];
      debugPrint = (String? m, {int? wrapWidth}) => lines.add(m ?? '');
      final blob = await vault.blobs.put(pageJpeg());
      await repo.save(sampleDoc('d1', pages: [
        DocPage(originalBlobId: blob, originalMime: 'image/jpeg', corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]),
      ]));
      queue.enqueue('d1');
      await queue.idle();
      expect(lines.where((l) => l.startsWith('queue timing')).single, contains('detect=skipped'));
    });
  });
}

class _ThrowingOcr extends FakeOcr {
  _ThrowingOcr(super.tracker);
  @override
  Future<OcrResult> readImage(Uint8List imageBytes) async => throw StateError('ocr broke');
}

class _FailingHeic implements HeicDecoder {
  @override
  Future<Uint8List> toJpeg(Uint8List heic) async =>
      throw const UnsupportedImageException('no HEIC here');
}

/// A repository that counts reads and fails them, like a vault that is gone.
class _GoneRepo extends DocumentRepository {
  _GoneRepo(super.vault);
  int reads = 0;
  @override
  Future<KeeperDocument> get(String id) async {
    reads++;
    throw StateError('vault is gone');
  }
}
