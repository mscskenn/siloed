import 'dart:math' as math;
import 'dart:typed_data';

import 'package:edge_eval/edge_eval.dart';
import 'package:edge_eval/src/eval.dart';
import 'package:test/test.dart';

/// A segment from p to q, cut short by [gap] (fraction of its length) at both
/// ends, like a real detector that misses the last bit of a paper edge.
Seg edge(List<double> p, List<double> q, {double gap = 0.05}) {
  final dx = q[0] - p[0], dy = q[1] - p[1];
  return Seg(p[0] + gap * dx, p[1] + gap * dy, q[0] - gap * dx, q[1] - gap * dy);
}

double maxCornerDist(List<double> a, List<double> b) {
  var m = 0.0;
  for (var k = 0; k < 4; k++) {
    m = math.max(m, math.sqrt(math.pow(a[2 * k] - b[2 * k], 2) + math.pow(a[2 * k + 1] - b[2 * k + 1], 2)));
  }
  return m;
}

void main() {
  // Map coordinates are the model's output grid: input 512 -> 256 x 256 map.
  const input = 512;
  // A slightly skewed page, TL,TR,BR,BL, in map coordinates.
  const page = <List<double>>[
    [40, 30],
    [220, 36],
    [226, 232],
    [34, 226],
  ];

  List<Seg> borders() => [
        edge(page[0], page[1]),
        edge(page[1], page[2]),
        edge(page[2], page[3]),
        edge(page[3], page[0]),
      ];

  // Noise inside the page: text lines (short horizontals) and a few verticals.
  List<Seg> noise() => [
        for (var k = 0; k < 10; k++) Seg(70.0 + 3 * k, 70.0 + 14 * k, 150.0 + 5 * k, 71.0 + 14 * k),
        Seg(100, 80, 101, 140),
        Seg(170, 90, 171, 200),
        Seg(60, 190, 120, 230 - 25), // a short slanted stroke
      ];

  group('decodeSegments (official pred_lines/pred_squares step 0)', () {
    test('keeps centers with score > thr and length > 20, adds displacements', () {
      const mapW = 8, mapH = 8;
      final vmap = Float32List(mapW * mapH * 4);
      // center (y=2, x=3): start (-10,-1) end (+15,+2) -> length ~25.2 > 20
      var o = (2 * mapW + 3) * 4;
      vmap.setAll(o, [-10, -1, 15, 2]);
      // center (y=5, x=5): short (length 5) -> dropped by the distance rule
      o = (5 * mapW + 5) * 4;
      vmap.setAll(o, [-2, 0, 3, 0]);
      final segs = decodeSegments(
        ptsYX: [2, 3, 5, 5, 2, 3],
        scores: [0.5, 0.9, 0.05],
        vmap: vmap,
        mapW: mapW,
        mapH: mapH,
        scoreThr: 0.10,
      );
      expect(segs, hasLength(1));
      expect([segs[0].x1, segs[0].y1, segs[0].x2, segs[0].y2], [-7, 1, 18, 4]);
    });
  });

  group('segmentsFromRaw (host re-run from the phone dump)', () {
    test('gives the same segments as decodeSegments on the same data', () {
      const mapW = 8, mapH = 8;
      final vmap = Float32List(mapW * mapH * 4);
      vmap.setAll((2 * mapW + 3) * 4, [-10, -1, 15, 2]);
      vmap.setAll((5 * mapW + 5) * 4, [-2, 0, 3, 0]);
      final pts = [2, 3, 5, 5, 2, 3];
      final scores = [0.5, 0.9, 0.05];
      final raw = [
        for (var k = 0; k < 3; k++)
          [pts[2 * k], pts[2 * k + 1], scores[k], ...vmap.sublist((pts[2 * k] * mapW + pts[2 * k + 1]) * 4, (pts[2 * k] * mapW + pts[2 * k + 1]) * 4 + 4)]
      ];
      for (final thr in [0.01, 0.10, 0.6]) {
        final a = decodeSegments(ptsYX: pts, scores: scores, vmap: vmap, mapW: mapW, mapH: mapH, scoreThr: thr);
        final b = segmentsFromRaw(raw, thr);
        expect(b.map((s) => s.toList()).toList(), a.map((s) => s.toList()).toList(), reason: 'thr $thr');
      }
    });
  });

  group('predSquares / detectQuad (quad fit)', () {
    test('four border lines plus noise inside -> outer quad within 1% of diagonal', () {
      const src = 2000.0; // source image 2000 x 2000 px
      final det = detectQuad(
        [...noise(), ...borders()],
        inputSize: input,
        srcW: src,
        srcH: src,
        params: MlsdParams.demo,
        confidenceThreshold: 0.0,
      );
      expect(det.usedFallback, isFalse);
      final want = [for (final p in page) ...[p[0] * 2 / input * src, p[1] * 2 / input * src]];
      final diag = math.sqrt(2) * src;
      expect(maxCornerDist(det.quad, want) / diag, lessThan(0.01), reason: 'got ${det.quad} want $want');
      expect(det.confidence, inInclusiveRange(0.0, 1.0));
    });

    test('same with the utils.py default parameter set', () {
      final det = detectQuad([...noise(), ...borders()],
          inputSize: input, srcW: 512, srcH: 512, params: MlsdParams.utilsDefault, confidenceThreshold: 0.0);
      expect(det.usedFallback, isFalse);
      final want = [for (final p in page) ...[p[0] * 2, p[1] * 2]];
      expect(maxCornerDist(det.quad, want) / (math.sqrt(2) * 512), lessThan(0.01));
    });

    test('order is TL, TR, BR, BL in image coordinates', () {
      final det = detectQuad(borders(),
          inputSize: input, srcW: 512, srcH: 512, params: MlsdParams.demo, confidenceThreshold: 0.0);
      final q = det.quad;
      expect(q[0] < q[2] && q[1] < q[5], isTrue); // TL left of TR, above BR
      expect(q[6] < q[4] && q[7] > q[1], isTrue); // BL left of BR, below TL
    });

    test('no plausible quad (two parallel lines only) -> fallback to full frame', () {
      final det = detectQuad([
        Seg(30, 40, 220, 42),
        Seg(30, 200, 220, 203),
      ], inputSize: input, srcW: 1000, srcH: 800, params: MlsdParams.demo, confidenceThreshold: 0.0);
      expect(det.usedFallback, isTrue);
      expect(det.quad, [0, 0, 1000, 0, 1000, 800, 0, 800]);
      expect(det.confidence, 0.0);
    });

    test('no segments at all -> fallback', () {
      final det = detectQuad(const [],
          inputSize: input, srcW: 10, srcH: 10, params: MlsdParams.demo, confidenceThreshold: 0.0);
      expect(det.usedFallback, isTrue);
    });

    test('confidence below threshold -> fallback, but the candidate is kept for the report', () {
      final det = detectQuad(borders(),
          inputSize: input, srcW: 512, srcH: 512, params: MlsdParams.demo, confidenceThreshold: 1.01);
      expect(det.usedFallback, isTrue);
      expect(det.candidate, isNotNull);
      expect(det.quad, [0, 0, 512, 0, 512, 512, 0, 512]);
    });

    test('border lines with full coverage give high confidence; tiny gaps lower it', () {
      final full = detectQuad([for (var k = 0; k < 4; k++) edge(page[k], page[(k + 1) % 4], gap: 0.0)],
          inputSize: input, srcW: 512, srcH: 512, params: MlsdParams.demo, confidenceThreshold: 0.0);
      final gappy = detectQuad([for (var k = 0; k < 4; k++) edge(page[k], page[(k + 1) % 4], gap: 0.08)],
          inputSize: input, srcW: 512, srcH: 512, params: MlsdParams.demo, confidenceThreshold: 0.0);
      expect(full.confidence, greaterThan(0.95));
      expect(gappy.confidence, lessThan(full.confidence));
    });
  });

  group('scorer geometry', () {
    // 1000 x 1000 image, paper from 100..900.
    const gt = <double>[100, 100, 900, 100, 900, 900, 100, 900];
    final diag = math.sqrt(2) * 1000;

    test('corner error is the worst corner, over cyclic shifts of the order', () {
      final det = <double>[110, 100, 900, 100, 900, 900, 100, 900];
      expect(cornerError(gt, det) * diag, closeTo(10, 1e-9));
      // same quad listed starting at TR: same error
      final shifted = <double>[900, 100, 900, 900, 100, 900, 110, 100];
      expect(cornerError(gt, shifted) * diag, closeTo(10, 1e-9));
    });

    test('a detected quad that contains the paper cuts nothing', () {
      expect(inwardCut(gt, const [50, 50, 950, 50, 950, 950, 50, 950]), 0.0);
    });

    test('a detected quad inside the paper cuts by its distance to the paper corner', () {
      // left edge moved in by 30 px
      final cut = inwardCut(gt, const [130, 100, 900, 100, 900, 900, 130, 900]);
      expect(cut * diag, closeTo(30, 1e-6));
    });

    test('a corner clipped diagonally: the cut is measured at the paper corner', () {
      // detected quad cuts the TL corner: TL replaced by (200,100) -> paper corner (100,100)
      // lies outside; its distance to the line (200,100)-(100,900)... use a simple case:
      final det = <double>[150, 100, 900, 100, 900, 900, 100, 900];
      final want = _distPointSeg(100, 100, 150, 100, 100, 900);
      expect(inwardCut(gt, det) * diag, closeTo(want, 1e-6));
    });

    test('scoreFixture: quad expectations and full-frame expectations', () {
      final ok = scoreFixture(expectFullFrame: false, gt: gt, det: const [110, 95, 905, 100, 900, 905, 95, 900],
          usedFallback: false, diag: diag);
      expect(ok.pass, isTrue);
      final cutting = scoreFixture(
          expectFullFrame: false, gt: gt, det: const [160, 100, 900, 100, 900, 900, 160, 900], usedFallback: false, diag: diag);
      expect(cutting.pass, isFalse); // 60 px = 4.2% inward cut and corner error
      final ff = scoreFixture(
          expectFullFrame: true,
          gt: const [0, 0, 1000, 0, 1000, 1000, 0, 1000],
          det: const [0, 0, 1000, 0, 1000, 1000, 0, 1000],
          usedFallback: true,
          diag: diag);
      expect(ff.pass, isTrue);
      final ffBad = scoreFixture(
          expectFullFrame: true,
          gt: const [0, 0, 1000, 0, 1000, 1000, 0, 1000],
          det: gt,
          usedFallback: false,
          diag: diag);
      expect(ffBad.pass, isFalse);
    });
  });
}

double _distPointSeg(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final t = (((px - ax) * dx + (py - ay) * dy) / (dx * dx + dy * dy)).clamp(0.0, 1.0);
  final cx = ax + t * dx, cy = ay + t * dy;
  return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
}
