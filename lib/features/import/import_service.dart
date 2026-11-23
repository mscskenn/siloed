import 'dart:typed_data';

import '../../ai/processing_queue.dart';
import '../../core/crypto/secure_random.dart';
import '../../core/vault/vault.dart';
import '../../domain/document_repository.dart';
import '../../domain/models.dart';
import 'mime_sniffer.dart';

/// A file the user picked, read into memory. The original name is used only
/// for messages; it is not stored.
class PickedFile {
  const PickedFile({required this.name, required this.bytes});

  final String name;
  final Uint8List bytes;
}

/// Largest file that can be imported: the blob store's limit (100 MB).
const int importLimitBytes = BlobStore.maxBytes;

/// True for the image types the app cleans up and reads.
bool isImageMime(String mime) =>
    mime == mimeJpeg || mime == mimePng || mime == mimeHeic;

/// An import of several documents stopped part way. The documents in
/// [savedIds] are complete and stay; [cause] is what stopped the next one,
/// which left nothing behind.
class PartialImport implements Exception {
  const PartialImport(this.savedIds, this.cause);

  final List<String> savedIds;
  final Object cause;

  @override
  String toString() =>
      'PartialImport(saved ${savedIds.length}, cause: ${cause.runtimeType})';
}

/// Turns picked files into documents. Originals are stored byte for byte and
/// never changed; the processing queue makes the cleaned copy afterwards.
class ImportService {
  ImportService(
    this._vault,
    this._docs,
    this._queue, {
    required this._nowMs,
  });

  final Vault _vault;
  final DocumentRepository _docs;
  final ProcessingQueue _queue;
  final int Function() _nowMs;

  /// Imports [files]: one document per file, or, with [asOneDocument] (images
  /// only), one document whose pages are the files in the picked order.
  /// Returns the new document ids in order.
  ///
  /// Each document is its own unit: all its blobs are written first and the
  /// record last; if anything fails, the blobs written for it are deleted. A
  /// failure after earlier documents were saved is a [PartialImport]; a
  /// failure of the first document is rethrown as it is.
  ///
  /// Throws [FileTooLarge] (over 100 MB) and [ArgumentError] (`asOneDocument`
  /// with a PDF or another file) before anything is written.
  Future<List<String>> importFiles(
    List<PickedFile> files, {
    bool asOneDocument = false,
  }) async {
    if (files.isEmpty) return const [];
    final items = [
      for (final f in files) (file: f, mime: sniffMime(f.bytes)),
    ];
    for (final i in items) {
      if (i.file.bytes.length > importLimitBytes) {
        throw FileTooLarge(
          limit: importLimitBytes,
          size: i.file.bytes.length,
        );
      }
    }
    if (asOneDocument && items.any((i) => !isImageMime(i.mime))) {
      throw ArgumentError.value(
        asOneDocument,
        'asOneDocument',
        'only images can be combined into one document',
      );
    }

    final groups = asOneDocument ? [items] : [for (final i in items) [i]];
    final saved = <String>[];
    for (final group in groups) {
      try {
        saved.add(await _importDocument(group));
      } catch (e) {
        if (saved.isEmpty) rethrow;
        throw PartialImport(List.unmodifiable(saved), e);
      }
    }
    return saved;
  }

  Future<String> _importDocument(
    List<({PickedFile file, String mime})> items,
  ) async {
    final written = <String>[];
    final KeeperDocument doc;
    try {
      final pages = <DocPage>[];
      String? pdfBlobId;
      for (final item in items) {
        final blobId = await _vault.blobs.put(item.file.bytes);
        written.add(blobId);
        pages.add(DocPage(originalBlobId: blobId, originalMime: item.mime));
        if (item.mime == mimePdf) pdfBlobId = blobId;
      }
      doc = KeeperDocument(
        id: newUuidV4(),
        pages: pages,
        sourcePdfBlobId: pdfBlobId,
        source: '',
        category: 'other',
        total: '',
        addedAtMs: _nowMs(),
      );
      await _docs.save(doc);
    } catch (_) {
      for (final id in written) {
        try {
          await _vault.blobs.delete(id);
        } catch (_) {
          // A blob that cannot be deleted now is an orphan; the launch
          // clean-up removes it later.
        }
      }
      rethrow;
    }
    _queue.enqueue(doc.id);
    return doc.id;
  }
}
