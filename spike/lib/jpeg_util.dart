import 'dart:typed_data';

class JpegInfo {
  JpegInfo(this.sof, this.width, this.height, this.components);
  final String sof; // SOF0 / SOF1 / SOF2
  final int width;
  final int height;

  /// One entry per component: (id, h, v).
  final List<(int, int, int)> components;

  bool get all444 => components.every((c) => c.$2 == 1 && c.$3 == 1);

  @override
  String toString() => '$sof ${width}x$height components='
      '${components.map((c) => "id${c.$1}:${c.$2}x${c.$3}").join(" ")}';
}

/// Parses the first SOF0/SOF1/SOF2 marker of a JPEG. Throws if none.
JpegInfo parseJpegSof(Uint8List b) {
  if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) {
    throw const FormatException('not a JPEG (no SOI)');
  }
  var i = 2;
  while (i + 4 <= b.length) {
    if (b[i] != 0xFF) {
      i++;
      continue;
    }
    final m = b[i + 1];
    if (m == 0xFF) {
      i++;
      continue;
    }
    if (m == 0xD8 || m == 0x01 || (m >= 0xD0 && m <= 0xD7)) {
      i += 2;
      continue;
    }
    final len = (b[i + 2] << 8) | b[i + 3];
    if (m == 0xC0 || m == 0xC1 || m == 0xC2) {
      final h = (b[i + 5] << 8) | b[i + 6];
      final w = (b[i + 7] << 8) | b[i + 8];
      final n = b[i + 9];
      final comps = <(int, int, int)>[];
      for (var c = 0; c < n; c++) {
        final o = i + 10 + c * 3;
        comps.add((b[o], b[o + 1] >> 4, b[o + 1] & 0x0F));
      }
      return JpegInfo('SOF${m - 0xC0}', w, h, comps);
    }
    if (m == 0xDA) break; // start of scan, no SOF found before it
    i += 2 + len;
  }
  throw const FormatException('no SOF marker found');
}

/// Inserts a minimal EXIF APP1 segment with Orientation = [orientation]
/// right after the SOI of [jpeg]. Big-endian TIFF.
Uint8List withExifOrientation(Uint8List jpeg, int orientation) {
  final tiff = <int>[
    0x4D, 0x4D, 0x00, 0x2A, 0x00, 0x00, 0x00, 0x08, // header, IFD0 at 8
    0x00, 0x01, // 1 entry
    0x01, 0x12, 0x00, 0x03, 0x00, 0x00, 0x00, 0x01, // tag 0x0112, SHORT, count 1
    0x00, orientation, 0x00, 0x00, // value (left-justified)
    0x00, 0x00, 0x00, 0x00, // next IFD = none
  ];
  final payload = <int>[0x45, 0x78, 0x69, 0x66, 0x00, 0x00, ...tiff];
  final len = payload.length + 2;
  final seg = <int>[0xFF, 0xE1, len >> 8, len & 0xFF, ...payload];
  return Uint8List.fromList([0xFF, 0xD8, ...seg, ...jpeg.sublist(2)]);
}
