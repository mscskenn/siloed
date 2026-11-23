// Task 14: thumbnails (synthetic images only).
import 'dart:io';

import 'package:dockeeper/ai/cleanup_engine.dart' show UnsupportedImageException;
import 'package:dockeeper/ai/thumbnailer.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

Uint8List png(int w, int h, {bool grey = false}) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(200, 100, 50, 0));
  final (ok, out) = cv.imencode('.png', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

(int, int) dims(Uint8List b) {
  final m = cv.imdecode(b, cv.IMREAD_COLOR);
  final r = (m.cols, m.rows);
  m.dispose();
  return r;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final t = Thumbnailer();

  test('a large landscape image gets long edge 400, as a JPEG', () async {
    final out = await t.fromImage(png(1600, 900));
    expect(out.sublist(0, 2), [0xFF, 0xD8]);
    expect(dims(out), (400, 225));
  });

  test('a large portrait image gets long edge 400', () async {
    expect(dims(await t.fromImage(png(900, 1600))), (225, 400));
  });

  test('a small image is not upscaled', () async {
    expect(dims(await t.fromImage(png(120, 80))), (120, 80));
  });

  test('exactly 400 stays 400', () async {
    expect(dims(await t.fromImage(png(400, 300))), (400, 300));
  });

  test('sizeOf gives the stored frame', () async {
    final s = await t.sizeOf(png(123, 45));
    expect([s.width, s.height], [123, 45]);
  });

  test('undecodable bytes throw UnsupportedImageException', () async {
    await expectLater(t.fromImage(Uint8List.fromList([1, 2, 3])), throwsA(isA<UnsupportedImageException>()));
    await expectLater(t.sizeOf(Uint8List.fromList([1, 2, 3])), throwsA(isA<UnsupportedImageException>()));
  });

  group('pdf', () {
    late Directory fakeTemp;
    setUpAll(() async {
      fakeTemp = await Directory.systemTemp.createTemp('thumb_test_temp');
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger.setMockMethodCallHandler(
          const MethodChannel('plugins.flutter.io/path_provider'), (call) async => fakeTemp.path);
    });
    tearDownAll(() async {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null);
      if (fakeTemp.existsSync()) await fakeTemp.delete(recursive: true);
    });

    test('page 1 is rendered with long edge 400', () async {
      final font = pw.Font.ttf(ByteData.sublistView(File('assets/fonts/AtkinsonHyperlegible-Regular.ttf').readAsBytesSync()));
      final doc = pw.Document(theme: pw.ThemeData.withFont(base: font, bold: font));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Text('One')));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4.landscape, build: (_) => pw.Text('Two')));
      final out = await t.fromPdf(await doc.save());
      expect(out.sublist(0, 2), [0xFF, 0xD8]);
      final (w, h) = dims(out);
      expect(h, 400);
      expect(w, inInclusiveRange(280, 288)); // A4 portrait
    });

    test('garbage is not a PDF', () async {
      await expectLater(t.fromPdf(Uint8List.fromList([1, 2, 3])), throwsA(anything));
    });
  });
}
