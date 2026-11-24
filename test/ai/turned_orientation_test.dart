// Task 18d-2 ruling 8: turnedOrientation composes an EXIF orientation with
// clockwise quarter turns.
import 'package:dockeeper/ai/exif_orientation.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('one clockwise turn follows the two cycles', () {
    expect([for (final o in [1, 6, 3, 8]) turnedOrientation(o, 1)],
        [6, 3, 8, 1]);
    expect([for (final o in [2, 7, 4, 5]) turnedOrientation(o, 1)],
        [7, 4, 5, 2]);
  });

  test('turn 0 and 4 change nothing; the turn is taken mod 4', () {
    for (var o = 1; o <= 8; o++) {
      expect(turnedOrientation(o, 0), o);
      expect(turnedOrientation(o, 4), o);
      expect(turnedOrientation(o, 5), turnedOrientation(o, 1));
      expect(turnedOrientation(o, -1), turnedOrientation(o, 3));
    }
  });

  test('an orientation outside 1..8 is treated as 1', () {
    for (final o in [0, 9, -3, 255]) {
      expect(turnedOrientation(o, 0), 1);
      expect(turnedOrientation(o, 1), 6);
    }
  });

  test('every orientation and turn equals "shown frame turned clockwise"', () {
    const w = 400.0, h = 300.0;
    final pts = [(0.0, 0.0), (400.0, 0.0), (400.0, 300.0), (0.0, 300.0), (120.0, 70.0), (390.0, 11.0)];
    for (var o = 1; o <= 8; o++) {
      for (var q = 0; q < 4; q++) {
        final t = turnedOrientation(o, q);
        expect(t, inInclusiveRange(1, 8));
        for (final (x, y) in pts) {
          var (u, v) = storedPointToDisplay(x, y, w, h, o);
          var (dw, dh) = displaySize(w, h, o);
          for (var i = 0; i < q; i++) {
            (u, v) = (dh - v, u);
            (dw, dh) = (dh, dw);
          }
          final (tu, tv) = storedPointToDisplay(x, y, w, h, t);
          expect(tu, closeTo(u, 1e-9), reason: 'o=$o q=$q');
          expect(tv, closeTo(v, 1e-9), reason: 'o=$o q=$q');
          expect(displaySize(w, h, t), (dw, dh));
        }
      }
    }
  });

  test('corner conversions round trip under every turned orientation', () {
    const w = 400.0, h = 300.0;
    final xy = [30.0, 20.0, 380.0, 40.0, 370.0, 280.0, 25.0, 270.0];
    for (var o = 1; o <= 8; o++) {
      for (var q = 0; q < 4; q++) {
        final t = turnedOrientation(o, q);
        final shown = cornersStoredToDisplay(xy, w, h, t);
        final back = cornersDisplayToStored(shown, w, h, t);
        for (var i = 0; i < 8; i++) {
          expect(back[i], closeTo(xy[i], 1e-9));
        }
      }
    }
  });
}
