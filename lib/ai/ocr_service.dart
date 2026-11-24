// Task 13: offline text reading (AI 2).
//
// ML Kit text recognition, bundled Latin model (reads English and Filipino),
// fed from memory: nothing is written to disk (deviation D1 does not apply,
// docs/spike-results.md section 5). The text is only used for search and for
// suggestions (date_suggester.dart); handwriting is read unreliably.
//
//   readImage: decode in memory with the Flutter engine codec (applies EXIF, so
//     the page is upright) -> RGBA -> InputImage.fromBitmap.
//   readPdf: per page, the PDF text layer when it has text, else render the
//     page (long side [pdfRenderLongSide] px, BGRA) and read the render.
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:pdfrx/pdfrx.dart';

import 'cleanup_engine.dart' show UnsupportedImageException;

/// Long side, in pixels, of a PDF page rendered for reading. The spike read an
/// A4 page rendered at 1191x1684 (2x); 2000 keeps the same order of magnitude
/// and gives small print a little more room.
const pdfRenderLongSide = 2000.0;

class OcrResult {
  const OcrResult({required this.text, this.pageCount});
  final String text;

  /// Page count of a PDF read by [OcrService.readPdf]; null for single images.
  final int? pageCount;
}

abstract class OcrService {
  /// Reads the text of one image (any format the Flutter engine decodes), upright.
  ///
  /// Throws ONLY [UnsupportedImageException] (the bytes cannot be decoded).
  /// Every other failure (recognizer error, PlatformException) returns empty
  /// text and is reported locally with debugPrint: the text is only for search
  /// and suggestions, so it must never block saving a document.
  Future<OcrResult> readImage(Uint8List imageBytes);

  /// Reads a PDF held in memory: the text layer of each page when it has text,
  /// otherwise the rendered page. Pages are joined with a blank line, in page
  /// order. Never throws: a PDF that cannot be opened (corrupt, password
  /// protected) or a page that cannot be read gives empty text for that part
  /// and a local debugPrint.
  Future<OcrResult> readPdf(Uint8List pdfBytes);

  /// Closes the ML Kit recognizer. Safe to call more than once; a later read
  /// creates it again.
  Future<void> dispose();
}

/// The recognizer part only, so host tests can swap in a fake.
abstract class TextRecognizerPort {
  /// Text found in [bytes] (4 bytes per pixel, [width] x [height]). [bgra] says
  /// the byte order is B,G,R,A (pdfrx renders); otherwise R,G,B,A.
  Future<String> recognizeRgba(Uint8List bytes, int width, int height, {required bool bgra});

  Future<void> close();
}

/// ML Kit, bundled Latin model, created on the first call and reused.
/// The only code that touches google_mlkit_text_recognition.
class MlKitRecognizerPort implements TextRecognizerPort {
  TextRecognizer? _recognizer;

  @override
  Future<String> recognizeRgba(Uint8List bytes, int width, int height, {required bool bgra}) async {
    final recognizer = _recognizer ??= TextRecognizer(script: TextRecognitionScript.latin);
    final rgba = bgra ? _bgraToRgba(bytes) : bytes;
    final result = await recognizer.processImage(InputImage.fromBitmap(bitmap: rgba, width: width, height: height));
    return result.text;
  }

  @override
  Future<void> close() async {
    final r = _recognizer;
    _recognizer = null;
    await r?.close();
  }
}

Uint8List _bgraToRgba(Uint8List bgra) {
  final out = Uint8List.fromList(bgra);
  for (var i = 0; i + 3 < out.length; i += 4) {
    final b = out[i];
    out[i] = out[i + 2];
    out[i + 2] = b;
  }
  return out;
}

class MlKitOcrService implements OcrService {
  /// [recognizer] defaults to ML Kit.
  MlKitOcrService({TextRecognizerPort? recognizer}) : _recognizer = recognizer ?? MlKitRecognizerPort();

  final TextRecognizerPort _recognizer;
  Future<void>? _pdfiumReady;

  @override
  Future<OcrResult> readImage(Uint8List imageBytes) async {
    // The only failure that reaches the caller: the image itself cannot be decoded.
    final img = await _decode(imageBytes);
    try {
      final text = await _recognizer.recognizeRgba(img.rgba, img.width, img.height, bgra: false);
      return OcrResult(text: text);
    } catch (e, st) {
      // Local report only: no telemetry, no files.
      debugPrint('Text reading failed, returning no text: $e\n$st');
      return const OcrResult(text: '');
    }
  }

  @override
  Future<OcrResult> readPdf(Uint8List pdfBytes) async {
    PdfDocument? doc;
    try {
      await _ensurePdfium();
      doc = await PdfDocument.openData(pdfBytes);
      final pages = <String>[];
      for (final page in doc.pages) {
        pages.add(await _readPage(page));
      }
      return OcrResult(text: pages.join('\n\n'), pageCount: doc.pages.length);
    } catch (e, st) {
      debugPrint('The PDF could not be read, returning no text: $e\n$st');
      return const OcrResult(text: '');
    } finally {
      try {
        await doc?.dispose();
      } catch (e) {
        debugPrint('Closing the PDF failed: $e');
      }
    }
  }

  Future<String> _readPage(PdfPage page) async {
    try {
      final layer = (await page.loadText())?.fullText ?? '';
      if (layer.trim().isNotEmpty) return layer;

      final scale = pdfRenderLongSide / (page.width > page.height ? page.width : page.height);
      final image = await page.render(fullWidth: page.width * scale, fullHeight: page.height * scale);
      if (image == null) return '';
      try {
        return await _recognizer.recognizeRgba(image.pixels, image.width, image.height, bgra: true);
      } finally {
        image.dispose();
      }
    } catch (e, st) {
      debugPrint('A PDF page could not be read, skipping it: $e\n$st');
      return '';
    }
  }

  /// pdfrx needs its one-time setup before first use. A failed setup is not kept.
  Future<void> _ensurePdfium() {
    return _pdfiumReady ??= pdfrxFlutterInitialize().catchError((Object e, StackTrace st) {
      _pdfiumReady = null;
      Error.throwWithStackTrace(e, st);
    });
  }

  @override
  Future<void> dispose() async {
    try {
      await _recognizer.close();
    } catch (e) {
      debugPrint('Closing the text recognizer failed: $e');
    }
  }
}

class _Decoded {
  _Decoded(this.rgba, this.width, this.height);
  final Uint8List rgba;
  final int width, height;
}

/// Engine decode, EXIF applied. Anything that goes wrong is "cannot decode".
Future<_Decoded> _decode(Uint8List bytes) async {
  ui.Codec? codec;
  ui.Image? image;
  try {
    codec = await ui.instantiateImageCodec(bytes);
    image = (await codec.getNextFrame()).image;
    final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
    if (data == null) throw StateError('no pixel data');
    return _Decoded(data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes), image.width, image.height);
  } catch (e) {
    throw UnsupportedImageException('The image could not be decoded ($e).');
  } finally {
    image?.dispose();
    codec?.dispose();
  }
}
