// Task 14: list thumbnails (long edge 400 px, never upscaled, JPEG quality 85),
// made in memory. Images are decoded and resized with opencv in a short-lived
// isolate (INTER_AREA); a PDF's first page is rendered with pdfrx.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:pdfrx/pdfrx.dart';

import 'cleanup_engine.dart' show UnsupportedImageException;

const thumbnailLongEdge = 400;
const thumbnailJpegQuality = 85;

class ImageSize {
  const ImageSize(this.width, this.height);
  final int width, height;
}

class Thumbnailer {
  Future<void>? _pdfiumReady;

  /// Thumbnail of a JPEG/PNG (stored frame, EXIF ignored: the cleaned copy has
  /// none). Throws [UnsupportedImageException] when it cannot be decoded.
  Future<Uint8List> fromImage(Uint8List bytes) => _inIsolate(_thumbFromImage, bytes);

  /// Width and height of the stored frame (EXIF ignored). Throws
  /// [UnsupportedImageException] when it cannot be decoded.
  Future<ImageSize> sizeOf(Uint8List bytes) => _inIsolate(_sizeOf, bytes);

  /// Thumbnail of page 1 of a PDF held in memory. Throws when the PDF cannot
  /// be opened or rendered.
  Future<Uint8List> fromPdf(Uint8List pdfBytes) async {
    await (_pdfiumReady ??= pdfrxFlutterInitialize().catchError((Object e, StackTrace st) {
      _pdfiumReady = null;
      Error.throwWithStackTrace(e, st);
    }));
    PdfDocument? doc;
    try {
      doc = await PdfDocument.openData(pdfBytes);
      if (doc.pages.isEmpty) throw StateError('The PDF has no pages');
      final page = doc.pages.first;
      final scale = math.min(1.0, thumbnailLongEdge / math.max(page.width, page.height));
      final image = await page.render(
        fullWidth: math.max(1, (page.width * scale).roundToDouble()),
        fullHeight: math.max(1, (page.height * scale).roundToDouble()),
      );
      if (image == null) throw StateError('The PDF page could not be rendered');
      try {
        final bgra = Uint8List.fromList(image.pixels);
        final w = image.width, h = image.height;
        return await _thumbFromBgraInIsolate(bgra, w, h);
      } finally {
        image.dispose();
      }
    } finally {
      await doc?.dispose();
    }
  }
}

cv.Mat _decode(Uint8List bytes) {
  cv.Mat m;
  try {
    m = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  } catch (_) {
    throw const UnsupportedImageException('The image could not be decoded');
  }
  if (m.isEmpty) {
    m.dispose();
    throw const UnsupportedImageException('The image could not be decoded');
  }
  return m;
}

ImageSize _sizeOf(Uint8List bytes) {
  final m = _decode(bytes);
  try {
    return ImageSize(m.cols, m.rows);
  } finally {
    m.dispose();
  }
}

Uint8List _thumbFromImage(Uint8List bytes) {
  final src = _decode(bytes);
  try {
    return _encodeThumb(src);
  } finally {
    src.dispose();
  }
}

Uint8List _thumbFromBgra(Uint8List bgra, int w, int h) {
  final four = cv.Mat.fromList(h, w, cv.MatType.CV_8UC4, bgra);
  cv.Mat? three;
  try {
    three = cv.cvtColor(four, cv.COLOR_BGRA2BGR);
    return _encodeThumb(three);
  } finally {
    three?.dispose();
    four.dispose();
  }
}

Uint8List _encodeThumb(cv.Mat src) {
  final long = math.max(src.cols, src.rows);
  cv.Mat? small;
  final params = cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, thumbnailJpegQuality]);
  try {
    var m = src;
    if (long > thumbnailLongEdge) {
      final s = thumbnailLongEdge / long;
      small = cv.resize(
        src,
        (math.max(1, (src.cols * s).round()), math.max(1, (src.rows * s).round())),
        interpolation: cv.INTER_AREA,
      );
      m = small;
    }
    final (ok, out) = cv.imencode('.jpg', m, params: params);
    if (!ok) throw StateError('The thumbnail could not be encoded');
    return Uint8List.fromList(out);
  } finally {
    params.dispose();
    small?.dispose();
  }
}

/// A top-level function, so the isolate closure captures only the pixels (a
/// closure made inside [Thumbnailer] would drag the instance along).
Future<Uint8List> _thumbFromBgraInIsolate(Uint8List bgra, int w, int h) =>
    Isolate.run(() => _thumbFromBgra(bgra, w, h));

Future<R> _inIsolate<R>(R Function(Uint8List) f, Uint8List bytes) => Isolate.run(() => f(bytes));
