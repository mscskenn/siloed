import 'dart:async';
import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:pdfrx/pdfrx.dart';

import '../../ai/heic_decoder.dart';
import '../../core/vault/blob_store.dart';
import '../../domain/models.dart';
import '../capture/captured_photo.dart';
import '../import/import_service.dart' show isImageMime;
import '../import/mime_sniffer.dart';
import '../library/thumbnail_cache.dart';

/// Longest side, in pixels, of what is drawn: in the 270 dp box and in the
/// full-screen view (Task 18 ruling 18).
const int originalBoxLongEdge = photoPreviewLongEdge; // 1400
const int originalFullLongEdge = 4096;
const int pdfBoxLongEdge = 2000;
const int pdfFullLongEdge = 3000;

/// What a document is, for the viewer.
enum DocumentKind {
  /// One or more photos: cleaned copy and original, page by page.
  images,

  /// One PDF: its own pages, drawn from memory. No cleaned copy (spec 4).
  pdf,

  /// Any other file: a tile, nothing to read or show.
  other,
}

DocumentKind documentKind(KeeperDocument d) {
  if (d.pages.length == 1 &&
      d.pages.first.originalMime.toLowerCase() == mimePdf) {
    return DocumentKind.pdf;
  }
  if (d.pages.isNotEmpty && d.pages.every((p) => isImageMime(p.originalMime))) {
    return DocumentKind.images;
  }
  return DocumentKind.other;
}

Future<void>? _pdfiumReady;

Future<void> _ensurePdfium() {
  return _pdfiumReady ??= pdfrxFlutterInitialize().catchError((
    Object e,
    StackTrace st,
  ) {
    _pdfiumReady = null;
    Error.throwWithStackTrace(e, st);
  });
}

/// Makes what the page viewer draws, in memory only: decrypted cleaned copies,
/// upright previews of originals, and PDF pages drawn from the decrypted
/// bytes. Nothing is written anywhere. One per open document screen; [dispose]
/// drops everything it holds.
class PagePictures {
  PagePictures({required this.blobs, required this.heic});

  final BlobStore blobs;
  final HeicDecoder heic;

  // Decrypted bytes by what they are (cleaned copy, or original preview at a
  // size). A screen-owned least-recently-used cache, emptied on dispose.
  final ThumbnailCache _bytes = ThumbnailCache(capacity: 8);
  bool _disposed = false;

  // PDFs that could not be opened: never tried again on this screen.
  final Set<String> _unreadable = {};

  Uint8List? _pdfBytes;
  String? _pdfBlobId;
  Future<Uint8List>? _pdfLoading;

  /// The cleaned copy, decrypted. Null when it cannot be read.
  Future<Uint8List?> cleaned(String blobId) {
    if (_disposed) return Future.value(null);
    return _bytes.get('c:$blobId', () => blobs.get(blobId));
  }

  /// The original as an upright JPEG (HEIC goes through [heic] first), no
  /// longer than [full] ? 4096 : 1400 on its long side. Null when it cannot
  /// be made. The stored original is never touched.
  Future<Uint8List?> originalPreview(DocPage page, {required bool full}) {
    if (_disposed) return Future.value(null);
    final longEdge = full ? originalFullLongEdge : originalBoxLongEdge;
    return _bytes.get('o:${page.originalBlobId}:$longEdge', () async {
      var bytes = await blobs.get(page.originalBlobId);
      final mime = page.originalMime.toLowerCase();
      if (mime == mimeHeic || mime == 'image/heif') {
        bytes = await heic.toJpeg(bytes);
      }
      return uprightPreview(bytes, longEdge: longEdge);
    });
  }

  Future<Uint8List> _pdf(String blobId) {
    final have = _pdfBytes;
    if (_pdfBlobId == blobId && have != null) return Future.value(have);
    final running = _pdfLoading;
    if (_pdfBlobId == blobId && running != null) return running;
    _pdfBlobId = blobId;
    _pdfBytes = null;
    final loading = () async {
      try {
        final bytes = await blobs.get(blobId);
        if (_pdfBlobId == blobId && !_disposed) _pdfBytes = bytes;
        return bytes;
      } catch (_) {
        if (_pdfBlobId == blobId) {
          _pdfBlobId = null;
          _pdfLoading = null;
        }
        rethrow;
      }
    }();
    _pdfLoading = loading;
    return loading;
  }

  /// How many pages the PDF has. Throws when it cannot be opened.
  Future<int> pdfPageCount(String blobId) async {
    if (_unreadable.contains(blobId)) throw StateError('The PDF is unreadable');
    try {
      await _ensurePdfium();
      final bytes = await _pdf(blobId);
      final doc = await PdfDocument.openData(bytes);
      try {
        return doc.pages.length;
      } finally {
        await doc.dispose();
      }
    } catch (_) {
      _unreadable.add(blobId);
      rethrow;
    }
  }

  /// Draws page [index] of the PDF, from memory. The caller owns the returned
  /// image and must dispose it. The PDF is closed again after drawing.
  Future<ui.Image> renderPdfPage(
    String blobId,
    int index, {
    required bool full,
  }) async {
    if (_unreadable.contains(blobId)) throw StateError('The PDF is unreadable');
    await _ensurePdfium();
    final bytes = await _pdf(blobId);
    final doc = await PdfDocument.openData(bytes);
    try {
      final page = doc.pages[index];
      final longEdge = full ? pdfFullLongEdge : pdfBoxLongEdge;
      final scale = longEdge / math.max(page.width, page.height);
      final pdfImage = await page.render(
        fullWidth: math.max(1, (page.width * scale).roundToDouble()),
        fullHeight: math.max(1, (page.height * scale).roundToDouble()),
      );
      if (pdfImage == null) throw StateError('The PDF page could not be drawn');
      try {
        final done = Completer<ui.Image>();
        ui.decodeImageFromPixels(
          pdfImage.pixels,
          pdfImage.width,
          pdfImage.height,
          ui.PixelFormat.bgra8888,
          done.complete,
        );
        final image = await done.future;
        if (_disposed) {
          image.dispose();
          throw StateError('The viewer is closed');
        }
        return image;
      } finally {
        pdfImage.dispose();
      }
    } finally {
      await doc.dispose();
    }
  }

  /// Forgets every decrypted byte it holds.
  void dispose() {
    _disposed = true;
    _bytes.clear();
    _pdfBytes = null;
    _pdfBlobId = null;
    _pdfLoading = null;
  }
}
