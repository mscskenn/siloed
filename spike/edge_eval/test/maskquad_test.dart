import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edge_eval/edge_eval.dart';
import 'package:test/test.dart';

const n = 320;

/// Fills every pixel whose center lies inside [poly] (x0,y0,..) with 255.
Uint8List raster(List<double> poly, {Uint8List? into}) {
  final m = into ?? Uint8List(n * n);
  for (var y = 0; y < n; y++) {
    for (var x = 0; x < n; x++) {
      if (pointInPolygon(x + 0.5, y + 0.5, poly)) m[y * n + x] = 255;
    }
  }
  return m;
}

double worstCorner(List<double> got, List<double> want) => cornerErrorPx(want, got);
final diag = math.sqrt2 * n;

void main() {
  group('maskToQuad (u2netp mask -> quad, mask pixel coordinates)', () {
    test('filled rotated rectangle -> its 4 corners within 1% of the diagonal', () {
      // 12 degree rotation around (160,160), 200 x 250
      final c = math.cos(12 * math.pi / 180), s = math.sin(12 * math.pi / 180);
      final pts = <double>[];
      for (final p in [
        [-100.0, -125.0],
        [100.0, -125.0],
        [100.0, 125.0],
        [-100.0, 125.0]
      ]) {
        pts
          ..add(160 + p[0] * c - p[1] * s)
          ..add(160 + p[0] * s + p[1] * c);
      }
      final r = maskToQuad(raster(pts), n, n);
      expect(r.quad, isNotNull);
      expect(worstCorner(r.quad!, pts) / diag, lessThan(0.01), reason: '${r.quad} vs $pts');
      expect(r.confidence, greaterThan(0.95));
    });

    test('pentagon (rectangle with the top-right corner cut) -> quad where the long edges meet', () {
      final pent = <double>[40, 30, 240, 30, 280, 70, 280, 290, 40, 290];
      final r = maskToQuad(raster(pent), n, n);
      final want = <double>[40, 30, 280, 30, 280, 290, 40, 290];
      expect(r.quad, isNotNull);
      expect(worstCorner(r.quad!, want) / diag, lessThan(0.01), reason: '${r.quad}');
    });

    test('corner order is TL, TR, BR, BL (clockwise on screen, TL first)', () {
      final r = maskToQuad(raster(<double>[60, 40, 270, 50, 260, 300, 50, 280]), n, n);
      final q = r.quad!;
      expect(q[0] < 100 && q[1] < 100, isTrue, reason: '$q');
      expect(q[2] > 200 && q[3] < 100, isTrue, reason: '$q');
      expect(q[4] > 200 && q[5] > 200, isTrue, reason: '$q');
      expect(q[6] < 100 && q[7] > 200, isTrue, reason: '$q');
    });

    test('empty mask -> null', () {
      final r = maskToQuad(Uint8List(n * n), n, n);
      expect(r.quad, isNull);
      expect(r.confidence, 0.0);
    });

    test('mask below the threshold (all 127) -> null', () {
      final r = maskToQuad(Uint8List(n * n)..fillRange(0, n * n, 127), n, n);
      expect(r.quad, isNull);
    });

    test('picks the largest region, ignores a small blob', () {
      final m = raster(<double>[100, 100, 300, 100, 300, 300, 100, 300]);
      raster(<double>[5, 5, 30, 5, 30, 30, 5, 30], into: m);
      final r = maskToQuad(m, n, n);
      expect(worstCorner(r.quad!, <double>[100, 100, 300, 100, 300, 300, 100, 300]) / diag, lessThan(0.01));
      expect(r.touchesAllBorders, isFalse);
    });

    test('a region that touches all four borders is flagged', () {
      final r = maskToQuad(Uint8List(n * n)..fillRange(0, n * n, 255), n, n);
      expect(r.touchesAllBorders, isTrue);
    });

    test('confidence = region area / quad area (an ellipse is about pi/4)', () {
      final m = Uint8List(n * n);
      for (var y = 0; y < n; y++) {
        for (var x = 0; x < n; x++) {
          final dx = (x + 0.5 - 160) / 120, dy = (y + 0.5 - 160) / 90;
          if (dx * dx + dy * dy <= 1) m[y * n + x] = 255;
        }
      }
      final r = maskToQuad(m, n, n);
      expect(r.confidence, closeTo(math.pi / 4, 0.06));
    });
  });

  group('detectFromMask (global rules)', () {
    final rect = raster(<double>[32, 32, 288, 32, 288, 288, 32, 288]);

    test('scales mask coordinates to source pixels', () {
      final d = detectFromMask(rect, n, n, srcW: 3200, srcH: 6400, confidenceThreshold: 0.0);
      expect(d.usedFallback, isFalse);
      expect(worstCorner(d.quad, <double>[320, 640, 2880, 640, 2880, 5760, 320, 5760]), lessThan(0.01 * 7155));
    });

    test('region touching all four borders -> full frame', () {
      final d = detectFromMask(Uint8List(n * n)..fillRange(0, n * n, 255), n, n,
          srcW: 1000, srcH: 800, confidenceThreshold: 0.0);
      expect(d.usedFallback, isTrue);
      expect(d.quad, [0, 0, 1000, 0, 1000, 800, 0, 800]);
    });

    test('confidence below threshold -> full frame, candidate kept', () {
      final d = detectFromMask(rect, n, n, srcW: 320, srcH: 320, confidenceThreshold: 1.01);
      expect(d.usedFallback, isTrue);
      expect(d.candidate, isNotNull);
    });

    test('empty mask -> full frame', () {
      final d = detectFromMask(Uint8List(n * n), n, n, srcW: 10, srcH: 20, confidenceThreshold: 0.0);
      expect(d.usedFallback, isTrue);
      expect(d.quad, [0, 0, 10, 0, 10, 20, 0, 20]);
    });
  });

  group('normaliseMask (rembg: min-max to 0..255)', () {
    test('maps min to 0 and max to 255, truncating like astype(uint8)', () {
      final m = normaliseMask(Float32List.fromList([2.0, 4.0, 3.0, 3.999]));
      expect(m, [0, 255, 127, 254]);
    });
  });
}
