// Task 13: OcrService host tests. The ML Kit recognizer is replaced by a fake
// (ML Kit is Android only); pdfrx and the Flutter image codec are real.
// Synthetic images and PDFs only: no real photos or personal text.
import 'dart:io';

import 'package:dockeeper/ai/cleanup_engine.dart' show UnsupportedImageException;
import 'package:dockeeper/ai/ocr_service.dart';
import 'package:flutter/foundation.dart' show DebugPrintCallback, debugPrint;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;

import 'exif_test_helper.dart';

class Call {
  Call(this.bytes, this.width, this.height, this.bgra);
  final Uint8List bytes;
  final int width, height;
  final bool bgra;
}

/// Records every call. [answer] gives the text per call (1-based call number).
class FakeRecognizer implements TextRecognizerPort {
  final calls = <Call>[];
  Object? failWith;
  int closed = 0;
  String Function(int callNo) answer = (n) => 'READ$n';

  @override
  Future<String> recognizeRgba(Uint8List bytes, int width, int height, {required bool bgra}) async {
    // Copy: the service may reuse or dispose its buffer after the call.
    calls.add(Call(Uint8List.fromList(bytes), width, height, bgra));
    if (failWith != null) throw failWith!;
    return answer(calls.length);
  }

  @override
  Future<void> close() async => closed++;
}

Uint8List encode(String ext, int w, int h, {void Function(cv.Mat)? paint}) {
  final m = cv.Mat.zeros(h, w, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(255, 255, 255, 0)); // white
  paint?.call(m);
  final (ok, out) = cv.imencode(ext, m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

/// A white page with a red block in the top-left corner, so orientation is checkable.
Uint8List redTopLeftPng(int w, int h) => encode('.png', w, h,
    paint: (m) => cv.rectangle(m, cv.Rect(0, 0, w ~/ 4, h ~/ 4), cv.Scalar(0, 0, 255, 0), thickness: -1));

late pw.Font testFont;

/// A document with an embedded font (the built-in Helvetica prints a warning).
pw.Document newDoc() => pw.Document(theme: pw.ThemeData.withFont(base: testFont, bold: testFont));

Future<Uint8List> textPdf(List<String> pageTexts) async {
  final doc = newDoc();

  for (final t in pageTexts) {
    doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Text(t, style: const pw.TextStyle(fontSize: 24))));
  }
  return doc.save();
}

/// One page that holds only a picture (no text layer).
Future<Uint8List> imageOnlyPdf(Uint8List png, {PdfPageFormat format = PdfPageFormat.a4}) async {
  final doc = newDoc();
  doc.addPage(pw.Page(
      pageFormat: format,
      margin: pw.EdgeInsets.zero,
      build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
  return doc.save();
}

List<String> filesIn(Directory d) =>
    d.listSync(recursive: true).whereType<File>().map((f) => f.path).toList();

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory fakeTemp;
  late FakeRecognizer fake;
  late MlKitOcrService service;
  late DebugPrintCallback originalDebugPrint;
  late List<String> logs;

  setUpAll(() async {
    testFont = pw.Font.ttf(ByteData.sublistView(File('assets/fonts/AtkinsonHyperlegible-Regular.ttf').readAsBytesSync()));
    // pdfrxFlutterInitialize asks path_provider for the temp dir; there is no plugin on the host.
    fakeTemp = await Directory.systemTemp.createTemp('ocr_test_temp');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), (call) async {
      return fakeTemp.path;
    });
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('plugins.flutter.io/path_provider'), null);
    if (fakeTemp.existsSync()) await fakeTemp.delete(recursive: true);
  });

  setUp(() {
    originalDebugPrint = debugPrint;
    logs = [];
    debugPrint = (String? m, {int? wrapWidth}) => logs.add(m ?? '');
    fake = FakeRecognizer();
    service = MlKitOcrService(recognizer: fake);
  });

  tearDown(() async {
    debugPrint = originalDebugPrint;
    await service.dispose();
  });

  group('readImage', () {
    test('passes the decoded RGBA pixels with the right size to the recognizer', () async {
      final r = await service.readImage(redTopLeftPng(40, 24));
      expect(r.text, 'READ1');
      expect(fake.calls, hasLength(1));
      final c = fake.calls.single;
      expect([c.width, c.height], [40, 24]);
      expect(c.bytes.length, 40 * 24 * 4);
      expect(c.bgra, isFalse);
      // top-left pixel is red (RGBA), a pixel far from the block is white.
      expect(c.bytes.sublist(0, 4), [255, 0, 0, 255]);
      final far = ((24 - 1) * 40 + (40 - 1)) * 4;
      expect(c.bytes.sublist(far, far + 4), [255, 255, 255, 255]);
    });

    test('an EXIF-rotated JPEG reaches the recognizer upright (width and height swapped)', () async {
      final jpg = encode('.jpg', 40, 24);
      final r = await service.readImage(withOrientation(jpg, 6));
      expect(r.text, 'READ1');
      final c = fake.calls.single;
      expect([c.width, c.height], [24, 40]);
      expect(c.bytes.length, 24 * 40 * 4);
    });

    test('a JPEG without EXIF keeps its size', () async {
      await service.readImage(encode('.jpg', 40, 24));
      expect([fake.calls.single.width, fake.calls.single.height], [40, 24]);
    });

    test('undecodable bytes throw UnsupportedImageException and never reach the recognizer', () async {
      await expectLater(service.readImage(Uint8List.fromList([1, 2, 3, 4, 5])), throwsA(isA<UnsupportedImageException>()));
      await expectLater(service.readImage(Uint8List(0)), throwsA(isA<UnsupportedImageException>()));
      expect(fake.calls, isEmpty);
    });

    test('a recognizer failure gives empty text, not an exception', () async {
      fake.failWith = PlatformException(code: 'boom');
      final r = await service.readImage(redTopLeftPng(8, 8));
      expect(r.text, '');
      expect(fake.calls, hasLength(1));
      expect(logs.single, contains('Text reading failed')); // reported locally
    });

    test('any other recognizer error also gives empty text', () async {
      fake.failWith = StateError('native crash');
      expect((await service.readImage(redTopLeftPng(8, 8))).text, '');
    });
  });

  group('readPdf', () {
    test('a text-layer PDF returns its text and never calls the recognizer', () async {
      final r = await service.readPdf(await textPdf(['HELLO 20409']));
      expect(r.text, contains('HELLO 20409'));
      expect(fake.calls, isEmpty);
    });

    test('an image-only page is rendered (about 2000 px long side) and read once with bgra true', () async {
      final png = redTopLeftPng(120, 160);
      final r = await service.readPdf(await imageOnlyPdf(png));
      expect(r.text, 'READ1');
      expect(fake.calls, hasLength(1));
      final c = fake.calls.single;
      expect(c.bgra, isTrue);
      expect(c.bytes.length, c.width * c.height * 4);
      // A4 portrait: long side 2000, short side 2000 * 595/842.
      expect(c.height, inInclusiveRange(1995, 2005));
      expect(c.width, inInclusiveRange(1405, 1425));
      // BGRA: the red block at the top-left is [B=0, G=0, R=255, A=255]; the page centre is white.
      final p = (10 * c.width + 10) * 4;
      expect(c.bytes.sublist(p, p + 4), [0, 0, 255, 255]);
      final mid = ((c.height ~/ 2) * c.width + c.width ~/ 2) * 4;
      expect(c.bytes.sublist(mid, mid + 4), [255, 255, 255, 255]);
    });

    test('a landscape page also gets a 2000 px long side', () async {
      await service.readPdf(await imageOnlyPdf(redTopLeftPng(160, 120), format: PdfPageFormat.a4.landscape));
      final c = fake.calls.single;
      expect(c.width, inInclusiveRange(1995, 2005));
      expect(c.height, lessThan(c.width));
    });

    test('mixed pages keep page order and are joined with a blank line', () async {
      final png = redTopLeftPng(120, 160);
      final doc = newDoc();
      doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Text('SECOND PAGE TEXT')));
      doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
      fake.answer = (n) => 'IMG$n';
      final r = await service.readPdf(await doc.save());
      expect(fake.calls, hasLength(2));
      final parts = r.text.split('\n\n');
      expect(parts, hasLength(3));
      expect(parts[0], 'IMG1');
      expect(parts[1], contains('SECOND PAGE TEXT'));
      expect(parts[2], 'IMG2');
    });

    test('a recognizer failure on a rendered page keeps the other pages', () async {
      final png = redTopLeftPng(120, 160);
      final doc = newDoc();
      doc.addPage(pw.Page(
          pageFormat: PdfPageFormat.a4,
          margin: pw.EdgeInsets.zero,
          build: (_) => pw.Image(pw.MemoryImage(png), fit: pw.BoxFit.fill)));
      doc.addPage(pw.Page(pageFormat: PdfPageFormat.a4, build: (_) => pw.Text('KEPT TEXT')));
      fake.failWith = StateError('native crash');
      final r = await service.readPdf(await doc.save());
      expect(r.text, contains('KEPT TEXT'));
    });

    test('corrupt bytes give empty text', () async {
      final r = await service.readPdf(Uint8List.fromList(List.generate(300, (i) => i % 251)));
      expect(r.text, '');
      expect(fake.calls, isEmpty);
      expect(logs.first, contains('could not be read'));
    });

    test('empty bytes give empty text', () async {
      expect((await service.readPdf(Uint8List(0))).text, '');
      expect(logs, isNotEmpty);
    });
  });

  test('dispose closes the recognizer and is safe to repeat', () async {
    await service.dispose();
    await service.dispose();
    expect(fake.closed, greaterThanOrEqualTo(1));
  });

  test('no file is written to the temp dir (best effort on the host)', () async {
    await service.readImage(redTopLeftPng(16, 16));
    await service.readPdf(await imageOnlyPdf(redTopLeftPng(60, 80)));
    await service.readPdf(await textPdf(['TEXT']));
    expect(filesIn(fakeTemp), isEmpty);
  });
}
