// Task 18d-3 ruling 22 & 29: DetailsChange and saveDetails.
import 'dart:io';

import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/details/details_change.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../domain/helpers.dart';

class _FailingDocs extends DocumentRepository {
  _FailingDocs(super.vault, {super.nowMs, this.failOnId});

  final String? failOnId;
  final List<String> updatedOrder = [];

  @override
  Future<KeeperDocument?> update(
    String id,
    void Function(KeeperDocument doc) change,
  ) async {
    updatedOrder.add(id);
    if (id == failOnId) throw const FileSystemException('disk full');
    return super.update(id, change);
  }
}

void main() {
  late Directory dir;
  late _FailingDocs docs;

  setUp(() async {
    dir = await Directory.systemTemp.createTemp('details_change_');
    final vault = await openTestVault(dir);
    docs = _FailingDocs(vault, nowMs: () => 1000);
  });

  tearDown(() async => dir.delete(recursive: true));

  KeeperDocument seedDoc(String id) => KeeperDocument(
    id: id,
    pages: [
      DocPage(
        originalBlobId: 'orig-$id',
        originalMime: 'image/jpeg',
        cleanedBlobId: 'clean-$id',
        thumbBlobId: 'thumb-$id',
        ocrText: 'words $id',
        needsCornerCheck: true,
        quarterTurns: 2,
      ),
    ],
    source: 'Old $id',
    category: 'receipt',
    total: '50',
    documentDateMs: 1234,
    addedAtMs: 5678,
    suggestedDateIso: '2025-08-01',
    suggestedDateText: '8-1-25',
    suggestedDateAmbiguous: true,
  );

  test('only non-null fields change; other fields and all page fields are untouched', () async {
    final before = seedDoc('d1');
    await docs.save(before);

    const change = DetailsChange(source: 'Meralco', category: 'bill');
    expect(change.isEmpty, isFalse);
    await saveDetails(docs, ['d1'], change, alive: () => true);

    final after = await docs.get('d1');
    expect(after.source, 'Meralco');
    expect(after.category, 'bill');
    expect(after.total, '50');
    expect(after.documentDateMs, 1234);
    expect(after.addedAtMs, 5678);
    expect(after.suggestedDateIso, '2025-08-01');
    expect(after.suggestedDateText, '8-1-25');
    expect(after.suggestedDateAmbiguous, isTrue);
    final p = after.pages.single;
    expect(p.originalBlobId, 'orig-d1');
    expect(p.cleanedBlobId, 'clean-d1');
    expect(p.thumbBlobId, 'thumb-d1');
    expect(p.ocrText, 'words d1');
    expect(p.needsCornerCheck, isTrue);
    expect(p.quarterTurns, 2);
  });

  test('ids are written in order; a gone id is skipped', () async {
    await docs.save(seedDoc('d1'));
    await docs.save(seedDoc('d3'));

    await saveDetails(
      docs,
      ['d1', 'd2-missing', 'd3'],
      const DetailsChange(source: 'Mercury Drug', total: '99.50', documentDateMs: 9999),
      alive: () => true,
    );

    expect(docs.updatedOrder, ['d1', 'd2-missing', 'd3']);
    for (final id in ['d1', 'd3']) {
      final d = await docs.get(id);
      expect(d.source, 'Mercury Drug');
      expect(d.total, '99.50');
      expect(d.documentDateMs, 9999);
    }
  });

  test('alive turning false mid-way leaves later ids untouched and earlier ones written', () async {
    await docs.save(seedDoc('d1'));
    await docs.save(seedDoc('d2'));
    await docs.save(seedDoc('d3'));

    var calls = 0;
    await saveDetails(
      docs,
      ['d1', 'd2', 'd3'],
      const DetailsChange(source: 'Updated'),
      alive: () => ++calls <= 1,
    );

    expect(docs.updatedOrder, ['d1']);
    expect((await docs.get('d1')).source, 'Updated');
    expect((await docs.get('d2')).source, 'Old d2');
    expect((await docs.get('d3')).source, 'Old d3');
  });

  test('an error on the 2nd id rethrows; 1st stays written and 3rd is untouched', () async {
    final vault = await openTestVault(dir);
    final failing = _FailingDocs(vault, nowMs: () => 1000, failOnId: 'd2');
    await failing.save(seedDoc('d1'));
    await failing.save(seedDoc('d2'));
    await failing.save(seedDoc('d3'));

    await expectLater(
      saveDetails(
        failing,
        ['d1', 'd2', 'd3'],
        const DetailsChange(source: 'Batch'),
        alive: () => true,
      ),
      throwsA(isA<FileSystemException>()),
    );

    expect((await failing.get('d1')).source, 'Batch');
    expect((await failing.get('d2')).source, 'Old d2');
    expect((await failing.get('d3')).source, 'Old d3');
  });

  test('isEmpty writes nothing', () async {
    await docs.save(seedDoc('d1'));
    const change = DetailsChange();
    expect(change.isEmpty, isTrue);
    await saveDetails(docs, ['d1'], change, alive: () => true);
    expect(docs.updatedOrder, isEmpty);
    expect((await docs.get('d1')).source, 'Old d1');
  });
}
