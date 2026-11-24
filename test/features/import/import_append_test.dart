// Task 18a ruling 9: ImportService.appendPages. Real vault and crypto.
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/import/import_service.dart';
import 'package:flutter_test/flutter_test.dart';

import 'import_fakes.dart';

Uint8List _jpeg(int seed, {int length = 3000}) {
  final b = Uint8List(length);
  for (var i = 0; i < length; i++) {
    b[i] = (i * 31 + seed) & 0xFF;
  }
  b.setRange(0, 4, [0xFF, 0xD8, 0xFF, 0xE0]);
  return b;
}

Uint8List _png(int seed) {
  final b = _jpeg(seed, length: 2500);
  b.setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  return b;
}

Uint8List _pdf(int seed) {
  final head = ascii.encode('%PDF-1.7\n');
  final rest = _jpeg(seed, length: 4000);
  return Uint8List.fromList([...head, ...rest.sublist(4)]);
}

/// Fails every [update] (after the blobs were written).
class _FailingUpdateDocs extends DocumentRepository {
  _FailingUpdateDocs(super.vault);

  @override
  Future<KeeperDocument?> update(
          String id, void Function(KeeperDocument d) change) =>
      throw const FileSystemException('cannot write record (test)');
}

void main() {
  late Directory tmp;
  late Directory blobsDir;
  late SecretKey key;
  late Vault vault;
  late DocumentRepository docs;
  late RecordingQueue queue;
  late ImportService service;
  var now = 1700000000000;

  const goodCorners = [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9];

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('append_test');
    key = await AesGcm.with256bits().newSecretKey();
    vault = Vault.open(tmp, key, deviceId: 'dev-test');
    blobsDir = Directory('${tmp.path}${Platform.pathSeparator}blobs');
    docs = DocumentRepository(vault);
    queue = RecordingQueue(vault, docs);
    now = 1700000000000;
    service = ImportService(vault, docs, queue, nowMs: () => now);
  });

  tearDown(() async {
    await queue.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  PickedFile pick(String name, Uint8List bytes, {List<double>? corners}) =>
      PickedFile(name: name, bytes: bytes, corners: corners);

  /// A two-image document; the queue record is cleared afterwards.
  Future<String> twoPageDoc() async {
    final ids = await service
        .importFiles([pick('a.jpg', _jpeg(1)), pick('b.png', _png(2))], asOneDocument: true);
    queue.enqueued.clear();
    return ids.single;
  }

  Future<Set<String>> blobIds() async => (await vault.blobs.listIds()).toSet();

  group('appending', () {
    test('new pages come after the old ones, in picked order, each in a NEW blob', () async {
      final id = await twoPageDoc();
      final before = await docs.get(id);
      final oldIds = referencedBlobIds(before);
      final c = _jpeg(3), d = _png(4);
      await service.appendPages(id, [pick('c.jpg', c), pick('d.png', d, corners: goodCorners)]);

      final after = await docs.get(id);
      expect(after.pages, hasLength(4));
      expect(after.pages.take(2).map((p) => p.originalBlobId),
          before.pages.map((p) => p.originalBlobId));
      final added = after.pages.skip(2).toList();
      expect(added.map((p) => p.originalMime), ['image/jpeg', 'image/png']);
      expect(await vault.blobs.get(added[0].originalBlobId), c);
      expect(await vault.blobs.get(added[1].originalBlobId), d);
      for (final p in added) {
        expect(oldIds.contains(p.originalBlobId), isFalse, reason: 'never an existing id');
        expect(p.cleanedBlobId, isNull);
        expect(p.thumbBlobId, isNull);
      }
      expect(added[0].corners, isNull);
      expect(added[1].corners, goodCorners);
      expect(added[1].needsCornerCheck, isFalse);
      expect(queue.enqueued, [id], reason: 'enqueued once');
      expect(await blobIds(), referencedBlobIds(after));
    });

    test('the other fields of the document are untouched', () async {
      final id = await twoPageDoc();
      await docs.update(id, (d) {
        d.source = 'Fung';
        d.total = '12.50';
        d.documentDateMs = 99;
      });
      await service.appendPages(id, [pick('c.jpg', _jpeg(3))]);
      final d = await docs.get(id);
      expect([d.source, d.total, d.documentDateMs], ['Fung', '12.50', 99]);
    });

    test('an empty list does nothing, even for a missing document', () async {
      await service.appendPages('nope', const []);
      expect(queue.enqueued, isEmpty);
    });
  });

  group('refused before anything is written', () {
    Future<void> expectNothingWritten(String id, Set<String> blobsBefore, int pages) async {
      expect(await blobIds(), blobsBefore);
      expect((await docs.get(id)).pages, hasLength(pages));
      expect(queue.enqueued, isEmpty);
    }

    test('a PDF in the list: ArgumentError', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      await expectLater(
          service.appendPages(id, [pick('c.jpg', _jpeg(3)), pick('x.pdf', _pdf(5))]),
          throwsArgumentError);
      await expectNothingWritten(id, before, 2);
    });

    test('another file in the list: ArgumentError', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      await expectLater(
          service.appendPages(id, [pick('c.bin', Uint8List.fromList([1, 2, 3, 4]))]),
          throwsArgumentError);
      await expectNothingWritten(id, before, 2);
    });

    test('bad corners: ArgumentError', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      await expectLater(
          service.appendPages(id, [
            pick('ok.jpg', _jpeg(3)),
            pick('bad.jpg', _jpeg(4), corners: const [0.1, 0.1, 1.2, 0.1, 0.9, 0.9, 0.1, 0.9]),
          ]),
          throwsArgumentError);
      await expectNothingWritten(id, before, 2);
    });

    test('101 MB: FileTooLarge', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      final big = Uint8List(101 * 1024 * 1024)..setRange(0, 3, [0xFF, 0xD8, 0xFF]);
      await expectLater(
          service.appendPages(id, [pick('s.jpg', _jpeg(3)), pick('big.jpg', big)]),
          throwsA(isA<FileTooLarge>()));
      await expectNothingWritten(id, before, 2);
    });

    test('a missing document: StateError, nothing written', () async {
      await expectLater(service.appendPages('nope', [pick('c.jpg', _jpeg(3))]),
          throwsStateError);
      expect(await blobIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test('a trashed document: StateError, nothing written', () async {
      final id = await twoPageDoc();
      await docs.moveToTrash(id);
      final before = await blobIds();
      await expectLater(service.appendPages(id, [pick('c.jpg', _jpeg(3))]), throwsStateError);
      await expectNothingWritten(id, before, 2);
    });

    test('a PDF document: StateError, nothing written', () async {
      final id = (await service.importFiles([pick('a.pdf', _pdf(1))])).single;
      queue.enqueued.clear();
      final before = await blobIds();
      await expectLater(service.appendPages(id, [pick('c.jpg', _jpeg(3))]), throwsStateError);
      await expectNothingWritten(id, before, 1);
    });

    test('an "other" file document: StateError, nothing written', () async {
      final id = (await service.importFiles([pick('a.bin', Uint8List.fromList([9, 9, 9, 9]))])).single;
      queue.enqueued.clear();
      final before = await blobIds();
      await expectLater(service.appendPages(id, [pick('c.jpg', _jpeg(3))]), throwsStateError);
      await expectNothingWritten(id, before, 1);
    });
  });

  group('rollback (Review Focus 4)', () {
    test('a blob store failing on the 2nd file: the document is unchanged, no orphan', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      final fv = FlakyVault(vault, blobsDir, key, failOnPut: 2);
      final svc = ImportService(fv, docs, queue, nowMs: () => now);
      await expectLater(
          svc.appendPages(id, [
            pick('c.jpg', _jpeg(3)),
            pick('d.jpg', _jpeg(4)),
            pick('e.jpg', _jpeg(5)),
          ]),
          throwsA(isA<FileSystemException>()));
      expect(fv.blobs.puts, 2);
      expect((await docs.get(id)).pages, hasLength(2));
      expect(await blobIds(), before);
      expect(queue.enqueued, isEmpty);
    });

    test('a failing record update deletes the new blobs', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      // A counting (never failing) blob store: the blobs really were written
      // before the record update failed, so the equal listing below proves the
      // rollback and not just that nothing happened.
      final fv = FlakyVault(vault, blobsDir, key);
      final svc = ImportService(fv, _FailingUpdateDocs(vault), queue, nowMs: () => now);
      await expectLater(
          svc.appendPages(id, [pick('c.jpg', _jpeg(3)), pick('d.jpg', _jpeg(4))]),
          throwsA(isA<FileSystemException>()));
      expect(fv.blobs.puts, greaterThanOrEqualTo(1), reason: 'blobs were written first');
      expect(await blobIds(), before);
      expect(queue.enqueued, isEmpty);
    });

    test('trashed while the blobs are being written: StateError, new blobs deleted, no page added', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      final gated = GatedVault(vault, blobsDir, key);
      final svc = ImportService(gated, docs, queue, nowMs: () => now);
      final result = svc
          .appendPages(id, [pick('c.jpg', _jpeg(3)), pick('d.jpg', _jpeg(4))])
          .then<Object?>((_) => null, onError: (Object e) => e);
      await gated.firstPutEntered.future;
      await docs.moveToTrash(id);
      gated.gate.complete();
      expect(await result, isA<StateError>());
      expect((await docs.get(id)).pages, hasLength(2));
      expect(await blobIds(), before);
      expect(queue.enqueued, isEmpty);
    });

    test('the document disappears while the blobs are being written: StateError, new blobs deleted', () async {
      final id = await twoPageDoc();
      final gated = GatedVault(vault, blobsDir, key);
      final svc = ImportService(gated, docs, queue, nowMs: () => now);
      final before = await blobIds();
      final result = svc
          .appendPages(id, [pick('c.jpg', _jpeg(3))])
          .then<Object?>((_) => null, onError: (Object e) => e);
      await gated.firstPutEntered.future;
      await docs.moveToTrash(id);
      await docs.deleteForever(id);
      gated.gate.complete();
      expect(await result, isA<StateError>());
      expect(await blobIds(), isEmpty, reason: '$before were the document\'s, deleted for good');
      expect(queue.enqueued, isEmpty);
    });
  });

  group('a lock while appending', () {
    test('close waits for the append, which is rolled back, never half made', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      final gated = GatedVault(vault, blobsDir, key);
      final svc = ImportService(gated, docs, queue, nowMs: () => now);
      final result = svc
          .appendPages(id, [pick('c.jpg', _jpeg(3)), pick('d.jpg', _jpeg(4))])
          .then<Object?>((_) => null, onError: (Object e) => e);
      await gated.firstPutEntered.future;
      var closed = false;
      final closing = svc.close().then((_) => closed = true);
      await pumpEventQueue();
      expect(closed, isFalse, reason: 'the key is held until it ends');
      gated.gate.complete();
      await closing;
      expect(await result, isA<ImportClosedException>());
      expect(gated.puts, 1, reason: 'no blob is put after the lock');
      expect((await docs.get(id)).pages, hasLength(2));
      expect(await blobIds(), before);
    });

    test('after close nothing starts', () async {
      final id = await twoPageDoc();
      await service.close();
      await expectLater(service.appendPages(id, [pick('c.jpg', _jpeg(3))]),
          throwsA(isA<ImportClosedException>()));
      expect((await docs.get(id)).pages, hasLength(2));
    });
  });

  group('quarter turns (Task 18d-2)', () {
    test('appendPages copies each file\'s turn into its new page', () async {
      final id = await twoPageDoc();
      await service.appendPages(id, [
        PickedFile(name: 'c.jpg', bytes: _jpeg(3), quarterTurns: 2, corners: goodCorners),
        PickedFile(name: 'd.png', bytes: _png(4)),
      ]);
      final d = await docs.get(id);
      expect(d.pages.map((p) => p.quarterTurns), [0, 0, 2, 0]);
    });

    test('a turn outside 0..3 is an ArgumentError and nothing is written', () async {
      final id = await twoPageDoc();
      final before = await blobIds();
      await expectLater(
        service.appendPages(id, [PickedFile(name: 'c.jpg', bytes: _jpeg(3), quarterTurns: 4)]),
        throwsArgumentError,
      );
      expect(await blobIds(), before);
      expect((await docs.get(id)).pages, hasLength(2));
    });
  });
}
