@Tags(['device'])
library;

// Task 13 device test (ruling R4: the controller runs it with John, not the
// implementer). Real ML Kit bundled Latin model, real pdfrx, in airplane mode.
//
// Needs fixture f06 in the app's files dir (debug build only):
//   tool/push_fixtures.sh
// Run:
//   flutter test integration_test/ocr_service_device_test.dart -d <phone>
// (this overwrites build/app/outputs/flutter-apk/app-debug.apk: rebuild before installing the app)
//
// Bar: the printed header and receipt number of f06 are found from the image,
// from a PDF that only embeds the picture (render path) and the text layer of a
// text PDF is returned as is. Deviation D1 does not apply to OCR: no file may be
// left in the temp, support or documents dirs, and no .jpg or .png in the cache.
import 'dart:io';

import 'package:dockeeper/ai/ocr_service.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

/// Fixture f06: the shop receipt (file name from test/fixtures/corners.json).
const f06Name = '887050397_1881050676411802_6616437250798558644_n.jpg';
const needles = ["FUNG'S GARMENT", 'SERVICE RECEIPT', '20409'];

/// Upper-cased, curly apostrophe normalised (as in the spike).
String normalise(String t) => t.toUpperCase().replaceAll('’', "'");

List<String> missing(String text) {
  final u = normalise(text);
  return needles.where((n) => !u.contains(n)).toList();
}

Future<Set<String>> allFiles() async {
  final dirs = <Directory>[
    await getTemporaryDirectory(),
    await getApplicationSupportDirectory(),
    await getApplicationDocumentsDirectory(),
  ];
  final out = <String>{};
  for (final d in dirs) {
    if (!d.existsSync()) continue;
    for (final e in d.listSync(recursive: true, followLinks: false)) {
      if (e is File) out.add(e.path);
    }
  }
  return out;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Task 13: ML Kit text reading from image and PDF, nothing left on disk', (tester) async {
    final support = await getApplicationSupportDirectory();
    final f06 = File('${support.path}/fixtures/$f06Name');
    expect(f06.existsSync(), isTrue, reason: 'run tool/push_fixtures.sh first');
    final jpeg = f06.readAsBytesSync();

    final font = pw.Font.ttf(await rootBundle.load('assets/fonts/AtkinsonHyperlegible-Regular.ttf'));
    final imagePdf = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font))
      ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(jpeg), fit: pw.BoxFit.contain)));
    final imagePdfBytes = await imagePdf.save();
    final textPdf = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font))
      ..addPage(pw.Page(
          pageFormat: PdfPageFormat.a4, build: (_) => pw.Text('SYNTHETIC TEXT LAYER 20409', style: const pw.TextStyle(fontSize: 24))));
    final textPdfBytes = await textPdf.save();

    final filesBefore = await allFiles();
    final cache = await getTemporaryDirectory();
    final service = MlKitOcrService();
    try {
      final sw = Stopwatch()..start();
      final fromImage = await service.readImage(jpeg);
      // ignore: avoid_print
      print('OCR readImage f06 ms: ${sw.elapsedMilliseconds} (first call, includes recognizer creation)');
      expect(missing(fromImage.text), isEmpty, reason: 'image text was:\n${fromImage.text}');

      sw
        ..reset()
        ..start();
      final again = await service.readImage(jpeg);
      // ignore: avoid_print
      print('OCR readImage f06 ms: ${sw.elapsedMilliseconds} (second call)');
      expect(missing(again.text), isEmpty);

      sw
        ..reset()
        ..start();
      final fromImagePdf = await service.readPdf(imagePdfBytes);
      // ignore: avoid_print
      print('OCR readPdf image-only ms: ${sw.elapsedMilliseconds} (render path)');
      expect(missing(fromImagePdf.text), isEmpty, reason: 'rendered PDF text was:\n${fromImagePdf.text}');

      sw
        ..reset()
        ..start();
      final fromTextPdf = await service.readPdf(textPdfBytes);
      // ignore: avoid_print
      print('OCR readPdf text-layer ms: ${sw.elapsedMilliseconds}');
      expect(fromTextPdf.text, contains('SYNTHETIC TEXT LAYER 20409'));
    } finally {
      await service.dispose();
    }

    // D1 does not apply to OCR: nothing may have been written.
    final images = (await allFiles()).where((p) {
      final l = p.toLowerCase();
      return p.startsWith(cache.path) && (l.endsWith('.jpg') || l.endsWith('.jpeg') || l.endsWith('.png'));
    }).toList();
    expect(images, isEmpty, reason: 'image files left in the cache dir: $images');
    final added = (await allFiles()).difference(filesBefore);
    expect(added, isEmpty, reason: 'new files in temp, support or documents dirs: $added');
  }, timeout: const Timeout(Duration(minutes: 5)));
}
