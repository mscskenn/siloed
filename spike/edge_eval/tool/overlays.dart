// Review overlays for the developer (host only; output stays in private/).
//
//   dart run tool/overlays.dart <corners.json> <fixtures dir> <result json> <out dir>
//       [--params demo|utils] [--threshold t] [--center faithful|map] [--tag name]
//   dart run tool/overlays.dart <corners.json> <fixtures dir> <u2netp.json> <out dir> --u2netp [--threshold t]
//       (round 2: also writes <id>_u2netp_mask.png, the 320x320 saliency mask upscaled to the overlay size)
//   dart run tool/overlays.dart <corners.json> <fixtures dir> <docaligner.json> <out dir> --docaligner [--threshold t]
//       (round 3: <id>_docaligner.jpg)
//
// For each fixture (not the ID screenshots): the photo, long edge 1000 px, with
// the marked paper quad in green and the detected quad in red (orange when the
// candidate was rejected and the result fell back to full frame). JPEG.
import 'dart:io';
import 'dart:math' as math;

import 'package:edge_eval/edge_eval.dart';
import 'package:edge_eval/src/eval.dart';
import 'package:image/image.dart' as img;

void drawQuad(img.Image im, List<double> q, double s, img.Color c, int thick) {
  for (var k = 0; k < 4; k++) {
    final a = k, b = (k + 1) % 4;
    img.drawLine(im,
        x1: (q[2 * a] * s).round(),
        y1: (q[2 * a + 1] * s).round(),
        x2: (q[2 * b] * s).round(),
        y2: (q[2 * b + 1] * s).round(),
        color: c,
        thickness: thick);
  }
}

void main(List<String> args) {
  String? opt(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final fixtures = loadFixtures(args[0]);
  final fixDir = args[1];
  final resultPath = args[2];
  final outDir = Directory(args[3])..createSync(recursive: true);
  final params = MlsdParams.all.firstWhere((p) => p.name == (opt('--params') ?? 'demo'));
  final threshold = double.tryParse(opt('--threshold') ?? '') ?? 0.0;
  final faithful = (opt('--center') ?? 'faithful') == 'faithful';
  final tag = opt('--tag') ?? '';
  final u2 = args.contains('--u2netp');
  final masksDir = '${File(resultPath).parent.path}/u2netp_masks';
  final da = args.contains('--docaligner');
  final v = da
      ? evalDocAligner(resultPath, '${File(resultPath).parent.path}/docaligner_heatmaps', fixtures, threshold: threshold)
      : u2
      ? evalU2netp(resultPath, masksDir, fixtures, threshold: threshold)
      : evalVariant(resultPath, fixtures, params: params, threshold: threshold, faithfulCenter: faithful);
  for (final e in v.fixtures) {
    final fx = e.fixture!;
    final src = img.decodeJpg(File('$fixDir/${fx.file}').readAsBytesSync())!;
    final s = 1000 / math.max(src.width, src.height);
    final small = img.copyResize(src, width: (src.width * s).round(), height: (src.height * s).round());
    drawQuad(small, fx.cornersPx(), s, img.ColorRgb8(0, 220, 0), 3);
    if (e.detection.usedFallback && e.detection.candidate != null) {
      drawQuad(small, e.detection.candidate!, s, img.ColorRgb8(255, 150, 0), 3);
    }
    drawQuad(small, e.detection.quad, s, img.ColorRgb8(230, 0, 0), 3);
    final name = da ? '${fx.id}_docaligner$tag.jpg' : u2 ? '${fx.id}_u2netp$tag.jpg' : '${fx.id}_${v.variant}_${params.name}$tag.jpg';
    if (u2) {
      final m = File('$masksDir/${fx.file}.bin').readAsBytesSync();
      final mi = img.Image.fromBytes(width: 320, height: 320, bytes: m.buffer, numChannels: 1);
      final up = img.copyResize(mi, width: small.width, height: small.height, interpolation: img.Interpolation.linear);
      File('${outDir.path}/${fx.id}_u2netp_mask.png').writeAsBytesSync(img.encodePng(up));
    }
    File('${outDir.path}/$name').writeAsBytesSync(img.encodeJpg(small, quality: 85));
    stdout.writeln('wrote $name (${e.score!.pass ? 'PASS' : 'FAIL'})');
  }
}
