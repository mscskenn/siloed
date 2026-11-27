import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/features/import/incoming_metadata.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _asciiBytes(String s) => Uint8List.fromList(latin1.encode(s));

String _utf16BeHex(String s) {
  final buf = StringBuffer('FEFF');
  for (final cu in s.codeUnits) {
    buf.write(cu.toRadixString(16).padLeft(4, '0').toUpperCase());
  }
  return buf.toString();
}

Uint8List _buildObjStmPdf(List<int> compressedStream) {
  final head = _asciiBytes(
    '%PDF-1.7\n'
    '1 0 obj\n'
    '<< /Type /ObjStm /Filter /FlateDecode /N 1 /First 4 '
    '/Length ${compressedStream.length} >>\n'
    'stream\n',
  );
  final tail = _asciiBytes('\nendstream\nendobj\n%%EOF\n');
  final builder = BytesBuilder(copy: false)
    ..add(head)
    ..add(compressedStream)
    ..add(tail);
  return builder.toBytes();
}

void main() {
  final nowNov26 = DateTime(2026, 11, 26, 14, 30).millisecondsSinceEpoch;

  test('parses valid siloed:v1 payload from PDF literal /Keywords', () {
    final pdf = _asciiBytes(
      '%PDF-1.4\n'
      '2 0 obj\n'
      '<< /Keywords (siloed:v1 {"source":"Resibilis","date":"2026-11-26","total":"1,450.50","category":"receipt"}) >>\n'
      'endobj\n',
    );

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis');
    expect(result.total, '1450.50');
    expect(result.category, 'receipt');
    expect(
      result.documentDateMs,
      DateTime(2026, 11, 26).millisecondsSinceEpoch,
    );
  });

  test('handles escaped parentheses and backslashes in PDF literal /Keywords',
      () {
    final pdf = _asciiBytes(
      r'%PDF-1.4'
      '\n'
      r'<< /Keywords (siloed:v1 {"source":"Resibilis \(Main\)","total":250}) >>'
      '\n',
    );

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis (Main)');
    expect(result.total, '250');

    final withBackslash = _asciiBytes(
      r'%PDF-1.4'
      '\n'
      r'<< /Keywords (siloed:v1 {"source":"A\\\\B \(Main\)","total":250}) >>'
      '\n',
    );
    final backslashResult =
        parseIncomingMetadata(pdfBytes: withBackslash, nowMs: nowNov26);
    expect(backslashResult, isNotNull);
    expect(backslashResult!.source, r'A\B (Main)');
    expect(backslashResult.total, '250');
  });

  test('parses UTF-16BE hex /Keywords string (pdf-lib output)', () {
    final hex =
        _utf16BeHex('siloed:v1 {"source":"Resibilis","category":"receipt"}');
    final pdf = _asciiBytes(
      '%PDF-1.7\n'
      '<< /Keywords <$hex> >>\n',
    );

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis');
    expect(result.category, 'receipt');
    expect(result.total, isNull);
    expect(result.documentDateMs, isNull);
  });

  test(
      'parses /Keywords inside a FlateDecode-compressed /ObjStm (pdf-lib v1.17.1 default save())',
      () {
    final hex = _utf16BeHex(
      'siloed:v1 {"source":"Resibilis","date":"2026-11-25","total":"42.50","category":"bill"}',
    );
    final objStmBody = latin1.encode('1 0 << /Keywords <$hex> >>');
    final compressed = zlib.encode(objStmBody);
    final pdf = _buildObjStmPdf(compressed);

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis');
    expect(result.total, '42.50');
    expect(result.category, 'bill');
    expect(
      result.documentDateMs,
      DateTime(2026, 11, 25).millisecondsSinceEpoch,
    );

    // Corrupted FlateDecode stream fails safely and returns null.
    final corruptPdf = _buildObjStmPdf([0x78, 0x9C, 0xFF, 0x00, 0xAB, 0xCD]);
    expect(
      parseIncomingMetadata(pdfBytes: corruptPdf, nowMs: nowNov26),
      isNull,
    );

    // Oversized (>256 KiB decompressed) stream fails safely and returns null.
    final oversizedPayload = Uint8List(260 * 1024)..fillRange(0, 260 * 1024, 0x20);
    final oversizedCompressed = zlib.encode(oversizedPayload);
    final oversizedPdf = _buildObjStmPdf(oversizedCompressed);
    expect(
      parseIncomingMetadata(pdfBytes: oversizedPdf, nowMs: nowNov26),
      isNull,
    );
  });

  test('parses XMP <pdf:Keywords> packet', () {
    final pdf = _asciiBytes(
      '%PDF-1.7\n'
      '<?xpacket begin="" id="W5M0MpCehiHzreSzNTczkc9d"?>\n'
      '<x:xmpmeta xmlns:x="adobe:ns:meta/">\n'
      '  <rdf:RDF xmlns:rdf="http://www.w3.org/1999/02/22-rdf-syntax-ns#">\n'
      '    <rdf:Description xmlns:pdf="http://ns.adobe.com/pdf/1.3/">\n'
      '      <pdf:Keywords>siloed:v1 {&quot;source&quot;:&quot;Resibilis&quot;,&quot;total&quot;:&quot;99.00&quot;}</pdf:Keywords>\n'
      '    </rdf:Description>\n'
      '  </rdf:RDF>\n'
      '</x:xmpmeta>\n',
    );

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis');
    expect(result.total, '99.00');
  });

  test('falls back to extraText when PDF has no marker', () {
    final pdf = _asciiBytes('%PDF-1.4\n1 0 obj\n<< /Type /Catalog >>\nendobj\n');
    const extraText =
        'Receipt\nsiloed:v1 {"source":"Resibilis","date":"2026-11-20"}';

    final result = parseIncomingMetadata(
      pdfBytes: pdf,
      extraText: extraText,
      nowMs: nowNov26,
    );

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis');
    expect(
      result.documentDateMs,
      DateTime(2026, 11, 20).millisecondsSinceEpoch,
    );
  });

  test('PDF-embedded field wins over extraText per field', () {
    final pdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"Resibilis PDF"}) >>\n',
    );
    const extraText = 'siloed:v1 {"source":"Other","total":"500"}';

    final result = parseIncomingMetadata(
      pdfBytes: pdf,
      extraText: extraText,
      nowMs: nowNov26,
    );

    expect(result, isNotNull);
    expect(result!.source, 'Resibilis PDF');
    expect(result.total, '500');
  });

  test('drops invalid and future fields without discarding valid siblings', () {
    // Future date
    final futurePdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"Shop","date":"2099-01-01"}) >>\n',
    );
    final futureRes = parseIncomingMetadata(pdfBytes: futurePdf, nowMs: nowNov26);
    expect(futureRes, isNotNull);
    expect(futureRes!.source, 'Shop');
    expect(futureRes.documentDateMs, isNull);

    // Rollover calendar date
    final rolloverPdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"Shop","date":"2026-02-31"}) >>\n',
    );
    final rolloverRes =
        parseIncomingMetadata(pdfBytes: rolloverPdf, nowMs: nowNov26);
    expect(rolloverRes, isNotNull);
    expect(rolloverRes!.source, 'Shop');
    expect(rolloverRes.documentDateMs, isNull);

    // Before 1900
    final pre1900Pdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"Shop","date":"1899-12-31"}) >>\n',
    );
    final pre1900Res =
        parseIncomingMetadata(pdfBytes: pre1900Pdf, nowMs: nowNov26);
    expect(pre1900Res, isNotNull);
    expect(pre1900Res!.source, 'Shop');
    expect(pre1900Res.documentDateMs, isNull);

    // Invalid total
    final badTotalPdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"Shop","total":"abc"}) >>\n',
    );
    final badTotalRes =
        parseIncomingMetadata(pdfBytes: badTotalPdf, nowMs: nowNov26);
    expect(badTotalRes, isNotNull);
    expect(badTotalRes!.source, 'Shop');
    expect(badTotalRes.total, isNull);

    // Blank source
    final blankSourcePdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"source":"   ","total":"10"}) >>\n',
    );
    final blankSourceRes =
        parseIncomingMetadata(pdfBytes: blankSourcePdf, nowMs: nowNov26);
    expect(blankSourceRes, isNotNull);
    expect(blankSourceRes!.source, isNull);
    expect(blankSourceRes.total, '10');

    // Invalid JSON returns null
    final badJsonPdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {not-json}) >>\n',
    );
    expect(parseIncomingMetadata(pdfBytes: badJsonPdf, nowMs: nowNov26), isNull);

    // Missing marker returns null
    final plainPdf = _asciiBytes('%PDF-1.4\n<< /Title (Receipt) >>\n');
    expect(parseIncomingMetadata(pdfBytes: plainPdf, nowMs: nowNov26), isNull);
  });

  test('strips control characters and caps source at 120 chars', () {
    final longSource = 'A\nB\rC\t${'x' * 150}';
    final jsonPayload = jsonEncode({'source': longSource});
    final pdfLiteralEscaped = jsonPayload
        .replaceAll(r'\', r'\\')
        .replaceAll('(', r'\(')
        .replaceAll(')', r'\)');
    final pdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 $pdfLiteralEscaped) >>\n',
    );

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(result, isNotNull);
    expect(result!.source, isNotNull);
    expect(result.source!.length, 120);
    expect(result.source!.startsWith('ABC'), isTrue);
    expect(result.source!.contains('\n'), isFalse);
    expect(result.source!.contains('\r'), isFalse);
    expect(result.source!.contains('\t'), isFalse);
  });

  test('accepts today and 1900-01-01 boundary dates and never mutates pdfBytes',
      () {
    final pdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"date":"1900-01-01","category":"  other  "}) >>\n',
    );
    final originalCopy = Uint8List.fromList(pdf);

    final result = parseIncomingMetadata(pdfBytes: pdf, nowMs: nowNov26);

    expect(pdf, equals(originalCopy));
    expect(result, isNotNull);
    expect(
      result!.documentDateMs,
      DateTime(1900, 1, 1).millisecondsSinceEpoch,
    );
    expect(result.category, 'other');

    final todayPdf = _asciiBytes(
      '%PDF-1.4\n<< /Keywords (siloed:v1 {"date":"2026-11-26"}) >>\n',
    );
    final todayRes = parseIncomingMetadata(pdfBytes: todayPdf, nowMs: nowNov26);
    expect(todayRes, isNotNull);
    expect(
      todayRes!.documentDateMs,
      DateTime(2026, 11, 26).millisecondsSinceEpoch,
    );
  });
}
