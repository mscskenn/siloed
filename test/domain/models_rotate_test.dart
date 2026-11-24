// Task 18d-2 ruling 7: DocPage.quarterTurns.
import 'dart:io';

import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

DocPage _page({int quarterTurns = 0}) => DocPage(
    originalBlobId: 'o', originalMime: 'image/jpeg', quarterTurns: quarterTurns);

void main() {
  test('a new page has no turn and toJson always writes the key', () {
    final p = DocPage(originalBlobId: 'o', originalMime: 'image/jpeg');
    expect(p.quarterTurns, 0);
    expect(p.toJson()['quarterTurns'], 0);
  });

  for (final q in [0, 1, 2, 3]) {
    test('round trip $q', () {
      final back = DocPage.fromJson(_page(quarterTurns: q).toJson());
      expect(back.quarterTurns, q);
    });
  }

  test('a record written before 18d (no key, or null) reads as 0', () {
    final j = _page().toJson()..remove('quarterTurns');
    expect(DocPage.fromJson(j).quarterTurns, 0);
    expect(DocPage.fromJson({...j, 'quarterTurns': null}).quarterTurns, 0);
    final doc = sampleDoc('a').toJson();
    ((doc['pages'] as List).single as Map).remove('quarterTurns');
    expect(KeeperDocument.fromJson(doc).pages.single.quarterTurns, 0);
  });

  for (final bad in <Object>[4, -1, 1.5, '1', true, 2.0]) {
    test('invalid value $bad is a FormatException', () {
      final j = _page().toJson();
      expect(() => DocPage.fromJson({...j, 'quarterTurns': bad}),
          throwsFormatException);
    });
  }

  test('the schema version stays 1', () {
    expect(sampleDoc('a').toJson()['v'], 1);
  });

  test('save refuses a page with turn 4 and writes nothing', () async {
    final dir = await Directory.systemTemp.createTemp('rot_model_');
    try {
      final vault = await openTestVault(dir);
      final repo = DocumentRepository(vault, nowMs: () => 1);
      final d = sampleDoc('d1');
      await repo.save(d);
      final before = (await vault.records.get('d1'))!.updatedAtMs;
      d.pages.single.quarterTurns = 4;
      await expectLater(repo.save(d), throwsFormatException);
      d.pages.single.quarterTurns = -1;
      await expectLater(repo.save(d), throwsFormatException);
      final back = await repo.get('d1');
      expect(back.pages.single.quarterTurns, 0);
      expect((await vault.records.get('d1'))!.updatedAtMs, before);
      // and a good value is saved
      d.pages.single.quarterTurns = 3;
      await repo.save(d);
      expect((await repo.get('d1')).pages.single.quarterTurns, 3);
    } finally {
      await dir.delete(recursive: true);
    }
  });
}
