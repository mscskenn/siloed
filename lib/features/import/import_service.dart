import 'dart:async';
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
  const PickedFile({
    required this.name,
    required this.bytes,
    this.corners,
    this.quarterTurns = 0,
  });

  final String name;
  final Uint8List bytes;

  /// Corners the user set (the capture flow): 8 numbers for TL, TR, BR, BL,
  /// each 0..1 of the STORED image's width and height, in the same format as
  /// `DocPage.corners`. Images only. Null: the processing queue detects them.
  final List<double>? corners;

  /// Clockwise quarter turns (0..3) the user chose on the Check corners screen;
  /// they are stored with the page and baked into its cleaned copy. Images
  /// only. The original bytes are never turned.
  final int quarterTurns;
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

/// The vault was locked while an import ran: nothing more is written. Sibling
/// of `QueueClosedException` (the processing queue's equivalent).
class ImportClosedException implements Exception {
  const ImportClosedException();

  @override
  String toString() => 'ImportClosedException: the vault was locked';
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

  bool _closed = false;
  final List<Future<void>> _inFlight = [];

  /// Called when the vault locks. From now on no new document starts and no
  /// blob is put ([ImportClosedException]); the document being written is
  /// either finished or rolled back, and this future completes when it has
  /// ended. The session holds the data key until then.
  Future<void> close() async {
    _closed = true;
    while (_inFlight.isNotEmpty) {
      await Future.wait(List.of(_inFlight));
    }
  }

  void _requireOpen() {
    if (_closed) throw const ImportClosedException();
  }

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
    final items = _checked(files);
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

  /// Sniffs every file and refuses what can never be stored: [FileTooLarge]
  /// over 100 MB, [ArgumentError] for corners on a non-image or bad corners.
  /// Nothing is written.
  List<({PickedFile file, String mime})> _checked(List<PickedFile> files) {
    final items = [
      for (final f in files) (file: f, mime: sniffMime(f.bytes, fileName: f.name)),
    ];
    for (final i in items) {
      if (i.file.bytes.length > importLimitBytes) {
        throw FileTooLarge(
          limit: importLimitBytes,
          size: i.file.bytes.length,
        );
      }
    }
    for (final i in items) {
      final q = i.file.quarterTurns;
      if (q < 0 || q > 3) {
        throw ArgumentError.value(q, 'quarterTurns', 'must be 0..3');
      }
      if (q != 0 && !isImageMime(i.mime)) {
        throw ArgumentError.value(q, 'quarterTurns', 'only images can be turned');
      }
    }
    for (final i in items) {
      final c = i.file.corners;
      if (c == null) continue;
      if (!isImageMime(i.mime)) {
        throw ArgumentError.value(c, 'corners', 'only images can have corners');
      }
      if (c.length != 8 ||
          c.any((v) => !(v >= 0 && v <= 1)) ||
          !isConvexQuadInOrder(c)) {
        throw ArgumentError.value(
          c,
          'corners',
          'must be 8 numbers in 0..1, a convex quad in order TL, TR, BR, BL',
        );
      }
    }
    return items;
  }

  /// Adds [files] (images only) as new pages at the end of the document
  /// [documentId], in the given order. Same rules as `importFiles(...,
  /// asOneDocument: true)`: an empty list does nothing; [FileTooLarge] and
  /// [ArgumentError] (a file that is not an image, bad corners) come before
  /// anything is written. The document must exist, not be in the trash, and
  /// be an image document (no PDF, no other file), else [StateError] before
  /// anything is written.
  ///
  /// Every file gets a NEW blob (an id is never shared); the record is
  /// changed last, in one [DocumentRepository.update] that checks again that
  /// the document is not trashed. If anything fails (also a document that
  /// disappeared or was trashed meanwhile, [StateError]), every blob written
  /// for this call is deleted and nothing changes. On success the queue is
  /// told once; it only processes the pages without a thumbnail.
  Future<void> appendPages(String documentId, List<PickedFile> files) async {
    if (files.isEmpty) return;
    final items = _checked(files);
    if (items.any((i) => !isImageMime(i.mime))) {
      throw ArgumentError.value(
        files,
        'files',
        'only images can be added as pages',
      );
    }
    _requireOpen();
    final done = Completer<void>();
    _inFlight.add(done.future);
    try {
      await _appendChecked(documentId, items);
    } finally {
      _inFlight.remove(done.future);
      done.complete();
    }
  }

  static bool _isImageDocument(KeeperDocument d) =>
      !d.isTrashed &&
      d.sourcePdfBlobId == null &&
      d.pages.every((p) => isImageMime(p.originalMime));

  Future<void> _appendChecked(
    String documentId,
    List<({PickedFile file, String mime})> items,
  ) async {
    final current = await _docs.get(documentId); // StateError when missing
    if (!_isImageDocument(current)) {
      throw StateError('Pages can only be added to an image document that is not in the trash');
    }
    final written = <String>[];
    try {
      final pages = <DocPage>[];
      for (final item in items) {
        _requireOpen();
        final blobId = await _vault.blobs.put(item.file.bytes);
        written.add(blobId);
        pages.add(
          DocPage(
            originalBlobId: blobId,
            originalMime: item.mime,
            corners: item.file.corners == null
                ? null
                : List<double>.of(item.file.corners!),
            quarterTurns: item.file.quarterTurns,
          ),
        );
      }
      final saved = await _docs.update(documentId, (d) {
        if (!_isImageDocument(d)) {
          throw StateError('The document changed while pages were being added');
        }
        d.pages.addAll(pages);
      });
      if (saved == null) throw StateError('The document is gone');
    } catch (_) {
      for (final id in written) {
        try {
          await _vault.blobs.delete(id);
        } catch (_) {
          // An orphan; the unlock clean-up removes it later.
        }
      }
      rethrow;
    }
    _queue.enqueue(documentId);
  }

  Future<String> _importDocument(
    List<({PickedFile file, String mime})> items,
  ) async {
    _requireOpen();
    final done = Completer<void>();
    _inFlight.add(done.future);
    try {
      return await _writeDocument(items);
    } finally {
      _inFlight.remove(done.future);
      done.complete();
    }
  }

  Future<String> _writeDocument(
    List<({PickedFile file, String mime})> items,
  ) async {
    final written = <String>[];
    final KeeperDocument doc;
    try {
      final pages = <DocPage>[];
      String? pdfBlobId;
      for (final item in items) {
        _requireOpen();
        final blobId = await _vault.blobs.put(item.file.bytes);
        written.add(blobId);
        pages.add(
          DocPage(
            originalBlobId: blobId,
            originalMime: item.mime,
            // Corners the user set are kept as they are; the queue then does
            // not run the detector for this page.
            corners: item.file.corners == null
                ? null
                : List<double>.of(item.file.corners!),
            quarterTurns: item.file.quarterTurns,
          ),
        );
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
