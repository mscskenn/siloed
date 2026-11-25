// Task 18d-2 ruling 9: CleanupEngine.clean(quarterTurns:). Synthetic images only.
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'cleanup_engine_test.dart'
    show Img, decode, encodeMat, make, sofSampling;
import 'exif_test_helper.dart';

// Quadrant colours (B, G, R): TL red, TR green, BR blue, BL yellow.
const _red = [0, 0, 255], _green = [0, 255, 0], _blue = [255, 0, 0], _yellow = [0, 255, 255];

Img _quadrants(int w, int h) => make(w, h, (x, y) {
      final right = x >= w ~/ 2, bottom = y >= h ~/ 2;
      return switch ((right, bottom)) {
        (false, false) => _red,
        (true, false) => _green,
        (true, true) => _blue,
        (false, true) => _yellow,
      };
    });

/// Colour name at the centre of each quadrant: TL, TR, BR, BL.
List<String> _centres(Img i) {
  String name(int x, int y) {
    final c = [i.b(x, y), i.g(x, y), i.r(x, y)];
    for (final e in {'red': _red, 'green': _green, 'blue': _blue, 'yellow': _yellow}.entries) {
      var ok = true;
      for (var k = 0; k < 3; k++) {
        if ((c[k] - e.value[k]).abs() > 40) ok = false;
      }
      if (ok) return e.key;
    }
    return 'other$c';
  }

  return [
    name(i.w ~/ 4, i.h ~/ 4),
    name(3 * i.w ~/ 4, i.h ~/ 4),
    name(3 * i.w ~/ 4, 3 * i.h ~/ 4),
    name(i.w ~/ 4, 3 * i.h ~/ 4),
  ];
}

void main() {
  final engine = CleanupEngine();
  const w = 160, h = 100;
  late Uint8List src;
  setUpAll(() => src = encodeMat(_quadrants(w, h), '.png'));
  final full = Corners.fullFrame(w, h);

  test('quarterTurns 0 is byte-identical to a call without it', () async {
    final a = await engine.clean(src, full);
    final b = await engine.clean(src, full, quarterTurns: 0);
    expect(b, a);
  });

  test('turns 1, 2, 3 put each quadrant where a clockwise turn puts it',
      () async {
    final expected = {
      0: ['red', 'green', 'blue', 'yellow'],
      1: ['yellow', 'red', 'green', 'blue'],
      2: ['blue', 'yellow', 'red', 'green'],
      3: ['green', 'blue', 'yellow', 'red'],
    };
    for (final q in [0, 1, 2, 3]) {
      final out = decode(await engine.clean(src, full, quarterTurns: q));
      expect(out.w, q.isOdd ? h : w, reason: 'q=$q');
      expect(out.h, q.isOdd ? w : h, reason: 'q=$q');
      expect(_centres(out), expected[q], reason: 'q=$q');
    }
  });

  test('a JPEG with EXIF 6 and one turn gives the same picture as EXIF 3',
      () async {
    final jpg = encodeMat(_quadrants(w, h), '.jpg');
    final a = await engine.clean(withOrientation(jpg, 6), full, quarterTurns: 1);
    final b = await engine.clean(withOrientation(jpg, 3), full);
    expect(a, b);
    final c = await engine.clean(withOrientation(jpg, 1), full, quarterTurns: 1);
    final d = await engine.clean(withOrientation(jpg, 6), full);
    expect(c, d);
  });

  test('the source bytes are unchanged and the output is a plain 4:4:4 JPEG',
      () async {
    final copy = Uint8List.fromList(src);
    final out = await engine.clean(src, full, quarterTurns: 3);
    expect(src, copy);
    expect(out.sublist(0, 2), [0xFF, 0xD8]);
    expect(hasApp1(out), isFalse);
    expect(sofSampling(out), [(1, 1), (1, 1), (1, 1)]);
    final m = cv.imdecode(out, cv.IMREAD_COLOR);
    expect(m.isEmpty, isFalse);
    m.dispose();
  });

  test('the turn does not change the pixel values, only where they are',
      () async {
    final a = decode(await engine.clean(src, full));
    final b = decode(await engine.clean(src, full, quarterTurns: 2));
    // 180 degrees: pixel (x, y) moves to (w-1-x, h-1-y), no interpolation.
    var worst = 0;
    for (final (x, y) in [(3, 4), (80, 50), (150, 90), (10, 70)]) {
      for (var k = 0; k < 3; k++) {
        final va = [a.b(x, y), a.g(x, y), a.r(x, y)][k];
        final vb = [b.b(w - 1 - x, h - 1 - y), b.g(w - 1 - x, h - 1 - y), b.r(w - 1 - x, h - 1 - y)][k];
        if ((va - vb).abs() > worst) worst = (va - vb).abs();
      }
    }
    expect(worst, lessThan(3));
  });

  test('a quarterTurns outside 0..3 is an ArgumentError', () async {
    for (final q in [4, -1, 7]) {
      await expectLater(engine.clean(src, full, quarterTurns: q),
          throwsArgumentError);
    }
  });
}
