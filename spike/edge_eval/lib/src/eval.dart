import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'detect.dart';
import 'docaligner.dart';
import 'maskquad.dart';
import 'mlsd.dart';
import 'score.dart';

/// One hand-marked fixture from test/fixtures/corners.json.
class Fixture {
  Fixture(this.id, this.file, this.width, this.height, this.expectFullFrame, this.cornersNorm, this.doc);
  final String id, file, doc;
  final int width, height;
  final bool expectFullFrame;
  final List<double> cornersNorm;

  List<double> cornersPx() => [
        for (var k = 0; k < 4; k++) ...[cornersNorm[2 * k] * width, cornersNorm[2 * k + 1] * height]
      ];
  double get diag => math.sqrt(width * width + height * height.toDouble());
}

List<Fixture> loadFixtures(String cornersJsonPath) {
  final j = jsonDecode(File(cornersJsonPath).readAsStringSync()) as Map<String, dynamic>;
  return [
    for (final f in (j['fixtures'] as List).cast<Map<String, dynamic>>())
      Fixture(
        f['id'] as String,
        f['file'] as String,
        f['width'] as int,
        f['height'] as int,
        f['expect'] == 'full_frame',
        [for (final v in f['corners'] as List) (v as num).toDouble()],
        f['doc'] as String,
      )
  ];
}

/// Raw top-K rows written by the phone: [y, x, score, sdx, sdy, edx, edy].
List<Seg> segmentsFromRaw(List raw, double scoreThr, {double distThr = 20.0}) {
  final out = <Seg>[];
  for (final r in raw.cast<List>()) {
    final y = (r[0] as num).toDouble(), x = (r[1] as num).toDouble(), s = (r[2] as num).toDouble();
    final sx = (r[3] as num).toDouble(), sy = (r[4] as num).toDouble();
    final ex = (r[5] as num).toDouble(), ey = (r[6] as num).toDouble();
    final dist = math.sqrt((sx - ex) * (sx - ex) + (sy - ey) * (sy - ey));
    if (s > scoreThr && dist > distThr) out.add(Seg(x + sx, y + sy, x + ex, y + ey));
  }
  return out;
}

/// One image of one phone run, re-scored on the host.
class ImageEval {
  ImageEval({
    required this.file,
    required this.group,
    required this.fixture,
    required this.detection,
    required this.phoneQuad,
    required this.us,
    required this.srcW,
    required this.srcH,
    this.score,
  });
  final String file, group;
  final double srcW, srcH;
  final Fixture? fixture; // null for the ID screenshots
  final Detection detection;
  final List<double>? phoneQuad; // the phone's own result (demo params, thr 0)
  final Map<String, int> us;
  final FixtureScore? score;
}

class VariantEval {
  VariantEval(this.variant, this.modelBytes, this.inputShape, this.outputs, this.images, this.error);
  final String variant;
  final int modelBytes;
  final List<int>? inputShape;
  final List outputs;
  final List<ImageEval> images;
  final String? error;

  Iterable<ImageEval> get fixtures => images.where((e) => e.fixture != null);
  Iterable<ImageEval> get ids => images.where((e) => e.group == 'ids');
  int get passCount => fixtures.where((e) => e.score!.pass).length;
  bool get idsFullFrame => ids.isNotEmpty && ids.every((e) => e.detection.usedFallback);
}

int medianInt(List<int> v) {
  if (v.isEmpty) return -1;
  final s = [...v]..sort();
  return s[s.length ~/ 2];
}

VariantEval evalVariant(
  String resultJsonPath,
  List<Fixture> fixtures, {
  required MlsdParams params,
  required double threshold,
  bool faithfulCenter = true,
}) {
  final j = jsonDecode(File(resultJsonPath).readAsStringSync()) as Map<String, dynamic>;
  final variant = j['variant'] as String;
  if (j['error'] != null) {
    return VariantEval(variant, j['modelBytes'] as int, null, const [], const [], j['error'] as String);
  }
  final input = j['inputSize'] as int;
  final byFile = {for (final f in fixtures) f.file: f};
  final out = <ImageEval>[];
  for (final im in (j['images'] as List).cast<Map<String, dynamic>>()) {
    final file = im['file'] as String;
    final group = im['group'] as String;
    if (im['error'] != null) continue;
    final srcW = (im['srcW'] as num).toDouble(), srcH = (im['srcH'] as num).toDouble();
    final segs = segmentsFromRaw(im['raw'] as List, params.score);
    final det = detectQuad(segs,
        inputSize: input,
        srcW: srcW,
        srcH: srcH,
        params: params,
        confidenceThreshold: threshold,
        faithfulCenter: faithfulCenter);
    final fx = group == 'fixtures' ? byFile[file] : null;
    if (group == 'fixtures' && fx == null) throw StateError('no fixture entry for $file');
    if (fx != null && (fx.width != srcW || fx.height != srcH)) {
      throw StateError('${fx.id}: size ${srcW}x$srcH differs from corners.json ${fx.width}x${fx.height}');
    }
    final pd = (im['det'] as Map<String, dynamic>)['candidate'];
    out.add(ImageEval(
      file: file,
      group: group,
      fixture: fx,
      detection: det,
      phoneQuad: pd == null ? null : [for (final v in pd as List) (v as num).toDouble()],
      srcW: srcW,
      srcH: srcH,
      us: (im['us'] as Map).map((k, v) => MapEntry(k as String, v as int)),
      score: fx == null
          ? null
          : scoreFixture(
              expectFullFrame: fx.expectFullFrame,
              gt: fx.cornersPx(),
              det: det.quad,
              usedFallback: det.usedFallback,
              diag: fx.diag),
    ));
  }
  out.sort((a, b) => (a.fixture?.id ?? 'z${a.file}').compareTo(b.fixture?.id ?? 'z${b.file}'));
  return VariantEval(variant, j['modelBytes'] as int, [1, input, input, 4], j['outputs'] as List, out, null);
}

/// Round 2: u2netp. Re-runs the mask -> quad geometry on the host from the
/// pulled 320x320 masks (`<masksDir>/<file>.bin`), with one global threshold.
VariantEval evalU2netp(String resultJsonPath, String masksDir, List<Fixture> fixtures, {required double threshold}) {
  return _evalFromModelOutput(resultJsonPath, fixtures, (im, size, srcW, srcH) {
    final file = im['file'] as String;
    final mask = File('$masksDir/$file.bin').readAsBytesSync();
    if (mask.length != size * size) throw StateError('$file: mask has ${mask.length} bytes');
    return detectFromMask(mask, size, size, srcW: srcW, srcH: srcH, confidenceThreshold: threshold);
  });
}

/// Round 3: DocAligner. Re-runs the heatmap -> corners post-processing on the
/// host from the pulled raw heatmaps (`<heatmapsDir>/<file>.f32`, float32,
/// shape `heatmapShape` [1, 4, H, W]).
VariantEval evalDocAligner(String resultJsonPath, String heatmapsDir, List<Fixture> fixtures, {required double threshold}) {
  return _evalFromModelOutput(resultJsonPath, fixtures, (im, size, srcW, srcH) {
    final file = im['file'] as String;
    final shape = [for (final v in im['heatmapShape'] as List) v as int];
    final bytes = File('$heatmapsDir/$file.f32').readAsBytesSync();
    final hm = bytes.buffer.asFloat32List(bytes.offsetInBytes, bytes.length ~/ 4);
    if (hm.length != shape[1] * shape[2] * shape[3]) throw StateError('$file: heatmap has ${hm.length} values');
    return detectFromHeatmap(Float32List.fromList(hm), shape[2], shape[3], srcW.toInt(), srcH.toInt(),
        confidenceThreshold: threshold);
  });
}

VariantEval _evalFromModelOutput(String resultJsonPath, List<Fixture> fixtures,
    Detection Function(Map<String, dynamic> im, int size, double srcW, double srcH) detect) {
  final j = jsonDecode(File(resultJsonPath).readAsStringSync()) as Map<String, dynamic>;
  final size = j['inputSize'] as int;
  final byFile = {for (final f in fixtures) f.file: f};
  final out = <ImageEval>[];
  for (final im in (j['images'] as List).cast<Map<String, dynamic>>()) {
    final file = im['file'] as String;
    final group = im['group'] as String;
    final srcW = (im['srcW'] as num).toDouble(), srcH = (im['srcH'] as num).toDouble();
    final det = detect(im, size, srcW, srcH);
    final fx = group == 'fixtures' ? byFile[file] : null;
    if (group == 'fixtures' && fx == null) throw StateError('no fixture entry for $file');
    if (fx != null && (fx.width != srcW || fx.height != srcH)) {
      throw StateError('${fx.id}: size ${srcW}x$srcH differs from corners.json ${fx.width}x${fx.height}');
    }
    final pd = (im['det'] as Map<String, dynamic>)['candidate'];
    out.add(ImageEval(
      file: file,
      group: group,
      fixture: fx,
      detection: det,
      phoneQuad: pd == null ? null : [for (final v in pd as List) (v as num).toDouble()],
      srcW: srcW,
      srcH: srcH,
      us: (im['us'] as Map).map((k, v) => MapEntry(k as String, v as int)),
      score: fx == null
          ? null
          : scoreFixture(
              expectFullFrame: fx.expectFullFrame,
              gt: fx.cornersPx(),
              det: det.quad,
              usedFallback: det.usedFallback,
              diag: fx.diag),
    ));
  }
  out.sort((a, b) => (a.fixture?.id ?? 'z${a.file}').compareTo(b.fixture?.id ?? 'z${b.file}'));
  return VariantEval(j['variant'] as String, j['modelBytes'] as int, [1, 3, size, size], j['outputs'] as List, out, null);
}
