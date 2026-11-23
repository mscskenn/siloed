// Task 18a rulings 6, 7 and 8: removing one page, deleting a trashed document
// for good, and the days-left figure. Real vault and crypto; a SpyVault shows
// the order of record and blob deletions.
import 'dart:io';

import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';
import 'spy_vault.dart';

const _day = 86400000;

void main() {
  late Directory dir;
  late SpyVault vault;
  late int now;
  late DocumentRepository repo;

  late DebugPrintCallback originalDebugPrint;

  setUp(() async {
    originalDebugPrint = debugPrint;
    debugPrint = (String? m, {int? wrapWidth}) {};
    dir = await Directory.systemTemp.createTemp('docrepo18a_');
    vault = await SpyVault.open(dir);
    now = 5 * _day;
    repo = DocumentRepository(vault, nowMs: () => now);
  });
  tearDown(() async {
    debugPrint = originalDebugPrint;
    await dir.delete(recursive: true);
  });

  Future<String> blob(int n) => vault.blobs.put(Uint8List.fromList([n, 2, 3]));

  /// A document with [count] processed pages, each with three real blobs.
  Future<KeeperDocument> makeDoc(String id, int count) async {
    final pages = <DocPage>[];
    for (var i = 0; i < count; i++) {
      pages.add(DocPage(
          originalBlobId: await blob(i),
          originalMime: 'image/jpeg',
          cleanedBlobId: await blob(i + 10),
          thumbBlobId: await blob(i + 20),
          ocrText: 'page $i'));
    }
    final d = sampleDoc(id, pages: pages);
    await repo.save(d);
    return d;
  }

  Future<Set<String>> blobIds() async => (await vault.blobs.listIds()).toSet();

  group('removePage', () {
    test('removes that page and its three blobs; the others stay in order', () async {
      final d = await makeDoc('d1', 3);
      final gone = d.pages[1];
      await repo.removePage('d1', gone.originalBlobId);
      final back = await repo.get('d1');
      expect(back.pages.map((p) => p.originalBlobId),
          [d.pages[0].originalBlobId, d.pages[2].originalBlobId]);
      expect(back.pages.map((p) => p.ocrText), ['page 0', 'page 2']);
      final left = await blobIds();
      expect(left.contains(gone.originalBlobId), isFalse);
      expect(left.contains(gone.cleanedBlobId), isFalse);
      expect(left.contains(gone.thumbBlobId), isFalse);
      expect(left, referencedBlobIds(back), reason: 'nothing else was deleted');
    });

    test('the record is saved BEFORE any blob is deleted', () async {
      final d = await makeDoc('d1', 2);
      final removed = d.pages[0];
      final seen = <int>[];
      vault.blobs.beforeDelete = (id) async {
        seen.add((await repo.get('d1')).pages.length);
      };
      await repo.removePage('d1', removed.originalBlobId);
      expect(seen, [1, 1, 1],
          reason: 'three deletes, each after the record lost the page');
      expect(vault.log.toSet(), {
        'delete ${removed.originalBlobId}',
        'delete ${removed.cleanedBlobId}',
        'delete ${removed.thumbBlobId}',
      });
    });

    test('a failing delete leaves an orphan, never a broken record', () async {
      final d = await makeDoc('d1', 2);
      vault.blobs.beforeDelete = (id) async {
        if (id == d.pages[0].cleanedBlobId) {
          throw const FileSystemException('x');
        }
      };
      await repo.removePage('d1', d.pages[0].originalBlobId);
      expect((await repo.get('d1')).pages, hasLength(1));
      final left = await blobIds();
      expect(left.contains(d.pages[0].originalBlobId), isFalse);
      expect(left.contains(d.pages[0].thumbBlobId), isFalse,
          reason: 'the others are still tried');
      expect(left.contains(d.pages[0].cleanedBlobId), isTrue,
          reason: 'an orphan, swept at unlock');
    });

    test('the last page: LastPageException, nothing changes or is deleted', () async {
      final d = await makeDoc('d1', 1);
      final before = await blobIds();
      await expectLater(repo.removePage('d1', d.pages.single.originalBlobId),
          throwsA(isA<LastPageException>()));
      expect((await repo.get('d1')).pages, hasLength(1));
      expect(await blobIds(), before);
      expect(vault.log, isEmpty);
    });

    test('unknown blob id: ArgumentError, nothing deleted', () async {
      await makeDoc('d1', 2);
      final before = await blobIds();
      await expectLater(repo.removePage('d1', 'nope'), throwsArgumentError);
      expect(await blobIds(), before);
    });

    test('a cleaned id does not select a page (original ids only)', () async {
      final d = await makeDoc('d1', 2);
      await expectLater(
          repo.removePage('d1', d.pages[0].cleanedBlobId!), throwsArgumentError);
    });

    test('unknown or deleted document: StateError', () async {
      await expectLater(repo.removePage('nope', 'x'), throwsStateError);
      final d = await makeDoc('d1', 2);
      await repo.moveToTrash('d1');
      await vault.records.tombstone('d1', nowMs: now, deviceId: 'dev-test');
      await expectLater(
          repo.removePage('d1', d.pages[0].originalBlobId), throwsStateError);
    });

    test('never overlaps an update: both changes survive', () async {
      final d = await makeDoc('d1', 2);
      final u = repo.update('d1', (x) => x.source = 'Fung');
      final r = repo.removePage('d1', d.pages[0].originalBlobId);
      await Future.wait([u, r]);
      final back = await repo.get('d1');
      expect(back.source, 'Fung');
      expect(back.pages, hasLength(1));
    });

    test('ids are read inside the serialised step: a cleaned copy swapped in just before is deleted', () async {
      final d = await makeDoc('d1', 2);
      final oldCleaned = d.pages[0].cleanedBlobId!;
      final newCleaned = await blob(99);
      final u = repo.update('d1', (x) => x.pages[0].cleanedBlobId = newCleaned);
      final r = repo.removePage('d1', d.pages[0].originalBlobId); // no await between
      await Future.wait([u, r]);
      final left = await blobIds();
      expect(left.contains(newCleaned), isFalse);
      expect(left.difference(referencedBlobIds(await repo.get('d1'))), {oldCleaned},
          reason: 'only the copy the update itself replaced is left, for the sweep');
    });

    test('a PDF source blob is never touched', () async {
      final pdf = await blob(77);
      final d = await makeDoc('d1', 2);
      await repo.update('d1', (x) => x.sourcePdfBlobId = pdf);
      await repo.removePage('d1', d.pages[0].originalBlobId);
      expect(await blobIds(), contains(pdf));
    });
  });

  group('deleteForever', () {
    test('a trashed document: tombstone first, then every blob', () async {
      final d = await makeDoc('d1', 2);
      final keep = await makeDoc('d2', 1);
      await repo.moveToTrash('d1');
      final stillListed = <bool>[];
      vault.blobs.beforeDelete = (id) async {
        stillListed.add((await repo.loadAll()).any((x) => x.id == 'd1'));
      };
      await repo.deleteForever('d1');
      expect(stillListed, hasLength(referencedBlobIds(d).length));
      expect(stillListed, everyElement(isFalse));
      expect((await repo.loadAll()).map((x) => x.id), ['d2']);
      expect(await blobIds(), referencedBlobIds(keep));
      expect((await vault.records.get('d1'))?.deletedAtMs, now,
          reason: 'a tombstone with the clock time');
    });

    test('a document that is not in the trash: StateError, nothing changes', () async {
      final d = await makeDoc('d1', 1);
      final before = await blobIds();
      await expectLater(repo.deleteForever('d1'), throwsStateError);
      expect((await repo.loadAll()).single.id, 'd1');
      expect(await blobIds(), before);
      expect(before, referencedBlobIds(d));
    });

    test('unknown document: StateError', () async {
      await expectLater(repo.deleteForever('nope'), throwsStateError);
    });

    test('a failing blob delete does not stop the others', () async {
      final d = await makeDoc('d1', 1);
      await repo.moveToTrash('d1');
      vault.blobs.beforeDelete = (id) async {
        if (id == d.pages[0].originalBlobId) {
          throw const FileSystemException('x');
        }
      };
      await repo.deleteForever('d1');
      expect(await repo.loadAll(), isEmpty);
      expect(await blobIds(), {d.pages[0].originalBlobId});
    });
  });

  group('trashDaysLeft', () {
    const t0 = 10 * _day;
    test('just trashed is 30', () => expect(trashDaysLeft(t0, t0), 30));
    test('29.5 days ago is 1',
        () => expect(trashDaysLeft(t0, t0 + 29 * _day + _day ~/ 2), 1));
    test('29 days and a second ago is 1',
        () => expect(trashDaysLeft(t0, t0 + 29 * _day + 1000), 1));
    test('exactly 30 days ago is 0',
        () => expect(trashDaysLeft(t0, t0 + 30 * _day), 0));
    test('more than 30 days ago is 0, never negative',
        () => expect(trashDaysLeft(t0, t0 + 90 * _day), 0));
    test('one hour ago is 30',
        () => expect(trashDaysLeft(t0, t0 + 3600000), 30));
    test('a day and an hour ago is 29',
        () => expect(trashDaysLeft(t0, t0 + _day + 3600000), 29));
    test('the clock set back is 30, never more',
        () => expect(trashDaysLeft(t0, t0 - 5 * _day), 30));
  });
}
