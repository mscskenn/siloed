// Test-only scorer for the edge detector fixtures, copied from the Task 1 spike
// (spike/edge_eval/lib/src/score.dart). cornerErrorPx tolerates a cyclic shift of
// the corner order, so it must NOT be used for the strict order test.
import 'dart:math' as math;

/// Worst corner distance in pixels between [gt] and [det] (both
/// x0,y0..x3,y3). The order of the detected corners only matters up to a
/// cyclic shift (the crop is the same quad), so this is the minimum over the
/// 4 cyclic shifts of the worst corner distance.
double cornerErrorPx(List<double> gt, List<double> det) {
  var best = double.infinity;
  for (var s = 0; s < 4; s++) {
    var worst = 0.0;
    for (var k = 0; k < 4; k++) {
      final d = (k + s) % 4;
      final dx = det[2 * d] - gt[2 * k], dy = det[2 * d + 1] - gt[2 * k + 1];
      worst = math.max(worst, math.sqrt(dx * dx + dy * dy));
    }
    best = math.min(best, worst);
  }
  return best;
}

/// [cornerErrorPx] as a fraction of [diag] (default: a 1000 x 1000 frame).
double cornerError(List<double> gt, List<double> det, {double? diag}) =>
    cornerErrorPx(gt, det) / (diag ?? 1000 * math.sqrt2);

bool pointInPolygon(double x, double y, List<double> poly) {
  var inside = false;
  final n = poly.length ~/ 2;
  for (var i = 0, j = n - 1; i < n; j = i++) {
    final xi = poly[2 * i], yi = poly[2 * i + 1], xj = poly[2 * j], yj = poly[2 * j + 1];
    if (((yi > y) != (yj > y)) && (x < (xj - xi) * (y - yi) / (yj - yi) + xi)) inside = !inside;
  }
  return inside;
}

double distPointSeg(double px, double py, double ax, double ay, double bx, double by) {
  final dx = bx - ax, dy = by - ay;
  final l2 = dx * dx + dy * dy;
  final t = l2 == 0 ? 0.0 : (((px - ax) * dx + (py - ay) * dy) / l2).clamp(0.0, 1.0);
  final cx = ax + t * dx, cy = ay + t * dy;
  return math.sqrt((px - cx) * (px - cx) + (py - cy) * (py - cy));
}

double distToOutline(double x, double y, List<double> poly) {
  var m = double.infinity;
  for (var k = 0; k < 4; k++) {
    final a = k, b = (k + 1) % 4;
    m = math.min(m, distPointSeg(x, y, poly[2 * a], poly[2 * a + 1], poly[2 * b], poly[2 * b + 1]));
  }
  return m;
}

/// How far the marked paper reaches outside the detected quad (pixels):
/// the largest distance from a point of the paper outline that lies outside
/// [det] to [det]'s outline. 0 when [det] contains the paper. The paper
/// outline is sampled densely (and includes its corners), so this also works
/// for a non-convex detected quad.
double inwardCutPx(List<double> gt, List<double> det, {int samplesPerEdge = 200}) {
  var worst = 0.0;
  for (var k = 0; k < 4; k++) {
    final ax = gt[2 * k], ay = gt[2 * k + 1], bx = gt[2 * ((k + 1) % 4)], by = gt[2 * ((k + 1) % 4) + 1];
    for (var s = 0; s <= samplesPerEdge; s++) {
      final t = s / samplesPerEdge;
      final x = ax + t * (bx - ax), y = ay + t * (by - ay);
      if (pointInPolygon(x, y, det)) continue;
      worst = math.max(worst, distToOutline(x, y, det));
    }
  }
  return worst;
}

/// [inwardCutPx] as a fraction of [diag] (default: a 1000 x 1000 frame).
double inwardCut(List<double> gt, List<double> det, {double? diag}) =>
    inwardCutPx(gt, det) / (diag ?? 1000 * math.sqrt2);

class FixtureScore {
  FixtureScore(this.cornerErr, this.cut, this.pass);

  /// Fractions of the image diagonal.
  final double cornerErr, cut;
  final bool pass;
}

/// The approved pass bar (test/fixtures/corners.json `pass_bar`, Task 1C scope):
///  * expect quad: every corner within [tol] of the diagonal AND the detected
///    quad does not cut inside the paper by more than [tol];
///  * expect full_frame: the result is the full-frame fallback, or every
///    corner is within [tol].
FixtureScore scoreFixture({
  required bool expectFullFrame,
  required List<double> gt,
  required List<double> det,
  required bool usedFallback,
  required double diag,
  double tol = 0.03,
}) {
  final err = cornerErrorPx(gt, det) / diag;
  final cut = inwardCutPx(gt, det) / diag;
  final pass = expectFullFrame ? (usedFallback || err <= tol) : (err <= tol && cut <= tol);
  return FixtureScore(err, cut, pass);
}
