import 'package:dockeeper/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

import 'helpers.dart';

void main() {
  group('effectiveDateMs', () {
    test('documentDate basis uses the document date', () {
      final d = sampleDoc('a', addedAtMs: 5000)..documentDateMs = 2000;
      expect(effectiveDateMs(d, DateBasis.documentDate), 2000);
    });
    test('documentDate basis falls back to dateAdded when null', () {
      final d = sampleDoc('a', addedAtMs: 5000);
      expect(effectiveDateMs(d, DateBasis.documentDate), 5000);
    });
    test('dateAdded basis ignores the document date', () {
      final d = sampleDoc('a', addedAtMs: 5000)..documentDateMs = 2000;
      expect(effectiveDateMs(d, DateBasis.dateAdded), 5000);
    });
  });

  test('referencedBlobIds covers pages and pdf, once each', () {
    final d = KeeperDocument(
      id: 'a',
      pages: [
        DocPage(
            originalBlobId: 'pdf',
            originalMime: 'application/pdf',
            thumbBlobId: 't'),
        DocPage(
            originalBlobId: 'o2',
            originalMime: 'image/png',
            cleanedBlobId: 'c2'),
      ],
      sourcePdfBlobId: 'pdf',
      source: 'import',
      category: 'other',
      total: '',
      addedAtMs: 1,
    );
    expect(referencedBlobIds(d), {'pdf', 't', 'o2', 'c2'});
  });

  group('json', () {
    test('page round trip with corners', () {
      final p = DocPage(
          originalBlobId: 'o',
          originalMime: 'image/jpeg',
          cleanedBlobId: 'c',
          thumbBlobId: 't',
          corners: [0, 0, 1, 0, 1, 1, 0, 1],
          ocrText: 'hello',
          needsCornerCheck: true);
      final q = DocPage.fromJson(p.toJson());
      expect(q.corners, [0, 0, 1, 0, 1, 1, 0, 1]);
      expect(q.ocrText, 'hello');
      expect(q.needsCornerCheck, true);
      expect(q.cleanedBlobId, 'c');
    });
    test('corners with wrong length or out of range are rejected', () {
      final j =
          DocPage(originalBlobId: 'o', originalMime: 'image/jpeg').toJson();
      expect(() => DocPage.fromJson({...j, 'corners': [0.1, 0.2]}),
          throwsFormatException);
      expect(
          () => DocPage.fromJson(
              {...j, 'corners': [0, 0, 1, 0, 1, 1, 0, 1.5]}),
          throwsFormatException);
      expect(
          () => DocPage.fromJson(
              {...j, 'corners': [0, 0, 1, 0, 1, 1, 0, -0.1]}),
          throwsFormatException);
    });
    test('missing or wrong-typed fields are FormatException', () {
      final j = sampleDoc('a').toJson();
      expect(() => KeeperDocument.fromJson({...j}..remove('category')),
          throwsFormatException);
      expect(() => KeeperDocument.fromJson({...j, 'addedAtMs': 'x'}),
          throwsFormatException);
      expect(() => KeeperDocument.fromJson({...j, 'pages': 'x'}),
          throwsFormatException);
    });
    test('wrong schema version is FormatException', () {
      final j = sampleDoc('a').toJson();
      expect(() => KeeperDocument.fromJson({...j, 'v': 2}),
          throwsFormatException);
    });
  });
}
