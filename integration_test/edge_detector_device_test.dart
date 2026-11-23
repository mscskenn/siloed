@Tags(['device'])
library;

// Task 12 device test (ruling R4: the controller runs it with John, not the
// implementer). Real model, real ONNX Runtime, the 21 fixtures.
//
// Needs the fixtures in the app's files dir (debug build only):
//   tool/push_fixtures.sh        (pushes every file named in corners.json + corners.json)
// Run:
//   flutter test integration_test/edge_detector_device_test.dart -d <phone>
// (this overwrites build/app/outputs/flutter-apk/app-debug.apk: rebuild before installing the app)
//
// Bar (Task 1 outcome): >= 17 of 21 within 3% of the diagonal, zero results
// cutting more than 3% inside the paper, at threshold 0.70.
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:dockeeper/ai/cleanup_engine.dart';
import 'package:dockeeper/ai/edge_detector.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;
import 'package:path_provider/path_provider.dart';

import '../test/ai/edge_scorer.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('Task 12: DocAligner edge detection on the 21 fixtures', (tester) async {
    final files = await getApplicationSupportDirectory();
    final dir = Directory('${files.path}/fixtures');
    final cornersFile = File('${dir.path}/corners.json');
    expect(cornersFile.existsSync(), isTrue, reason: 'run tool/push_fixtures.sh first');
    final fixtures = (jsonDecode(cornersFile.readAsStringSync())['fixtures'] as List).cast<Map<String, dynamic>>();
    expect(fixtures, hasLength(21));

    final model = OnnxHeatmapModel();
    final detector = DocAlignerEdgeDetector(model: model);
    try {
      // Session creation on its own, so the per-fixture times below exclude it.
      final swSession = Stopwatch()..start();
      await model.warmUp();
      // ignore: avoid_print
      print('EDGE session-creation ms: ${swSession.elapsedMilliseconds}');
      var passes = 0, cuts = 0;
      final misses = <String>[];
      for (final f in fixtures) {
        final bytes = File('${dir.path}/${f['file']}').readAsBytesSync();
        final w = f['width'] as int, h = f['height'] as int;
        final sw = Stopwatch()..start();
        final d = await detector.detect(bytes);
        final ms = sw.elapsedMilliseconds;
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
        print('EDGE ${f['id']} pass=${s.pass} err=${(100 * s.cornerErr).toStringAsFixed(2)}% '
            'cut=${(100 * s.cut).toStringAsFixed(2)}% conf=${d.confidence.toStringAsFixed(3)} '
            'fallback=${d.usedFallback} ${ms}ms corners=${d.corners.xy.map((v) => v.round()).toList()}');
      }
      // ignore: avoid_print
      print('EDGE RESULT: $passes/21 pass, $cuts cuts over 3%, misses $misses');
      expect(passes, greaterThanOrEqualTo(17));
      expect(cuts, 0);
      expect(misses..sort(), ['f10', 'f17', 'f18', 'f19']);

      // A blank white image has no page: full frame, flagged for a corner check.
      final m = cv.Mat.fromList(600, 800, cv.MatType.CV_8UC3, Uint8List(600 * 800 * 3)..fillRange(0, 600 * 800 * 3, 255));
      final (ok, png) = cv.imencode('.png', m);
      m.dispose();
      expect(ok, isTrue);
      final blank = await detector.detect(Uint8List.fromList(png));
      // ignore: avoid_print
      print('EDGE blank white: conf=${blank.confidence.toStringAsFixed(3)} fallback=${blank.usedFallback}');
      expect(blank.usedFallback, isTrue);
      expect(blank.corners.xy, Corners.fullFrame(800, 600).xy);
    } finally {
      await detector.dispose();
    }
  }, timeout: const Timeout(Duration(minutes: 20)));
}
