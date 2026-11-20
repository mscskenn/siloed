// Item 6 (pdfrx from memory) and item 8 (pdf package embeds JPEG unchanged).
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:dockeeper_spike/jpeg_util.dart';
import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:path_provider/path_provider.dart';
import 'package:pdf/pdf.dart' as p;
import 'package:pdf/widgets.dart' as pw;
import 'package:pdfrx/pdfrx.dart';

Future<Set<String>> allFiles() async {
  final out = <String>{};
  final dirs = <Directory>[
    await getTemporaryDirectory(),
    await getApplicationSupportDirectory(),
    await getApplicationDocumentsDirectory(),
  ];
  for (final d in dirs) {
    if (!await d.exists()) continue;
    await for (final e in d.list(recursive: true, followLinks: false)) {
      if (e is File && !e.path.contains('${Platform.pathSeparator}fixtures${Platform.pathSeparator}')) {
        out.add(e.path);
      }
    }
  }
  return out;
}

/// Returns the raw stream bytes of the first /Subtype /Image object with
/// /Filter /DCTDecode, plus its dictionary text.
(Uint8List, String)? extractDctStream(Uint8List pdfBytes) {
  final s = latin1.decode(pdfBytes);
  var from = 0;
  while (true) {
    final idx = s.indexOf('/DCTDecode', from);
    if (idx < 0) return null;
    final objStart = s.lastIndexOf(' obj', idx);
    final streamKw = s.indexOf('stream', idx);
    final dict = s.substring(objStart, streamKw);
    if (dict.replaceAll(RegExp(r'\s+'), '').contains('/Subtype/Image')) {
      final len =
          int.parse(RegExp(r'/Length\s*(\d+)').firstMatch(dict)!.group(1)!);
      var start = streamKw + 'stream'.length;
      if (s.codeUnitAt(start) == 0x0D) start++;
      if (s.codeUnitAt(start) == 0x0A) start++;
      final tail = s.substring(start + len, start + len + 12);
      if (!tail.contains('endstream')) {
        throw StateError('stream end mismatch: "$tail"');
      }
      return (Uint8List.sublistView(pdfBytes, start, start + len), dict);
    }
    from = idx + 1;
  }
}

String sha(List<int> b) => sha256.convert(b).toString();

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('item 6: pdfrx opens from memory, renders, extracts text',
      (tester) async {
    await pdfrxFlutterInitialize();
    final doc = pw.Document();
    for (var i = 1; i <= 2; i++) {
      doc.addPage(pw.Page(
        pageFormat: p.PdfPageFormat.a4,
        build: (_) => pw.Center(
            child: pw.Text('Dockeeper test 20409 page $i',
                style: const pw.TextStyle(fontSize: 24))),
      ));
    }
    final bytes = Uint8List.fromList(await doc.save());
    dk('ITEM6 built 2-page PDF in memory with pdf package: ${bytes.length} bytes');

    final before = await allFiles();
    final sw = Stopwatch()..start();
    final pdfDoc = await PdfDocument.openData(bytes, sourceName: 'dkspike-memory');
    sw.stop();
    dk('ITEM6 PdfDocument.openData (from memory): ${sw.elapsedMilliseconds} ms, '
        'pages=${pdfDoc.pages.length}');
    expect(pdfDoc.pages.length, 2);

    final page = pdfDoc.pages[0];
    final w = (page.width * 2).round(), h = (page.height * 2).round();
    final swr = Stopwatch()..start();
    final img = await page.render(
        fullWidth: w.toDouble(), fullHeight: h.toDouble(), width: w, height: h);
    swr.stop();
    expect(img, isNotNull);
    var nonWhite = 0;
    final px = img!.pixels;
    for (var i = 0; i < px.length; i += 4 * 97) {
      if (px[i] != 255 || px[i + 1] != 255 || px[i + 2] != 255) nonWhite++;
    }
    dk('ITEM6 page 1 render: ${img.width}x${img.height} px (page ${page.width}x${page.height} pt), '
        '${px.length} bytes BGRA, ${swr.elapsedMilliseconds} ms, sampled non-white pixels=$nonWhite');
    expect(img.width, w);
    expect(nonWhite, greaterThan(0));
    img.dispose();

    final raw = await page.loadText();
    dk('ITEM6 page 1 extracted text: "${raw?.fullText.trim()}"');
    expect(raw, isNotNull);
    expect(raw!.fullText.contains('20409'), isTrue);

    final text2 = await pdfDoc.pages[1].loadText();
    dk('ITEM6 page 2 extracted text: "${text2?.fullText.trim()}"');

    await pdfDoc.dispose();
    final after = await allFiles();
    final added = after.difference(before);
    dk('ITEM6 files added under cache/support/documents dirs during open+render+text: '
        '${added.length}${added.isEmpty ? "" : " -> ${added.join(", ")}"}');
    dk('ITEM6 RESULT: ${added.isEmpty ? "PASS" : "FAIL (temp file written)"} '
        '(open from memory, render, text layer)');
    expect(added, isEmpty);
  }, timeout: const Timeout(Duration(minutes: 5)));

  testWidgets('item 8: pdf package embeds JPEG byte-identical', (tester) async {
    final f = await f06File();
    expect(await f.exists(), isTrue,
        reason: 'f06 not on phone: run spike/tool/push_fixtures.sh first');
    final jpeg = await f.readAsBytes();
    final srcSha = sha(jpeg);
    dk('ITEM8 source JPEG f06: ${jpeg.length} bytes sha256=$srcSha ${parseJpegSof(jpeg)}');

    // Variant 1: low-level PdfImage.jpeg (the API named in the brief).
    final d1 = p.PdfDocument();
    final page1 = p.PdfPage(d1, pageFormat: p.PdfPageFormat.a4);
    final pimg = p.PdfImage.jpeg(d1, image: jpeg);
    final g = page1.getGraphics();
    g.drawImage(pimg, 0, 0, p.PdfPageFormat.a4.width, p.PdfPageFormat.a4.height);
    final pdf1 = Uint8List.fromList(await d1.save());

    // Variant 2: widget API pw.MemoryImage (what later tasks might use).
    final d2 = pw.Document();
    d2.addPage(pw.Page(
        pageFormat: p.PdfPageFormat.a4,
        margin: pw.EdgeInsets.zero,
        build: (_) => pw.Image(pw.MemoryImage(jpeg), fit: pw.BoxFit.contain)));
    final pdf2 = Uint8List.fromList(await d2.save());

    var allOk = true;
    for (final (name, bytes) in [('PdfImage.jpeg', pdf1), ('pw.MemoryImage', pdf2)]) {
      final r = extractDctStream(bytes);
      if (r == null) {
        dk('ITEM8 [$name] no /DCTDecode image stream found in PDF (${bytes.length} bytes)');
        allOk = false;
        continue;
      }
      final (stream, dict) = r;
      final outSha = sha(stream);
      final same = outSha == srcSha;
      dk('ITEM8 [$name] pdf=${bytes.length} bytes; image dict: ${dict.replaceAll(RegExp(r"\s+"), " ").trim()}');
      dk('ITEM8 [$name] extracted stream ${stream.length} bytes sha256=$outSha '
          'identical to source: $same');
      if (!same) allOk = false;
    }
    dk('ITEM8 RESULT: ${allOk ? "PASS" : "FAIL"}');
    expect(allOk, isTrue);
  }, timeout: const Timeout(Duration(minutes: 5)));
}
