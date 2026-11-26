import 'dart:typed_data';

const String mimeJpeg = 'image/jpeg';
const String mimePng = 'image/png';
const String mimeHeic = 'image/heic';
const String mimePdf = 'application/pdf';
const String mimeDocx =
    'application/vnd.openxmlformats-officedocument.wordprocessingml.document';
const String mimeDoc = 'application/msword';
const String mimeOther = 'application/octet-stream';

/// How many leading bytes [sniffMime] looks at.
const int sniffLength = 1024;

const Set<String> _heicBrands = {
  'heic', 'heix', 'hevc', 'hevx', 'heim', 'heis', 'mif1', 'msf1', //
};
const Set<String> _avifBrands = {'avif', 'avis'};

/// The type of a file from its first bytes; [fileName] is only consulted after
/// image/PDF magic checks, to distinguish `.docx` (ZIP) and `.doc` (OLE2) from
/// generic binary files so exports preserve the Word extension. Anything else
/// (AVIF included) is [mimeOther].
String sniffMime(Uint8List b, {String? fileName}) {
  if (_starts(b, const [0xFF, 0xD8, 0xFF])) return mimeJpeg;
  if (_starts(b, const [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])) {
    return mimePng;
  }
  if (_hasPdfMarker(b)) return mimePdf;
  if (_isHeic(b)) return mimeHeic;
  final lower = fileName?.toLowerCase();
  if (lower != null) {
    if (lower.endsWith('.docx') &&
        _starts(b, const [0x50, 0x4B, 0x03, 0x04])) {
      return mimeDocx;
    }
    if (lower.endsWith('.doc') &&
        _starts(b, const [0xD0, 0xCF, 0x11, 0xE0, 0xA1, 0xB1, 0x1A, 0xE1])) {
      return mimeDoc;
    }
  }
  return mimeOther;
}

bool _starts(Uint8List b, List<int> prefix) {
  if (b.length < prefix.length) return false;
  for (var i = 0; i < prefix.length; i++) {
    if (b[i] != prefix[i]) return false;
  }
  return true;
}

bool _hasPdfMarker(Uint8List b) {
  const marker = [0x25, 0x50, 0x44, 0x46, 0x2D]; // %PDF-
  final end = (b.length < sniffLength ? b.length : sniffLength) - marker.length;
  for (var i = 0; i <= end; i++) {
    var ok = true;
    for (var j = 0; j < marker.length; j++) {
      if (b[i + j] != marker[j]) {
        ok = false;
        break;
      }
    }
    if (ok) return true;
  }
  return false;
}

String _ascii4(Uint8List b, int at) => String.fromCharCodes(b, at, at + 4);

bool _isHeic(Uint8List b) {
  if (b.length < 12 || _ascii4(b, 4) != 'ftyp') return false;
  final boxSize = ByteData.sublistView(b).getUint32(0, Endian.big);
  var end = boxSize < 16 ? 16 : boxSize;
  if (end > b.length) end = b.length;
  if (end > sniffLength) end = sniffLength;
  // Major brand at 8, minor version at 12, compatible brands from 16.
  final brands = <String>[_ascii4(b, 8)];
  for (var at = 16; at + 4 <= end; at += 4) {
    brands.add(_ascii4(b, at));
  }
  if (brands.any(_avifBrands.contains)) return false;
  return brands.any(_heicBrands.contains);
}
