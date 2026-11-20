// u2netp saliency mask -> document quad (Task 1C round 2). Pure Dart.
//
// Global rules (the same for every image, never per fixture):
//  * foreground = mask value >= 128 (the rembg mask is min-max normalised
//    to 0..255, so this is "at least half way between the image's lowest and
//    highest saliency");
//  * main region = the largest 4-connected foreground region; regions under
//    1% of the mask are ignored;
//  * quad = convex hull of that region (pixel-corner coordinates), reduced to
//    4 sides by repeatedly dropping the hull side whose removal (extending its
//    two neighbours until they meet) adds the least area. For a sheet with a
//    cut or hidden corner this gives the point where the two long edges meet,
//    which is the corners.json convention;
//  * confidence = region area / quad area (1.0 = the quad matches the mask);
//  * "paper fills the photo": the main region touches all four mask borders
//    -> full frame.
import 'dart:math' as math;
import 'dart:typed_data';

import 'detect.dart';

class MaskQuad {
  MaskQuad(this.quad, this.confidence, this.area, this.touchesAllBorders);

  /// x0,y0..x3,y3, TL,TR,BR,BL, in mask pixel-corner coordinates (0..w, 0..h).
  final List<double>? quad;
  final double confidence;
  final int area;
  final bool touchesAllBorders;
}

/// rembg u2netp: pred = (pred - min) / (max - min); (pred * 255).astype(uint8).
Uint8List normaliseMask(Float32List pred) {
  var mi = double.infinity, ma = -double.infinity;
  for (final v in pred) {
    if (v < mi) mi = v;
    if (v > ma) ma = v;
  }
  final out = Uint8List(pred.length);
  final range = ma - mi;
  if (range <= 0 || !range.isFinite) return out;
  for (var i = 0; i < pred.length; i++) {
    // float32 arithmetic in numpy; double here. Truncation like astype(uint8).
    out[i] = ((pred[i] - mi) / range * 255).floor().clamp(0, 255);
  }
  return out;
}

double _cross(double ox, double oy, double ax, double ay, double bx, double by) =>
    (ax - ox) * (by - oy) - (ay - oy) * (bx - ox);

double polygonArea(List<double> p) {
  var a = 0.0;
  final k = p.length ~/ 2;
  for (var i = 0; i < k; i++) {
    final j = (i + 1) % k;
    a += p[2 * i] * p[2 * j + 1] - p[2 * j] * p[2 * i + 1];
  }
  return a / 2;
}

MaskQuad maskToQuad(Uint8List mask, int w, int h, {int threshold = 128, double minAreaFraction = 0.01}) {
  // 1. largest 4-connected foreground region
  final label = Int32List(w * h);
  final queue = Int32List(w * h);
  var best = 0, bestLabel = 0, next = 0;
  for (var start = 0; start < w * h; start++) {
    if (mask[start] < threshold || label[start] != 0) continue;
    next++;
    var head = 0, tail = 0, count = 0;
    queue[tail++] = start;
    label[start] = next;
    while (head < tail) {
      final p = queue[head++];
      count++;
      final x = p % w, y = p ~/ w;
      void visit(int q) {
        if (mask[q] >= threshold && label[q] == 0) {
          label[q] = next;
          queue[tail++] = q;
        }
      }

      if (x > 0) visit(p - 1);
      if (x < w - 1) visit(p + 1);
      if (y > 0) visit(p - w);
      if (y < h - 1) visit(p + w);
    }
    if (count > best) {
      best = count;
      bestLabel = next;
    }
  }
  if (best == 0 || best < minAreaFraction * w * h) return MaskQuad(null, 0.0, best, false);

  // 2. row extremes -> pixel-corner points; border contact
  final pts = <List<double>>[];
  var minX = w, maxX = -1, minY = h, maxY = -1;
  for (var y = 0; y < h; y++) {
    var l = -1, r = -1;
    for (var x = 0; x < w; x++) {
      if (label[y * w + x] == bestLabel) {
        if (l < 0) l = x;
        r = x;
      }
    }
    if (l < 0) continue;
    minX = math.min(minX, l);
    maxX = math.max(maxX, r);
    minY = math.min(minY, y);
    maxY = math.max(maxY, y);
    pts
      ..add([l.toDouble(), y.toDouble()])
      ..add([l.toDouble(), y + 1.0])
      ..add([r + 1.0, y.toDouble()])
      ..add([r + 1.0, y + 1.0]);
  }
  final touchesAll = minX == 0 && minY == 0 && maxX == w - 1 && maxY == h - 1;

  // 3. convex hull (monotone chain, collinear points dropped)
  pts.sort((a, b) => a[0] != b[0] ? a[0].compareTo(b[0]) : a[1].compareTo(b[1]));
  final hull = <List<double>>[];
  for (final pass in [0, 1]) {
    final start = hull.length;
    final seq = pass == 0 ? pts : pts.reversed;
    for (final p in seq) {
      while (hull.length >= start + 2 &&
          _cross(hull[hull.length - 2][0], hull[hull.length - 2][1], hull.last[0], hull.last[1], p[0], p[1]) <= 0) {
        hull.removeLast();
      }
      hull.add(p);
    }
    hull.removeLast();
  }
  if (hull.length < 4) return MaskQuad(null, 0.0, best, touchesAll);

  // 4. drop the cheapest side until 4 remain
  var poly = [for (final p in hull) [p[0], p[1]]];
  while (poly.length > 4) {
    final k = poly.length;
    var bestCost = double.infinity;
    var bestI = -1;
    List<double>? bestP;
    for (var i = 0; i < k; i++) {
      final a = poly[(i - 1 + k) % k], b = poly[i], c = poly[(i + 1) % k], d = poly[(i + 2) % k];
      // line a->b extended past b, line d->c extended past c
      final d1x = b[0] - a[0], d1y = b[1] - a[1];
      final d2x = c[0] - d[0], d2y = c[1] - d[1];
      final den = d1x * d2y - d1y * d2x;
      if (den.abs() < 1e-12) continue;
      final t = ((c[0] - b[0]) * d2y - (c[1] - b[1]) * d2x) / den;
      final s = ((c[0] - b[0]) * d1y - (c[1] - b[1]) * d1x) / den;
      if (t < 0 || s < 0) continue;
      final px = b[0] + t * d1x, py = b[1] + t * d1y;
      final cost = _cross(b[0], b[1], px, py, c[0], c[1]).abs() / 2;
      if (cost < bestCost) {
        bestCost = cost;
        bestI = i;
        bestP = [px, py];
      }
    }
    if (bestI < 0) return MaskQuad(null, 0.0, best, touchesAll);
    final j = (bestI + 1) % k;
    poly[bestI] = bestP!;
    poly.removeAt(j);
  }

  // 5. order TL,TR,BR,BL: clockwise on screen (positive shoelace with y down),
  // starting at the corner with the smallest x + y.
  var flat = [for (final p in poly) ...p];
  if (polygonArea(flat) < 0) {
    poly = poly.reversed.toList();
  }
  var first = 0;
  for (var i = 1; i < 4; i++) {
    if (poly[i][0] + poly[i][1] < poly[first][0] + poly[first][1]) first = i;
  }
  flat = [for (var i = 0; i < 4; i++) ...poly[(first + i) % 4]];
  final qa = polygonArea(flat).abs();
  final conf = qa <= 0 ? 0.0 : (best / qa).clamp(0.0, 1.0).toDouble();
  return MaskQuad(flat, conf, best, touchesAll);
}

/// Mask -> Detection in source pixels, with the global full-frame rules.
Detection detectFromMask(
  Uint8List mask,
  int w,
  int h, {
  required double srcW,
  required double srcH,
  required double confidenceThreshold,
}) {
  final r = maskToQuad(mask, w, h);
  if (r.quad == null) {
    return Detection(
        quad: fullFrame(srcW, srcH),
        confidence: 0.0,
        usedFallback: true,
        candidate: null,
        candidateScore: null,
        squareCount: 0,
        mergedCount: r.area);
  }
  final q = <double>[
    for (var k = 0; k < 4; k++) ...[r.quad![2 * k] / w * srcW, r.quad![2 * k + 1] / h * srcH]
  ];
  final fallback = r.touchesAllBorders || r.confidence < confidenceThreshold;
  return Detection(
      quad: fallback ? fullFrame(srcW, srcH) : q,
      confidence: r.confidence,
      usedFallback: fallback,
      candidate: q,
      candidateScore: r.touchesAllBorders ? 1.0 : 0.0, // 1.0 = full frame by the border rule
      squareCount: 1,
      mergedCount: r.area);
}
