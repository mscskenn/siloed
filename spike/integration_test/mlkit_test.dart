// Item 5: ML Kit bundled Latin text recognition on fixture f06.
import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'dart:ui' show Size;

import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';

class Img {
  Img(this.w, this.h, this.rgba);
  final int w, h;
  final Uint8List rgba;
}

/// Decodes a JPEG with the Flutter engine codec (no opencv). Honors EXIF.
Future<Img> decodeRgba(Uint8List jpeg) async {
  final codec = await ui.instantiateImageCodec(jpeg);
  final fi = await codec.getNextFrame();
  final bd = await fi.image.toByteData(format: ui.ImageByteFormat.rawRgba);
  return Img(fi.image.width, fi.image.height, bd!.buffer.asUint8List());
}

/// RGBA -> NV21 (Y plane, then interleaved V,U; BT.601 full-ish). Even w/h required.
Uint8List rgbaToNv21(Img im) {
  final w = im.w, h = im.h, p = im.rgba;
  final out = Uint8List(w * h * 3 ~/ 2);
  var yo = 0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final i = (y * w + x) * 4;
      final r = p[i], g = p[i + 1], b = p[i + 2];
      out[yo++] = ((66 * r + 129 * g + 25 * b + 128) >> 8) + 16;
    }
  }
  var uvo = w * h;
  for (var y = 0; y < h; y += 2) {
    for (var x = 0; x < w; x += 2) {
      final i = (y * w + x) * 4;
      final r = p[i], g = p[i + 1], b = p[i + 2];
      out[uvo++] = (((112 * r - 94 * g - 18 * b + 128) >> 8) + 128).clamp(0, 255); // V
      out[uvo++] = (((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128).clamp(0, 255); // U
    }
  }
  return out;
}

Future<List<String>> cacheImages() async {
  final cache = await getTemporaryDirectory();
  return imageFilesIn(cache);
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('item 5: ML Kit bundled Latin OCR on f06', (tester) async {
    final f = await f06File();
    expect(await f.exists(), isTrue,
        reason: 'f06 not on phone: run spike/tool/push_fixtures.sh first');
    final jpegBytes = await f.readAsBytes();
    final mat = await decodeRgba(jpegBytes);
    dk('ITEM5 f06 decoded ${mat.w}x${mat.h}, ${jpegBytes.length} bytes');

    final cacheBefore = await cacheImages();
    dk('ITEM5 image files in cache dir BEFORE: ${cacheBefore.length}');

    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    final needles = ["FUNG'S GARMENT", 'SERVICE RECEIPT', '20409'];

    bool containsAll(String t) {
      final u = t.toUpperCase().replaceAll('’', "'");
      return needles.every(u.contains);
    }

    String? nv21Text;
    // Path A: in-memory NV21 via InputImage.fromBytes.
    try {
      final nv21 = rgbaToNv21(mat);
      final sw = Stopwatch()..start();
      final res = await recognizer.processImage(InputImage.fromBytes(
        bytes: nv21,
        metadata: InputImageMetadata(
          size: Size(mat.w.toDouble(), mat.h.toDouble()),
          rotation: InputImageRotation.rotation0deg,
          format: InputImageFormat.nv21,
          bytesPerRow: mat.w,
        ),
      ));
      sw.stop();
      nv21Text = res.text;
      dk('ITEM5 PATH A in-memory NV21 (InputImage.fromBytes): ${sw.elapsedMilliseconds} ms, '
          '${res.blocks.length} blocks, contains all 3 needles=${containsAll(res.text)}');
      dk('ITEM5 PATH A full text of f06 (a service receipt, OK to print):\n${res.text}');
    } catch (e, st) {
      dk('ITEM5 PATH A in-memory NV21 FAILED: $e\n$st');
    }

    // Path B: in-memory RGBA bitmap via InputImage.fromBitmap (extra info only).
    try {
      final sw = Stopwatch()..start();
      final res = await recognizer.processImage(InputImage.fromBitmap(
          bitmap: mat.rgba,
          width: mat.w,
          height: mat.h));
      sw.stop();
      dk('ITEM5 PATH B in-memory bitmap (InputImage.fromBitmap, bgra8888 label, RGBA bytes): '
          '${sw.elapsedMilliseconds} ms, contains all 3 needles=${containsAll(res.text)}');
    } catch (e) {
      dk('ITEM5 PATH B in-memory bitmap FAILED: $e');
    }

    // Path C: file path (needs a cache file in real use = deviation D1). Measured for reference.
    try {
      final sw = Stopwatch()..start();
      final res = await recognizer.processImage(InputImage.fromFilePath(f.path));
      sw.stop();
      dk('ITEM5 PATH C file path (f06 in app files dir, no copy): ${sw.elapsedMilliseconds} ms, '
          'contains all 3 needles=${containsAll(res.text)}');
    } catch (e) {
      dk('ITEM5 PATH C file path FAILED: $e');
    }
    await recognizer.close();

    final cacheAfter = await cacheImages();
    dk('ITEM5 image files in cache dir AFTER: ${cacheAfter.length} -> '
        '${cacheAfter.isEmpty ? "PASS (none left)" : "FAIL: ${cacheAfter.map((p) => p.split(Platform.pathSeparator).last).join(", ")}"}');

    dk('ITEM5 RESULT: bundled Latin OCR works offline-capable: ${nv21Text != null && containsAll(nv21Text)}; '
        'in-memory NV21 input ${nv21Text != null && containsAll(nv21Text) ? "WORKS (no D1 needed for OCR)" : "did NOT work"}');
    expect(nv21Text, isNotNull);
    expect(containsAll(nv21Text!), isTrue);
    expect(cacheAfter, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
