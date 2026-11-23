// Task 15 wiring: the one repository and the one processing queue that the
// session creates after unlock, and how they end on lock. The AI parts are
// fakes (see import_fakes.dart).
import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/core/security/app_lock_controller.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/import/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ui_helpers.dart';
import '../import/import_fakes.dart';

void main() {
  late Harness h;
  late List<RecordingQueue> queues;
  late List<String> events;
  Future<void>? gateForNext;

  setUp(() {
    queues = [];
    events = [];
    gateForNext = null;
    h = Harness(
      queueFactory: (vault, docs) {
        final q = RecordingQueue(vault, docs, events: events)
          ..closeGate = gateForNext;
        queues.add(q);
        return q;
      },
    );
  });

  tearDown(() => h.dispose());

  KeeperDocument doc(
    String id, {
    String mime = 'image/jpeg',
    String? thumb,
    String? error,
    int? deletedAtMs,
  }) => KeeperDocument(
    id: id,
    pages: [
      DocPage(
        originalBlobId: 'o-$id',
        originalMime: mime,
        thumbBlobId: thumb,
        processingError: error,
      ),
    ],
    source: '',
    category: 'other',
    total: '',
    addedAtMs: 1000,
    deletedAtMs: deletedAtMs,
  );

  test('unlock enqueues only documents that still need processing', () async {
    await h.seed();
    await h.session.unlock(testPassword);
    final docs = h.session.services!.docs;
    for (final d in [
      doc('needs-work'),
      doc('pdf-needs-work', mime: 'application/pdf'),
      doc('done', thumb: 't1'),
      doc('failed', error: 'Exception: boom'),
      doc('other-file', mime: 'application/octet-stream'),
      doc('in-trash', deletedAtMs: 5),
    ]) {
      await docs.save(d);
    }
    h.session.lock();
    await pumpEventQueue();

    await h.session.unlock(testPassword);
    final q = queues.last;
    expect(q.enqueued.toSet(), {'needs-work', 'pdf-needs-work'});
    expect(q.enqueued, hasLength(2));
  });

  test('the repository and the queue are created once per unlock', () async {
    await h.seed();
    final before = queues.length;
    await h.session.unlock(testPassword);
    expect(queues, hasLength(before + 1));
    final a = h.session.services!;
    expect(identical(h.session.services, a), isTrue);
    expect(identical(a.queue, queues.last), isTrue);
    h.session.lock();
    expect(h.session.services, isNull);
  });

  test('lock: the UI locks at once, the queue closes before the key is '
      'released', () async {
    await h.seed();
    final gate = Completer<void>();
    gateForNext = gate.future;
    await h.session.unlock(testPassword);
    events.clear();

    h.session.lock();

    // At once: locked for every screen, nothing reachable.
    expect(h.session.isUnlocked, isFalse);
    expect(h.session.vault, isNull);
    expect(h.session.dataKey, isNull);
    expect(h.session.services, isNull);
    expect(h.lock.state, LockState.locked);
    // The queue is closing; the session still holds the key for it.
    await pumpEventQueue();
    expect(events, ['close start']);
    expect(h.session.holdsKeyForTest, isTrue);

    gate.complete();
    await pumpEventQueue();
    expect(events, ['close start', 'close end']);
    expect(h.session.holdsKeyForTest, isFalse);
  });

  test('lock: the importer is closed before the queue and before the key is '
      'released; a late import writes nothing', () async {
    await h.seed();
    final gate = Completer<void>();
    gateForNext = gate.future;
    await h.session.unlock(testPassword);
    final services = h.session.services!;
    final blobs = Directory('${h.root.path}${Platform.pathSeparator}blobs');
    int blobCount() =>
        blobs.existsSync() ? blobs.listSync(recursive: true).whereType<File>().length : 0;
    final before = blobCount();

    h.session.lock();
    await pumpEventQueue();
    expect(h.session.holdsKeyForTest, isTrue, reason: 'queue still closing');

    await expectLater(
      services.importer.importFiles([
        PickedFile(
          name: 'a.jpg',
          bytes: Uint8List.fromList([0xFF, 0xD8, 0xFF, 1, 2, 3]),
        ),
      ]),
      throwsA(isA<ImportClosedException>()),
    );
    expect(blobCount(), before);
    expect(await services.docs.loadAll(), isEmpty);

    gate.complete();
    await pumpEventQueue();
    expect(h.session.holdsKeyForTest, isFalse);
  });

  test('idle auto-lock does the same as the Lock button', () async {
    await h.seed();
    final gate = Completer<void>();
    gateForNext = gate.future;
    await h.session.unlock(testPassword);
    events.clear();

    h.now += 91 * 1000;
    h.lock.checkIdle();

    expect(h.session.isUnlocked, isFalse);
    await pumpEventQueue();
    expect(events, ['close start']);
    expect(h.session.holdsKeyForTest, isTrue);
    gate.complete();
    await pumpEventQueue();
    expect(h.session.holdsKeyForTest, isFalse);
  });

  test('unlocking again while the old queue still closes keeps the new '
      'session', () async {
    await h.seed();
    final gate = Completer<void>();
    gateForNext = gate.future;
    await h.session.unlock(testPassword);
    h.session.lock();
    gateForNext = null;

    await h.session.unlock(testPassword);
    expect(h.session.isUnlocked, isTrue);
    gate.complete();
    await pumpEventQueue();
    expect(h.session.isUnlocked, isTrue);
    expect(h.session.holdsKeyForTest, isTrue);
    expect(h.session.vault, isNotNull);
    expect(h.session.services, isNotNull);
  });

  test('housekeeping deletes everything under file_picker, any extension, '
      'and keeps other files with unknown extensions', () async {
    await h.seed();
    final sep = Platform.pathSeparator;
    final dir = Directory('${h.cache.path}${sep}file_picker${sep}1700000000')
      ..createSync(recursive: true);
    File('${dir.path}${sep}scan.jpg').writeAsBytesSync([1]);
    File('${dir.path}${sep}notes.txt').writeAsBytesSync([1]);
    File('${dir.path}${sep}no_extension').writeAsBytesSync([1]);
    File('${h.cache.path}${sep}stray.png').writeAsBytesSync([1]);
    File('${h.cache.path}${sep}keep.bin').writeAsBytesSync([1]);

    await h.session.unlock(testPassword);

    expect(
      Directory('${h.cache.path}${sep}file_picker').listSync(recursive: true),
      isEmpty,
    );
    expect(File('${h.cache.path}${sep}stray.png').existsSync(), isFalse);
    expect(File('${h.cache.path}${sep}keep.bin').existsSync(), isTrue);
  });

  test('housekeeping deletes a camera temporary photo left in the cache '
      '(Task 16: camerax writes <cache>/CAP<n>.jpg)', () async {
    await h.seed();
    final sep = Platform.pathSeparator;
    File('${h.cache.path}${sep}CAP8172635.jpg').writeAsBytesSync([0xFF, 0xD8]);
    File('${h.cache.path}${sep}CAP4455.jpg').writeAsBytesSync([0xFF, 0xD8]);

    await h.session.unlock(testPassword);

    expect(
      h.cache.listSync().whereType<File>().where((f) => f.path.contains('CAP')),
      isEmpty,
    );
  });
}
