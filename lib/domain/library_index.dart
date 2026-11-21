import 'models.dart';

/// What the library screen asks for. Filters combine with AND.
class LibraryQuery {
  final int? year;

  /// 1-12, only with [year].
  final int? month;

  /// Matches `KeeperDocument.source` exactly.
  final String? source;
  final String text;

  LibraryQuery({this.year, this.month, this.source, this.text = ''}) {
    if (month != null && (year == null || month! < 1 || month! > 12)) {
      throw ArgumentError('month must be 1-12 and needs a year');
    }
  }
}

/// Immutable search and count index over the non-trashed documents.
class LibraryIndex {
  final DateBasis basis;
  final List<_Entry> _entries;

  /// [categoryLabels] maps a category key to its display label; the label is
  /// searchable too.
  LibraryIndex(
    List<KeeperDocument> docs,
    this.basis, {
    Map<String, String> categoryLabels = const {},
  }) : _entries = _build(docs, basis, categoryLabels);

  static List<_Entry> _build(List<KeeperDocument> docs, DateBasis basis,
      Map<String, String> labels) {
    final out = <_Entry>[];
    for (final d in docs) {
      if (d.isTrashed) continue;
      final date = DateTime.fromMillisecondsSinceEpoch(effectiveDateMs(d, basis));
      final blob = [
        d.source,
        d.category,
        if (labels[d.category] != null) labels[d.category]!,
        d.total,
        for (final p in d.pages) p.ocrText,
      ].join('\n').toLowerCase();
      out.add(_Entry(d, date.year, date.month, effectiveDateMs(d, basis), blob));
    }
    out.sort((a, b) {
      final byDate = b.dateMs.compareTo(a.dateMs);
      if (byDate != 0) return byDate;
      final byAdded = b.doc.addedAtMs.compareTo(a.doc.addedAtMs);
      if (byAdded != 0) return byAdded;
      return a.doc.id.compareTo(b.doc.id);
    });
    return out;
  }

  /// Newest effective date first.
  List<KeeperDocument> search(LibraryQuery q) {
    final terms = q.text
        .trim()
        .toLowerCase()
        .split(RegExp(r'\s+'))
        .where((t) => t.isNotEmpty)
        .toList();
    return [
      for (final e in _entries)
        if ((q.year == null || e.year == q.year) &&
            (q.month == null || e.month == q.month) &&
            (q.source == null || e.doc.source == q.source) &&
            terms.every(e.blob.contains))
          e.doc
    ];
  }

  Map<int, int> yearCounts() {
    final m = <int, int>{};
    for (final e in _entries) {
      m[e.year] = (m[e.year] ?? 0) + 1;
    }
    return m;
  }

  /// Only months that have documents.
  Map<int, int> monthCounts(int year) {
    final m = <int, int>{};
    for (final e in _entries) {
      if (e.year == year) m[e.month] = (m[e.month] ?? 0) + 1;
    }
    return m;
  }

  Map<String, int> sourceCounts() {
    final m = <String, int>{};
    for (final e in _entries) {
      m[e.doc.source] = (m[e.doc.source] ?? 0) + 1;
    }
    return m;
  }
}

class _Entry {
  final KeeperDocument doc;
  final int year;
  final int month;
  final int dateMs;
  final String blob;
  _Entry(this.doc, this.year, this.month, this.dateMs, this.blob);
}
