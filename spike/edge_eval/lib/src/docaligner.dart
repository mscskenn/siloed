// DocAligner (DocsaidLab) heatmap -> corners, ported to pure Dart (Task 1C
// round 3).
//
// Source followed: github.com/DocsaidLab/DocAligner
// docaligner/heatmap_reg/infer.py `postprocess` (Apache-2.0), with the
// Capybara helpers it calls (github.com/DocsaidLab/Capybara):
//   cb.imresize(pred, size=(H, W))   -> cv2.resize(..., INTER_LINEAR)
//   pred[pred < 0.3] = 0; np.uint8(pred * 255)
//   cb.imbinarize(pred)              -> cv2.threshold(THRESH_BINARY + THRESH_OTSU)
//   cb.Polygons.from_image(mask)     -> cv2.findContours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE),
//                                       contours with > 1 point
//   .drop_empty()                    -> polygons with >= 3 vertices
//   polygons[area == area.max()]     -> area = cv2.moments(contour)['m00']
//   .centroid                        -> (m10 / (m00 + 1e-5), m01 / (m00 + 1e-5))
//   a channel yields a corner only if exactly one polygon has the max area;
//   channels 0..3 only.
//
// Exact shortcuts (same result, less work): bilinear interpolation is a
// convex combination, so a full-size pixel can reach 0.3 only if one of its
// 2x2 heatmap neighbours does; only the bounding box of those pixels is
// interpolated, every other pixel is 0 (counted as 0 in the Otsu histogram).
//
// Known differences: arithmetic in double (OpenCV uses float32 weights);
// external contours are traced per 8-connected component with Moore
// neighbour tracing (same outer border as OpenCV's Suzuki-Abe for the usual
// case; a blob sitting inside a hole of another blob would be counted here
// but not by RETR_EXTERNAL).
import 'dart:math' as math;
import 'dart:typed_data';

import 'detect.dart';

/// OpenCV getThreshVal_Otsu_8u.
int otsuThreshold(List<int> hist) {
  var n = 0;
  for (final v in hist) {
    n += v;
  }
  if (n == 0) return 0;
  final scale = 1.0 / n;
  var mu = 0.0;
  for (var i = 0; i < 256; i++) {
    mu += i * hist[i] * scale;
  }
  var mu1 = 0.0, q1 = 0.0, maxSigma = 0.0;
  var maxVal = 0;
  const eps = 1.1920928955078125e-07; // FLT_EPSILON
  for (var i = 0; i < 256; i++) {
    final pi = hist[i] * scale;
    mu1 *= q1;
    q1 += pi;
    final q2 = 1.0 - q1;
    if (math.min(q1, q2) < eps || math.max(q1, q2) > 1.0 - eps) continue;
    mu1 = (mu1 + i * pi) / q1;
    final mu2 = (mu - q1 * mu1) / q2;
    final sigma = q1 * q2 * (mu1 - mu2) * (mu1 - mu2);
    if (sigma > maxSigma) {
      maxSigma = sigma;
      maxVal = i;
    }
  }
  return maxVal;
}

class ContourBlob {
  ContourBlob(this.area, this.cx, this.cy, this.vertices);
  final double area, cx, cy;
  final int vertices; // after CHAIN_APPROX_SIMPLE
}

// Clockwise on screen (y down), starting West.
const _dx = [-1, -1, 0, 1, 1, 1, 0, -1];
const _dy = [0, -1, -1, -1, 0, 1, 1, 1];

int _dirOf(int ddx, int ddy) {
  for (var k = 0; k < 8; k++) {
    if (_dx[k] == ddx && _dy[k] == ddy) return k;
  }
  throw StateError('not a neighbour: $ddx,$ddy');
}

/// External contours of the 8-connected foreground regions (mask != 0) as
/// cv2.findContours(RETR_EXTERNAL, CHAIN_APPROX_SIMPLE) + cv2.moments would
/// see them. Contours with 1 point, or fewer than 3 vertices after the
/// simple chain approximation, are dropped (Polygons.from_image + drop_empty).
List<ContourBlob> contourBlobs(Uint8List mask, int w, int h) {
  bool fg(int x, int y) => x >= 0 && y >= 0 && x < w && y < h && mask[y * w + x] != 0;
  final seen = Uint8List(w * h);
  final out = <ContourBlob>[];
  final stack = <int>[];
  for (var start = 0; start < w * h; start++) {
    if (mask[start] == 0 || seen[start] != 0) continue;
    // mark the whole 8-connected component
    stack.add(start);
    seen[start] = 1;
    while (stack.isNotEmpty) {
      final p = stack.removeLast();
      final px = p % w, py = p ~/ w;
      for (var k = 0; k < 8; k++) {
        final nx = px + _dx[k], ny = py + _dy[k];
        if (fg(nx, ny) && seen[ny * w + nx] == 0) {
          seen[ny * w + nx] = 1;
          stack.add(ny * w + nx);
        }
      }
    }
    // Moore-neighbour trace of the outer border, from the raster-first pixel.
    final sx = start % w, sy = start ~/ w;
    final xs = <int>[sx], ys = <int>[sy];
    var cx = sx, cy = sy, back = 0; // backtrack = West
    var guard = 0;
    while (true) {
      var found = -1;
      for (var k = 1; k <= 8; k++) {
        final d = (back + k) % 8;
        if (fg(cx + _dx[d], cy + _dy[d])) {
          found = d;
          break;
        }
      }
      if (found < 0) break; // isolated pixel
      final nx = cx + _dx[found], ny = cy + _dy[found];
      final bx = cx + _dx[(found + 7) % 8], by = cy + _dy[(found + 7) % 8];
      if (cx == sx && cy == sy && xs.length > 1 && nx == xs[1] && ny == ys[1]) {
        xs.removeLast();
        ys.removeLast();
        break;
      }
      back = _dirOf(bx - nx, by - ny);
      cx = nx;
      cy = ny;
      xs.add(cx);
      ys.add(cy);
      if (++guard > 4 * w * h + 8) throw StateError('contour trace did not close');
    }
    final n = xs.length;
    if (n <= 1) continue; // c.shape[0] > 1
    // CHAIN_APPROX_SIMPLE: keep only points where the direction changes.
    var vertices = 0;
    for (var i = 0; i < n; i++) {
      final ip = (i - 1 + n) % n, inx = (i + 1) % n;
      final d1x = xs[i] - xs[ip], d1y = ys[i] - ys[ip];
      final d2x = xs[inx] - xs[i], d2y = ys[inx] - ys[i];
      if (d1x != d2x || d1y != d2y) vertices++;
    }
    if (vertices < 3) continue; // drop_empty(threshold=3)
    // cv2.moments of the contour polygon (Green's theorem), sign normalised.
    var a = 0.0, mx = 0.0, my = 0.0;
    for (var i = 0; i < n; i++) {
      final j = (i + 1) % n;
      final cr = xs[i] * ys[j] - xs[j] * ys[i].toDouble();
      a += cr;
      mx += (xs[i] + xs[j]) * cr;
      my += (ys[i] + ys[j]) * cr;
    }
    var m00 = a / 2, m10 = mx / 6, m01 = my / 6;
    if (m00.abs() <= 1.1920928955078125e-07) {
      m00 = 0;
      m10 = 0;
      m01 = 0;
    } else if (m00 < 0) {
      m00 = -m00;
      m10 = -m10;
      m01 = -m01;
    }
    out.add(ContourBlob(m00, m10 / (m00 + 1e-5), m01 / (m00 + 1e-5), vertices));
  }
  return out;
}

class HeatmapCorners {
  HeatmapCorners(this.points, this.peaks);

  /// One entry per channel 0..3; null when that channel gave no corner.
  /// Source pixel coordinates.
  final List<List<double>?> points;

  /// Max heatmap value per channel (raw model output).
  final List<double> peaks;
}

class _Axis {
  _Axis(this.i0, this.i1, this.f);
  final Int32List i0, i1;
  final Float64List f;
}

/// cv2.resize INTER_LINEAR source index/weight per destination index.
_Axis _axis(int src, int dst) {
  final i0 = Int32List(dst), i1 = Int32List(dst);
  final f = Float64List(dst);
  final scale = src / dst;
  for (var d = 0; d < dst; d++) {
    var fx = (d + 0.5) * scale - 0.5;
    var sx = fx.floor();
    fx -= sx;
    if (sx < 0) {
      fx = 0;
      sx = 0;
    }
    if (sx >= src - 1) {
      fx = 0;
      sx = src - 1;
    }
    i0[d] = sx;
    i1[d] = math.min(sx + 1, src - 1);
    f[d] = fx;
  }
  return _Axis(i0, i1, f);
}

/// DocAligner heatmap_reg postprocess. [preds] is the [4, hh, hw] heatmap
/// (batch 0), [srcW] x [srcH] the original image size.
HeatmapCorners heatmapToCorners(Float32List preds, int hh, int hw, int srcW, int srcH,
    {double heatmapThreshold = 0.3, int channels = 4}) {
  final ax = _axis(hw, srcW), ay = _axis(hh, srcH);
  final points = <List<double>?>[];
  final peaks = <double>[];
  for (var c = 0; c < channels; c++) {
    final base = c * hh * hw;
    var peak = -double.infinity;
    var minX = hw, maxX = -1, minY = hh, maxY = -1;
    for (var y = 0; y < hh; y++) {
      for (var x = 0; x < hw; x++) {
        final v = preds[base + y * hw + x];
        if (v > peak) peak = v;
        if (v >= heatmapThreshold) {
          minX = math.min(minX, x);
          maxX = math.max(maxX, x);
          minY = math.min(minY, y);
          maxY = math.max(maxY, y);
        }
      }
    }
    peaks.add(peak);
    if (maxX < 0) {
      points.add(null);
      continue;
    }
    // destination pixels whose 2x2 source neighbourhood touches the box
    var dx0 = srcW, dx1 = -1, dy0 = srcH, dy1 = -1;
    for (var d = 0; d < srcW; d++) {
      if (ax.i1[d] >= minX && ax.i0[d] <= maxX) {
        dx0 = math.min(dx0, d);
        dx1 = math.max(dx1, d);
      }
    }
    for (var d = 0; d < srcH; d++) {
      if (ay.i1[d] >= minY && ay.i0[d] <= maxY) {
        dy0 = math.min(dy0, d);
        dy1 = math.max(dy1, d);
      }
    }
    final bw = dx1 - dx0 + 1, bh = dy1 - dy0 + 1;
    final u8 = Uint8List(bw * bh);
    final hist = List<int>.filled(256, 0);
    hist[0] = srcW * srcH - bw * bh;
    for (var y = 0; y < bh; y++) {
      final dy = dy0 + y;
      final r0 = base + ay.i0[dy] * hw, r1 = base + ay.i1[dy] * hw;
      final fy = ay.f[dy];
      for (var x = 0; x < bw; x++) {
        final dx = dx0 + x;
        final fx = ax.f[dx];
        final a0 = preds[r0 + ax.i0[dx]], a1 = preds[r0 + ax.i1[dx]];
        final b0 = preds[r1 + ax.i0[dx]], b1 = preds[r1 + ax.i1[dx]];
        var v = (1 - fy) * ((1 - fx) * a0 + fx * a1) + fy * ((1 - fx) * b0 + fx * b1);
        if (v < heatmapThreshold) v = 0;
        // np.uint8(float): truncation; out-of-range values wrap like the C cast on arm64/x86.
        final q = (v * 255).truncate() & 0xFF;
        u8[y * bw + x] = q;
        hist[q]++;
      }
    }
    final t = otsuThreshold(hist);
    for (var i = 0; i < u8.length; i++) {
      u8[i] = u8[i] > t ? 255 : 0;
    }
    final blobs = contourBlobs(u8, bw, bh);
    if (blobs.isEmpty) {
      points.add(null);
      continue;
    }
    final maxArea = blobs.map((b) => b.area).reduce(math.max);
    final top = blobs.where((b) => b.area == maxArea).toList();
    if (top.length != 1) {
      points.add(null); // flatten() gives more than 2 numbers: the corner is dropped
      continue;
    }
    final b = top.first;
    // A zero-area polygon has moments 0 -> centroid (0, 0) in image coordinates.
    points.add(b.area == 0 ? [0.0, 0.0] : [b.cx + dx0, b.cy + dy0]);
  }
  return HeatmapCorners(points, peaks);
}

/// Heatmap -> Detection in source pixels. Channels 0..3 are TL, TR, BR, BL
/// (DocAligner README example output order). Fewer than 4 corners -> full
/// frame. Confidence = the weakest channel's heatmap peak (clamped 0..1).
Detection detectFromHeatmap(
  Float32List preds,
  int hh,
  int hw,
  int srcW,
  int srcH, {
  required double confidenceThreshold,
}) {
  final r = heatmapToCorners(preds, hh, hw, srcW, srcH);
  final conf = r.peaks.reduce(math.min).clamp(0.0, 1.0).toDouble();
  final found = r.points.where((p) => p != null).length;
  if (found < 4) {
    return Detection(
        quad: fullFrame(srcW.toDouble(), srcH.toDouble()),
        confidence: conf,
        usedFallback: true,
        candidate: null,
        candidateScore: null,
        squareCount: found,
        mergedCount: 0);
  }
  final q = <double>[for (final p in r.points) ...p!];
  final fallback = conf < confidenceThreshold;
  return Detection(
      quad: fallback ? fullFrame(srcW.toDouble(), srcH.toDouble()) : q,
      confidence: conf,
      usedFallback: fallback,
      candidate: q,
      candidateScore: null,
      squareCount: 4,
      mergedCount: 0);
}
