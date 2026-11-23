import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

const _day = 86400000;

void main() {
  late Directory dir;
  late Vault vault;
  late int now;
  late DocumentRepository repo;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('docrepo_');
    vault = await openTestVault(dir);
    now = 1000000;
    repo = DocumentRepository(vault, nowMs: () => now);
  });
  tearDown(() async => dir.delete(recursive: true));

  Future<String> blob() => vault.blobs.put(Uint8List.fromList([1, 2, 3]));

  test('save and loadAll round trip with several pages', () async {
    final d = KeeperDocument(
      id: 'doc-1',
      pages: [
        DocPage(
            originalBlobId: 'o1',
            originalMime: 'image/jpeg',
            cleanedBlobId: 'c1',
            thumbBlobId: 't1',
            corners: [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9],
            ocrText: 'Total 12.50',
            needsCornerCheck: true),
        DocPage(originalBlobId: 'o2', originalMime: 'image/png'),
      ],
      source: 'camera',
      category: 'bill',
      total: '12.50',
      documentDateMs: 777,
      addedAtMs: 888,
      suggestedDateIso: '2026-11-01',
    );
    await repo.save(d);
    final all = await repo.loadAll();
    expect(all, hasLength(1));
    final r = all.single;
    expect(r.id, 'doc-1');
    expect(r.pages, hasLength(2));
    expect(r.pages[0].cleanedBlobId, 'c1');
    expect(r.pages[0].thumbBlobId, 't1');
    expect(r.pages[0].corners, [0.1, 0.1, 0.9, 0.1, 0.9, 0.9, 0.1, 0.9]);
    expect(r.pages[0].ocrText, 'Total 12.50');
    expect(r.pages[0].needsCornerCheck, true);
    expect(r.pages[1].originalMime, 'image/png');
    expect(r.pages[1].corners, isNull);
    expect([r.source, r.category, r.total], ['camera', 'bill', '12.50']);
    expect([r.documentDateMs, r.addedAtMs, r.suggestedDateIso],
        [777, 888, '2026-11-01']);
    expect(r.deletedAtMs, isNull);
  });

  test('save rejects bad corners, writes nothing, loadAll still works',
      () async {
    await repo.save(sampleDoc('good-1'));
    for (final bad in [
      [-0.002, 0, 1, 0, 1, 1, 0, 1],
      [0, 0, 1, 0, 1, 1, 0, 1.0000001],
      [0.1, 0.2, 0.3, 0.4],
      [double.nan, 0, 1, 0, 1, 1, 0, 1],
    ]) {
      final d = sampleDoc('bad-1', pages: [
        DocPage(
            originalBlobId: 'o1',
            originalMime: 'image/jpeg',
            corners: List<double>.from(bad.map((e) => e.toDouble())))
      ]);
      await expectLater(repo.save(d), throwsFormatException);
      expect(await vault.records.get('bad-1'), isNull);
    }
    expect((await repo.loadAll()).map((d) => d.id), ['good-1']);
  });

  test('record uses kind doc, vault deviceId and repository clock', () async {
    await repo.save(sampleDoc('doc-1'));
    final rec = (await vault.records.get('doc-1'))!;
    expect(rec.kind, 'doc');
    expect(rec.deviceId, 'dev-test');
    expect(rec.updatedAtMs, now);
  });

  test('save rejects a document with no pages', () async {
    await expectLater(
        repo.save(sampleDoc('doc-1', pages: [])), throwsArgumentError);
    expect(await vault.records.get('doc-1'), isNull);
  });

  test('moveToTrash hides from active list, restore brings it back', () async {
    await repo.save(sampleDoc('doc-1'));
    now = 5000;
    await repo.moveToTrash('doc-1');
    var all = await repo.loadAll();
    expect(all.where((d) => !d.isTrashed), isEmpty);
    expect(all.single.deletedAtMs, 5000);
    await repo.restore('doc-1');
    all = await repo.loadAll();
    expect(all.where((d) => !d.isTrashed), hasLength(1));
    expect(all.single.deletedAtMs, isNull);
  });

  test('moveToTrash keeps the first deletedAtMs', () async {
    await repo.save(sampleDoc('doc-1'));
    now = 5000;
    await repo.moveToTrash('doc-1');
    now = 9000;
    await repo.moveToTrash('doc-1');
    expect((await repo.loadAll()).single.deletedAtMs, 5000);
  });

  test('unknown id throws StateError', () async {
    await expectLater(repo.moveToTrash('nope'), throwsStateError);
    await expectLater(repo.restore('nope'), throwsStateError);
  });

  group('purgeTrash', () {
    Future<KeeperDocument> trashed(String id, int deletedAt) async {
      final o = await blob(), c = await blob(), t = await blob();
      final d = sampleDoc(id, pages: [
        DocPage(
            originalBlobId: o,
            originalMime: 'image/jpeg',
            cleanedBlobId: c,
            thumbBlobId: t),
      ], deletedAtMs: deletedAt);
      await repo.save(d);
      return d;
    }

    test('removes 31 days with blobs, keeps 29 days', () async {
      const t0 = 100 * _day;
      final old = await trashed('old-1', t0 - 31 * _day);
      final recent = await trashed('new-1', t0 - 29 * _day);
      final n = await repo.purgeTrash(nowMs: t0);
      expect(n, 1);
      expect((await repo.loadAll()).map((d) => d.id), ['new-1']);
      final left = await vault.blobs.listIds();
      expect(left.toSet(), referencedBlobIds(recent));
      for (final b in referencedBlobIds(old)) {
        expect(left, isNot(contains(b)));
      }
      final tomb = (await vault.records.get('old-1'))!;
      expect(tomb.deletedAtMs, isNotNull);
      expect(tomb.body, isEmpty);
    });

    test('exactly 30 days is purged', () async {
      const t0 = 100 * _day;
      await trashed('edge-1', t0 - 30 * _day);
      expect(await repo.purgeTrash(nowMs: t0), 1);
      expect(await repo.loadAll(), isEmpty);
    });

    test('active documents are never purged', () async {
      final o = await blob();
      await repo.save(sampleDoc('act-1', pages: [
        DocPage(originalBlobId: o, originalMime: 'image/jpeg')
      ]));
      expect(await repo.purgeTrash(nowMs: 1000 * _day), 0);
      expect(await repo.loadAll(), hasLength(1));
      expect(await vault.blobs.listIds(), [o]);
    });

    test('shared pdf blob is deleted once without error', () async {
      final pdf = await blob();
      await repo.save(KeeperDocument(
        id: 'pdf-1',
        pages: [DocPage(originalBlobId: pdf, originalMime: 'application/pdf')],
        sourcePdfBlobId: pdf,
        source: 'import',
        category: 'other',
        total: '',
        addedAtMs: 1,
        deletedAtMs: 0,
      ));
      expect(await repo.purgeTrash(nowMs: 40 * _day), 1);
      expect(await vault.blobs.listIds(), isEmpty);
    });

    test('a blob delete that fails leaves the tombstone in place', () async {
      // Order proof: make the blob delete fail (blob path is a non-empty
      // directory), then check the record is already a tombstone.
      const t0 = 100 * _day;
      final d = await trashed('ord-1', t0 - 31 * _day);
      final id = d.pages.single.originalBlobId;
      final f = File('${dir.path}${Platform.pathSeparator}blobs'
          '${Platform.pathSeparator}$id');
      await f.delete();
      final asDir = await Directory(f.path).create();
      await File('${asDir.path}${Platform.pathSeparator}x').writeAsString('x');
      await expectLater(
          repo.purgeTrash(nowMs: t0), throwsA(isA<FileSystemException>()));
      final rec = (await vault.records.get('ord-1'))!;
      expect(rec.deletedAtMs, isNotNull);
      expect(rec.body, isEmpty);
    });
  });

  test('purgeOldTombstones removes tombstones older than 90 days', () async {
    await repo.save(sampleDoc('a-1', deletedAtMs: 0));
    await repo.save(sampleDoc('b-1', deletedAtMs: 0));
    await vault.records
        .tombstone('a-1', nowMs: 10 * _day, deviceId: 'dev-test');
    await vault.records
        .tombstone('b-1', nowMs: 50 * _day, deviceId: 'dev-test');
    final n = await repo.purgeOldTombstones(nowMs: 110 * _day);
    expect(n, 1); // a-1 is 100 days old, b-1 is 60
    expect(await vault.records.get('a-1'), isNull);
    expect(await vault.records.get('b-1'), isNotNull);
  });

  test('settings record is not listed as a document', () async {
    await vault.records.put(const VaultRecord(
        id: 'settings',
        kind: 'settings',
        deviceId: 'dev-test',
        updatedAtMs: 1,
        body: {'v': 1}));
    expect(await repo.loadAll(), isEmpty);
  });

  test('a doc record with a bad body propagates FormatException', () async {
    await vault.records.put(const VaultRecord(
        id: 'bad-1',
        kind: 'doc',
        deviceId: 'dev-test',
        updatedAtMs: 1,
        body: {'v': 1}));
    await expectLater(repo.loadAll(), throwsFormatException);
  });

  group('get and update', () {
    test('get returns the document; unknown id and tombstone throw', () async {
      await repo.save(sampleDoc('a-1'));
      expect((await repo.get('a-1')).id, 'a-1');
      await expectLater(repo.get('nope'), throwsStateError);
      await vault.records.tombstone('a-1', nowMs: 5, deviceId: 'dev-test');
      await expectLater(repo.get('a-1'), throwsStateError);
    });

    test('update applies the change and saves it', () async {
      await repo.save(sampleDoc('a-1'));
      final r = await repo.update('a-1', (d) => d.source = 'import');
      expect(r!.source, 'import');
      expect((await repo.get('a-1')).source, 'import');
    });

    test('update returns null for a missing document or a tombstone', () async {
      expect(await repo.update('nope', (d) => d.source = 'x'), isNull);
      await repo.save(sampleDoc('a-1'));
      await vault.records.tombstone('a-1', nowMs: 5, deviceId: 'dev-test');
      expect(await repo.update('a-1', (d) => d.source = 'x'), isNull);
    });

    test('concurrent updates are serialised: no lost update', () async {
      await repo.save(sampleDoc('a-1'));
      await Future.wait([
        for (var i = 0; i < 10; i++)
          repo.update('a-1', (d) => d.total = '${d.total}.'),
      ]);
      expect((await repo.get('a-1')).total, '12.50${'.' * 10}');
    });

    test('a throwing change saves nothing and does not block later updates',
        () async {
      await repo.save(sampleDoc('a-1'));
      await expectLater(
          repo.update('a-1', (d) {
            d.source = 'half';
            throw StateError('x');
          }),
          throwsStateError);
      expect((await repo.get('a-1')).source, 'camera');
      expect(await repo.update('a-1', (d) => d.source = 'ok'), isNotNull);
    });
  });
}
