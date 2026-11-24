import '../../domain/document_repository.dart';
import '../../domain/models.dart';

/// The label fields changed on the Details form (Task 18d-3 ruling 22).
///
/// Only non-null fields are written to a document; every other field and every
/// page field is left untouched so a background processing job running at the
/// same time is never overwritten.
class DetailsChange {
  const DetailsChange({
    this.source,
    this.total,
    this.category,
    this.documentDateMs,
  });

  /// Trimmed source text; empty string is allowed (e.g. clearing it when editing).
  final String? source;

  /// Normalized total text (see `normalizeTotal`).
  final String? total;

  /// Category key (e.g. 'receipt', 'bill', 'other', or a custom category).
  final String? category;

  /// Local midnight of the chosen day, in milliseconds since epoch.
  final int? documentDateMs;

  bool get isEmpty =>
      source == null &&
      total == null &&
      category == null &&
      documentDateMs == null;

  void applyTo(KeeperDocument d) {
    if (source != null) d.source = source!;
    if (total != null) d.total = total!;
    if (category != null) d.category = category!;
    if (documentDateMs != null) d.documentDateMs = documentDateMs;
  }
}

/// Writes [change] to every document in [ids], in order, with one atomic
/// `docs.update` per document. Stops quietly when [alive] turns false (for
/// example, the app locked). A document that is gone (`update` returns null)
/// is skipped. The first error is rethrown; documents already written stay
/// written.
Future<void> saveDetails(
  DocumentRepository docs,
  List<String> ids,
  DetailsChange change, {
  required bool Function() alive,
}) async {
  if (change.isEmpty) return;
  for (final id in ids) {
    if (!alive()) return;
    await docs.update(id, change.applyTo);
  }
}
