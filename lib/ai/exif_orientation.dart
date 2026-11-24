// Task 16: EXIF orientation, shared by the cleanup engine (which bakes it into
// the cleaned copy) and the corner editor (which shows the photo upright while
// the corners stay in the STORED frame, as the cleanup engine needs them).
//
// Orientation values follow the EXIF/TIFF spec, and match what the cleanup
// engine does to the pixels (see `_applyOrientation` in cleanup_engine.dart):
//   1 none, 2 mirror, 3 rotate 180, 4 flip vertical, 5 transpose,
//   6 rotate 90 clockwise, 7 transverse, 8 rotate 90 counter-clockwise.
import 'dart:typed_data';

import 'package:opencv_dart/opencv_dart.dart' as cv;

/// Size of the frame the photo is SHOWN in: width and height swap for
/// orientations 5 to 8.
(double, double) displaySize(double w, double h, int o) =>
    o >= 5 && o <= 8 ? (h, w) : (w, h);

/// A point of the stored frame (width [w], height [h]) in the upright frame.
(double, double) storedPointToDisplay(
  double x,
  double y,
  double w,
  double h,
  int o,
) => switch (o) {
  2 => (w - x, y),
  3 => (w - x, h - y),
  4 => (x, h - y),
  5 => (y, x),
  6 => (h - y, x),
  7 => (h - y, w - x),
  8 => (y, w - x),
  _ => (x, y),
};

/// Inverse of [storedPointToDisplay].
(double, double) displayPointToStored(
  double u,
  double v,
  double w,
  double h,
  int o,
) => switch (o) {
  2 => (w - u, v),
  3 => (w - u, h - v),
  4 => (u, h - v),
  5 => (v, u),
  6 => (v, h - u),
  7 => (w - v, h - u),
  8 => (w - v, u),
  _ => (u, v),
};

/// For each stored corner (TL, TR, BR, BL), the index (TL, TR, BR, BL) of the
/// upright corner it lands on. Taken from where the four corners of the frame
/// itself go, so it does not depend on the shape of the quad.
List<int> _cornerPermutation(double w, double h, int o) {
  final (dw, dh) = displaySize(w, h, o);
  final frame = [(0.0, 0.0), (w, 0.0), (w, h), (0.0, h)];
  return [
    for (final (x, y) in frame)
      () {
        final (u, v) = storedPointToDisplay(x, y, w, h, o);
        final right = u > dw / 2, bottom = v > dh / 2;
        return switch ((right, bottom)) {
          (false, false) => 0,
          (true, false) => 1,
          (true, true) => 2,
          (false, true) => 3,
        };
      }(),
  ];
}

/// Stored-frame corners (x,y for TL,TR,BR,BL) as the user sees them: the
/// points are mapped to the upright frame and re-ordered so the result is
/// TL,TR,BR,BL of what is on the screen.
List<double> cornersStoredToDisplay(List<double> xy, double w, double h, int o) {
  final perm = _cornerPermutation(w, h, o);
  final out = List<double>.filled(8, 0);
  for (var i = 0; i < 4; i++) {
    final (u, v) = storedPointToDisplay(xy[i * 2], xy[i * 2 + 1], w, h, o);
    out[perm[i] * 2] = u;
    out[perm[i] * 2 + 1] = v;
  }
  return out;
}

/// Inverse of [cornersStoredToDisplay]: upright-frame corners (TL,TR,BR,BL as
/// seen) back to the stored frame, in stored TL,TR,BR,BL order.
List<double> cornersDisplayToStored(List<double> xy, double w, double h, int o) {
  final perm = _cornerPermutation(w, h, o);
  final out = List<double>.filled(8, 0);
  for (var i = 0; i < 4; i++) {
    final (x, y) = displayPointToStored(
      xy[perm[i] * 2],
      xy[perm[i] * 2 + 1],
      w,
      h,
      o,
    );
    out[i * 2] = x;
    out[i * 2 + 1] = y;
  }
  return out;
}

/// Width and height of the STORED frame of a JPEG or PNG, read from its header
/// (nothing is decoded, EXIF is ignored). Null for anything else or a damaged
/// header.
({int width, int height})? readImageSize(Uint8List b) {
  try {
    if (b.length >= 24 &&
        b[0] == 0x89 &&
        b[1] == 0x50 &&
        b[2] == 0x4E &&
        b[3] == 0x47 &&
        b[12] == 0x49 && // IHDR
        b[13] == 0x48 &&
        b[14] == 0x44 &&
        b[15] == 0x52) {
      int u32(int o) =>
          (b[o] << 24) | (b[o + 1] << 16) | (b[o + 2] << 8) | b[o + 3];
      final w = u32(16), h = u32(20);
      return w > 0 && h > 0 ? (width: w, height: h) : null;
    }
    if (b.length < 4 || b[0] != 0xFF || b[1] != 0xD8) return null;
    var i = 2;
    while (i + 4 <= b.length) {
      if (b[i] != 0xFF) return null;
      final marker = b[i + 1];
      if (marker == 0xFF) {
        i++;
        continue;
      }
      if (marker == 0xD9 || marker == 0xDA) return null; // no frame header
      final len = (b[i + 2] << 8) | b[i + 3];
      if (len < 2) return null;
      // Start-of-frame markers: C0 to CF except DHT (C4), JPG (C8), DAC (CC).
      if (marker >= 0xC0 &&
          marker <= 0xCF &&
          marker != 0xC4 &&
          marker != 0xC8 &&
          marker != 0xCC) {
        if (i + 9 > b.length) return null;
        final h = (b[i + 5] << 8) | b[i + 6];
        final w = (b[i + 7] << 8) | b[i + 8];
        return w > 0 && h > 0 ? (width: w, height: h) : null;
      }
      i += 2 + len;
    }
  } catch (_) {
    // fall through
  }
  return null;
}

/// Reads the EXIF Orientation (1..8) from a JPEG's APP1/TIFF header. Anything
/// missing, truncated or garbled (and any non-JPEG input) gives 1.
int readExifOrientation(Uint8List b) {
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

/// Bakes the EXIF orientation (1..8) into the pixels of [m]. Returns [m] itself
/// for 1 (the caller disposes only a result that is not [m]). The one place
/// that turns a stored-frame image upright: the cleanup engine and the
/// corner-editor preview both use it.
cv.Mat applyExifOrientation(cv.Mat m, int orientation) {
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

/// The EXIF orientation (1..8) that means "apply [orientation], then turn
/// [quarterTurns] x 90 degrees clockwise". [quarterTurns] is taken mod 4; an
/// [orientation] outside 1..8 is treated as 1 (as [readExifOrientation] does).
/// The result is again an orientation, so every helper above works unchanged
/// for a turned page. One clockwise turn maps 1->6->3->8->1 and 2->7->4->5->2.
int turnedOrientation(int orientation, int quarterTurns) {
  const cycleA = [1, 6, 3, 8];
  const cycleB = [2, 7, 4, 5];
  final o = orientation >= 1 && orientation <= 8 ? orientation : 1;
  final q = quarterTurns % 4; // Dart's % is never negative for a positive divisor
  final a = cycleA.indexOf(o);
  if (a >= 0) return cycleA[(a + q) % 4];
  return cycleB[(cycleB.indexOf(o) + q) % 4];
}
