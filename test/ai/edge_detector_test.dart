// Task 12: edge detector host tests. Synthetic images only, plus one regression
// over the saved real heatmaps in the git-ignored private/ folder (skipped, with
// a clear reason, when those files are missing). No model runs on the host.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:flutter/services.dart' show PlatformException;
import 'package:flutter_test/flutter_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import 'edge_scorer.dart';
import 'exif_test_helper.dart';

/// Stand-in for the ONNX session: returns a fixed heatmap and keeps the input.
class FakeModel implements HeatmapModel {
  FakeModel(this.heatmap);
  Float32List heatmap;
  Float32List? lastInput;
  int runs = 0;
  bool disposed = false;

  Object? failWith;

  @override
  Future<Float32List> run(Float32List input) async {
    lastInput = input;
    runs++;
    if (failWith != null) throw failWith!;
    return heatmap;
  }

  @override
  Future<void> dispose() async => disposed = true;
}

const hh = 128, hw = 128;

Float32List blobs(List<List<double>> centers, {double peak = 1.0, double sigma = 2.0}) {
  final out = Float32List(4 * hh * hw);
  for (var c = 0; c < centers.length; c++) {
    for (var y = 0; y < hh; y++) {
      for (var x = 0; x < hw; x++) {
        final dx = x - centers[c][0], dy = y - centers[c][1];
        out[c * hh * hw + y * hw + x] = peak * math.exp(-(dx * dx + dy * dy) / (2 * sigma * sigma));
      }
    }
  }
  return out;
}

const centers = [
  [20.0, 15.0],
  [105.0, 18.0],
  [108.0, 112.0],
  [16.0, 110.0],
];

Uint8List png(int w, int h, List<int> Function(int x, int y) bgrAt) {
  final data = Uint8List(w * h * 3);
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final c = bgrAt(x, y);
      data.setRange((y * w + x) * 3, (y * w + x) * 3 + 3, c);
    }
  }
  final m = cv.Mat.fromList(h, w, cv.MatType.CV_8UC3, data);
  try {
    final (ok, out) = cv.imencode('.png', m);
    if (!ok) throw StateError("imencode failed");
    return Uint8List.fromList(out);
  } finally {
    m.dispose();
  }
}

Uint8List white(int w, int h) => png(w, h, (x, y) => [255, 255, 255]);

void main() {
  test('the confidence threshold is the one chosen in Task 1', () {
    expect(edgeConfidenceThreshold, 0.70);
  });

  group('preprocessForModel (DocAligner contract)', () {
    // Left half B,G,R = 10,100,200; right half 250,50,0. 300 wide, 200 high: not square.
    final img = png(300, 200, (x, y) => x < 150 ? [10, 100, 200] : [250, 50, 0]);
    final p = preprocessForModel(img);

    test('tensor is [1,3,256,256] float32 and the source size is the stored frame', () {
      expect(p.tensor, hasLength(3 * 256 * 256));
      expect(p.width, 300);
      expect(p.height, 200);
    });
    test('channel order is BGR (B first), values divided by 255, aspect not kept', () {
      double at(int c, int x, int y) => p.tensor[c * 256 * 256 + y * 256 + x];
      // far from the colour edge (x = 128) so linear resize leaves the colours exact
      expect(at(0, 10, 128), closeTo(10 / 255, 1e-6));
      expect(at(1, 10, 128), closeTo(100 / 255, 1e-6));
      expect(at(2, 10, 128), closeTo(200 / 255, 1e-6));
      expect(at(0, 245, 5), closeTo(250 / 255, 1e-6));
      expect(at(1, 245, 5), closeTo(50 / 255, 1e-6));
      expect(at(2, 245, 5), closeTo(0, 1e-6));
      // the whole 300x200 frame is squeezed into 256x256: the colour edge sits mid-way
      expect(at(0, 120, 200), closeTo(10 / 255, 1e-6));
      expect(at(0, 136, 200), closeTo(250 / 255, 1e-6));
    });
    test('bytes that are not an image -> UnsupportedImageException', () {
      expect(() => preprocessForModel(Uint8List.fromList([1, 2, 3, 4])), throwsA(isA<UnsupportedImageException>()));
    });
  });

  group('stored frame (EXIF orientation is ignored)', () {
    // 300x200 JPEG, left half red, right half blue, tagged EXIF orientation 6.
    // A decoder that applied it would report 200x300 and split the colours on the y axis.
    Uint8List jpegWith(int orientation) {
      final data = Uint8List(300 * 200 * 3);
      for (var y = 0; y < 200; y++) {
        for (var x = 0; x < 300; x++) {
          final i = (y * 300 + x) * 3;
          final c = x < 150 ? [0, 0, 255] : [255, 0, 0]; // BGR
          data[i] = c[0];
          data[i + 1] = c[1];
          data[i + 2] = c[2];
        }
      }
      final m = cv.Mat.fromList(200, 300, cv.MatType.CV_8UC3, data);
      try {
        final (ok, out) = cv.imencode('.jpg', m, params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 100]));
        if (!ok) throw StateError('imencode failed');
        return withOrientation(Uint8List.fromList(out), orientation);
      } finally {
        m.dispose();
      }
    }

    test('orientation 6: still 300 wide and 200 high, colour split stays on the x axis', () {
      final p = preprocessForModel(jpegWith(6));
      expect(p.width, 300);
      expect(p.height, 200);
      double at(int c, int x, int y) => p.tensor[c * 256 * 256 + y * 256 + x];
      // left = red (R high, B low), right = blue; the same at the top and the bottom
      for (final y in [10, 245]) {
        expect(at(2, 20, y), greaterThan(0.9));
        expect(at(0, 20, y), lessThan(0.1));
        expect(at(0, 235, y), greaterThan(0.9));
        expect(at(2, 235, y), lessThan(0.1));
      }
    });
  });

  group('LazyResource (the session holder)', () {
    test('a failed open is not cached: the next get retries and works', () async {
      var calls = 0;
      final r = LazyResource<String>(() async {
        if (++calls == 1) throw StateError('no session');
        return 'ok';
      }, (_) async {});
      await expectLater(r.get(), throwsStateError);
      expect(await r.get(), 'ok');
      expect(await r.get(), 'ok');
      expect(calls, 2, reason: 'a good session is opened once and reused');
    });
    test('close after a failed open completes and does not throw', () async {
      final r = LazyResource<String>(() async => throw StateError('no session'), (_) async {});
      await expectLater(r.get(), throwsStateError);
      await r.close();
    });
    test('close closes an open value once; a close error does not throw', () async {
      var closed = 0;
      final r = LazyResource<String>(() async => 'ok', (_) async {
        closed++;
        throw StateError('close failed');
      });
      await r.get();
      await r.close();
      await r.close();
      expect(closed, 1);
    });
  });

  group('detectionFromHeatmap', () {
    test('a confident 4-blob heatmap gives the corners in source pixels, TL TR BR BL', () {
      final d = detectionFromHeatmap(blobs(centers, peak: 0.95), 3000, 4000);
      expect(d.usedFallback, isFalse);
      expect(d.confidence, closeTo(0.95, 0.01));
      double sx(double u) => (u + 0.5) * 3000 / hw - 0.5;
      double sy(double v) => (v + 0.5) * 4000 / hh - 0.5;
      for (var k = 0; k < 4; k++) {
        expect(d.corners.xy[2 * k], closeTo(sx(centers[k][0]), 3000 * 0.005));
        expect(d.corners.xy[2 * k + 1], closeTo(sy(centers[k][1]), 4000 * 0.005));
      }
    });
    test('all-zero heatmap -> full frame, fallback, confidence 0', () {
      final d = detectionFromHeatmap(Float32List(4 * hh * hw), 640, 480);
      expect(d.usedFallback, isTrue);
      expect(d.corners.xy, Corners.fullFrame(640, 480).xy);
      expect(d.confidence, 0);
    });
    test('confident shape but peak below 0.70 -> full frame, fallback keeps the confidence', () {
      final d = detectionFromHeatmap(blobs(centers, peak: 0.69), 640, 480);
      expect(d.usedFallback, isTrue);
      expect(d.corners.xy, Corners.fullFrame(640, 480).xy);
      expect(d.confidence, closeTo(0.69, 0.01));
    });
    test('just above 0.70 is accepted (the rule is confidence < 0.70)', () {
      final d = detectionFromHeatmap(blobs(centers, peak: 0.71), 640, 480);
      expect(d.usedFallback, isFalse);
    });
    test('one channel with no blob -> full frame, fallback', () {
      final d = detectionFromHeatmap(blobs(centers.sublist(0, 3)), 640, 480);
      expect(d.usedFallback, isTrue);
      expect(d.corners.xy, Corners.fullFrame(640, 480).xy);
    });
    test('confidence is the weakest channel peak, clamped to 0..1', () {
      final hm = blobs(centers, peak: 1.0);
      for (var i = 0; i < hh * hw; i++) {
        hm[2 * hh * hw + i] *= 0.8; // channel 2 peaks at 0.8
        hm[i] *= 1.5; // channel 0 peaks at 1.5, clamped only matters for the min
      }
      final d = detectionFromHeatmap(hm, 640, 480);
      expect(d.confidence, closeTo(0.8, 0.01));
    });
  });

  group('DocAlignerEdgeDetector with a fake model', () {
    test('a blank white image and an all-zero heatmap -> full frame, usedFallback', () async {
      final det = DocAlignerEdgeDetector(model: FakeModel(Float32List(4 * hh * hw)));
      final r = await det.detect(white(400, 300));
      expect(r.usedFallback, isTrue);
      expect(r.corners.xy, Corners.fullFrame(400, 300).xy);
      await det.dispose();
    });
    test('feeds the model the pre-processed tensor and reports corners in source pixels', () async {
      final fake = FakeModel(blobs(centers, peak: 0.9));
      final det = DocAlignerEdgeDetector(model: fake);
      final r = await det.detect(white(1000, 500));
      expect(fake.lastInput, hasLength(3 * 256 * 256));
      expect(fake.lastInput!.every((v) => v == 1.0), isTrue);
      expect(r.usedFallback, isFalse);
      expect(r.corners.xy[0], closeTo((20.5) * 1000 / hw - 0.5, 5));
      expect(r.corners.xy[5], closeTo((112.5) * 500 / hh - 0.5, 5));
      await det.dispose();
    });
    test('below-threshold heatmap -> fallback', () async {
      final det = DocAlignerEdgeDetector(model: FakeModel(blobs(centers, peak: 0.5)));
      final r = await det.detect(white(400, 300));
      expect(r.usedFallback, isTrue);
      expect(r.corners.xy, Corners.fullFrame(400, 300).xy);
      expect(r.confidence, closeTo(0.5, 0.01));
    });
    test('a model that returns the wrong number of values -> full frame, fallback, confidence 0', () async {
      final det = DocAlignerEdgeDetector(model: FakeModel(Float32List(10)));
      final r = await det.detect(white(40, 30));
      expect(r.usedFallback, isTrue);
      expect(r.corners.xy, Corners.fullFrame(40, 30).xy);
      expect(r.confidence, 0);
    });
    test('a model that throws (any exception) -> full frame, fallback, confidence 0', () async {
      for (final err in <Object>[StateError('boom'), PlatformException(code: 'INVALID_SESSION')]) {
        final fake = FakeModel(Float32List(4 * hh * hw))..failWith = err;
        final r = await DocAlignerEdgeDetector(model: fake).detect(white(40, 30));
        expect(r.usedFallback, isTrue);
        expect(r.corners.xy, Corners.fullFrame(40, 30).xy);
        expect(r.confidence, 0);
      }
    });
    test('a NaN or infinite heatmap value -> full frame, fallback, confidence 0', () async {
      for (final bad in [double.nan, double.infinity, double.negativeInfinity]) {
        final hm = blobs(centers, peak: 0.95)..[5] = bad;
        final r = await DocAlignerEdgeDetector(model: FakeModel(hm)).detect(white(40, 30));
        expect(r.usedFallback, isTrue, reason: "$bad");
        expect(r.corners.xy, Corners.fullFrame(40, 30).xy);
        expect(r.confidence, 0);
      }
    });
    test('undecodable bytes throw UnsupportedImageException', () async {
      final det = DocAlignerEdgeDetector(model: FakeModel(Float32List(4 * hh * hw)));
      await expectLater(det.detect(Uint8List.fromList([9, 9, 9])), throwsA(isA<UnsupportedImageException>()));
    });
    test('dispose closes the model', () async {
      final fake = FakeModel(Float32List(4 * hh * hw));
      await DocAlignerEdgeDetector(model: fake).dispose();
      expect(fake.disposed, isTrue);
    });
  });

  group('real heatmaps from the phone run (private, never in git)', () {
    const hmDir = 'private/edge_results/docaligner_heatmaps';
    const cornersFile = 'test/fixtures/corners.json';
    final missing = !Directory(hmDir).existsSync() || !File(cornersFile).existsSync();

    test('at least 17 of 21 fixtures within 3% of the diagonal, no cut over 3%, same misses as the spike', () {
      final fixtures = (jsonDecode(File(cornersFile).readAsStringSync())['fixtures'] as List).cast<Map<String, dynamic>>();
      expect(fixtures, hasLength(21));
      var passes = 0, cuts = 0;
      final misses = <String>[];
      for (final f in fixtures) {
        final w = f['width'] as int, h = f['height'] as int;
        final bytes = File('$hmDir/${f['file']}.f32').readAsBytesSync();
        final hm = Float32List.fromList(bytes.buffer.asFloat32List(bytes.offsetInBytes, bytes.length ~/ 4));
        expect(hm, hasLength(4 * 128 * 128), reason: '${f['id']} heatmap size');
        final d = detectionFromHeatmap(hm, w, h);
        final norm = [for (final v in f['corners'] as List) (v as num).toDouble()];
        final gt = [for (var i = 0; i < 8; i++) norm[i] * (i.isEven ? w : h)];
        final s = scoreFixture(
            expectFullFrame: f['expect'] == 'full_frame',
            gt: gt,
            det: d.corners.xy,
            usedFallback: d.usedFallback,
            diag: math.sqrt(w * w + h * h.toDouble()));
        if (s.pass) {
          passes++;
        } else {
          misses.add(f['id'] as String);
        }
        if (s.cut > 0.03) cuts++;
        // ignore: avoid_print
        print('${f['id']} pass=${s.pass} err=${(100 * s.cornerErr).toStringAsFixed(2)}% '
            'cut=${(100 * s.cut).toStringAsFixed(2)}% conf=${d.confidence.toStringAsFixed(3)} fallback=${d.usedFallback}');
      }
      // ignore: avoid_print
      print('REAL HEATMAPS: $passes/21 pass, $cuts cuts over 3%, misses $misses');
      expect(passes, greaterThanOrEqualTo(17));
      expect(cuts, 0);
      expect(misses..sort(), ['f10', 'f17', 'f18', 'f19']);
    },
        skip: missing
            ? 'private/edge_results/docaligner_heatmaps (git-ignored phone results) is missing on this machine'
            : false);
  });
}
