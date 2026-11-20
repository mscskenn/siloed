// Item 3: opencv_dart on the phone (arm64).
import 'dart:typed_data';

import 'package:dartcv4/dartcv.dart' as cv;
import 'package:dockeeper_spike/jpeg_util.dart';
import 'package:dockeeper_spike/spike_util.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('item 3: opencv warpPerspective 12 MP + JPEG 4:4:4',
      (tester) async {
    dk('ITEM3 opencv version: ${cv.openCvVersion()}');

    // Synthetic 4032x3024 noisy BGR image (noise is the worst case for JPEG).
    final src = cv.Mat.zeros(3024, 4032, cv.MatType.CV_8UC3);
    cv.randu(src, cv.Scalar.all(0), cv.Scalar.all(255));
    dk('ITEM3 source mat ${src.cols}x${src.rows} type=${src.type}');

    // Encode source to JPEG, then time the decode separately.
    final (ok0, srcJpeg) = cv.imencode('.jpg', src,
        params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 90]));
    expect(ok0, isTrue);
    dk('ITEM3 12 MP source JPEG bytes=${srcJpeg.length}');
    cv.Mat? decoded;
    final decUs = await timeRuns(3, () async {
      decoded?.dispose();
      decoded = cv.imdecode(srcJpeg, cv.IMREAD_COLOR);
    });
    dk('ITEM3 imdecode 12 MP JPEG (not part of the warp target): ${fmtMs(decUs)} '
        '-> ${decoded!.cols}x${decoded!.rows}');

    // warpPerspective: a slightly skewed quad -> 3800x2800 rectangle.
    final srcPts = cv.VecPoint2f.fromList([
      cv.Point2f(180, 140),
      cv.Point2f(3850, 190),
      cv.Point2f(3900, 2850),
      cv.Point2f(130, 2900),
    ]);
    final dstPts = cv.VecPoint2f.fromList([
      cv.Point2f(0, 0),
      cv.Point2f(3799, 0),
      cv.Point2f(3799, 2799),
      cv.Point2f(0, 2799),
    ]);
    final m = cv.getPerspectiveTransform2f(srcPts, dstPts);
    cv.Mat? warped;
    final warpUs = await timeRuns(3, () async {
      warped?.dispose();
      warped = cv.warpPerspective(decoded!, m, (3800, 2800));
    });
    expect(warped!.cols, 3800);
    expect(warped!.rows, 2800);
    dk('ITEM3 warpPerspective 4032x3024 -> ${warped!.cols}x${warped!.rows} '
        '(INTER_LINEAR): ${fmtMs(warpUs)} target <3000 ms -> '
        '${median(warpUs) < 3000000 ? "PASS" : "FAIL"}');

    // JPEG q95: default sampling (control) vs forced 4:4:4. Prove by parsing SOF.
    final (okD, jpgDefault) = cv.imencode('.jpg', warped!,
        params: cv.VecI32.fromList([cv.IMWRITE_JPEG_QUALITY, 95]));
    expect(okD, isTrue);
    final infoDefault = parseJpegSof(Uint8List.fromList(jpgDefault));
    dk('ITEM3 JPEG q95, DEFAULT sampling (control): $infoDefault bytes=${jpgDefault.length}');

    Uint8List? jpg444;
    final encUs = await timeRuns(3, () async {
      final (ok, out) = cv.imencode('.jpg', warped!,
          params: cv.VecI32.fromList([
            cv.IMWRITE_JPEG_QUALITY,
            95,
            cv.IMWRITE_JPEG_SAMPLING_FACTOR,
            cv.IMWRITE_JPEG_SAMPLING_FACTOR_444,
          ]));
      expect(ok, isTrue);
      jpg444 = Uint8List.fromList(out);
    });
    final info444 = parseJpegSof(jpg444!);
    dk('ITEM3 JPEG q95 with IMWRITE_JPEG_SAMPLING_FACTOR=0x${cv.IMWRITE_JPEG_SAMPLING_FACTOR_444.toRadixString(16)}: '
        '$info444 bytes=${jpg444!.length} encode: ${fmtMs(encUs)}');
    dk('ITEM3 4:4:4 proven (all components 1x1): ${info444.all444} -> '
        '${info444.all444 ? "PASS" : "FAIL"}');
    expect(info444.all444, isTrue);

    final back = cv.imdecode(jpg444!, cv.IMREAD_COLOR);
    dk('ITEM3 re-decode of 4:4:4 output: ${back.cols}x${back.rows}');
    expect(back.cols, 3800);
  }, timeout: const Timeout(Duration(minutes: 10)));

  testWidgets('item 3: imdecode vs EXIF orientation', (tester) async {
    final img = cv.Mat.zeros(300, 400, cv.MatType.CV_8UC3); // 400 wide, 300 high
    cv.randu(img, cv.Scalar.all(0), cv.Scalar.all(255));
    final (_, jpg) = cv.imencode('.jpg', img);
    final base = Uint8List.fromList(jpg);
    final o6 = withExifOrientation(base, 6);
    expect(parseJpegSof(o6).width, 400); // stored frame is still 400x300
    final dDefault = cv.imdecode(o6, cv.IMREAD_COLOR);
    final dIgnore =
        cv.imdecode(o6, cv.IMREAD_COLOR | cv.IMREAD_IGNORE_ORIENTATION);
    final dPlain = cv.imdecode(base, cv.IMREAD_COLOR);
    dk('ITEM3 EXIF: stored 400x300. imdecode(no exif)=${dPlain.cols}x${dPlain.rows}; '
        'imdecode(exif orient 6, IMREAD_COLOR)=${dDefault.cols}x${dDefault.rows}; '
        'imdecode(exif orient 6, IMREAD_COLOR|IGNORE_ORIENTATION)=${dIgnore.cols}x${dIgnore.rows}');
    dk('ITEM3 EXIF conclusion: default imdecode '
        '${(dDefault.cols == 300 && dDefault.rows == 400) ? "APPLIES (rotates) EXIF orientation" : "IGNORES EXIF orientation"}; '
        'IGNORE_ORIENTATION flag '
        '${(dIgnore.cols == 400) ? "keeps the stored frame" : "did not keep the stored frame"}');
  });
}
