// Task 16: EXIF orientation reader (moved from the cleanup engine), the
// stored-frame <-> upright-frame maps for all 8 orientations, and the header
// size reader.
import 'dart:typed_data';

import 'package:dockeeper/ai/exif_orientation.dart';
import 'package:dockeeper/ai/processing_queue.dart' show isConvexQuadInOrder;
import 'package:flutter_test/flutter_test.dart';

import 'exif_test_helper.dart';

Uint8List _jpegHeader(int w, int h, {int marker = 0xC0, bool withApp0 = true}) {
  return Uint8List.fromList([
    0xFF, 0xD8,
    if (withApp0) ...[0xFF, 0xE0, 0, 6, 1, 2, 3, 4],
    0xFF, marker, 0, 17, 8, h >> 8, h & 255, w >> 8, w & 255, 3,
    1, 0x22, 0, 2, 0x11, 1, 3, 0x11, 1,
    0xFF, 0xDA, 0, 2,
  ]);
}

Uint8List _png(int w, int h) {
  final b = ByteData(33);
  final out = Uint8List(33);
  out.setRange(0, 8, [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]);
  b.setUint32(8, 13);
  out.setRange(12, 16, 'IHDR'.codeUnits);
  b.setUint32(16, w);
  b.setUint32(20, h);
  final bytes = b.buffer.asUint8List();
  out.setRange(16, 24, bytes.sublist(16, 24));
  out.setRange(8, 12, bytes.sublist(8, 12));
  return out;
}

const _w = 400.0, _h = 300.0;

// Where each stored corner (TL, TR, BR, BL) lands in the upright frame, as an
// index into the upright TL, TR, BR, BL.
const _perm = <int, List<int>>{
  1: [0, 1, 2, 3],
  2: [1, 0, 3, 2],
  3: [2, 3, 0, 1],
  4: [3, 2, 1, 0],
  5: [0, 3, 2, 1],
  6: [1, 2, 3, 0],
  7: [2, 1, 0, 3],
  8: [3, 0, 1, 2],
};

// Stored point (100, 50) in the upright frame for each orientation.
const _expectedPoint = <int, (double, double)>{
  1: (100, 50),
  2: (300, 50),
  3: (300, 250),
  4: (100, 250),
  5: (50, 100),
  6: (250, 100),
  7: (250, 300),
  8: (50, 300),
};

void main() {
  group('readExifOrientation', () {
    final base = _jpegHeader(10, 10, withApp0: false);
    test('reads 1 to 8, both byte orders', () {
      for (var o = 1; o <= 8; o++) {
        expect(readExifOrientation(withOrientation(base, o)), o);
        expect(
          readExifOrientation(withOrientation(base, o, bigEndian: false)),
          o,
        );
      }
    });

    test('no EXIF, garbage and non-JPEG give 1', () {
      expect(readExifOrientation(base), 1);
      expect(readExifOrientation(Uint8List(0)), 1);
      expect(readExifOrientation(Uint8List.fromList([1, 2, 3, 4, 5])), 1);
      expect(readExifOrientation(_png(5, 5)), 1);
    });
  });

  group('readImageSize', () {
    test('JPEG baseline and progressive, with an APP0 before the frame', () {
      expect(readImageSize(_jpegHeader(3000, 4000)), (width: 3000, height: 4000));
      expect(
        readImageSize(_jpegHeader(640, 480, marker: 0xC2)),
        (width: 640, height: 480),
      );
      expect(
        readImageSize(withOrientation(_jpegHeader(123, 45), 6)),
        (width: 123, height: 45),
        reason: 'EXIF is ignored: this is the stored frame',
      );
    });

    test('PNG', () {
      expect(readImageSize(_png(800, 600)), (width: 800, height: 600));
    });

    test('anything else is null', () {
      expect(readImageSize(Uint8List(0)), isNull);
      expect(readImageSize(Uint8List.fromList(List.filled(40, 7))), isNull);
      expect(readImageSize(Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xDA])), isNull);
    });
  });

  group('orientation maps', () {
    test('display size swaps for 5 to 8 only', () {
      for (var o = 1; o <= 8; o++) {
        expect(displaySize(_w, _h, o), o >= 5 ? (_h, _w) : (_w, _h), reason: '$o');
      }
    });

    for (var o = 1; o <= 8; o++) {
      test('orientation $o: point, round trip and corner order', () {
        final p = storedPointToDisplay(100, 50, _w, _h, o);
        expect(p, _expectedPoint[o], reason: 'stored (100,50)');
        final back = displayPointToStored(p.$1, p.$2, _w, _h, o);
        expect(back.$1, closeTo(100, 1e-9));
        expect(back.$2, closeTo(50, 1e-9));

        final stored = <double>[40, 30, 360, 20, 350, 280, 30, 270];
        final shown = cornersStoredToDisplay(stored, _w, _h, o);
        final (dw, dh) = displaySize(_w, _h, o);
        // Order is what the user sees: TL, TR, BR, BL, clockwise on screen.
        expect(isConvexQuadInOrder(shown), isTrue, reason: 'shown order');
        for (var i = 0; i < 4; i++) {
          final m = storedPointToDisplay(stored[i * 2], stored[i * 2 + 1], _w, _h, o);
          final at = _perm[o]![i];
          expect(shown[at * 2], closeTo(m.$1, 1e-9), reason: 'corner $i x');
          expect(shown[at * 2 + 1], closeTo(m.$2, 1e-9), reason: 'corner $i y');
        }
        expect(shown[0] < dw / 2 && shown[1] < dh / 2, isTrue, reason: 'TL is top-left');
        expect(shown[2] > dw / 2 && shown[3] < dh / 2, isTrue, reason: 'TR is top-right');

        final again = cornersDisplayToStored(shown, _w, _h, o);
        expect(isConvexQuadInOrder(again), isTrue, reason: 'stored order');
        for (var i = 0; i < 8; i++) {
          expect(again[i], closeTo(stored[i], 1e-9), reason: 'round trip $i');
        }
      });
    }

    test('a quad edited in the upright frame comes back as a valid stored quad', () {
      for (var o = 1; o <= 8; o++) {
        final (dw, dh) = displaySize(_w, _h, o);
        final edited = <double>[dw * .1, dh * .1, dw * .9, dh * .15, dw * .85, dh * .9, dw * .05, dh * .8];
        final stored = cornersDisplayToStored(edited, _w, _h, o);
        expect(isConvexQuadInOrder(stored), isTrue, reason: 'orientation $o');
        for (var i = 0; i < 8; i++) {
          expect(stored[i], greaterThanOrEqualTo(0));
          expect(stored[i], lessThanOrEqualTo(i.isEven ? _w : _h));
        }
      }
    });
  });
}
