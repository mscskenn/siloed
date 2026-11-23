import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dockeeper/ai/docaligner_post.dart';
import 'package:flutter_test/flutter_test.dart';

/// 4-channel heatmap [4, hh, hw] with one Gaussian blob per channel at the
/// given heatmap coordinates (pixel centers), peak [peak].
Float32List blobs(int hh, int hw, List<List<double>> centers, {double sigma = 2.0, double peak = 1.0}) {
  final out = Float32List(4 * hh * hw);
  for (var c = 0; c < 4; c++) {
    if (c >= centers.length) continue;
    for (var y = 0; y < hh; y++) {
      for (var x = 0; x < hw; x++) {
        final dx = x - centers[c][0], dy = y - centers[c][1];
        out[c * hh * hw + y * hw + x] = peak * math.exp(-(dx * dx + dy * dy) / (2 * sigma * sigma));
      }
    }
  }
  return out;
}

/// Where heatmap pixel center u lands in a source of size [src] (OpenCV
/// pixel-center convention for resize).
double toSrc(double u, int heat, int src) => (u + 0.5) * src / heat - 0.5;

void main() {
  group('otsuThreshold (cv2 THRESH_OTSU on uint8)', () {
    test('bimodal histogram -> threshold between the modes', () {
      final h = List<int>.filled(256, 0);
      h[20] = 100;
      h[200] = 50;
      final t = otsuThreshold(h);
      expect(t, greaterThanOrEqualTo(20));
      expect(t, lessThan(200));
    });
    test('all pixels in one bin -> 0', () {
      final h = List<int>.filled(256, 0);
      h[0] = 1000;
      expect(otsuThreshold(h), 0);
    });
  });

  group('outer contour polygon (findContours RETR_EXTERNAL + cv2.moments)', () {
    test('filled 10x10 block: area 81 (pixel-center polygon), centroid at its middle', () {
      const w = 40, h = 40;
      final m = Uint8List(w * h);
      for (var y = 20; y < 30; y++) {
        for (var x = 10; x < 20; x++) {
          m[y * w + x] = 255;
        }
      }
      final blobsFound = contourBlobs(m, w, h);
      expect(blobsFound, hasLength(1));
      expect(blobsFound[0].area, closeTo(81, 1e-9));
      expect(blobsFound[0].cx, closeTo(14.5, 1e-3));
      expect(blobsFound[0].cy, closeTo(24.5, 1e-3));
    });
    test('single pixel is not a polygon (dropped like drop_empty / shape[0] > 1)', () {
      const w = 10, h = 10;
      final m = Uint8List(w * h)..[55] = 255;
      expect(contourBlobs(m, w, h), isEmpty);
    });
    test('two blobs are traced separately; 8-connected diagonal pixels join', () {
      const w = 30, h = 30;
      final m = Uint8List(w * h);
      for (var y = 2; y < 6; y++) {
        for (var x = 2; x < 6; x++) {
          m[y * w + x] = 255;
        }
      }
      for (var y = 15; y < 25; y++) {
        for (var x = 15; x < 25; x++) {
          m[y * w + x] = 255;
        }
      }
      m[6 * w + 6] = 255; // touches the first block diagonally
      final b = contourBlobs(m, w, h)..sort((p, q) => p.area.compareTo(q.area));
      expect(b, hasLength(2));
      expect(b[1].area, closeTo(81, 1e-9));
    });
  });

  group('heatmapToCorners (DocAligner heatmap_reg postprocess)', () {
    const hh = 64, hw = 64, srcW = 3000, srcH = 4000;
    final centers = [
      [8.0, 10.0],
      [55.0, 9.0],
      [52.0, 56.0],
      [10.0, 54.0],
    ];

    test('4 blobs -> 4 corners in source pixels within 1% of the diagonal, in channel order', () {
      final r = heatmapToCorners(blobs(hh, hw, centers), hh, hw, srcW, srcH);
      expect(r.points, hasLength(4));
      final diag = math.sqrt(srcW * srcW + srcH * srcH.toDouble());
      for (var c = 0; c < 4; c++) {
        final want = [toSrc(centers[c][0], hw, srcW), toSrc(centers[c][1], hh, srcH)];
        final p = r.points[c]!;
        final d = math.sqrt(math.pow(p[0] - want[0], 2) + math.pow(p[1] - want[1], 2));
        expect(d / diag, lessThan(0.01), reason: 'channel $c got $p want $want');
      }
      expect(r.peaks.every((v) => v > 0.99), isTrue);
    });

    test('an empty heatmap -> no corners', () {
      final r = heatmapToCorners(Float32List(4 * hh * hw), hh, hw, srcW, srcH);
      expect(r.points.every((p) => p == null), isTrue);
      expect(r.peaks, everyElement(0.0));
    });

    test('blobs below the 0.3 heatmap threshold are ignored', () {
      final r = heatmapToCorners(blobs(hh, hw, centers, peak: 0.29), hh, hw, srcW, srcH);
      expect(r.points.every((p) => p == null), isTrue);
    });

    test('one channel missing -> that channel gives no corner, the others do', () {
      final r = heatmapToCorners(blobs(hh, hw, centers.sublist(0, 3)), hh, hw, srcW, srcH);
      expect(r.points.where((p) => p != null), hasLength(3));
      expect(r.points[3], isNull);
    });

    test('STRICT channel order: channels 0..3 come back as TL, TR, BR, BL with no rotation or reorder', () {
      // Four distinct, well separated positions: a rotated or swapped result
      // puts a point in the wrong corner and fails by far more than 1%.
      final r = heatmapToCorners(blobs(hh, hw, centers), hh, hw, srcW, srcH);
      final diag = math.sqrt(srcW * srcW + srcH * srcH.toDouble());
      for (var c = 0; c < 4; c++) {
        final p = r.points[c]!;
        for (var other = 0; other < 4; other++) {
          final want = [toSrc(centers[other][0], hw, srcW), toSrc(centers[other][1], hh, srcH)];
          final d = math.sqrt(math.pow(p[0] - want[0], 2) + math.pow(p[1] - want[1], 2)) / diag;
          if (other == c) {
            expect(d, lessThan(0.01), reason: 'channel $c must sit at its own position');
          } else {
            expect(d, greaterThan(0.2), reason: 'channel $c must not sit at position $other');
          }
        }
      }
      // TL is left of TR, top above bottom, so the order is a clockwise quad.
      expect(r.points[0]![0], lessThan(r.points[1]![0]));
      expect(r.points[0]![1], lessThan(r.points[3]![1]));
      expect(r.points[2]![0], greaterThan(r.points[3]![0]));
      expect(r.points[2]![1], greaterThan(r.points[1]![1]));
    });
  });
}
