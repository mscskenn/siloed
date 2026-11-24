// Task 18d-2 ruling 13: the turn-aware frame helpers of CapturedPhoto.
import 'dart:ui' show Size;

import 'package:dockeeper/features/capture/captured_photo.dart';
import 'package:flutter_test/flutter_test.dart';

import 'capture_fakes.dart';

void main() {
  // Stored 160x120; EXIF 1 and 6 both used below.
  const stored = [10.0, 12.0, 150.0, 14.0, 148.0, 110.0, 12.0, 108.0];

  test('displaySizeFor and fullFrameFor swap the sides for an odd turn', () async {
    final p = await CapturedPhoto.open(jpegOf(160, 120));
    expect(p.displaySizeFor(0), const Size(160, 120));
    expect(p.displaySizeFor(1), const Size(120, 160));
    expect(p.displaySizeFor(2), const Size(160, 120));
    expect(p.displaySizeFor(3), const Size(120, 160));
    expect(p.fullFrameFor(1), [0, 0, 120, 0, 120, 160, 0, 160]);
    expect(p.fullFrameFor(0), p.fullFrameUpright);
    expect(p.displaySizeFor(0), p.displaySize);
  });

  test('one clockwise turn: shown TL is the stored BL turned', () async {
    final p = await CapturedPhoto.open(jpegOf(160, 120));
    final shown = p.storedToShown(stored, 1);
    // (x, y) of the stored frame -> (120 - y, x) in the turned frame, and the
    // corners are named again as seen: shown TL is the stored BL.
    expect(shown, [12, 12, 108, 10, 106, 150, 10, 148]);
  });

  for (final o in [1, 3, 6, 8, 2, 5]) {
    test('shown <-> stored round trip for orientation $o and every turn', () async {
      final bytes = o == 1 ? jpegOf(160, 120) : jpegOf(160, 120, orientation: o);
      final p = await CapturedPhoto.open(bytes);
      for (var q = 0; q < 4; q++) {
        final shown = p.storedToShown(stored, q);
        final back = p.shownToStored(shown, q);
        for (var i = 0; i < 8; i++) {
          expect(back[i], closeTo(stored[i], 1e-9), reason: 'o=$o q=$q');
        }
        final n = p.shownToNormalizedStored(shown, q);
        for (var i = 0; i < 8; i++) {
          expect(n[i], closeTo(stored[i] / (i.isEven ? 160 : 120), 1e-9));
        }
        expect(p.shownToStoredCorners(shown, q).xy, back);
      }
    });
  }

  test('rotating by the ruling-13 formula keeps every circle on its paper point', () async {
    final p = await CapturedPhoto.open(jpegOf(160, 120, orientation: 6));
    var q = 0;
    var corners = p.storedToShown(stored, 0);
    for (var tap = 0; tap < 4; tap++) {
      corners = p.storedToShown(p.shownToStored(corners, q), (q + 1) % 4);
      q = (q + 1) % 4;
      final back = p.shownToStored(corners, q);
      for (var i = 0; i < 8; i++) {
        expect(back[i], closeTo(stored[i], 1e-9));
      }
    }
    final start = p.storedToShown(stored, 0);
    for (var i = 0; i < 8; i++) {
      expect(corners[i], closeTo(start[i], 1e-9));
    }
  });

  test('the existing upright helpers are the turn 0 case', () async {
    final p = await CapturedPhoto.open(jpegOf(160, 120, orientation: 6));
    expect(p.storedToShown(stored, 0), p.storedToUpright(stored));
    final up = p.storedToUpright(stored);
    expect(p.shownToStored(up, 0), p.uprightToStored(up));
    expect(p.shownToNormalizedStored(up, 0), p.uprightToNormalizedStored(up));
    expect(p.fullFrameFor(0), p.fullFrameUpright);
  });
}
