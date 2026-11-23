import 'dart:convert';
import 'dart:typed_data';

import 'package:dockeeper/features/import/mime_sniffer.dart';
import 'package:flutter_test/flutter_test.dart';

Uint8List _bytes(List<int> head, {int total = 64}) {
  final out = Uint8List(total);
  out.setRange(0, head.length, head);
  return out;
}

/// An ISO-BMFF file type box: size, `ftyp`, major brand, minor version,
/// then the compatible brands.
Uint8List _ftyp(String major, List<String> compatible) {
  final size = 16 + 4 * compatible.length;
  final out = Uint8List(size + 32);
  ByteData.sublistView(out).setUint32(0, size, Endian.big);
  out.setRange(4, 8, ascii.encode('ftyp'));
  out.setRange(8, 12, ascii.encode(major));
  var at = 16;
  for (final c in compatible) {
    out.setRange(at, at + 4, ascii.encode(c));
    at += 4;
  }
  return out;
}

void main() {
  test('JPEG by its first bytes', () {
    expect(sniffMime(_bytes([0xFF, 0xD8, 0xFF, 0xE0])), 'image/jpeg');
  });

  test('PNG by its signature', () {
    expect(
      sniffMime(_bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])),
      'image/png',
    );
  });

  test('PNG signature that stops early is not a PNG', () {
    expect(sniffMime(_bytes([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A])),
        'application/octet-stream');
  });

  test('PDF marker at the start and inside the first 1024 bytes', () {
    expect(sniffMime(Uint8List.fromList(ascii.encode('%PDF-1.7\n'))),
        'application/pdf');
    final late = Uint8List(2000);
    late.setRange(1019, 1024, ascii.encode('%PDF-'));
    expect(sniffMime(late), 'application/pdf');
  });

  test('PDF marker after the first 1024 bytes is not found', () {
    final tooLate = Uint8List(2000);
    tooLate.setRange(1020, 1025, ascii.encode('%PDF-'));
    expect(sniffMime(tooLate), 'application/octet-stream');
  });

  test('HEIC and HEIF brands, as major or compatible brand', () {
    for (final major in ['heic', 'heix', 'hevc', 'hevx', 'heim', 'heis']) {
      expect(sniffMime(_ftyp(major, const [])), 'image/heic', reason: major);
    }
    expect(sniffMime(_ftyp('mif1', ['heic'])), 'image/heic');
    expect(sniffMime(_ftyp('mif1', const [])), 'image/heic');
    expect(sniffMime(_ftyp('msf1', const [])), 'image/heic');
    expect(sniffMime(_ftyp('isom', ['mif1', 'miaf'])), 'image/heic');
  });

  test('AVIF is stored as another file', () {
    expect(sniffMime(_ftyp('avif', ['mif1', 'miaf'])),
        'application/octet-stream');
    expect(sniffMime(_ftyp('avis', const [])), 'application/octet-stream');
    expect(sniffMime(_ftyp('mif1', ['avif'])), 'application/octet-stream');
  });

  test('an MP4 is another file', () {
    expect(sniffMime(_ftyp('isom', ['iso2', 'mp41'])),
        'application/octet-stream');
  });

  test('empty, short and random bytes are another file', () {
    expect(sniffMime(Uint8List(0)), 'application/octet-stream');
    expect(sniffMime(Uint8List.fromList([1, 2, 3])), 'application/octet-stream');
    expect(sniffMime(Uint8List.fromList(ascii.encode('hello world'))),
        'application/octet-stream');
  });

  test('a JPEG whose name says pdf is a JPEG, a PDF named jpg is a PDF', () {
    // The sniffer takes only bytes: the name cannot matter by construction.
    final jpeg = _bytes([0xFF, 0xD8, 0xFF, 0xDB]);
    final pdf = Uint8List.fromList(ascii.encode('%PDF-1.4 ...'));
    expect(sniffMime(jpeg), 'image/jpeg'); // "photo.pdf"
    expect(sniffMime(pdf), 'application/pdf'); // "scan.jpg"
  });
}
