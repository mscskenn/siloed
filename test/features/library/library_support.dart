// Shared helpers for the Task 17 library tests: documents with dates and
// pictures, a queue whose status the test controls, and a screen pumper.
import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:dockeeper/features/library/library_screen.dart';
import 'package:dockeeper/features/library/thumbnail_cache.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart' show Text, TextField;

import '../import/import_fakes.dart';
import '../ui_helpers.dart';

/// A real 1x1 PNG, so `Image.memory` can decode it.
final Uint8List tinyPng = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==',
);

int ms(int y, int m, int d) => DateTime(y, m, d, 12).millisecondsSinceEpoch;

/// A processing queue that does no work; the test sets its status.
class StatusQueue extends RecordingQueue {
  StatusQueue(super.vault, super.docs);

  final StreamController<QueueStatus> ctl =
      StreamController<QueueStatus>.broadcast();
  QueueStatus shown = const QueueStatus(0, null);

  @override
  Stream<QueueStatus> get status => ctl.stream;

  @override
  QueueStatus get currentStatus => shown;

  void emit(QueueStatus s) {
    shown = s;
    ctl.add(s);
  }

  @override
  Future<void> close() async {
    await super.close();
    await ctl.close();
  }
}

/// A document with one page per entry of [pages] (default: one JPEG page).
KeeperDocument doc(
  String id, {
  String source = "Fung's Garment",
  String total = '1450.00',
  int? date,
  int? added,
  String? thumb,
  bool needsCheck = false,
  String mime = 'image/jpeg',
  String ocr = '',
  List<DocPage>? pages,
  String? processingError,
}) => KeeperDocument(
  id: id,
  pages:
      pages ??
      [
        DocPage(
          originalBlobId: 'orig-$id',
          originalMime: mime,
          thumbBlobId: thumb,
          needsCornerCheck: needsCheck,
          ocrText: ocr,
          processingError: processingError,
        ),
      ],
  source: source,
  category: 'receipt',
  total: total,
  documentDateMs: date,
  addedAtMs: added ?? ms(2026, 1, 1),
);

/// What a test needs to run the library screen on a real unlocked session.
class LibraryRig {
  LibraryRig() {
    h = Harness(queueFactory: (v, d) => queue = StatusQueue(v, d));
    picker = FakePicker(h.cache);
  }

  late final Harness h;
  late final FakePicker picker;
  late StatusQueue queue;

  Vault get vault => h.session.vault!;
  DocumentRepository get docs => h.session.services!.docs;

  /// Creates the vault and unlocks it (call inside `tester.runAsync`).
  Future<void> unlock() async {
    await h.seed();
    await h.session.unlock(testPassword);
  }

  Future<void> save(Iterable<KeeperDocument> list) async {
    for (final d in list) {
      await docs.save(d);
    }
  }

  /// Stores [bytes] as a blob and returns its id.
  Future<String> blob(Uint8List bytes) => vault.blobs.put(bytes);

  Future<void> saveSettings(AppSettings s) => SettingsRepository(vault).save(s);

  /// The sample library of most tests: Fung's Garment twice in 2025 and once in
  /// 2024, Mercury Drug in 2025, Meralco in 2024.
  Future<void> seedSample() => save([
    doc('f1', date: ms(2025, 8, 1), total: '1450.00'),
    doc('f2', date: ms(2025, 7, 18), total: '980'),
    doc('f3', source: "Fung's Garment", date: ms(2024, 12, 5), total: ''),
    doc('m1', source: 'Mercury Drug', date: ms(2025, 3, 3), total: '120.5'),
    doc('e1', source: 'Meralco', date: ms(2024, 6, 9), total: '2300'),
  ]);

  void dispose() => h.dispose();
}

CameraPortFactory failingCamera = (_) =>
    throw UnimplementedError('the camera is not used in this test');

Future<void> pumpLibrary(
  WidgetTester tester,
  LibraryRig rig, {
  double width = 360,
  double height = 800,
  double textScale = 1.0,
  String lang = 'en',
  ThumbnailCache? thumbnails,
  void Function(String id)? onOpen,
  CameraPortFactory? camera,
}) async {
  setWindow(tester, width: width, height: height);
  await tester.pumpWidget(
    testApp(
      lang: lang,
      textScale: textScale,
      home: LibraryScreen(
        session: rig.h.session,
        picker: rig.picker,
        cameraFactory: camera ?? failingCamera,
        onOpenDocument: onOpen,
        thumbnails: thumbnails,
      ),
    ),
  );
  await tester.pump();
  // The first read of the vault is real file I/O.
  await waitFor(
    tester,
    () =>
        find.byType(TextField).evaluate().isNotEmpty ||
        find.text('No documents yet').evaluate().isNotEmpty ||
        find.text('Wala pang dokumento').evaluate().isNotEmpty,
  );
}

/// Pumps until [text] is on screen (real I/O in between).
Future<void> waitForText(WidgetTester tester, String text) =>
    waitFor(tester, () => find.text(text).evaluate().isNotEmpty);

/// The text of a whole `Text` or `Text.rich` widget that contains [part].
Finder textContaining(String part) => find.byWidgetPredicate(
  (w) =>
      (w is Text && (w.data ?? w.textSpan?.toPlainText() ?? '').contains(part)),
);
