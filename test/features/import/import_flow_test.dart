// The picker side of the import (deviation D1): the cache copies are deleted
// right after use, also when something fails, and the picker runs inside the
// "outside the app on purpose" mode.
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/features/import/file_picker_port.dart';
import 'package:dockeeper/features/import/import_flow.dart';
import 'package:dockeeper/features/import/import_service.dart';
import 'package:dockeeper/features/import/picker_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import 'import_fakes.dart';

Uint8List _jpeg(int seed) {
  final b = Uint8List(2000);
  for (var i = 0; i < b.length; i++) {
    b[i] = (i * 17 + seed) & 0xFF;
  }
  b.setRange(0, 3, [0xFF, 0xD8, 0xFF]);
  return b;
}

Uint8List _pdf() =>
    Uint8List.fromList([...'%PDF-1.4\n'.codeUnits, ...List.filled(500, 7)]);

void main() {
  late Directory tmp;
  late Directory cache;
  late Vault vault;
  late DocumentRepository docs;
  late RecordingQueue queue;
  late FakePicker picker;
  late int externalDepth;

  Future<T> external<T>(Future<T> Function() run) async {
    externalDepth++;
    try {
      return await run();
    } finally {
      externalDepth--;
    }
  }

  ImportFlow flowFor(Vault v) => ImportFlow(
    importer: ImportService(v, docs, queue, nowMs: () => 1000),
    picker: picker,
    cacheDir: cache,
    runExternal: external,
  );

  late SecretKey key;

  setUp(() async {
    externalDepth = 0;
    tmp = Directory.systemTemp.createTempSync('flow_test');
    cache = Directory('${tmp.path}${Platform.pathSeparator}cache')
      ..createSync();
    key = await AesGcm.with256bits().newSecretKey();
    vault = Vault.open(
      Directory('${tmp.path}${Platform.pathSeparator}vault')..createSync(),
      key,
      deviceId: 'dev',
    );
    docs = DocumentRepository(vault);
    queue = RecordingQueue(vault, docs);
    picker = FakePicker(cache)..insideExternal = () => externalDepth > 0;
  });

  tearDown(() async {
    await queue.close();
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  });

  test('the picker opens inside the outside-the-app mode', () async {
    picker.next = [('a.jpg', _jpeg(1))];
    await flowFor(vault).pick();
    expect(picker.openedInsideExternal, isTrue);
    expect(externalDepth, 0);
  });

  test('a lock between file 1 and file 2: outcome carries the error, '
      'document 2 is never written, every cache copy is deleted', () async {
    final gated = GatedVault(vault, Directory('${tmp.path}${Platform.pathSeparator}vault${Platform.pathSeparator}blobs'), key);
    final importer = ImportService(gated, docs, queue, nowMs: () => 1000);
    final flow = ImportFlow(
      importer: importer,
      picker: picker,
      cacheDir: cache,
      runExternal: external,
    );
    picker.next = [('a.jpg', _jpeg(1)), ('b.jpg', _jpeg(2)), ('c.jpg', _jpeg(3))];
    final pick = (await flow.pick())!;
    final running = flow.run(pick.items);
    await gated.firstPutEntered.future;
    final closing = importer.close();
    gated.gate.complete();
    await closing;
    final outcome = await running;

    expect(outcome.saved, 1);
    expect(outcome.total, 3);
    expect(outcome.error, isA<ImportClosedException>());
    expect(gated.puts, 1);
    expect(await docs.loadAll(), hasLength(1));
    expect(countPickerCacheFiles(cache), 0);
  });

  test('a cancelled pick gives null and leaves nothing', () async {
    picker.next = null;
    expect(await flowFor(vault).pick(), isNull);
    expect(countPickerCacheFiles(cache), 0);
  });

  test('several images can be combined; a PDF among them cannot', () async {
    picker.next = [('a.jpg', _jpeg(1)), ('b.png', _jpeg(2))];
    expect((await flowFor(vault).pick())!.canCombine, isTrue);
    picker.next = [('a.jpg', _jpeg(1)), ('b.pdf', _pdf())];
    expect((await flowFor(vault).pick())!.canCombine, isFalse);
    picker.next = [('a.jpg', _jpeg(1))];
    expect((await flowFor(vault).pick())!.canCombine, isFalse);
  });

  test('the type comes from the bytes, not the name', () async {
    picker.next = [('photo.pdf', _jpeg(1)), ('scan.jpg', _pdf())];
    final r = (await flowFor(vault).pick())!;
    expect(r.items.map((i) => i.mime), ['image/jpeg', 'application/pdf']);
  });

  test('separate import: every copy is deleted, the plugin cleanup runs, '
      'progress is reported', () async {
    picker.next = [for (var i = 0; i < 3; i++) ('f$i.jpg', _jpeg(i))];
    final flow = flowFor(vault);
    final r = (await flow.pick())!;
    expect(countPickerCacheFiles(cache), 3);
    final progress = <(int, int)>[];
    final out = await flow.run(
      r.items,
      onProgress: (c, t) => progress.add((c, t)),
    );
    expect(out.error, isNull);
    expect(out.saved, 3);
    expect(out.photos, isTrue);
    expect(progress, [(1, 3), (2, 3), (3, 3)]);
    expect(countPickerCacheFiles(cache), 0);
    expect(picker.cleared, greaterThanOrEqualTo(1));
    expect(await docs.loadAll(), hasLength(3));
  });

  test('one document: a single document, copies deleted', () async {
    picker.next = [for (var i = 0; i < 3; i++) ('f$i.jpg', _jpeg(i))];
    final flow = flowFor(vault);
    final r = (await flow.pick())!;
    final out = await flow.run(r.items, oneDocument: true);
    expect(out.saved, 1);
    expect(out.total, 1);
    expect((await docs.loadAll()).single.pages, hasLength(3));
    expect(countPickerCacheFiles(cache), 0);
  });

  test('a PDF alone is saved without the photos flag', () async {
    picker.next = [('a.pdf', _pdf())];
    final flow = flowFor(vault);
    final r = (await flow.pick())!;
    final out = await flow.run(r.items);
    expect(out.saved, 1);
    expect(out.photos, isFalse);
  });

  test('a failure stops the run, reports what was saved, and still deletes '
      'every copy', () async {
    final blobsDir = Directory(
      '${tmp.path}${Platform.pathSeparator}vault${Platform.pathSeparator}blobs',
    );
    final fv = FlakyVault(vault, blobsDir, key, failOnPut: 2);
    picker.next = [for (var i = 0; i < 4; i++) ('f$i.jpg', _jpeg(i))];
    final flow = flowFor(fv);
    final r = (await flow.pick())!;
    final out = await flow.run(r.items);
    expect(out.error, isA<FileSystemException>());
    expect(out.saved, 1);
    expect(out.total, 4);
    expect(countPickerCacheFiles(cache), 0);
    expect(picker.cleared, greaterThanOrEqualTo(1));
    expect(await vault.blobs.listIds(), hasLength(1));
  });

  test('a file over 100 MB is refused and its copy deleted at once', () async {
    final big = File(
      '${cache.path}${Platform.pathSeparator}file_picker${Platform.pathSeparator}'
      'big.bin',
    )..createSync(recursive: true);
    final raf = big.openSync(mode: FileMode.write)
      ..truncateSync(101 * 1024 * 1024);
    raf.closeSync();
    final small = File(
      '${cache.path}${Platform.pathSeparator}file_picker${Platform.pathSeparator}'
      'small.jpg',
    )..writeAsBytesSync(_jpeg(1));
    final fake = _Fixed([
      PickedPath(path: big.path, name: 'big.bin', size: 101 * 1024 * 1024),
      PickedPath(path: small.path, name: 'small.jpg', size: 2000),
    ]);
    final flow = ImportFlow(
      importer: ImportService(vault, docs, queue, nowMs: () => 1),
      picker: fake,
      cacheDir: cache,
      runExternal: external,
    );
    final r = (await flow.pick())!;
    expect(r.tooBig, 1);
    expect(r.items, hasLength(1));
    expect(big.existsSync(), isFalse);
    expect(small.existsSync(), isTrue);
    await flow.discard(r.items);
    expect(small.existsSync(), isFalse);
  });

  test('backing out after picking deletes the copies', () async {
    picker.next = [('a.jpg', _jpeg(1)), ('b.jpg', _jpeg(2))];
    final flow = flowFor(vault);
    final r = (await flow.pick())!;
    expect(countPickerCacheFiles(cache), 2);
    await flow.discard(r.items);
    expect(countPickerCacheFiles(cache), 0);
    expect(await docs.loadAll(), isEmpty);
  });

  group('runAppend (18a ruling 11)', () {
    Future<String> existingDoc() async {
      final id = (await ImportService(vault, docs, queue, nowMs: () => 1000)
              .importFiles([PickedFile(name: 'a.jpg', bytes: _jpeg(90))]))
          .single;
      queue.enqueued.clear();
      return id;
    }

    test('adds the photos as pages, deletes every cache copy, clears the plugin', () async {
      final id = await existingDoc();
      picker.next = [for (var i = 0; i < 3; i++) ('f$i.jpg', _jpeg(i))];
      final flow = flowFor(vault);
      final r = (await flow.pick())!;
      final bytes = [for (var i = 0; i < 3; i++) _jpeg(i)];
      final out = await flow.runAppend(id, r.items);
      expect(out.error, isNull);
      expect(out.saved, 3);
      expect(out.total, 3);
      expect(out.photos, isTrue);
      final d = await docs.get(id);
      expect(d.pages, hasLength(4));
      for (var i = 0; i < 3; i++) {
        expect(await vault.blobs.get(d.pages[i + 1].originalBlobId), bytes[i]);
      }
      expect(countPickerCacheFiles(cache), 0);
      expect(picker.cleared, greaterThanOrEqualTo(1));
      expect(queue.enqueued, [id]);
    });

    test('a failure is in the outcome, nothing is added, every copy is still deleted', () async {
      final id = await existingDoc();
      picker.next = [('a.jpg', _jpeg(1)), ('b.pdf', _pdf()), ('c.jpg', _jpeg(3))];
      final flow = flowFor(vault);
      final r = (await flow.pick())!;
      final out = await flow.runAppend(id, r.items);
      expect(out.error, isA<ArgumentError>());
      expect(out.saved, 0);
      expect(out.total, 3);
      expect(out.photos, isFalse);
      expect((await docs.get(id)).pages, hasLength(1));
      expect(countPickerCacheFiles(cache), 0);
      expect(picker.cleared, greaterThanOrEqualTo(1));
      expect(queue.enqueued, isEmpty);
    });

    test('a document that is gone: the outcome carries a StateError, copies deleted', () async {
      picker.next = [('a.jpg', _jpeg(1))];
      final flow = flowFor(vault);
      final r = (await flow.pick())!;
      final out = await flow.runAppend('nope', r.items);
      expect(out.error, isA<StateError>());
      expect(out.saved, 0);
      expect(countPickerCacheFiles(cache), 0);
    });

    test('a copy that cannot be read: the outcome carries the error, the other copies are deleted', () async {
      final id = await existingDoc();
      picker.next = [('a.jpg', _jpeg(1)), ('b.jpg', _jpeg(2))];
      final flow = flowFor(vault);
      final r = (await flow.pick())!;
      File(r.items[1].file.path).deleteSync(); // vanished after picking
      final out = await flow.runAppend(id, r.items);
      expect(out.error, isNotNull);
      expect(out.saved, 0);
      expect((await docs.get(id)).pages, hasLength(1));
      expect(countPickerCacheFiles(cache), 0);
    });

    test('a lock while appending: the outcome carries ImportClosedException', () async {
      final id = await existingDoc();
      final svc = ImportService(vault, docs, queue, nowMs: () => 1000);
      await svc.close();
      final flow = ImportFlow(importer: svc, picker: picker, cacheDir: cache, runExternal: external);
      picker.next = [('a.jpg', _jpeg(1))];
      final r = (await flow.pick())!;
      final out = await flow.runAppend(id, r.items);
      expect(out.error, isA<ImportClosedException>());
      expect(countPickerCacheFiles(cache), 0);
    });
  });

  test('a picker error deletes what was left and is rethrown', () async {
    picker.failWith = StateError('picker broke');
    await expectLater(flowFor(vault).pick(), throwsStateError);
    expect(picker.cleared, 1);
  });
}

class _Fixed implements FilePickerPort {
  _Fixed(this.files);
  final List<PickedPath> files;

  @override
  Future<List<PickedPath>?> pickFiles() async => files;

  @override
  Future<void> clearTemporaryFiles() async {}
}
