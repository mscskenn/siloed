import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import '../../ai/exif_orientation.dart';
import '../../ai/heic_decoder.dart';
import '../../core/vault/blob_store.dart';
import '../../domain/models.dart';
import '../import/import_service.dart' show isImageMime;
import '../import/mime_sniffer.dart';

/// Which copy of an image document to export or print.
enum ExportVersion { original, cleaned }

/// How exported files are packaged.
enum ExportShape { separateFiles, onePdf }

/// One decrypted file ready to share or print, held in memory.
class ExportFile {
  const ExportFile({
    required this.name,
    required this.bytes,
    required this.mime,
  });

  final String name;
  final Uint8List bytes;
  final String mime;
}

/// Builds decrypted copies for Share a copy and Print, entirely in memory.
///
/// - Original files exported via [ExportShape.separateFiles] are returned
///   byte-for-byte as stored (never re-encoded or turned).
/// - A PDF document exported in either shape is returned byte-for-byte as
///   stored.
/// - Image PDFs embed JPEG streams byte-identically (via `PdfImage.jpeg`,
///   spike item 8) and PNGs losslessly. When printing/exporting originals as a
///   PDF, any per-page `quarterTurns` is applied through the PDF image
///   orientation transform with zero pixel changes (John, 2026-11-25).
class ExportService {
  ExportService({required this.blobs, HeicDecoder? heic})
    : _heic = heic ?? AndroidHeicDecoder();

  final BlobStore blobs;
  final HeicDecoder _heic;

  /// Builds exported file(s) for [doc].
  ///
  /// [pageIndices] (0-based) selects a subset of pages when non-null; null
  /// means every page in document order.
  Future<List<ExportFile>> build(
    KeeperDocument doc,
    ExportVersion version,
    ExportShape shape, {
    List<int>? pageIndices,
  }) async {
    if (doc.pages.isEmpty) {
      throw StateError('Document ${doc.id} has no pages');
    }
    final indices = pageIndices == null
        ? [for (var i = 0; i < doc.pages.length; i++) i]
        : _validatedIndices(pageIndices, doc.pages.length);
    if (indices.isEmpty) {
      throw ArgumentError('At least one page must be selected');
    }

    // Single PDF document: always export the stored PDF bytes unchanged.
    if (doc.pages.length == 1 &&
        doc.pages.first.originalMime.toLowerCase() == mimePdf) {
      final bytes = await blobs.get(doc.pages.first.originalBlobId);
      return [
        ExportFile(
          name: exportFileName(doc, extension: 'pdf'),
          bytes: bytes,
          mime: mimePdf,
        ),
      ];
    }

    // Non-image ("other") document: always export the stored bytes unchanged.
    if (!doc.pages.every((p) => isImageMime(p.originalMime))) {
      final out = <ExportFile>[];
      for (var n = 0; n < indices.length; n++) {
        final p = doc.pages[indices[n]];
        final bytes = await blobs.get(p.originalBlobId);
        final ext = _extensionForMime(p.originalMime);
        out.add(
          ExportFile(
            name: exportFileName(
              doc,
              pageNumber: indices.length > 1 ? n + 1 : null,
              extension: ext,
            ),
            bytes: bytes,
            mime: p.originalMime,
          ),
        );
      }
      return out;
    }

    if (shape == ExportShape.separateFiles) {
      final out = <ExportFile>[];
      for (var n = 0; n < indices.length; n++) {
        final p = doc.pages[indices[n]];
        final useCleaned =
            version == ExportVersion.cleaned && p.cleanedBlobId != null;
        final blobId = useCleaned ? p.cleanedBlobId! : p.originalBlobId;
        final mime = useCleaned ? mimeJpeg : p.originalMime;
        final bytes = await blobs.get(blobId);
        out.add(
          ExportFile(
            name: exportFileName(
              doc,
              pageNumber: indices.length > 1 ? n + 1 : null,
              extension: _extensionForMime(mime),
            ),
            bytes: bytes,
            mime: mime,
          ),
        );
      }
      return out;
    }

    // ExportShape.onePdf for image documents.
    final pdf = pw.Document();
    for (final idx in indices) {
      final p = doc.pages[idx];
      final useCleaned =
          version == ExportVersion.cleaned && p.cleanedBlobId != null;
      final pw.MemoryImage img;
      if (useCleaned) {
        final bytes = await blobs.get(p.cleanedBlobId!);
        // Cleaned copy is already upright q95 JPEG with quarterTurns baked in.
        img = pw.MemoryImage(bytes, orientation: PdfImageOrientation.topLeft);
      } else {
        final orig = await blobs.get(p.originalBlobId);
        img = await _originalMemoryImage(orig, p.originalMime, p.quarterTurns);
      }
      final w = img.width ?? 1;
      final h = img.height ?? 1;
      final format = w > h ? PdfPageFormat.a4.landscape : PdfPageFormat.a4;
      pdf.addPage(
        pw.Page(
          pageFormat: format,
          margin: const pw.EdgeInsets.all(18),
          build: (_) => pw.Center(child: pw.Image(img, fit: pw.BoxFit.contain)),
        ),
      );
    }
    final pdfBytes = await pdf.save();
    return [
      ExportFile(
        name: exportFileName(doc, extension: 'pdf'),
        bytes: pdfBytes,
        mime: mimePdf,
      ),
    ];
  }

  Future<pw.MemoryImage> _originalMemoryImage(
    Uint8List bytes,
    String mime,
    int quarterTurns,
  ) async {
    final lower = mime.toLowerCase();
    if (lower == mimeHeic || lower == 'image/heif') {
      // Android ImageDecoder applies HEIC orientation; apply quarterTurns on top.
      final decoded = await _heic.toJpeg(bytes);
      final turned = turnedOrientation(1, quarterTurns);
      return pw.MemoryImage(
        decoded,
        orientation: PdfImageOrientation.values[turned - 1],
      );
    }
    final baseExif = lower == mimeJpeg ? readExifOrientation(bytes) : 1;
    final turned = turnedOrientation(baseExif, quarterTurns);
    return pw.MemoryImage(
      bytes,
      orientation: PdfImageOrientation.values[turned - 1],
    );
  }

  static List<int> _validatedIndices(List<int> indices, int pageCount) {
    final seen = <int>{};
    final result = <int>[];
    for (final i in indices) {
      if (i < 0 || i >= pageCount) {
        throw RangeError.index(i, List<int>.filled(pageCount, 0), 'pageIndex');
      }
      if (seen.add(i)) result.add(i);
    }
    return result;
  }
}

/// Safe filename built from `doc.source` and document date (`YYYY-MM-DD`),
/// stripped of path separators and OS-reserved characters.
String exportFileName(
  KeeperDocument doc, {
  int? pageNumber,
  required String extension,
}) {
  final rawSource = doc.source.trim();
  final cleanSource = _sanitizeFileSegment(rawSource);
  final base = cleanSource.isEmpty ? 'document' : cleanSource;
  final dateMs = doc.documentDateMs ?? doc.addedAtMs;
  final dt = DateTime.fromMillisecondsSinceEpoch(dateMs);
  final dateStr =
      '${dt.year.toString().padLeft(4, '0')}-'
      '${dt.month.toString().padLeft(2, '0')}-'
      '${dt.day.toString().padLeft(2, '0')}';
  final pageSuffix = pageNumber == null ? '' : '_p$pageNumber';
  final cleanExt = extension.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '');
  final extPart = cleanExt.isEmpty ? '' : '.$cleanExt';
  return '${base}_$dateStr$pageSuffix$extPart';
}

String _sanitizeFileSegment(String input) {
  // Replace path separators, dots-only traversal, control chars, and forbidden
  // filename chars with spaces, then collapse whitespace.
  var s = input
      .replaceAll(RegExp(r'[<>:"/\\|?*\x00-\x1F]'), ' ')
      .replaceAll('..', ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
  while (s.endsWith('.')) {
    s = s.substring(0, s.length - 1).trim();
  }
  if (s.length > 60) s = s.substring(0, 60).trim();
  return s;
}

String _extensionForMime(String mime) => switch (mime.toLowerCase()) {
  mimeJpeg => 'jpg',
  mimePng => 'png',
  mimeHeic => 'heic',
  'image/heif' => 'heif',
  mimePdf => 'pdf',
  'application/vnd.openxmlformats-officedocument.wordprocessingml.document' =>
    'docx',
  'application/msword' => 'doc',
  _ => 'bin',
};

/// Builds a one-page PDF of the recovery key in memory (handoff 6.2.4).
/// Never written to storage. Optional [bodyFont], [boldFont], and [monoFont]
/// allow embedding the bundled Unicode fonts (so em-dashes and Tagalog render
/// cleanly); defaults to PDF standard fonts when omitted.
Future<Uint8List> buildRecoveryKeyPdf({
  required String appName,
  required String title,
  required String intro,
  required String recoveryKey,
  required String warning,
  required String dateLabel,
  pw.Font? bodyFont,
  pw.Font? boldFont,
  pw.Font? monoFont,
}) async {
  final groups = recoveryKey.split('-');
  final regular = bodyFont ?? pw.Font.helvetica();
  final bold = boldFont ?? pw.Font.helveticaBold();
  final mono = monoFont ?? pw.Font.courierBold();
  final pdf = pw.Document();
  pdf.addPage(
    pw.Page(
      pageFormat: PdfPageFormat.a4,
      margin: const pw.EdgeInsets.all(48),
      build: (_) => pw.Column(
        crossAxisAlignment: pw.CrossAxisAlignment.stretch,
        children: [
          pw.Row(
            mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
            children: [
              pw.Text(
                appName,
                style: pw.TextStyle(font: bold, fontSize: 16),
              ),
              pw.Text(
                dateLabel,
                style: pw.TextStyle(font: regular, fontSize: 13),
              ),
            ],
          ),
          pw.SizedBox(height: 18),
          pw.Text(
            title,
            style: pw.TextStyle(font: bold, fontSize: 26),
          ),
          pw.SizedBox(height: 10),
          pw.Text(
            intro,
            style: pw.TextStyle(font: regular, fontSize: 14, lineSpacing: 4),
          ),
          pw.SizedBox(height: 24),
          pw.Container(
            padding: const pw.EdgeInsets.symmetric(horizontal: 24, vertical: 24),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1.5),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(10)),
            ),
            child: pw.Column(
              children: [
                for (var i = 0; i < groups.length; i += 2) ...[
                  if (i > 0) pw.SizedBox(height: 12),
                  pw.Row(
                    mainAxisAlignment: pw.MainAxisAlignment.spaceEvenly,
                    children: [
                      pw.Text(
                        groups[i],
                        style: pw.TextStyle(
                          font: mono,
                          fontSize: 24,
                          letterSpacing: 2,
                        ),
                      ),
                      if (i + 1 < groups.length)
                        pw.Text(
                          groups[i + 1],
                          style: pw.TextStyle(
                            font: mono,
                            fontSize: 24,
                            letterSpacing: 2,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
          pw.SizedBox(height: 24),
          pw.Container(
            padding: const pw.EdgeInsets.all(14),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(width: 1),
              borderRadius: const pw.BorderRadius.all(pw.Radius.circular(8)),
            ),
            child: pw.Text(
              warning,
              style: pw.TextStyle(font: regular, fontSize: 13, lineSpacing: 3),
            ),
          ),
        ],
      ),
    ),
  );
  return pdf.save();
}
