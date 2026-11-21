import 'package:dockeeper/domain/library_index.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:flutter_test/flutter_test.dart';

int ms(int y, int m, int d) => DateTime(y, m, d, 12).millisecondsSinceEpoch;

KeeperDocument doc(
  String id, {
  String source = 'Jollibee',
  String category = 'receipt',
  String total = '100.00',
  int? documentDateMs,
  int? addedAtMs,
  List<String> ocr = const [''],
  bool trashed = false,
}) =>
    KeeperDocument(
      id: id,
      pages: [
        for (var i = 0; i < ocr.length; i++)
          DocPage(
              originalBlobId: '$id-$i', originalMime: 'image/jpeg', ocrText: ocr[i])
      ],
      source: source,
      category: category,
      total: total,
      documentDateMs: documentDateMs,
      addedAtMs: addedAtMs ?? ms(2025, 1, 1),
      deletedAtMs: trashed ? ms(2025, 6, 1) : null,
    );

List<String> ids(List<KeeperDocument> l) => [for (final d in l) d.id];

void main() {
  const basis = DateBasis.documentDate;

  test('year and source filters combine (overlap only)', () {
    final idx = LibraryIndex([
      doc('a', source: 'SM', documentDateMs: ms(2024, 3, 1)),
      doc('b', source: 'Meralco', documentDateMs: ms(2024, 4, 1)),
      doc('c', source: 'SM', documentDateMs: ms(2025, 3, 1)),
    ], basis);
    expect(ids(idx.search(LibraryQuery(year: 2024, source: 'SM'))), ['a']);
    expect(ids(idx.search(LibraryQuery(year: 2024))), ['b', 'a']);
    expect(ids(idx.search(LibraryQuery(source: 'SM'))), ['c', 'a']);
  });

  test('month filter and month counts sum to the year count', () {
    final idx = LibraryIndex([
      doc('a', documentDateMs: ms(2024, 3, 1)),
      doc('b', documentDateMs: ms(2024, 3, 20)),
      doc('c', documentDateMs: ms(2024, 12, 31)),
      doc('d', documentDateMs: ms(2025, 3, 1)),
    ], basis);
    final months = idx.monthCounts(2024);
    expect(months, {3: 2, 12: 1});
    expect(months.values.fold(0, (a, b) => a + b), idx.yearCounts()[2024]);
    expect(idx.monthCounts(1999), isEmpty);
    expect(ids(idx.search(LibraryQuery(year: 2024, month: 3))), ['b', 'a']);
  });

  test('text search is case-insensitive over source, category, total, ocr', () {
    final idx = LibraryIndex([
      doc('a', source: 'Jollibee', ocr: ['hello', 'second page ZEBRA']),
      doc('b', source: 'Meralco', category: 'bill', total: '1,234.50'),
    ], basis);
    expect(ids(idx.search(LibraryQuery(text: 'JOLLI'))), ['a']);
    expect(ids(idx.search(LibraryQuery(text: 'Bill'))), ['b']);
    expect(ids(idx.search(LibraryQuery(text: '1,234'))), ['b']);
    expect(ids(idx.search(LibraryQuery(text: 'zebra'))), ['a']);
  });

  test('receipt number inside noisy OCR text matches', () {
    final idx = LibraryIndex([
      doc('a', ocr: ['SI# 0020409 Tbl 5 CASHIER:ana  thank you']),
      doc('b', ocr: ['nothing here']),
    ], basis);
    expect(ids(idx.search(LibraryQuery(text: '20409'))), ['a']);
  });

  test('multi-word search needs every term (AND)', () {
    final idx = LibraryIndex([
      doc('a', source: 'Jollibee', ocr: ['burger']),
      doc('b', source: 'Jollibee', ocr: ['spaghetti']),
    ], basis);
    expect(ids(idx.search(LibraryQuery(text: '  jolli   BURGER '))), ['a']);
    expect(ids(idx.search(LibraryQuery(text: 'jolli'))).length, 2);
    expect(idx.search(LibraryQuery(text: 'jolli pizza')), isEmpty);
  });

  test('category label is searchable', () {
    final idx = LibraryIndex([
      doc('a', category: 'receipt'),
      doc('b', category: 'bill'),
    ], basis, categoryLabels: {'receipt': 'Resibo', 'bill': 'Bayarin'});
    expect(ids(idx.search(LibraryQuery(text: 'resibo'))), ['a']);
    expect(ids(idx.search(LibraryQuery(text: 'bayarin'))), ['b']);
  });

  test('switching basis re-groups the same documents', () {
    final d = doc('a',
        documentDateMs: ms(2024, 5, 1), addedAtMs: ms(2025, 2, 1));
    final byDoc = LibraryIndex([d], DateBasis.documentDate);
    final byAdded = LibraryIndex([d], DateBasis.dateAdded);
    expect(byDoc.yearCounts(), {2024: 1});
    expect(byAdded.yearCounts(), {2025: 1});
    expect(ids(byDoc.search(LibraryQuery(year: 2024))), ['a']);
    expect(byDoc.search(LibraryQuery(year: 2025)), isEmpty);
    expect(ids(byAdded.search(LibraryQuery(year: 2025))), ['a']);
  });

  test('document without a date appears under its added year in both bases',
      () {
    final d = doc('a', addedAtMs: ms(2025, 7, 4));
    for (final b in DateBasis.values) {
      final idx = LibraryIndex([d], b);
      expect(idx.yearCounts(), {2025: 1});
      expect(ids(idx.search(LibraryQuery(year: 2025, month: 7))), ['a']);
    }
  });

  test('trashed documents are excluded from search and all counts', () {
    final idx = LibraryIndex([
      doc('a', source: 'SM', documentDateMs: ms(2024, 3, 1)),
      doc('t', source: 'Trash Co', documentDateMs: ms(2024, 3, 1), trashed: true),
    ], basis);
    expect(ids(idx.search(LibraryQuery())), ['a']);
    expect(idx.search(LibraryQuery(text: 'trash')), isEmpty);
    expect(idx.yearCounts(), {2024: 1});
    expect(idx.monthCounts(2024), {3: 1});
    expect(idx.sourceCounts(), {'SM': 1});
  });

  test('sourceCounts counts documents per source', () {
    final idx = LibraryIndex([
      doc('a', source: 'SM'),
      doc('b', source: 'SM'),
      doc('c', source: 'Meralco'),
    ], basis);
    expect(idx.sourceCounts(), {'SM': 2, 'Meralco': 1});
  });

  test('order: newest effective date, then newer added, then id', () {
    final idx = LibraryIndex([
      doc('z', documentDateMs: ms(2024, 1, 1), addedAtMs: ms(2025, 1, 1)),
      doc('b', documentDateMs: ms(2024, 1, 1), addedAtMs: ms(2025, 1, 1)),
      doc('c', documentDateMs: ms(2024, 1, 1), addedAtMs: ms(2025, 2, 1)),
      doc('n', documentDateMs: ms(2024, 6, 1)),
    ], basis);
    expect(ids(idx.search(LibraryQuery())), ['n', 'c', 'b', 'z']);
  });

  test('month without year, or outside 1-12, throws ArgumentError', () {
    expect(() => LibraryQuery(month: 3), throwsArgumentError);
    expect(() => LibraryQuery(year: 2024, month: 0), throwsArgumentError);
    expect(() => LibraryQuery(year: 2024, month: 13), throwsArgumentError);
  });

  test('index copies the input list', () {
    final list = [doc('a', documentDateMs: ms(2024, 3, 1))];
    final idx = LibraryIndex(list, basis);
    list.add(doc('b', documentDateMs: ms(2024, 3, 2)));
    expect(ids(idx.search(LibraryQuery())), ['a']);
    expect(idx.yearCounts(), {2024: 1});
  });
}
