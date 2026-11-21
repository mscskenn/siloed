// Task 11: deterministic, never-alter cleanup engine. Host tests with synthetic
// images only (never anything under private/).
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

/// A decoded image as plain bytes (BGR, interleaved).
class Img {
  Img(this.w, this.h, this.bgr);
  final int w;
  final int h;
  final Uint8List bgr;
  int b(int x, int y) => bgr[(y * w + x) * 3];
  int g(int x, int y) => bgr[(y * w + x) * 3 + 1];
  int r(int x, int y) => bgr[(y * w + x) * 3 + 2];
}

Img decode(Uint8List bytes) {
  final m = cv.imdecode(bytes, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
  try {
    expect(m.isEmpty, isFalse, reason: 'output must decode');
    return Img(m.cols, m.rows, Uint8List.fromList(m.data));
  } finally {
    m.dispose();
  }
}

Uint8List encodeMat(Img img, String ext, {int quality = 95}) {
  final m = cv.Mat.fromList(img.h, img.w, cv.MatType.CV_8UC3, img.bgr);
  try {
    final (ok, out) = cv.imencode(ext, m,
        params: ext == '.jpg'
            ? cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, quality])
            : null);
    expect(ok, isTrue);
    return Uint8List.fromList(out);
  } finally {
    m.dispose();
  }
}

Img make(int w, int h, List<int> Function(int x, int y) bgrAt) {
  final data = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final c = bgrAt(x, y);
      final i = (y * w + x) * 3;
      data[i] = c[0];
      data[i + 1] = c[1];
      data[i + 2] = c[2];
    }
  }
  return Img(w, h, data);
}

/// Smooth colour gradient with some dark "text" bars: lots of distinct colours.
Img gradientWithText(int w, int h) => make(w, h, (x, y) {
      final bar = (y % 24 >= 8 && y % 24 < 12) && (x % 40 < 28) && x > 20;
      if (bar) return [30, 30, 30];
      return [
        (60 + x * 150 ~/ w),
        (90 + y * 120 ~/ h),
        (110 + (x + y) * 100 ~/ (w + h)),
      ];
    });

double meanAbsErr(Img a, Img b) {
  expect(a.w, b.w);
  expect(a.h, b.h);
  var s = 0;
  for (var i = 0; i < a.bgr.length; i++) {
    s += (a.bgr[i] - b.bgr[i]).abs();
  }
  return s / a.bgr.length;
}

/// Pixel-level SOF component sampling factors: list of (h, v).
List<(int, int)> sofSampling(Uint8List jpg) {
  var i = 2;
  while (i + 4 < jpg.length) {
    if (jpg[i] != 0xFF) {
      i++;
      continue;
    }
    final marker = jpg[i + 1];
    if (marker == 0xFF) {
      i++;
      continue;
    }
    final len = (jpg[i + 2] << 8) | jpg[i + 3];
    if (marker == 0xC0 || marker == 0xC1 || marker == 0xC2) {
      final n = jpg[i + 9];
      return [
        for (var c = 0; c < n; c++)
          (jpg[i + 10 + c * 3 + 1] >> 4, jpg[i + 10 + c * 3 + 1] & 15),
      ];
    }
    i += 2 + len;
  }
  fail('no SOF marker');
}

/// True when the JPEG has an APP1 (EXIF) segment before the scan data.
bool hasApp1(Uint8List jpg) {
  var i = 2;
  while (i + 4 < jpg.length) {
    if (jpg[i] != 0xFF) return false;
    final marker = jpg[i + 1];
    if (marker == 0xDA) return false;
    if (marker == 0xE1) return true;
    final len = (jpg[i + 2] << 8) | jpg[i + 3];
    i += 2 + len;
  }
  return false;
}

/// Inserts an EXIF APP1 segment with the given orientation right after SOI.
Uint8List withOrientation(Uint8List jpg, int orientation,
    {bool bigEndian = true}) {
  final tiff = <int>[
    ...(bigEndian ? [0x4D, 0x4D, 0x00, 0x2A] : [0x49, 0x49, 0x2A, 0x00]),
    ...(bigEndian ? [0, 0, 0, 8] : [8, 0, 0, 0]),
    ...(bigEndian ? [0, 1] : [1, 0]), // one IFD entry
    ...(bigEndian ? [0x01, 0x12] : [0x12, 0x01]), // tag Orientation
    ...(bigEndian ? [0, 3] : [3, 0]), // type SHORT
    ...(bigEndian ? [0, 0, 0, 1] : [1, 0, 0, 0]), // count
    ...(bigEndian ? [0, orientation, 0, 0] : [orientation, 0, 0, 0]),
    0, 0, 0, 0, // next IFD
  ];
  final body = [0x45, 0x78, 0x69, 0x66, 0, 0, ...tiff];
  final len = body.length + 2;
  return Uint8List.fromList([
    0xFF, 0xD8,
    0xFF, 0xE1, len >> 8, len & 255, ...body,
    ...jpg.sublist(2),
  ]);
}

/// Red left half, blue right half (BGR order below).
Img leftRedRightBlue(int w, int h) =>
    make(w, h, (x, y) => x < w ~/ 2 ? [0, 0, 255] : [255, 0, 0]);

bool near(List<int> a, List<int> b, [int tol = 60]) {
  for (var i = 0; i < 3; i++) {
    if ((a[i] - b[i]).abs() > tol) return false;
  }
  return true;
}

List<int> px(Img i, int x, int y) => [i.b(x, y), i.g(x, y), i.r(x, y)];

/// Circular mean hue in degrees over pixels with saturation > 0.1.
({double hue, double sat}) hueSat(Img img, {bool Function(int x, int y)? where}) {
  var sx = 0.0, sy = 0.0, sat = 0.0;
  var n = 0;
  for (var y = 0; y < img.h; y++) {
    for (var x = 0; x < img.w; x++) {
      if (where != null && !where(x, y)) continue;
      final r = img.r(x, y) / 255, g = img.g(x, y) / 255, b = img.b(x, y) / 255;
      final mx = math.max(r, math.max(g, b)), mn = math.min(r, math.min(g, b));
      final d = mx - mn;
      final s = mx == 0 ? 0.0 : d / mx;
      if (s <= 0.1) continue;
      double h;
      if (mx == r) {
        h = 60 * (((g - b) / d) % 6);
      } else if (mx == g) {
        h = 60 * ((b - r) / d + 2);
      } else {
        h = 60 * ((r - g) / d + 4);
      }
      sx += math.cos(h * math.pi / 180);
      sy += math.sin(h * math.pi / 180);
      sat += s;
      n++;
    }
  }
  expect(n, greaterThan(0));
  var hue = math.atan2(sy, sx) * 180 / math.pi;
  if (hue < 0) hue += 360;
  return (hue: hue, sat: sat / n);
}

void main() {
  final engine = CleanupEngine();

  group('Corners', () {
    test('fullFrame and validation', () {
      final c = Corners.fullFrame(300, 200);
      expect(c.xy, [0, 0, 300, 0, 300, 200, 0, 200]);
      expect(() => Corners(const [1, 2, 3]), throwsArgumentError);
    });

    test('(h) toNormalized then fromNormalized round-trips within 1e-6', () {
      final c = Corners([12.5, 30.25, 590.1, 44.7, 601.9, 380.33, 8.0, 395.5]);
      final n = c.toNormalized(640, 400);
      expect(n.length, 8);
      for (final v in n) {
        expect(v, inInclusiveRange(0.0, 1.0));
      }
      final back = Corners.fromNormalized(n, 640, 400);
      for (var i = 0; i < 8; i++) {
        expect(back.xy[i], closeTo(c.xy[i], 1e-6));
      }
    });

    test('toNormalized clamps float spill into 0..1', () {
      final c = Corners([-0.3, 0, 640.2, 0, 640, 400, 0, 400]);
      final n = c.toNormalized(640, 400);
      expect(n[0], 0.0);
      expect(n[2], 1.0);
    });

    test('fromNormalized validates length', () {
      expect(() => Corners.fromNormalized(const [0, 0, 1], 10, 10),
          throwsArgumentError);
    });
  });

  group('GlobalAdjust', () {
    test('presets', () {
      expect(GlobalAdjust.gentle.lowPercentile, 0.5);
      expect(GlobalAdjust.gentle.highPercentile, 99.5);
      expect(GlobalAdjust.gentle.enabled, isTrue);
      expect(GlobalAdjust.off.enabled, isFalse);
    });
  });

  group('CleanupEngine', () {
    test('(a) full frame + off equals the decoded source within JPEG tolerance',
        () async {
      final src = gradientWithText(320, 240);
      final png = encodeMat(src, '.png');
      final out = await engine.clean(png, Corners.fullFrame(320, 240),
          adjust: GlobalAdjust.off);
      final img = decode(out);
      expect(img.w, 320);
      expect(img.h, 240);
      expect(meanAbsErr(img, src), lessThanOrEqualTo(1.5));
    });

    test('(b) same input gives byte-identical output', () async {
      final png = encodeMat(gradientWithText(200, 150), '.png');
      final c = Corners([10, 8, 190, 14, 186, 140, 6, 136]);
      final a = await engine.clean(png, c);
      final b = await engine.clean(png, c);
      expect(a, orderedEquals(b));
    });

    test('(c) skewed page warps to a rectangle with corners within 2 px',
        () async {
      // Known target: four colour quadrants, 200x150.
      final target = make(200, 150, (x, y) {
        final right = x >= 100, bottom = y >= 75;
        if (!right && !bottom) return [0, 0, 255]; // TL red
        if (right && !bottom) return [0, 255, 0]; // TR green
        if (right && bottom) return [255, 0, 0]; // BR blue
        return [0, 255, 255]; // BL yellow
      });
      final quad = [60.0, 40.0, 340.0, 70.0, 320.0, 260.0, 40.0, 230.0];
      final t = cv.Mat.fromList(150, 200, cv.MatType.CV_8UC3, target.bgr);
      final m = cv.getPerspectiveTransform2f(
        cv.VecPoint2f.fromList(
            [cv.Point2f(0, 0), cv.Point2f(200, 0), cv.Point2f(200, 150), cv.Point2f(0, 150)]),
        cv.VecPoint2f.fromList([
          for (var i = 0; i < 8; i += 2) cv.Point2f(quad[i], quad[i + 1])
        ]),
      );
      final canvas = cv.warpPerspective(t, m, (400, 300),
          borderMode: cv.BORDER_CONSTANT, borderValue: cv.Scalar(128, 128, 128, 0));
      final srcImg = Img(400, 300, Uint8List.fromList(canvas.data));
      t.dispose();
      m.dispose();
      canvas.dispose();

      final out = await engine.clean(
          encodeMat(srcImg, '.png'), Corners(quad),
          adjust: GlobalAdjust.off);
      final img = decode(out);
      // Size from the measured edges.
      double d(double x0, double y0, double x1, double y1) =>
          math.sqrt((x1 - x0) * (x1 - x0) + (y1 - y0) * (y1 - y0));
      final top = d(quad[0], quad[1], quad[2], quad[3]);
      final bottom = d(quad[6], quad[7], quad[4], quad[5]);
      final left = d(quad[0], quad[1], quad[6], quad[7]);
      final right = d(quad[2], quad[3], quad[4], quad[5]);
      expect(img.w, math.max(top, bottom).round());
      expect(img.h, math.max(left, right).round());
      // Corner content (2 px inside the corner = within 2 px of expected).
      expect(near(px(img, 2, 2), [0, 0, 255]), isTrue);
      expect(near(px(img, img.w - 3, 2), [0, 255, 0]), isTrue);
      expect(near(px(img, img.w - 3, img.h - 3), [255, 0, 0]), isTrue);
      expect(near(px(img, 2, img.h - 3), [0, 255, 255]), isTrue);
      // The red/green boundary sits at the middle column within 2 px.
      final row = img.h ~/ 4;
      var edge = 0;
      while (edge < img.w && img.r(edge, row) > img.g(edge, row)) {
        edge++;
      }
      expect((edge - img.w / 2).abs(), lessThanOrEqualTo(2.0));
    });

    test('(d) pink page keeps its hue and saturation', () async {
      final pink = make(320, 240, (x, y) {
        final text = (y % 20 >= 6 && y % 20 < 10) && x > 20 && x < 280;
        return text ? [40, 40, 40] : [205, 190, 240];
      });
      final out = await engine.clean(
          encodeMat(pink, '.png'), Corners.fullFrame(320, 240));
      // Paper only (rows well away from the ink bars), so JPEG ringing at
      // the ink edges does not enter the hue measurement.
      bool paper(int x, int y) => y % 20 >= 16;
      final before = hueSat(pink, where: paper);
      final after = hueSat(decode(out), where: paper);
      var dh = (after.hue - before.hue).abs();
      if (dh > 180) dh = 360 - dh;
      expect(dh, lessThanOrEqualTo(2.0));
      expect(after.sat, greaterThanOrEqualTo(before.sat * 0.9));
      expect(after.sat, greaterThan(0.1)); // not turned gray
    });

    test('(e) not binarized, red stamp stays red', () async {
      final base = gradientWithText(320, 240);
      // Red stamp disc.
      for (var y = 0; y < 240; y++) {
        for (var x = 0; x < 320; x++) {
          final dx = x - 250, dy = y - 60;
          if (dx * dx + dy * dy < 25 * 25) {
            final i = (y * 320 + x) * 3;
            base.bgr[i] = 30;
            base.bgr[i + 1] = 30;
            base.bgr[i + 2] = 210;
          }
        }
      }
      final out = await engine.clean(
          encodeMat(base, '.png'), Corners.fullFrame(320, 240));
      final img = decode(out);
      final colors = <int>{};
      for (var i = 0; i < img.bgr.length; i += 3) {
        colors.add(img.bgr[i] | (img.bgr[i + 1] << 8) | (img.bgr[i + 2] << 16));
      }
      expect(colors.length, greaterThan(64));
      final c = px(img, 250, 60);
      expect(c[2], greaterThan(150));
      expect(c[2] - c[1], greaterThan(100));
      expect(c[2] - c[0], greaterThan(100));
    });

    test('(f) adjustment never changes the output size', () async {
      final png = encodeMat(gradientWithText(300, 220), '.png');
      final c = Corners([20, 12, 280, 30, 270, 200, 10, 190]);
      final a = decode(await engine.clean(png, c, adjust: GlobalAdjust.off));
      final b = decode(await engine.clean(png, c));
      expect(b.w, a.w);
      expect(b.h, a.h);
    });

    test('(g) source bytes are not modified', () async {
      final png = encodeMat(gradientWithText(200, 150), '.png');
      final before = (await Sha256().hash(png)).bytes;
      await engine.clean(png, Corners([5, 5, 190, 10, 195, 140, 0, 148]));
      final after = (await Sha256().hash(png)).bytes;
      expect(after, orderedEquals(before));
    });

    test('output is JPEG q95 4:4:4 (every component 1x1)', () async {
      final png = encodeMat(gradientWithText(200, 150), '.png');
      final out = await engine.clean(png, Corners.fullFrame(200, 150));
      expect(out[0], 0xFF);
      expect(out[1], 0xD8);
      final s = sofSampling(out);
      expect(s.length, 3);
      for (final c in s) {
        expect(c, (1, 1));
      }
    });

    test('global adjust is one linear map: stretches a low-contrast page',
        () async {
      final dull = make(200, 150, (x, y) {
        final v = 100 + (x * 60 ~/ 200);
        return [v, v + 5, v + 10];
      });
      final png = encodeMat(dull, '.png');
      final off = decode(await engine.clean(png, Corners.fullFrame(200, 150),
          adjust: GlobalAdjust.off));
      final on = decode(await engine.clean(png, Corners.fullFrame(200, 150)));
      int range(Img i) {
        var lo = 255, hi = 0;
        for (final v in i.bgr) {
          lo = math.min(lo, v);
          hi = math.max(hi, v);
        }
        return hi - lo;
      }

      expect(range(on), greaterThan(range(off) + 40));
      // Same map for all channels: channel order of a left-to-right ramp is kept.
      expect(on.b(10, 10), lessThan(on.g(10, 10) + 1));
    });

    test('nearly blank page skips the map', () async {
      final flat = make(100, 80, (x, y) => [180, 185, 190]);
      final out = decode(await engine.clean(
          encodeMat(flat, '.png'), Corners.fullFrame(100, 80)));
      expect(meanAbsErr(out, flat), lessThanOrEqualTo(1.5));
    });

    // Fix round 1 (John's 2x gain cap + luminance-spread skip). PNG input, so
    // only the q95 JPEG output adds error; paper tolerances are +-4 per channel.
    test('(fix-a) flat tinted page with no ink is left alone (MAE <= 1.5)',
        () async {
      final flat = make(100, 80, (x, y) => [205, 190, 240]);
      final out = decode(await engine.clean(
          encodeMat(flat, '.png'), Corners.fullFrame(100, 80)));
      expect(meanAbsErr(out, flat), lessThanOrEqualTo(1.5));
    });

    test('(fix-b) faint pencil on pink paper: gain capped at 2, not 2.83',
        () async {
      // Pencil rows (gray 150) are 4% of the pixels: the min-channel low
      // percentile lands on 150, the luminance spread is ~57 (>= 16).
      final page = make(200, 100,
          (x, y) => y % 25 == 12 ? [150, 150, 150] : [205, 190, 240]);
      final out = decode(await engine.clean(
          encodeMat(page, '.png'), Corners.fullFrame(200, 100)));
      // Paper rows far from the pencil: capped map gives about [185,155,255];
      // the uncapped map would give [156,113,255].
      final c = px(out, 100, 3);
      expect(c[0], closeTo(185, 4));
      expect(c[1], closeTo(155, 4));
      expect(c[2], closeTo(255, 4));
    });

    test('(fix-c) pink receipt with dark ink: gain < 2, map unchanged',
        () async {
      final page = make(320, 240, (x, y) {
        final text = (y % 20 >= 6 && y % 20 < 10) && x > 20 && x < 280;
        return text ? [30, 30, 30] : [205, 190, 240];
      });
      final out = decode(await engine.clean(
          encodeMat(page, '.png'), Corners.fullFrame(320, 240)));
      // lo 30, hi 240, gain 1.21: paper about [212,194,255].
      final c = px(out, 160, 17);
      expect(c[0], closeTo(212, 4));
      expect(c[1], closeTo(194, 4));
      expect(c[2], closeTo(255, 4));
    });

    test('(fix-d) dim gray photo still brightens: paper ~255, ink dark',
        () async {
      final page = make(320, 240, (x, y) {
        final text = (y % 20 >= 6 && y % 20 < 10) && x > 20 && x < 280;
        return text ? [20, 20, 20] : [140, 140, 140];
      });
      final out = decode(await engine.clean(
          encodeMat(page, '.png'), Corners.fullFrame(320, 240)));
      final paper = px(out, 160, 17);
      for (final v in paper) {
        expect(v, greaterThanOrEqualTo(251));
      }
      final ink = px(out, 160, 8);
      for (final v in ink) {
        expect(v, lessThanOrEqualTo(25));
      }
    });

    test('JPEG EXIF orientation is baked in, no EXIF tag in the output',
        () async {
      final base = encodeMat(leftRedRightBlue(120, 80), '.jpg');
      for (final be in [true, false]) {
        for (var o = 1; o <= 8; o++) {
          final jpg = withOrientation(base, o, bigEndian: be);
          final out = await engine.clean(jpg, Corners.fullFrame(120, 80),
              adjust: GlobalAdjust.off);
          final img = decode(out);
          final swapped = o >= 5;
          expect(img.w, swapped ? 80 : 120, reason: 'o=$o be=$be');
          expect(img.h, swapped ? 120 : 80, reason: 'o=$o be=$be');
          expect(hasApp1(out), isFalse);
          if (o == 6) {
            // Rotated 90 CW: left (red) becomes top, right (blue) bottom.
            expect(near(px(img, 40, 10), [0, 0, 255]), isTrue);
            expect(near(px(img, 40, 110), [255, 0, 0]), isTrue);
          }
          if (o == 8) {
            expect(near(px(img, 40, 10), [255, 0, 0]), isTrue);
            expect(near(px(img, 40, 110), [0, 0, 255]), isTrue);
          }
          if (o == 3) {
            expect(near(px(img, 10, 40), [255, 0, 0]), isTrue);
            expect(near(px(img, 110, 40), [0, 0, 255]), isTrue);
          }
          if (o == 2) {
            expect(near(px(img, 10, 40), [255, 0, 0]), isTrue);
          }
          if (o == 1 || o == 4) {
            expect(near(px(img, 10, 40), [0, 0, 255]), isTrue);
          }
        }
      }
    });

    test('corners are in the stored frame: orientation applies after the warp',
        () async {
      // Stored 120x80, red left / blue right. Crop the left half only.
      final jpg = withOrientation(
          encodeMat(leftRedRightBlue(120, 80), '.jpg'), 6);
      final out = await engine.clean(
          jpg, Corners([0, 0, 60, 0, 60, 80, 0, 80]),
          adjust: GlobalAdjust.off);
      final img = decode(out);
      expect(img.w, 80);
      expect(img.h, 60);
      expect(near(px(img, 40, 30), [0, 0, 255]), isTrue);
    });

    test('garbled EXIF is treated as orientation 1', () async {
      final base = encodeMat(leftRedRightBlue(120, 80), '.jpg');
      final bad = Uint8List.fromList([
        0xFF, 0xD8, 0xFF, 0xE1, 0x00, 0x0A, 0x45, 0x78, 0x69, 0x66, 0, 0, 0xAA, 0xBB, //
        ...base.sublist(2),
      ]);
      final out = decode(await engine.clean(bad, Corners.fullFrame(120, 80),
          adjust: GlobalAdjust.off));
      expect(out.w, 120);
      expect(out.h, 80);
    });

    test('garbage bytes throw UnsupportedImageException', () async {
      await expectLater(
          engine.clean(Uint8List.fromList(List.filled(64, 7)),
              Corners.fullFrame(10, 10)),
          throwsA(isA<UnsupportedImageException>()));
    });

    test('collapsed quad is rejected, tiny quad gives 1x1', () async {
      final png = encodeMat(gradientWithText(100, 80), '.png');
      await expectLater(
          engine.clean(png, Corners([10, 10, 10, 10, 10, 10, 10, 10])),
          throwsA(isA<ArgumentError>()));
      final out = decode(await engine.clean(
          png, Corners([10, 10, 10.4, 10, 10.4, 10.4, 10, 10.4])));
      expect(out.w, 1);
      expect(out.h, 1);
    });

    test('rejects corners that are not 8 numbers', () {
      expect(() => Corners(const [0, 0, 1, 1]), throwsArgumentError);
    });
  });
}
