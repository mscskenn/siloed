// Shared helpers for the Task 18b document view tests: a real unlocked session
// with real documents (real blobs, real AES-GCM), a queue the test controls, a
// screen pumper and a few finders.

import 'dart:async';

import 'package:dockeeper/ai/cleanup_engine.dart' show Corners;
import 'package:dockeeper/ai/heic_decoder.dart';
import 'package:dockeeper/ai/processing_queue.dart' show QueueStatus;
import 'package:dockeeper/core/security/clipboard_guard.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:dockeeper/features/document_view/document_screen.dart';
import 'package:dockeeper/features/document_view/pages_screen.dart';
import 'package:dockeeper/features/document_view/trash_screen.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../import/import_fakes.dart';
import '../library/library_support.dart';
import '../ui_helpers.dart';

/// A queue that does no background work. Its `reprocessPage` stands in for the
/// real one: it makes a NEW cleaned copy and thumbnail, swaps them into the
/// page (a single-field update, like the real queue) and records the call.
class DocQueue extends StatusQueue {
  DocQueue(super.vault, super.docs) : _vault = vault, _docs = docs;

  final Vault _vault;
  final DocumentRepository _docs;
  final redone = <(String, int, Corners?)>[];

  /// The absolute turn each [reprocessPage] call was given (null = keep).
  final redoneTurns = <int?>[];

  /// Every [rotatePage] call: (document id, original blob id).
  final rotated = <(String, String)>[];

  /// When set, [rotatePage] waits for it (a slow turn).
  Completer<void>? rotateGate;

  /// When set, [rotatePage] throws it at once (before doing anything).
  Object? rotateError;

  /// When set, [rotatePage] records it as the page's processingError and does
  /// not turn (a cleanup failure).
  String? rotateRecordsError;

  /// Runs inside [rotatePage] just before it writes (a test can lock here).
  Future<void> Function()? beforeRotateWrite;
  int _n = 0;

  /// When true, [enqueue] finishes the job by itself: every page without a
  /// thumbnail gets a cleaned copy, a thumbnail and some words, in one update.
  bool processOnEnqueue = false;

  @override
  void enqueue(String documentId) {
    super.enqueue(documentId);
    if (processOnEnqueue) unawaited(_process(documentId));
  }

  Future<void> _process(String documentId) async {
    emit(QueueStatus(0, documentId));
    final doc = await _docs.get(documentId);
    final made = <String, (String, String)>{};
    for (final p in doc.pages) {
      if (p.thumbBlobId != null) continue;
      final cleaned = await _vault.blobs.put(jpegOf(60, 80, seed: 700 + ++_n));
      final thumb = await _vault.blobs.put(jpegOf(30, 40, seed: 800 + _n));
      made[p.originalBlobId] = (cleaned, thumb);
    }
    await _docs.update(documentId, (d) {
      for (final p in d.pages) {
        final m = made[p.originalBlobId];
        if (m == null) continue;
        p.cleanedBlobId = m.$1;
        p.thumbBlobId = m.$2;
        p.ocrText = 'Words of a new page';
      }
    });
    emit(const QueueStatus(0, null));
  }

  @override
  Future<void> reprocessPage(
    String documentId,
    int pageIndex, {
    Corners? corners,
    int? quarterTurns,
  }) async {
    redone.add((documentId, pageIndex, corners));
    redoneTurns.add(quarterTurns);
    final cleaned = await _vault.blobs.put(jpegOf(60, 80, seed: 500 + ++_n));
    final thumb = await _vault.blobs.put(jpegOf(30, 40, seed: 600 + _n));
    await _docs.update(documentId, (d) {
      d.pages[pageIndex].cleanedBlobId = cleaned;
      d.pages[pageIndex].thumbBlobId = thumb;
      d.pages[pageIndex].needsCornerCheck = false;
      if (quarterTurns != null) d.pages[pageIndex].quarterTurns = quarterTurns;
    });
  }

  /// Stands in for the real [rotatePage]: a NEW cleaned copy and thumbnail and
  /// one more quarter turn are written in ONE update (as the real queue does),
  /// or the error is recorded and the turn stays.
  @override
  Future<void> rotatePage(String documentId, String originalBlobId) async {
    rotated.add((documentId, originalBlobId));
    final e = rotateError;
    if (e != null) throw e;
    await rotateGate?.future;
    final err = rotateRecordsError;
    String? cleaned, thumb;
    if (err == null) {
      cleaned = await _vault.blobs.put(jpegOf(60, 80, seed: 900 + ++_n));
      thumb = await _vault.blobs.put(jpegOf(30, 40, seed: 950 + _n));
    }
    await beforeRotateWrite?.call();
    await _docs.update(documentId, (d) {
      final i = d.pages.indexWhere((p) => p.originalBlobId == originalBlobId);
      if (i < 0) return;
      final p = d.pages[i];
      if (err != null) {
        p.processingError = err;
        return;
      }
      p.cleanedBlobId = cleaned;
      p.thumbBlobId = thumb;
      p.quarterTurns = (p.quarterTurns + 1) % 4;
      p.processingError = null;
    });
  }
}

/// A fake HEIC decoder: hands back [jpeg] and counts the calls.
class FakeHeic implements HeicDecoder {
  FakeHeic(this.jpeg);
  final Uint8List jpeg;
  int calls = 0;

  @override
  Future<Uint8List> toJpeg(Uint8List heic) async {
    calls++;
    return jpeg;
  }
}

/// The bytes of every picture a document is built from, per page.
class PagePics {
  PagePics(this.original, this.cleaned, this.thumb);
  final Uint8List original;
  final Uint8List cleaned;
  final Uint8List thumb;
}

class DocRig {
  DocRig() {
    // A real-looking "today" (24 Nov 2026) for the date suggestion rules.
    h = Harness(
      queueFactory: (v, d) => queue = DocQueue(v, d),
      edgeDetectorFactory: () => detector,
    );
    picker = FakePicker(h.cache);
    h.now = ms(2026, 11, 24);
  }

  late final Harness h;
  late final FakePicker picker;

  /// The edge detector every capture flow of this rig uses.
  final FakeEdgeDetector detector = FakeEdgeDetector();
  late DocQueue queue;

  /// The pictures of each document made by [addDoc], by document id.
  final Map<String, List<PagePics>> pics = {};

  Vault get vault => h.session.vault!;
  DocumentRepository get docs => h.session.services!.docs;

  /// Creates the vault and unlocks it (call inside `tester.runAsync`).
  Future<void> unlock() async {
    await h.seed();
    await h.session.unlock(testPassword);
  }

  /// Saves a document with [pages] real pages (original, cleaned copy and
  /// thumbnail blobs). [ocr] gives each page's text (default: one line each).
  Future<KeeperDocument> addDoc(
    String id, {
    int pages = 2,
    String source = "Fung's Garment",
    String total = '1450.00',
    String category = 'receipt',
    int? date,
    int? added,
    List<String>? ocr,
    String? suggestedIso,
    String? suggestedText,
    bool ambiguous = false,
    bool processed = true,
    int? orientation,
  }) async {
    final list = <DocPage>[];
    final made = <PagePics>[];
    for (var i = 0; i < pages; i++) {
      final seed = id.hashCode % 50 + i * 3;
      final original = jpegOf(
        120,
        160,
        seed: seed + 1,
        orientation: orientation,
      );
      final cleaned = jpegOf(120, 160, seed: seed + 100);
      final thumb = jpegOf(30, 40, seed: seed + 200);
      final o = await vault.blobs.put(original);
      final c = processed ? await vault.blobs.put(cleaned) : null;
      final t = processed ? await vault.blobs.put(thumb) : null;
      made.add(PagePics(original, cleaned, thumb));
      list.add(
        DocPage(
          originalBlobId: o,
          originalMime: 'image/jpeg',
          cleanedBlobId: c,
          thumbBlobId: t,
          ocrText: processed
              ? (ocr != null ? ocr[i] : 'Line of page ${i + 1}')
              : '',
        ),
      );
    }
    pics[id] = made;
    final d = KeeperDocument(
      id: id,
      pages: list,
      source: source,
      category: category,
      total: total,
      documentDateMs: date,
      addedAtMs: added ?? ms(2026, 11, 21),
      suggestedDateIso: suggestedIso,
      suggestedDateText: suggestedText,
      suggestedDateAmbiguous: ambiguous,
    );
    await docs.save(d);
    return d;
  }

  /// A document made of one PDF (or any one file), as the importer stores it.
  Future<KeeperDocument> addFileDoc(
    String id,
    Uint8List bytes,
    String mime, {
    String source = 'A file',
    String ocr = '',
    bool processed = true,
  }) async {
    final blob = await vault.blobs.put(bytes);
    final thumb = processed ? await vault.blobs.put(jpegOf(30, 40)) : null;
    final d = KeeperDocument(
      id: id,
      pages: [
        DocPage(
          originalBlobId: blob,
          originalMime: mime,
          thumbBlobId: thumb,
          ocrText: ocr,
        ),
      ],
      sourcePdfBlobId: mime == 'application/pdf' ? blob : null,
      source: source,
      category: 'other',
      total: '',
      addedAtMs: ms(2026, 11, 21),
    );
    await docs.save(d);
    return d;
  }

  void dispose() => h.dispose();
}

Future<void> pumpDocument(
  WidgetTester tester,
  DocRig rig,
  String id, {
  double width = 360,
  double height = 800,
  double textScale = 1.0,
  String lang = 'en',
  ClipboardGuard? clipboard,
  HeicDecoder? heic,
  CameraPortFactory? camera,
  bool waitForView = true,
}) async {
  setWindow(tester, width: width, height: height);
  await tester.pumpWidget(
    testApp(
      lang: lang,
      textScale: textScale,
      home: DocumentScreen(
        session: rig.h.session,
        documentId: id,
        picker: rig.picker,
        cameraFactory: camera ?? failingCamera,
        clipboard: clipboard,
        heic: heic,
      ),
    ),
  );
  await tester.pump();
  if (waitForView) {
    await waitFor(tester, () => find.byType(PageView).evaluate().isNotEmpty);
    await waitFor(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
  }
}

/// Like `pumpAndSettle`, but first waits for the pictures being loaded (their
/// spinner never stops animating, so a plain settle would time out).
Future<void> settleView(WidgetTester tester) async {
  // A route or sheet that was just opened builds in the first frames.
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  await waitFor(
    tester,
    () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
  );
  await tester.pumpAndSettle();
}

/// The bytes behind an [Image] widget's provider (through a resize wrapper).
Uint8List? bytesOf(ImageProvider p) {
  var x = p;
  if (x is ResizeImage) x = x.imageProvider;
  return x is MemoryImage ? x.bytes : null;
}

/// The bytes of every picture shown now.
List<Uint8List> shownPictures(WidgetTester tester) => [
  for (final w in tester.widgetList<Image>(find.byType(Image)))
    ?bytesOf(w.image),
];

/// Waits until at least one picture is on screen (decoding is real async work).
Future<void> waitForPicture(WidgetTester tester) => waitFor(
  tester,
  () => tester.widgetList<Image>(find.byType(Image)).isNotEmpty,
);

bool sameBytes(Uint8List a, Uint8List b) {
  if (a.length != b.length) return false;
  for (var i = 0; i < a.length; i++) {
    if (a[i] != b[i]) return false;
  }
  return true;
}

/// Mocks the platform clipboard channel and records the written texts.
class ClipboardLog {
  final List<String> written = [];

  void install() {
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, (call) async {
          if (call.method == 'Clipboard.setData') {
            written.add((call.arguments as Map)['text'] as String);
          }
          return null;
        });
  }

  void uninstall() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(SystemChannels.platform, null);
  }
}

/// Taps the widget whose semantics label is exactly [label].
Future<void> tapSemantics(WidgetTester tester, String label) async {
  final f = find.bySemanticsLabel(label);
  await tester.ensureVisible(f.first);
  await tester.pump();
  await tester.tap(f.first);
  await tester.pump();
}

/// Taps the "Edit ..." button with [semanticsLabel] and waits for the sheet
/// (the source and kind sheets read the vault first, which is real I/O).
Future<void> openSheet(WidgetTester tester, String semanticsLabel) async {
  await tapSemantics(tester, semanticsLabel);
  await waitFor(tester, () => find.byType(BottomSheet).evaluate().isNotEmpty);
  await settleView(tester);
}

/// Opens the Pages screen of document [id].
Future<void> pumpPages(
  WidgetTester tester,
  DocRig rig,
  String id, {
  double width = 360,
  double height = 800,
  double textScale = 1.0,
  String lang = 'en',
  CameraPortFactory? camera,
}) async {
  setWindow(tester, width: width, height: height);
  await tester.pumpWidget(
    testApp(
      lang: lang,
      textScale: textScale,
      home: PagesScreen(
        session: rig.h.session,
        documentId: id,
        picker: rig.picker,
        cameraFactory: camera ?? failingCamera,
      ),
    ),
  );
  await tester.pump();
  await waitFor(
    tester,
    () => find
        .textContaining(lang == 'en' ? 'Page 1' : 'Pahina 1')
        .evaluate()
        .isNotEmpty,
  );
  await tester.pumpAndSettle();
}

/// Opens the Trash screen.
Future<void> pumpTrash(
  WidgetTester tester,
  DocRig rig, {
  double width = 360,
  double height = 800,
  double textScale = 1.0,
  String lang = 'en',
}) async {
  setWindow(tester, width: width, height: height);
  await tester.pumpWidget(
    testApp(
      lang: lang,
      textScale: textScale,
      home: TrashScreen(session: rig.h.session),
    ),
  );
  await tester.pump();
  await settleIo(tester);
  await tester.pumpAndSettle();
}
