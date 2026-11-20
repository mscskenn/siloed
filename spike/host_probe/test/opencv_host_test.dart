import 'package:dartcv4/dartcv.dart' as cv;
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('host: opencv_dart small warpPerspective', () {
    final src = cv.Mat.zeros(200, 300, cv.MatType.CV_8UC3);
    cv.randu(src, cv.Scalar.all(0), cv.Scalar.all(255));
    final m = cv.getPerspectiveTransform2f(
        cv.VecPoint2f.fromList([cv.Point2f(10, 10), cv.Point2f(290, 15), cv.Point2f(285, 190), cv.Point2f(5, 195)]),
        cv.VecPoint2f.fromList([cv.Point2f(0, 0), cv.Point2f(249, 0), cv.Point2f(249, 149), cv.Point2f(0, 149)]));
    final out = cv.warpPerspective(src, m, (250, 150));
    expect(out.cols, 250);
    expect(out.rows, 150);
    // ignore: avoid_print
    print('HOST opencv ${cv.openCvVersion()} warp OK ${out.cols}x${out.rows}');
  });
}
