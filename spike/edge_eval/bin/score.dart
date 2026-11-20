// Host scorer for the Task 1C edge-model gate.
//
//   dart run bin/score.dart <corners.json> <results dir> [--detail <variant>]
//       [--params demo|utils] [--threshold <t>] [--center faithful|map]
//   dart run bin/score.dart <corners.json> <results dir> --u2netp [--threshold <t>]
//       (round 2: u2netp.json + u2netp_masks/*.bin; geometry re-run from the masks)
//
// Reads test/fixtures/corners.json and the phone's private/edge_results/*.json,
// re-runs the post-processing from the raw top-K rows, and prints per variant:
// pass count vs the 19/21 bar, the ID screenshots, timing medians, a
// confidence-threshold sweep, and (with --detail) the per-fixture table.
// Output is summary numbers only (no pixels, no segments).
import 'dart:io';
import 'dart:math' as math;

import 'package:edge_eval/edge_eval.dart';
import 'package:edge_eval/src/eval.dart';

String pct(double v) => (100 * v).toStringAsFixed(2);
String ms(int us) => (us / 1000).toStringAsFixed(0);

void main(List<String> args) {
  if (args.length < 2) {
    stderr.writeln('usage: score.dart <corners.json> <results dir> [--detail V] [--params demo|utils] '
        '[--threshold t] [--center faithful|map]');
    exit(2);
  }
  String? opt(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final fixtures = loadFixtures(args[0]);
  final files = Directory(args[1]).listSync().whereType<File>().where((f) => f.path.endsWith('.json') && f.uri.pathSegments.last.startsWith('M-LSD')).toList()
    ..sort((a, b) => a.path.compareTo(b.path));
  final paramsSel = opt('--params');
  final threshold = double.tryParse(opt('--threshold') ?? '') ?? 0.0;
  final faithful = (opt('--center') ?? 'faithful') == 'faithful';
  final detail = opt('--detail');
  if (args.contains('--u2netp')) {
    final d = args[1];
    scoreHost('u2netp', 'rules: mask >= 128, largest 4-connected region (>= 1% of mask), hull -> 4 sides by least added area, confidence = region area / quad area, region touching all 4 borders -> full frame',
        (t) => evalU2netp('$d/u2netp.json', '$d/u2netp_masks', fixtures, threshold: t), threshold);
    return;
  }
  if (args.contains('--docaligner')) {
    final d = args[1];
    scoreHost('docaligner', 'rules: DocAligner heatmap_reg postprocess (bilinear to full size, < 0.3 -> 0, Otsu, largest external contour centroid), '
        'channels 0..3 = TL,TR,BR,BL, fewer than 4 corners -> full frame, confidence = weakest channel peak',
        (t) => evalDocAligner('$d/docaligner.json', '$d/docaligner_heatmaps', fixtures, threshold: t), threshold);
    return;
  }
  final paramSets = paramsSel == null ? MlsdParams.all : MlsdParams.all.where((p) => p.name == paramsSel).toList();

  stdout.writeln('fixtures: ${fixtures.length} (quad: ${fixtures.where((f) => !f.expectFullFrame).length}, '
      'full_frame: ${fixtures.where((f) => f.expectFullFrame).length}); bar: >= 19/21, tol 3% of diagonal');
  stdout.writeln('center: ${faithful ? 'faithful (128,128)' : 'map center'}; threshold: $threshold');

  // 1. Reproducibility: host re-run (demo params, threshold 0) vs the phone's own result.
  stdout.writeln('\n== reproducibility (host re-run, demo params, thr 0, vs phone candidate quad)');
  for (final f in files) {
    final v = evalVariant(f.path, fixtures, params: MlsdParams.demo, threshold: 0.0);
    if (v.error != null) continue;
    var maxDiff = 0.0, mismatch = 0;
    for (final e in v.images) {
      final h = e.detection.candidate, p = e.phoneQuad;
      if ((h == null) != (p == null)) {
        mismatch++;
        continue;
      }
      if (h == null) continue;
      for (var k = 0; k < 8; k++) {
        maxDiff = math.max(maxDiff, (h[k] - p![k]).abs());
      }
    }
    stdout.writeln('${v.variant}: images=${v.images.length} null-mismatch=$mismatch max |host-phone| = '
        '${maxDiff.toStringAsFixed(3)} px');
  }

  // 2. Summary per variant x parameter set.
  stdout.writeln('\n== summary (threshold $threshold)');
  stdout.writeln('variant | params | model bytes | input | pass/21 | IDs fallback | fallbacks/21 | '
      'median total ms | max total ms | median decode ms | median infer ms | median post ms');
  for (final f in files) {
    for (final p in paramSets) {
      final v = evalVariant(f.path, fixtures, params: p, threshold: threshold, faithfulCenter: faithful);
      if (v.error != null) {
        stdout.writeln('${v.variant} | ${p.name} | ${v.modelBytes} | - | FAIL: ${v.error}');
        continue;
      }
      final tot = [for (final e in v.images) e.us['total']!];
      stdout.writeln('${v.variant} | ${p.name} | ${v.modelBytes} | ${v.inputShape} | ${v.passCount}/21 | '
          '${v.ids.where((e) => e.detection.usedFallback).length}/${v.ids.length} | '
          '${v.fixtures.where((e) => e.detection.usedFallback).length} | '
          '${ms(medianInt(tot))} | ${ms(tot.reduce(math.max))} | '
          '${ms(medianInt([for (final e in v.images) e.us['decode']!]))} | '
          '${ms(medianInt([for (final e in v.images) e.us['inference']!]))} | '
          '${ms(medianInt([for (final e in v.images) e.us['post']!]))}');
    }
  }

  // 3. Threshold sweep (one global threshold, never per fixture).
  stdout.writeln('\n== confidence-threshold sweep (pass/21, IDs fallback, fixtures falling back)');
  for (final f in files) {
    for (final p in paramSets) {
      final v0 = evalVariant(f.path, fixtures, params: p, threshold: 0.0, faithfulCenter: faithful);
      if (v0.error != null) continue;
      final confs = <double>{0.0, for (final e in v0.images) e.detection.confidence}.toList()..sort();
      final parts = <String>[];
      var best = -1;
      String bestAt = '';
      for (final c in confs) {
        // threshold just above c: images with confidence <= c fall back
        final t = c == 0.0 ? 0.0 : c + 1e-9;
        final v = evalVariant(f.path, fixtures, params: p, threshold: t, faithfulCenter: faithful);
        final ids = v.ids.where((e) => e.detection.usedFallback).length;
        final fb = v.fixtures.where((e) => e.detection.usedFallback).length;
        parts.add('t>${c.toStringAsFixed(3)}: ${v.passCount}/21 ids $ids/${v.ids.length} fb $fb');
        final key = v.passCount * 10 + ids;
        if (key > best) {
          best = key;
          bestAt = 'best: threshold just above ${c.toStringAsFixed(4)} -> ${v.passCount}/21, IDs $ids/${v.ids.length}, '
              'fallbacks $fb';
        }
      }
      stdout.writeln('${v0.variant} ${p.name}: $bestAt');
      stdout.writeln('   ${parts.join(' | ')}');
    }
  }

  // 4. Per-fixture detail.
  if (detail != null) {
    final f = files.firstWhere((f) => f.path.contains(detail));
    for (final p in paramSets) {
      final v = evalVariant(f.path, fixtures, params: p, threshold: threshold, faithfulCenter: faithful);
      stdout.writeln('\n== detail ${v.variant} params=${p.name} threshold=$threshold');
      stdout.writeln('id | expect | max corner err % | inward cut % | fallback | conf | squares | total ms | pass');
      for (final e in v.fixtures) {
        final s = e.score!;
        stdout.writeln('${e.fixture!.id} | ${e.fixture!.expectFullFrame ? 'full_frame' : 'quad'} | ${pct(s.cornerErr)} | '
            '${pct(s.cut)} | ${e.detection.usedFallback ? 'yes' : 'no'} | ${e.detection.confidence.toStringAsFixed(3)} | '
            '${e.detection.squareCount} | ${ms(e.us['total']!)} | ${s.pass ? 'PASS' : 'FAIL'}');
      }
      for (final e in v.ids) {
        // Only the pass/fail line and corner numbers for the IDs (scope rule).
        final w = e.srcW, h = e.srcH;
        final cand = e.detection.candidate;
        final err = cand == null
            ? 0.0
            : cornerErrorPx(fullFrame(w, h), cand) / math.sqrt(w * w + h * h);
        stdout.writeln('ID | full_frame | candidate vs full frame ${pct(err)} % | fallback ${e.detection.usedFallback ? 'yes' : 'no'} '
            '| conf ${e.detection.confidence.toStringAsFixed(3)} | ${e.detection.usedFallback ? 'PASS' : 'FAIL'}');
      }
      stdout.writeln('pass ${v.passCount}/21, IDs full frame: ${v.idsFullFrame ? 'yes' : 'no'}');
    }
  }
}

void scoreHost(String label, String rules, VariantEval Function(double t) ev, double threshold) {
  stdout.writeln('$label; $rules; threshold: $threshold');

  final v0 = ev(0.0);
  var maxDiff = 0.0, mismatch = 0;
  for (final e in v0.images) {
    final h = e.detection.candidate, p = e.phoneQuad;
    if ((h == null) != (p == null)) {
      mismatch++;
      continue;
    }
    if (h == null) continue;
    for (var k = 0; k < 8; k++) {
      maxDiff = math.max(maxDiff, (h[k] - p![k]).abs());
    }
  }
  stdout.writeln('\n== reproducibility (host geometry from the pulled model outputs vs phone candidate, thr 0)');
  stdout.writeln('images=${v0.images.length} null-mismatch=$mismatch max |host-phone| = ${maxDiff.toStringAsFixed(3)} px');

  final v = ev(threshold);
  final tot = [for (final e in v.images) e.us['total']!];
  stdout.writeln('\n== summary (threshold $threshold)');
  stdout.writeln('model bytes | input | pass/21 | IDs fallback | fallbacks/21 | median total ms | max total ms | '
      'median decode ms | median resize ms | median infer ms | max infer ms | median post ms');
  stdout.writeln('${v.modelBytes} | ${v.inputShape} | ${v.passCount}/21 | ${v.ids.where((e) => e.detection.usedFallback).length}/${v.ids.length} | '
      '${v.fixtures.where((e) => e.detection.usedFallback).length} | ${ms(medianInt(tot))} | ${ms(tot.reduce(math.max))} | '
      '${ms(medianInt([for (final e in v.images) e.us['decode']!]))} | '
      '${ms(medianInt([for (final e in v.images) e.us['resize']!]))} | '
      '${ms(medianInt([for (final e in v.images) e.us['inference']!]))} | '
      '${ms([for (final e in v.images) e.us['inference']!].reduce(math.max))} | '
      '${ms(medianInt([for (final e in v.images) e.us['post']!]))}');

  stdout.writeln('\n== confidence-threshold sweep (pass/21, IDs fallback, fixtures falling back)');
  final confs = <double>{0.0, for (final e in v0.images) e.detection.confidence}.toList()..sort();
  final parts = <String>[];
  var best = -1;
  var bestAt = '';
  for (final c in confs) {
    final t = c == 0.0 ? 0.0 : c + 1e-9;
    final vt = ev(t);
    final ids = vt.ids.where((e) => e.detection.usedFallback).length;
    final fb = vt.fixtures.where((e) => e.detection.usedFallback).length;
    parts.add('t>${c.toStringAsFixed(3)}: ${vt.passCount}/21 ids $ids/${vt.ids.length} fb $fb');
    final key = vt.passCount * 10 + ids;
    if (key > best) {
      best = key;
      bestAt = 'best: threshold just above ${c.toStringAsFixed(4)} -> ${vt.passCount}/21, IDs $ids/${vt.ids.length}, fallbacks $fb';
    }
  }
  stdout.writeln(bestAt);
  stdout.writeln('   ${parts.join(' | ')}');

  stdout.writeln('\n== detail $label threshold=$threshold');
  stdout.writeln('id | expect | max corner err % | inward cut % | fallback | border rule | conf | '
      '${label == 'docaligner' ? 'corners found' : 'region px'} | total ms | pass');
  for (final e in v.fixtures) {
    final s = e.score!;
    stdout.writeln('${e.fixture!.id} | ${e.fixture!.expectFullFrame ? 'full_frame' : 'quad'} | ${pct(s.cornerErr)} | '
        '${pct(s.cut)} | ${e.detection.usedFallback ? 'yes' : 'no'} | ${e.detection.candidateScore == 1.0 ? 'yes' : 'no'} | '
        '${e.detection.confidence.toStringAsFixed(3)} | ${label == 'docaligner' ? e.detection.squareCount : e.detection.mergedCount} | '
        '${ms(e.us['total']!)} | ${s.pass ? 'PASS' : 'FAIL'}');
  }
  for (final e in v.ids) {
    final w = e.srcW, h = e.srcH;
    final cand = e.detection.candidate;
    final err = cand == null ? 0.0 : cornerErrorPx(fullFrame(w, h), cand) / math.sqrt(w * w + h * h);
    stdout.writeln('ID | full_frame | candidate vs full frame ${pct(err)} % | fallback ${e.detection.usedFallback ? 'yes' : 'no'} '
        '| border rule ${e.detection.candidateScore == 1.0 ? 'yes' : 'no'} | conf ${e.detection.confidence.toStringAsFixed(3)} '
        '| ${e.detection.usedFallback ? 'PASS' : 'FAIL'}');
  }
  stdout.writeln('pass ${v.passCount}/21, IDs full frame: ${v.idsFullFrame ? 'yes' : 'no'}');
}
