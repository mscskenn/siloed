// Port of the box ("square") post-processing of M-LSD to pure Dart.
//
// Source followed line by line: github.com/navervision/mlsd, utils.py,
// functions pred_lines / pred_squares (Copyright 2021-present NAVER Corp.,
// Apache License 2.0). Parameter sets: the demo_MLSD.py argparse defaults
// (MlsdParams.demo) and the pred_squares() keyword defaults
// (MlsdParams.utilsDefault).
//
// Deviations from the Python, all for cases where the Python would crash or
// produce NaN; none changes a normal result:
//  * a Hough cell outside the 513 x 181 accumulator is skipped (numpy would
//    raise IndexError and the whole call would fail);
//  * arccos input is clamped to [-1, 1] (numpy would return NaN);
//  * int32 casts of non-finite or out-of-range intersections give
//    -2147483648, which is what numpy gives on x86/arm64.
import 'dart:math' as math;
import 'dart:typed_data';

/// A line segment (x1, y1) -> (x2, y2).
class Seg {
  const Seg(this.x1, this.y1, this.x2, this.y2);
  final double x1, y1, x2, y2;

  List<double> toList() => [x1, y1, x2, y2];
  static Seg fromList(List<num> v) => Seg(v[0].toDouble(), v[1].toDouble(), v[2].toDouble(), v[3].toDouble());

  @override
  String toString() => 'Seg($x1, $y1, $x2, $y2)';
}

class MlsdParams {
  const MlsdParams({
    required this.name,
    required this.score,
    required this.outsideRatio,
    required this.insideRatio,
    required this.wOverlap,
    required this.wDegree,
    required this.wLength,
    required this.wArea,
    required this.wCenter,
  });
  final String name;
  final double score, outsideRatio, insideRatio, wOverlap, wDegree, wLength, wArea, wCenter;

  /// demo_MLSD.py argparse defaults (what the official demo runs).
  static const demo = MlsdParams(
      name: 'demo',
      score: 0.10,
      outsideRatio: 0.10,
      insideRatio: 0.50,
      wOverlap: 0.0,
      wDegree: 1.14,
      wLength: 0.03,
      wArea: 1.84,
      wCenter: 1.46);

  /// utils.py pred_squares() keyword defaults.
  static const utilsDefault = MlsdParams(
      name: 'utils',
      score: 0.06,
      outsideRatio: 0.28,
      insideRatio: 0.45,
      wOverlap: 0.0,
      wDegree: 1.95,
      wLength: 0.0,
      wArea: 1.86,
      wCenter: 0.14);

  static const all = [demo, utilsDefault];
}

/// Step 0 of pred_squares (same as pred_lines): turn the model's top-K
/// center points and the displacement map into segments, in map coordinates.
///
/// [ptsYX] is the flattened [K, 2] point tensor, (y, x) integers.
/// [vmap] is the [mapH, mapW, 4] displacement map (start dx, dy, end dx, dy).
List<Seg> decodeSegments({
  required List<int> ptsYX,
  required List<double> scores,
  required Float32List vmap,
  required int mapW,
  required int mapH,
  required double scoreThr,
  double distThr = 20.0,
}) {
  final out = <Seg>[];
  for (var k = 0; k < scores.length; k++) {
    final y = ptsYX[2 * k], x = ptsYX[2 * k + 1];
    if (y < 0 || y >= mapH || x < 0 || x >= mapW) continue;
    final o = (y * mapW + x) * 4;
    final sx = vmap[o], sy = vmap[o + 1], ex = vmap[o + 2], ey = vmap[o + 3];
    final distance = math.sqrt((sx - ex) * (sx - ex) + (sy - ey) * (sy - ey));
    if (scores[k] > scoreThr && distance > distThr) {
      out.add(Seg(x + sx, y + sy, x + ex, y + ey));
    }
  }
  return out;
}

class SquareCandidate {
  SquareCandidate(this.corners, this.score, this.overlapRaw);

  /// x0,y0 .. x3,y3 in map coordinates, order 0 TL, 1 TR, 2 BR, 3 BL.
  final List<double> corners;
  final double score;

  /// cover / perimeter before the max-normalisation (0..1): the share of the
  /// quad's outline that is backed by detected segments.
  final double overlapRaw;
}

class SquaresResult {
  SquaresResult(this.merged, this.squares, this.interPoints);
  final List<Seg> merged;

  /// Sorted best first (score descending), as pred_squares returns them.
  final List<SquareCandidate> squares;
  final int interPoints;
}

int _i32(double v) {
  if (!v.isFinite || v >= 2147483648.0 || v < -2147483648.0) return -2147483648;
  return v.truncate();
}

double _deg360(double dy, double dx) {
  var d = math.atan2(dy, dx) * 180 / math.pi;
  if (d < 0.0) d += 360;
  return d;
}

/// Port of pred_squares() after the model call. [segments] in map coordinates
/// (map = input / 2). Corners come back in map coordinates.
///
/// [faithfulCenter]: the Python uses a fixed center (128, 128) for every input
/// size (right for 512, off-center for 320). true = keep that; false = use
/// the map center.
SquaresResult predSquares(List<Seg> segments,
    {required int inputSize, required MlsdParams params, bool faithfulCenter = true}) {
  final n0 = segments.length;
  if (n0 == 0) return SquaresResult(const [], const [], 0);

  // ---- 1. unique lines (Hough-like accumulator) -------------------------
  final theta = List<double>.filled(n0, 0);
  final hd = List<int>.filled(n0, 0), ht = List<int>.filled(n0, 0);
  for (var k = 0; k < n0; k++) {
    final s = segments[k];
    final dx = s.x1 - s.x2, dy = s.y1 - s.y2;
    final a = dy, b = -dx;
    final c = a * s.x1 + b * s.y1;
    final d = (a * 0 + b * 0 - c).abs() / math.sqrt(a * a + b * b + 1e-10);
    var t = math.atan2(dx, dy) * 180 / math.pi;
    if (t < 0.0) t += 180;
    theta[k] = t;
    hd[k] = (d / 1).floor(); // d_quant = 1
    ht[k] = (t / 2).floor(); // theta_quant = 2
  }
  const rows = 512 ~/ 1 + 1, cols = 360 ~/ 2 + 1;
  final acc = Float32List(rows * cols);
  final idx = Int32List(rows * cols)..fillRange(0, rows * cols, -1);
  // np.unique(..., return_index) -> first occurrence and count per cell.
  for (var k = 0; k < n0; k++) {
    if (hd[k] < 0 || hd[k] >= rows || ht[k] < 0 || ht[k] >= cols) continue; // Python: IndexError
    final cell = hd[k] * cols + ht[k];
    if (idx[cell] == -1) idx[cell] = k;
    acc[cell] += 1;
  }
  // 5x5 max-pool (stride 1, 'same'), keep local maxima.
  final sup = Float32List(rows * cols);
  for (var y = 0; y < rows; y++) {
    for (var x = 0; x < cols; x++) {
      final v = acc[y * cols + x];
      if (v == 0) continue;
      var m = v;
      for (var yy = math.max(0, y - 2); yy <= math.min(rows - 1, y + 2); yy++) {
        for (var xx = math.max(0, x - 2); xx <= math.min(cols - 1, x + 2); xx++) {
          final w = acc[yy * cols + xx];
          if (w > m) m = w;
        }
      }
      if (v == m) sup[y * cols + x] = v;
    }
  }
  // top_k(k = len(pts)): values descending, ties by lower flat index first.
  // len(pts) is the model's K; we only need non-zero cells (zeros are skipped),
  // and there are at most n0 <= K of them.
  final peaks = <int>[for (var i = 0; i < rows * cols; i++) if (sup[i] > 0) i];
  peaks.sort((p, q) {
    final c = sup[q].compareTo(sup[p]);
    return c != 0 ? c : p.compareTo(q);
  });

  // Python-style indexing: negative wraps around, too large is out of range.
  int wrapRow(int r) => r < 0 ? r + rows : r;
  int wrapCol(int c) => c < 0 ? c + cols : c;

  final merged = <Seg>[];
  for (final p in peaks) {
    final y = p ~/ cols, x = p % cols;
    final maxIndice = idx[p];
    if (maxIndice == -1 || sup[p] == 0) continue;
    final pts = <List<double>>[];
    for (var yo = -2; yo <= 2; yo++) {
      for (var xo = -2; xo <= 2; xo++) {
        final r = wrapRow(y + yo), c = wrapCol(x + xo);
        if (r < 0 || r >= rows || c < 0 || c >= cols) continue; // (Python would raise)
        final cell = r * cols + c;
        final indice = idx[cell];
        final cnt = acc[cell].toInt();
        if (indice != -1) {
          final s = segments[indice];
          pts
            ..add([s.x1, s.y1])
            ..add([s.x2, s.y2]);
        }
        if (cnt > 1) {
          var checkCnt = 1;
          for (var k = 0; k < n0; k++) {
            if (hd[k] == hd[indice] && ht[k] == ht[indice] && k != indice) {
              final s = segments[k];
              pts
                ..add([s.x1, s.y1])
                ..add([s.x2, s.y2]);
              checkCnt++;
            }
            if (checkCnt == cnt) break;
          }
        }
      }
    }
    // np.sort(axis=0) sorts x and y independently.
    final xs = [for (final q in pts) q[0]]..sort();
    final ys = [for (final q in pts) q[1]]..sort();
    final xMin = xs.first, xMax = xs.last, yMin = ys.first, yMax = ys.last;
    if (theta[maxIndice] >= 90) {
      merged.add(Seg(xMin, yMax, xMax, yMin));
    } else {
      merged.add(Seg(xMin, yMin, xMax, yMax));
    }
  }

  // ---- 2. intersections ---------------------------------------------------
  final n = merged.length;
  final a = List<double>.filled(n, 0), b = List<double>.filled(n, 0), c = List<double>.filled(n, 0);
  final cx = List<double>.filled(n, 0), cy = List<double>.filled(n, 0), len = List<double>.filled(n, 0);
  for (var i = 0; i < n; i++) {
    final s = merged[i];
    final dx = s.x1 - s.x2, dy = s.y1 - s.y2;
    a[i] = dy;
    b[i] = -dx;
    c[i] = a[i] * s.x1 + b[i] * s.y1;
    cx[i] = (s.x1 + s.x2) / 2.0;
    cy[i] = (s.y1 + s.y2) / 2.0;
    len[i] = math.sqrt(dx * dx + dy * dy);
  }
  // inter[i][j] as int32; distances sorted [min, max] to segment i and j.
  final ix = Int32List(n * n), iy = Int32List(n * n);
  for (var i = 0; i < n; i++) {
    for (var j = 0; j < n; j++) {
      final det = a[i] * b[j] - a[j] * b[i];
      final yv = (a[i] * c[j] - a[j] * c[i]) / (det + 1e-10);
      final xv = (c[i] * b[j] - c[j] * b[i]) / (det + 1e-10);
      ix[i * n + j] = _i32(xv);
      iy[i * n + j] = _i32(yv);
    }
  }
  List<double> distsTo(int pt, int seg) {
    final px = ix[pt].toDouble(), py = iy[pt].toDouble();
    final s = merged[seg];
    final d1 = math.sqrt((px - s.x1) * (px - s.x1) + (py - s.y1) * (py - s.y1));
    final d2 = math.sqrt((px - s.x2) * (px - s.x2) + (py - s.y2) * (py - s.y2));
    return d1 <= d2 ? [d1, d2] : [d2, d1];
  }

  // ---- 3. corners -----------------------------------------------------------
  final corners = List.generate(4, (_) => <_Corner>[]);
  var interCount = 0;
  for (var i = 0; i < n; i++) {
    for (var j = i + 1; j < n; j++) {
      final pt = i * n + j;
      final x = ix[pt], y = iy[pt];
      final dA = _deg360(cy[i] - y, cx[i] - x);
      final dB = _deg360(cy[j] - y, cx[j] - x);
      final deg1 = math.min(dA, dB), deg2 = math.max(dA, dB);
      var degDiff = (dA - dB).abs();
      if (degDiff > 180) degDiff = 360 - degDiff;
      final checkDegree = degDiff > 60 && degDiff < 120;
      final s1 = distsTo(pt, i), s2 = distsTo(pt, j);
      final checkDistance = ((s1[1] >= len[i] && s1[0] <= len[i] * params.outsideRatio) ||
              (s1[1] <= len[i] && s1[0] <= len[i] * params.insideRatio)) &&
          ((s2[1] >= len[j] && s2[0] <= len[j] * params.outsideRatio) ||
              (s2[1] <= len[j] && s2[0] <= len[j] * params.insideRatio));
      if (!(checkDegree && checkDistance)) continue;
      int info;
      if ((deg1 >= 0 && deg1 <= 45 && deg2 >= 45 && deg2 <= 120) || (deg2 >= 315 && deg1 >= 45 && deg1 <= 120)) {
        info = 0;
      } else if (deg1 >= 45 && deg1 <= 125 && deg2 >= 125 && deg2 <= 225) {
        info = 1;
      } else if (deg1 >= 125 && deg1 <= 225 && deg2 >= 225 && deg2 <= 315) {
        info = 2;
      } else if ((deg1 >= 0 && deg1 <= 45 && deg2 >= 225 && deg2 <= 315) ||
          (deg2 >= 315 && deg1 >= 225 && deg1 <= 315)) {
        info = 3;
      } else {
        continue;
      }
      corners[info].add(_Corner(x, y, i, j));
      interCount++;
    }
  }

  // ---- squares: chains 0 -> 1 -> 2 -> 3 -> 0 sharing a line -------------------
  final sq = <_Square>[];
  int? shared(_Corner p, _Corner q) {
    for (final l in [p.i, p.j]) {
      if (l == q.i || l == q.j) return l;
    }
    return null;
  }

  for (final c0 in corners[0]) {
    for (final c1 in corners[1]) {
      final l01 = shared(c0, c1);
      if (l01 == null) continue;
      for (final c2 in corners[2]) {
        final l12 = shared(c1, c2);
        if (l12 == null) continue;
        for (final c3 in corners[3]) {
          final l23 = shared(c2, c3);
          if (l23 == null) continue;
          for (final l30 in [c3.i, c3.j]) {
            if (l30 == c0.i || l30 == c0.j) {
              sq.add(_Square([c0, c1, c2, c3], [l01, l12, l23, l30]));
            }
          }
        }
      }
    }
  }
  if (sq.isEmpty) return SquaresResult(merged, const [], interCount);

  // ---- ranking -----------------------------------------------------------------
  final mapSize = inputSize / 2;
  final centerX = faithfulCenter ? (256 ~/ 2).toDouble() : mapSize / 2;
  final centerY = centerX;
  final overlap = <double>[], degreeS = <double>[], lengthS = <double>[], areaS = <double>[], centerS = <double>[];

  // check_outside_inside: returns (min distance, cover param, peri param)
  (double, double, double) outsideInside(_Corner corner, int connect) {
    final pt = corner.i * n + corner.j;
    final d = connect == corner.i ? distsTo(pt, corner.i) : distsTo(pt, corner.j);
    if (d[1] > len[connect]) return (d[0], 0, 1);
    return (d[0], -1, -1);
  }

  for (final s in sq) {
    var cover = 0.0, perimeter = 0.0;
    final sideLen = <double>[];
    for (var k = 0; k < 4; k++) {
      final connect = s.connect[k];
      final (sMin, sCov, sPer) = outsideInside(s.c[k], connect);
      final (eMin, eCov, ePer) = outsideInside(s.c[(k + 1) % 4], connect);
      cover += len[connect] + sCov * sMin + eCov * eMin;
      perimeter += len[connect] + sPer * sMin + ePer * eMin;
      sideLen.add(len[connect] + sPer * sMin + ePer * eMin);
    }
    overlap.add(cover / perimeter);

    final deg = List<double>.generate(4, (k) {
      final cur = s.c[k], prev = s.c[(k + 3) % 4], next = s.c[(k + 1) % 4];
      final v1x = (prev.x - cur.x).toDouble(), v1y = (prev.y - cur.y).toDouble();
      final v2x = (next.x - cur.x).toDouble(), v2y = (next.y - cur.y).toDouble();
      final n1 = math.sqrt(v1x * v1x + v1y * v1y) + 1e-10, n2 = math.sqrt(v2x * v2x + v2y * v2y) + 1e-10;
      final dot = ((v1x / n1) * (v2x / n2) + (v1y / n1) * (v2y / n2)).clamp(-1.0, 1.0);
      return math.acos(dot) * 180 / math.pi;
    });
    var r1 = deg[0] / deg[2];
    if (r1 > 1.0) r1 = 1 / r1;
    var r2 = deg[1] / deg[3];
    if (r2 > 1.0) r2 = 1 / r2;
    degreeS.add((r1 + r2) / 2);

    final l0 = sideLen[0], l1 = sideLen[1], l2 = sideLen[2], l3 = sideLen[3];
    final lr1 = l2 > l0 ? l0 / l2 : l2 / l0;
    final lr2 = l3 > l1 ? l1 / l3 : l3 / l1;
    lengthS.add((lr1 + lr2) / 2);

    var area = 0.0;
    for (var k = 0; k < 4; k++) {
      final p = s.c[k], q = s.c[(k + 1) % 4];
      area += p.x * q.y - p.y * q.x;
    }
    areaS.add(0.5 * area.abs() / (mapSize * mapSize));

    final mx = s.c.map((e) => e.x).reduce((u, v) => u + v) / 4;
    final my = s.c.map((e) => e.y).reduce((u, v) => u + v) / 4;
    centerS.add(math.sqrt((centerX - mx) * (centerX - mx) + (centerY - my) * (centerY - my)) / (mapSize / math.sqrt(2.0)));
  }
  final maxOverlap = overlap.reduce(math.max);
  final out = <SquareCandidate>[];
  for (var k = 0; k < sq.length; k++) {
    final score = params.wOverlap * (overlap[k] / maxOverlap) +
        params.wDegree * degreeS[k] +
        params.wArea * areaS[k] -
        params.wCenter * centerS[k] +
        params.wLength * lengthS[k];
    out.add(SquareCandidate([for (final cc in sq[k].c) ...[cc.x.toDouble(), cc.y.toDouble()]], score,
        overlap[k].isFinite ? overlap[k] : 0.0));
  }
  // np.argsort(score)[::-1]: descending; for equal scores the later one first.
  final order = List<int>.generate(out.length, (k) => k)
    ..sort((p, q) {
      final c = out[q].score.compareTo(out[p].score);
      return c != 0 ? c : q.compareTo(p);
    });
  return SquaresResult(merged, [for (final k in order) out[k]], interCount);
}

class _Corner {
  _Corner(this.x, this.y, this.i, this.j);
  final int x, y, i, j;
}

class _Square {
  _Square(this.c, this.connect);
  final List<_Corner> c;
  final List<int> connect;
}
