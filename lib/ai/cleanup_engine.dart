// Task 11: the deterministic, never-alter cleanup engine.
//
// Rule 1 of the project: the original is sacred. The cleaned copy may only use
// crop, perspective correction, rotation and ONE global brightness/contrast
// change. This file therefore has no method that takes a mask, a region, a
// model output or a per-channel setting. The whole pipeline is
//   decode -> perspective warp -> one identical linear map on all channels
//   -> EXIF rotation baked in -> JPEG q95 4:4:4.
// No white balance, no binarization, no gamma, no regional retouching.
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

/// Thrown when the bytes are not a JPEG or PNG that OpenCV can decode
/// (for example HEIC, which is decoded to JPEG/PNG by Android before cleanup).
class UnsupportedImageException implements Exception {
  const UnsupportedImageException(this.message);
  final String message;
  @override
  String toString() => 'UnsupportedImageException: $message';
}

/// Four document corners in SOURCE pixels (the image's stored frame, EXIF
/// orientation ignored), in the order top-left, top-right, bottom-right,
/// bottom-left.
class Corners {
  /// [xy] must hold exactly 8 finite numbers: x0,y0,x1,y1,x2,y2,x3,y3.
  Corners(List<double> xy)
      : xy = List<double>.unmodifiable(xy) {
    if (xy.length != 8) {
      throw ArgumentError.value(xy.length, 'xy.length', 'must be 8 numbers');
    }
    for (final v in xy) {
      if (!v.isFinite) {
        throw ArgumentError.value(v, 'xy', 'must be finite');
      }
    }
  }

  final List<double> xy;

  /// The whole image: (0,0), (W,0), (W,H), (0,H). With these corners the warp
  /// is the identity and the output is exactly W x H.
  static Corners fullFrame(int width, int height) => Corners([
        0,
        0,
        width.toDouble(),
        0,
        width.toDouble(),
        height.toDouble(),
        0,
        height.toDouble(),
      ]);

  /// 8 numbers in 0..1 as stored in `DocPage.corners`. Each value is clamped,
  /// because float maths can land just outside the image.
  List<double> toNormalized(int width, int height) => [
        for (var i = 0; i < 8; i++)
          (xy[i] / (i.isEven ? width : height)).clamp(0.0, 1.0).toDouble(),
      ];

  /// Inverse of [toNormalized].
  static Corners fromNormalized(List<double> n, int width, int height) {
    if (n.length != 8) {
      throw ArgumentError.value(n.length, 'n.length', 'must be 8 numbers');
    }
    return Corners([
      for (var i = 0; i < 8; i++) n[i] * (i.isEven ? width : height),
    ]);
  }
}

/// The one global brightness/contrast change: a levels stretch from the low
/// percentile of the per-pixel minimum channel and the high percentile of the
/// per-pixel maximum channel, with the gain capped at 2x, applied as the same
/// linear map to all three channels. Skipped when the page's luminance spread
/// is under 16 (see `_applyGlobalAdjust`).
class GlobalAdjust {
  const GlobalAdjust(this.lowPercentile, this.highPercentile, this.enabled);
  final double lowPercentile;
  final double highPercentile;
  final bool enabled;

  static const gentle = GlobalAdjust(0.5, 99.5, true);
  static const off = GlobalAdjust(0, 100, false);
}

class CleanupEngine {
  /// Returns the cleaned page as JPEG (quality 95, 4:4:4, no EXIF orientation
  /// tag: the rotation is baked in). The input bytes are never modified.
  ///
  /// [corners] are in the stored pixel frame of [sourceImageBytes]. Throws
  /// [UnsupportedImageException] when the bytes cannot be decoded and
  /// [ArgumentError] when the quad is degenerate (cannot be warped).
  Future<Uint8List> clean(
    Uint8List sourceImageBytes,
    Corners corners, {
    GlobalAdjust adjust = GlobalAdjust.gentle,
  }) async {
    final job = _Job(
      sourceImageBytes,
      corners.xy,
      adjust.enabled,
      adjust.lowPercentile,
      adjust.highPercentile,
    );
    final result = await Isolate.run(() => _run(job));
    switch (result.error) {
      case null:
        return result.bytes!;
      case _ErrorKind.unsupported:
        throw UnsupportedImageException(result.message!);
      case _ErrorKind.argument:
        throw ArgumentError(result.message);
    }
  }
}

// ---------------------------------------------------------------------------
// Everything below runs inside the background isolate. Only bytes and plain
// numbers cross the isolate boundary, never Mats.

class _Job {
  const _Job(this.bytes, this.xy, this.adjustEnabled, this.low, this.high);
  final Uint8List bytes;
  final List<double> xy;
  final bool adjustEnabled;
  final double low;
  final double high;
}

enum _ErrorKind { unsupported, argument }

class _Result {
  const _Result.ok(Uint8List this.bytes)
      : error = null,
        message = null;
  const _Result.fail(_ErrorKind this.error, String this.message) : bytes = null;
  final Uint8List? bytes;
  final _ErrorKind? error;
  final String? message;
}

_Result _run(_Job job) {
  cv.Mat? src;
  cv.Mat? warped;
  cv.Mat? oriented;
  try {
    try {
      src = cv.imdecode(
          job.bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
    } catch (_) {
      return const _Result.fail(
          _ErrorKind.unsupported, 'The image could not be decoded');
    }
    if (src.isEmpty) {
      return const _Result.fail(
          _ErrorKind.unsupported, 'Only JPEG and PNG images are supported');
    }

    warped = _warp(src, job.xy);
    if (warped == null) {
      return const _Result.fail(
          _ErrorKind.argument, 'The four corners do not form a valid quad');
    }
    _applyGlobalAdjust(warped, job.low, job.high, enabled: job.adjustEnabled);
    oriented = _applyOrientation(warped, _readExifOrientation(job.bytes));

    final params = cv.VecI32.fromList([
      cv.IMWRITE_JPEG_QUALITY,
      95,
      cv.IMWRITE_JPEG_SAMPLING_FACTOR,
      cv.IMWRITE_JPEG_SAMPLING_FACTOR_444,
    ]);
    try {
      final (ok, out) = cv.imencode('.jpg', oriented, params: params);
      if (!ok) {
        return const _Result.fail(
            _ErrorKind.unsupported, 'The cleaned image could not be encoded');
      }
      return _Result.ok(Uint8List.fromList(out));
    } finally {
      params.dispose();
    }
  } finally {
    if (oriented != null && !identical(oriented, warped)) oriented.dispose();
    warped?.dispose();
    src?.dispose();
  }
}

double _dist(List<double> p, int a, int b) {
  final dx = p[b * 2] - p[a * 2];
  final dy = p[b * 2 + 1] - p[a * 2 + 1];
  return math.sqrt(dx * dx + dy * dy);
}

/// Perspective warp to a rectangle sized from the measured quad edges (never
/// more pixels per source pixel than the source has). Bilinear, replicated
/// border. Returns null for a degenerate quad.
cv.Mat? _warp(cv.Mat src, List<double> p) {
  // Corner order: 0 TL, 1 TR, 2 BR, 3 BL.
  final top = _dist(p, 0, 1);
  final bottom = _dist(p, 3, 2);
  final left = _dist(p, 0, 3);
  final right = _dist(p, 1, 2);
  final w = math.max(1, math.max(top, bottom).round());
  final h = math.max(1, math.max(left, right).round());

  // Shoelace area: a collapsed quad cannot be warped.
  var area2 = 0.0;
  for (var i = 0; i < 4; i++) {
    final j = (i + 1) % 4;
    area2 += p[i * 2] * p[j * 2 + 1] - p[j * 2] * p[i * 2 + 1];
  }
  if (area2.abs() < 1e-6) return null;

  final from = cv.VecPoint2f.fromList([
    for (var i = 0; i < 4; i++) cv.Point2f(p[i * 2], p[i * 2 + 1]),
  ]);
  // Pixel-edge convention: the full image (0,0)..(W,H) maps to (0,0)..(W,H),
  // so full-frame corners give the exact identity.
  final to = cv.VecPoint2f.fromList([
    cv.Point2f(0, 0),
    cv.Point2f(w.toDouble(), 0),
    cv.Point2f(w.toDouble(), h.toDouble()),
    cv.Point2f(0, h.toDouble()),
  ]);
  cv.Mat? m;
  try {
    try {
      m = cv.getPerspectiveTransform2f(from, to);
    } catch (_) {
      return null;
    }
    return cv.warpPerspective(
      src,
      m,
      (w, h),
      flags: cv.INTER_LINEAR,
      borderMode: cv.BORDER_REPLICATE,
    );
  } finally {
    m?.dispose();
    from.dispose();
    to.dispose();
  }
}

/// The largest slope the global map may have (John's choice, 2026-11-22).
/// Stops a tinted page with almost no ink from being stretched into hot colour.
const double maxGlobalGain = 2.0;

/// Low and high percentile (same rule as the adjust) of a 256-bin histogram
/// over [n] pixels. The high end only lands on an occupied bin.
(int, int) _percentiles(List<int> hist, int n, double lowP, double highP) {
  final lowTarget = n * lowP / 100.0;
  final highTarget = n * highP / 100.0;
  var cum = 0;
  var lo = -1;
  var hi = 255;
  var hiFound = false;
  for (var v = 0; v < 256; v++) {
    cum += hist[v];
    if (lo < 0 && cum > lowTarget) lo = v;
    if (!hiFound && cum >= highTarget && hist[v] > 0) {
      hi = v;
      hiFound = true;
    }
  }
  return (lo < 0 ? 0 : lo, hi);
}

/// ONE linear map, identical for B, G and R:
/// out = clamp(255 - (hi - in) * gain), gain = min(255 / (hi - lo), 2.0).
/// hi always maps to 255; with an uncapped gain this is
/// (in - lo) * 255 / (hi - lo).
///
/// lo is the low percentile of the per-pixel MIN channel and hi the high
/// percentile of the per-pixel MAX channel, not of luminance. With luminance
/// percentiles a tinted page (pink receipt) has a channel above the luminance
/// "white" point, that channel clips, and the paper tint shifts (measured 14
/// degrees of hue on a test page). Min/max percentiles keep every channel
/// from clipping by more than the percentile fraction, so hue is preserved.
///
/// Skipped (identity) when [enabled] is false, or when the page has no real
/// contrast: the spread between the low and high percentiles of Rec.601
/// luminance (Y = 0.299 R + 0.587 G + 0.114 B) is under 16 (a flat tinted
/// page has a wide min/max gap that is only its paper colour), or hi - lo is
/// under 16. The gain is capped at [maxGlobalGain] so a tinted page with
/// faint marks is not blown out. Edits [m] in place.
void _applyGlobalAdjust(cv.Mat m, double lowP, double highP,
    {bool enabled = true}) {
  if (!enabled) return;
  final data = m.data; // BGR, continuous (fresh warp output)
  final histMin = List<int>.filled(256, 0);
  final histMax = List<int>.filled(256, 0);
  final histY = List<int>.filled(256, 0);
  final n = m.rows * m.cols;
  for (var i = 0; i < n; i++) {
    final b = data[i * 3], g = data[i * 3 + 1], r = data[i * 3 + 2];
    histMin[math.min(b, math.min(g, r))]++;
    histMax[math.max(b, math.max(g, r))]++;
    histY[(0.299 * r + 0.587 * g + 0.114 * b).round()]++;
  }
  final lo = _percentiles(histMin, n, lowP, highP).$1;
  final hi = _percentiles(histMax, n, lowP, highP).$2;
  final (yLo, yHi) = _percentiles(histY, n, lowP, highP);
  if (yHi - yLo < 16 || hi - lo < 16) return;

  final gain = math.min(255.0 / (hi - lo), maxGlobalGain);
  final lut = Uint8List(256);
  for (var v = 0; v < 256; v++) {
    lut[v] = (255 - (hi - v) * gain).round().clamp(0, 255);
  }
  final lutMat = cv.Mat.fromList(1, 256, cv.MatType.CV_8UC1, lut);
  try {
    // A one-channel LUT is applied identically to every channel.
    cv.LUT(m, lutMat, dst: m);
  } finally {
    lutMat.dispose();
  }
}

/// Bakes the EXIF orientation (1..8) into the warped pixels.
cv.Mat _applyOrientation(cv.Mat m, int orientation) {
  switch (orientation) {
    case 2:
      return cv.flip(m, 1);
    case 3:
      return cv.rotate(m, cv.ROTATE_180);
    case 4:
      return cv.flip(m, 0);
    case 5:
      return cv.transpose(m);
    case 6:
      return cv.rotate(m, cv.ROTATE_90_CLOCKWISE);
    case 7:
      final t = cv.transpose(m);
      try {
        return cv.rotate(t, cv.ROTATE_180);
      } finally {
        t.dispose();
      }
    case 8:
      return cv.rotate(m, cv.ROTATE_90_COUNTERCLOCKWISE);
    default:
      return m;
  }
}

/// Reads the EXIF Orientation (1..8) from a JPEG's APP1/TIFF header. Anything
/// missing, truncated or garbled (and any non-JPEG input) gives 1.
int _readExifOrientation(Uint8List b) {
  try {
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return 1;
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) return 1;
      final marker = b[i + 1];
      if (marker == 0xFF) {
        i++;
        continue;
      }
      if (marker == 0xDA || marker == 0xD9) return 1; // scan data: no EXIF
      final len = (b[i + 2] << 8) | b[i + 3];
      if (len < 2) return 1;
      if (marker == 0xE1) {
        final start = i + 4;
        final end = i + 2 + len;
        if (end > b.length) return 1;
        if (end - start >= 6 &&
            b[start] == 0x45 &&
            b[start + 1] == 0x78 &&
            b[start + 2] == 0x69 &&
            b[start + 3] == 0x66 &&
            b[start + 4] == 0 &&
            b[start + 5] == 0) {
          final o = _tiffOrientation(b, start + 6, end);
          if (o != null) return o;
        }
      }
      i += 2 + len;
    }
  } catch (_) {
    // fall through
  }
  return 1;
}

int? _tiffOrientation(Uint8List b, int t, int end) {
  if (end - t < 8) return null;
  final bool big;
  if (b[t] == 0x4D && b[t + 1] == 0x4D) {
    big = true;
  } else if (b[t] == 0x49 && b[t + 1] == 0x49) {
    big = false;
  } else {
    return null;
  }
  int u16(int o) =>
      big ? (b[o] << 8) | b[o + 1] : b[o] | (b[o + 1] << 8);
  int u32(int o) => big
      ? (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3]
      : b[o] | (b[o + 1] << 8) | (b[o + 2] << 16) | (b[o + 3] << 24);
  if (u16(t + 2) != 42) return null;
  final ifd = t + u32(t + 4);
  if (ifd < t || ifd + 2 > end) return null;
  final count = u16(ifd);
  for (var e = 0; e < count; e++) {
    final entry = ifd + 2 + e * 12;
    if (entry + 12 > end) return null;
    if (u16(entry) == 0x0112) {
      if (u16(entry + 2) != 3 || u32(entry + 4) != 1) return null;
      final v = u16(entry + 8);
      return (v >= 1 && v <= 8) ? v : null;
    }
  }
  return null;
}
