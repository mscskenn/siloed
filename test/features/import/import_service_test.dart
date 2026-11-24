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

Future<List<int>> _sha(Uint8List b) async => (await Sha256().hash(b)).bytes;

/// Fails every save (after the blobs were written).
class _FailingSaveDocs extends DocumentRepository {
  _FailingSaveDocs(super.vault);

  @override
  Future<void> save(KeeperDocument d) =>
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

  setUp(() async {
    tmp = Directory.systemTemp.createTempSync('import_test');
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

  PickedFile pick(String name, Uint8List bytes) =>
      PickedFile(name: name, bytes: bytes);

  Future<void> expectStoredEqual(String blobId, Uint8List original) async {
    final stored = await vault.blobs.get(blobId);
    expect(await _sha(stored), await _sha(original));
    expect(stored, original);
  }

  group('originals are stored byte for byte', () {
    test('a JPEG', () async {
      final bytes = _jpeg(1);
      final ids = await service.importFiles([pick('a.jpg', bytes)]);
      final d = await docs.get(ids.single);
      expect(d.pages.single.originalMime, 'image/jpeg');
      await expectStoredEqual(d.pages.single.originalBlobId, bytes);
      expect(d.sourcePdfBlobId, isNull);
    });

    test('a PNG', () async {
      final bytes = _png(2);
      final ids = await service.importFiles([pick('a.png', bytes)]);
      final d = await docs.get(ids.single);
      expect(d.pages.single.originalMime, 'image/png');
      await expectStoredEqual(d.pages.single.originalBlobId, bytes);
    });

    test('a PDF, referenced as the source PDF and as the only page', () async {
      final bytes = _pdf(3);
      final ids = await service.importFiles([pick('a.pdf', bytes)]);
      final d = await docs.get(ids.single);
      final page = d.pages.single;
      expect(page.originalMime, 'application/pdf');
      expect(d.sourcePdfBlobId, page.originalBlobId);
      await expectStoredEqual(d.sourcePdfBlobId!, bytes);
    });

    test('another file is stored as it is, as one page', () async {
      final bytes = Uint8List.fromList(utf8.encode('plain text file'));
      final ids = await service.importFiles([pick('notes.txt', bytes)]);
      final d = await docs.get(ids.single);
      expect(d.pages.single.originalMime, 'application/octet-stream');
      expect(d.sourcePdfBlobId, isNull);
      await expectStoredEqual(d.pages.single.originalBlobId, bytes);
    });

    test('the type comes from the bytes, never from the name', () async {
      final jpeg = _jpeg(4), pdf = _pdf(5);
      final ids = await service.importFiles([
        pick('photo.pdf', jpeg),
        pick('scan.jpg', pdf),
      ]);
      expect((await docs.get(ids[0])).pages.single.originalMime, 'image/jpeg');
      final second = await docs.get(ids[1]);
      expect(second.pages.single.originalMime, 'application/pdf');
      expect(second.sourcePdfBlobId, second.pages.single.originalBlobId);
    });
  });

  group('one document or separate documents', () {
    test('asOneDocument: 3 images give 1 document with 3 pages in order',
        () async {
      final a = _jpeg(10), b = _png(11), c = _jpeg(12);
      final ids = await service.importFiles(
        [pick('a.jpg', a), pick('b.png', b), pick('c.jpg', c)],
        asOneDocument: true,
      );
      expect(ids, hasLength(1));
      expect(await docs.loadAll(), hasLength(1));
      final d = await docs.get(ids.single);
      expect(d.pages, hasLength(3));
      await expectStoredEqual(d.pages[0].originalBlobId, a);
      await expectStoredEqual(d.pages[1].originalBlobId, b);
      await expectStoredEqual(d.pages[2].originalBlobId, c);
      expect(d.pages.map((p) => p.originalMime),
          ['image/jpeg', 'image/png', 'image/jpeg']);
    });

    test('without it: 3 images give 3 documents, ids in picked order',
        () async {
      final files = [for (var i = 0; i < 3; i++) _jpeg(20 + i)];
      final ids = await service.importFiles(
        [for (var i = 0; i < 3; i++) pick('f$i.jpg', files[i])],
      );
      expect(ids, hasLength(3));
      expect(ids.toSet(), hasLength(3));
      expect(await docs.loadAll(), hasLength(3));
      for (var i = 0; i < 3; i++) {
        final d = await docs.get(ids[i]);
        expect(d.pages, hasLength(1));
        await expectStoredEqual(d.pages.single.originalBlobId, files[i]);
      }
    });

    test('asOneDocument with a PDF or another file is refused, nothing written',
        () async {
      for (final second in [_pdf(1), Uint8List.fromList([1, 2, 3])]) {
        await expectLater(
          service.importFiles(
            [pick('a.jpg', _jpeg(1)), pick('x', second)],
            asOneDocument: true,
          ),
          throwsArgumentError,
        );
      }
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test('nothing picked gives nothing', () async {
      expect(await service.importFiles([]), isEmpty);
      expect(await service.importFiles([], asOneDocument: true), isEmpty);
    });
  });

  group('the record', () {
    test('addedAtMs is the injected clock; source, category, total start empty',
        () async {
      now = 1234567890123;
      final ids = await service.importFiles([pick('a.jpg', _jpeg(1))]);
      now = 5; // later changes of the clock must not matter
      final d = await docs.get(ids.single);
      expect(d.addedAtMs, 1234567890123);
      expect(d.source, '');
      expect(d.category, 'other');
      expect(d.total, '');
      expect(d.documentDateMs, isNull);
      expect(d.deletedAtMs, isNull);
      expect(d.pages.single.thumbBlobId, isNull);
      expect(d.pages.single.cleanedBlobId, isNull);
    });

    test('each imported document is enqueued once', () async {
      final ids = await service.importFiles(
        [for (var i = 0; i < 3; i++) pick('f$i.jpg', _jpeg(30 + i))],
      );
      expect(queue.enqueued, ids);
      final one = await service.importFiles(
        [pick('a.jpg', _jpeg(1)), pick('b.jpg', _jpeg(2))],
        asOneDocument: true,
      );
      expect(queue.enqueued, [...ids, ...one]);
    });
  });

  group('failures leave nothing behind (Review Focus 4)', () {
    FlakyVault flaky(int failOnPut) =>
        FlakyVault(vault, blobsDir, key, failOnPut: failOnPut);

    test('a blob store that fails on the 2nd page: no record, no orphan blob',
        () async {
      final fv = flaky(2);
      final svc = ImportService(fv, docs, queue, nowMs: () => now);
      await expectLater(
        svc.importFiles(
          [
            pick('a.jpg', _jpeg(1)),
            pick('b.jpg', _jpeg(2)),
            pick('c.jpg', _jpeg(3)),
          ],
          asOneDocument: true,
        ),
        throwsA(isA<FileSystemException>()),
      );
      expect(fv.blobs.puts, 2);
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test('a failed record save deletes the blobs of that document', () async {
      final failing = _FailingSaveDocs(vault);
      final svc = ImportService(vault, failing, queue, nowMs: () => now);
      await expectLater(
        svc.importFiles([pick('a.jpg', _jpeg(1)), pick('b.jpg', _jpeg(2))],
            asOneDocument: true),
        throwsA(isA<FileSystemException>()),
      );
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test(
        'separate documents: earlier ones stay, the failing one leaves '
        'nothing, and the error says what was saved', () async {
      final fv = flaky(3); // doc 1 = put 1, doc 2 = put 2, doc 3 fails
      final svc = ImportService(fv, docs, queue, nowMs: () => now);
      final files = [
        for (var i = 0; i < 4; i++) pick('f$i.jpg', _jpeg(40 + i)),
      ];
      final err = await svc.importFiles(files).then<Object?>(
            (_) => null,
            onError: (Object e) => e,
          );
      expect(err, isA<PartialImport>());
      final partial = err as PartialImport;
      expect(partial.savedIds, hasLength(2));
      expect(partial.cause, isA<FileSystemException>());
      expect((await docs.loadAll()).map((d) => d.id).toSet(),
          partial.savedIds.toSet());
      expect(await vault.blobs.listIds(), hasLength(2));
      expect(queue.enqueued, partial.savedIds);
    });
  });


  group('a lock while an import runs (fix round 1, F1)', () {
    late GatedVault gated;
    late ImportService svc;

    setUp(() {
      gated = GatedVault(vault, blobsDir, key);
      svc = ImportService(gated, docs, queue, nowMs: () => now);
    });

    test('close waits for the document in flight, document 2 is never '
        'written', () async {
      final result = svc
          .importFiles([pick('a.jpg', _jpeg(1)), pick('b.jpg', _jpeg(2))])
          .then<Object?>((v) => v, onError: (Object e) => e);
      await gated.firstPutEntered.future;

      var closed = false;
      final closing = svc.close().then((_) => closed = true);
      await pumpEventQueue();
      expect(closed, isFalse, reason: 'the key must be held until it ends');

      gated.gate.complete();
      await closing;
      final r = await result;

      expect(r, isA<PartialImport>());
      final p = r as PartialImport;
      expect(p.savedIds, hasLength(1));
      expect(p.cause, isA<ImportClosedException>());
      expect(gated.puts, 1, reason: 'no blob is put after the lock');
      expect((await docs.loadAll()).map((d) => d.id), p.savedIds);
      expect(await vault.blobs.listIds(), hasLength(1));
      expect(queue.enqueued, p.savedIds);
    });

    test('a one-document import is rolled back, never half made', () async {
      final result = svc
          .importFiles(
            [
              pick('a.jpg', _jpeg(1)),
              pick('b.jpg', _jpeg(2)),
              pick('c.jpg', _jpeg(3)),
            ],
            asOneDocument: true,
          )
          .then<Object?>((v) => v, onError: (Object e) => e);
      await gated.firstPutEntered.future;
      final closing = svc.close();
      gated.gate.complete();
      await closing;

      expect(await result, isA<ImportClosedException>());
      expect(gated.puts, 1);
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty, reason: 'no orphan blob');
      expect(queue.enqueued, isEmpty);
    });

    test('after close nothing starts: no blob, no record', () async {
      gated.gate.complete();
      await svc.close();
      await expectLater(
        svc.importFiles([pick('a.jpg', _jpeg(1))]),
        throwsA(isA<ImportClosedException>()),
      );
      expect(gated.puts, 0);
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
    });

    test('close with nothing running returns at once', () async {
      await svc.close();
      await svc.close();
    });
  });

  group('size limit', () {
    test('101 MB is refused with FileTooLarge before anything is written',
        () async {
      final big = Uint8List(101 * 1024 * 1024);
      big.setRange(0, 3, [0xFF, 0xD8, 0xFF]);
      await expectLater(
        service.importFiles(
            [pick('small.jpg', _jpeg(1)), pick('big.jpg', big)]),
        throwsA(isA<FileTooLarge>()),
      );
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test('the limit is the blob store limit, 100 MB', () {
      expect(importLimitBytes, 100 * 1024 * 1024);
      expect(importLimitBytes, BlobStore.maxBytes);
    });
  });

  group('corners the user set (Task 16)', () {
    const goodCorners = <double>[0.1, 0.1, 0.9, 0.12, 0.88, 0.9, 0.08, 0.85];

    test('are stored in the page, flagged as checked, in the given order', () async {
      final ids = await service.importFiles([
        PickedFile(name: 'a.jpg', bytes: _jpeg(1), corners: goodCorners),
        PickedFile(name: 'b.jpg', bytes: _jpeg(2)),
      ], asOneDocument: true);
      final d = await docs.get(ids.single);
      expect(d.pages[0].corners, goodCorners);
      expect(d.pages[0].needsCornerCheck, isFalse);
      expect(d.pages[0].thumbBlobId, isNull, reason: 'the queue makes it');
      expect(d.pages[1].corners, isNull, reason: 'no corners given: detected later');
      expect(d.pages[1].needsCornerCheck, isFalse);
      expect(queue.enqueued, [ids.single]);
    });

    test('the original is still stored byte for byte', () async {
      final bytes = _jpeg(7);
      final ids = await service.importFiles([
        PickedFile(name: 'a.jpg', bytes: bytes, corners: goodCorners),
      ]);
      await expectStoredEqual((await docs.get(ids.single)).pages.single.originalBlobId, bytes);
    });

    test('bad corners throw ArgumentError before anything is written', () async {
      final bad = <String, List<double>>{
        'seven numbers': [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1],
        'above 1': [0.1, 0.1, 1.2, 0.1, 0.9, 0.9, 0.1, 0.9],
        'below 0': [-0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9],
        'not a number': [0.1, 0.1, double.nan, 0.1, 0.9, 0.9, 0.1, 0.9],
        'bow-tie': [0.1, 0.1, 0.9, 0.9, 0.9, 0.1, 0.1, 0.9],
        'wrong order': [0.9, 0.1, 0.1, 0.1, 0.1, 0.9, 0.9, 0.9],
        'zero area': [0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5, 0.5],
      };
      for (final e in bad.entries) {
        await expectLater(
          service.importFiles([
            PickedFile(name: 'ok.jpg', bytes: _jpeg(1)),
            PickedFile(name: 'a.jpg', bytes: _jpeg(2), corners: e.value),
          ], asOneDocument: true),
          throwsArgumentError,
          reason: e.key,
        );
      }
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });

    test('corners on a PDF are refused', () async {
      await expectLater(
        service.importFiles([PickedFile(name: 'a.pdf', bytes: _pdf(1), corners: goodCorners)]),
        throwsArgumentError,
      );
      expect(await vault.blobs.listIds(), isEmpty);
    });
  });

  group('quarter turns (Task 18d-2)', () {
    test('importFiles copies each file\'s turn into its page; the original is byte for byte', () async {
      final a = _jpeg(1), b = _png(2);
      final ids = await service.importFiles([
        PickedFile(name: 'a.jpg', bytes: a, quarterTurns: 3),
        PickedFile(name: 'b.png', bytes: b, quarterTurns: 1),
        PickedFile(name: 'c.jpg', bytes: _jpeg(3)),
      ], asOneDocument: true);
      final d = await docs.get(ids.single);
      expect(d.pages.map((p) => p.quarterTurns), [3, 1, 0]);
      await expectStoredEqual(d.pages[0].originalBlobId, a);
      await expectStoredEqual(d.pages[1].originalBlobId, b);
    });

    test('separate documents each get their own turn', () async {
      final ids = await service.importFiles([
        PickedFile(name: 'a.jpg', bytes: _jpeg(1), quarterTurns: 2),
        PickedFile(name: 'b.jpg', bytes: _jpeg(2)),
      ]);
      expect((await docs.get(ids[0])).pages.single.quarterTurns, 2);
      expect((await docs.get(ids[1])).pages.single.quarterTurns, 0);
    });

    test('a turn on a PDF, or outside 0..3, is an ArgumentError with nothing written', () async {
      for (final bad in <PickedFile>[
        PickedFile(name: 'a.pdf', bytes: _pdf(1), quarterTurns: 1),
        PickedFile(name: 'a.jpg', bytes: _jpeg(1), quarterTurns: 4),
        PickedFile(name: 'a.jpg', bytes: _jpeg(1), quarterTurns: -1),
      ]) {
        await expectLater(
          service.importFiles([PickedFile(name: 'ok.jpg', bytes: _jpeg(9)), bad], asOneDocument: true),
          throwsArgumentError,
        );
      }
      expect(await docs.loadAll(), isEmpty);
      expect(await vault.blobs.listIds(), isEmpty);
      expect(queue.enqueued, isEmpty);
    });
  });
}
