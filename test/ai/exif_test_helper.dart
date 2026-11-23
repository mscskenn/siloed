// Shared test helpers: synthetic EXIF orientation for JPEG bytes.
import 'dart:typed_data';

/// True when the JPEG has an APP1 (EXIF) segment before the scan data.
bool hasApp1(Uint8List jpg) {
  var i = 2;
  while (i + 4 < jpg.length) {
    if (jpg[i] != 0xFF) return false;
    final marker = jpg[i + 1];
    if (marker == 0xDA) return false;
    if (marker == 0xE1) return true;
    final len = (jpg[i + 2] << 8) | jpg[i + 3];
    i += 2 + len;
  }
  return false;
}

/// Inserts an EXIF APP1 segment with the given orientation right after SOI.
Uint8List withOrientation(Uint8List jpg, int orientation,
    {bool bigEndian = true}) {
  final tiff = <int>[
    ...(bigEndian ? [0x4D, 0x4D, 0x00, 0x2A] : [0x49, 0x49, 0x2A, 0x00]),
    ...(bigEndian ? [0, 0, 0, 8] : [8, 0, 0, 0]),
    ...(bigEndian ? [0, 1] : [1, 0]), // one IFD entry
    ...(bigEndian ? [0x01, 0x12] : [0x12, 0x01]), // tag Orientation
    ...(bigEndian ? [0, 3] : [3, 0]), // type SHORT
    ...(bigEndian ? [0, 0, 0, 1] : [1, 0, 0, 0]), // count
    ...(bigEndian ? [0, orientation, 0, 0] : [orientation, 0, 0, 0]),
    0, 0, 0, 0, // next IFD
  ];
  final body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff];
  final len = body.length + 2;
  return Uint8List.fromList([
    0xFF, 0xD8,
    0xFF, 0xE1, len >> 8, len & 255, ...body,
    ...jpg.sublist(2),
  ]);
}
