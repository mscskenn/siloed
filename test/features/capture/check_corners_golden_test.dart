// Task 16 / handoff section 10: a golden of the Check corners screen in
// English at 390 x 844, so later changes do not drift from the design.
import 'dart:typed_data';

import 'package:dockeeper/features/capture/capture_review.dart';
import 'package:dockeeper/features/capture/captured_photo.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../ui_helpers.dart';

/// A 300 x 400 "receipt" on a table: pale page, a few dark lines.
Uint8List _receipt() {
  final m = cv.Mat.zeros(400, 300, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(99, 122, 140, 0));
  cv.fillPoly(
    m,
    cv.VecVecPoint.fromList([
      [cv.Point(40, 30), cv.Point(250, 40), cv.Point(240, 360), cv.Point(30, 350)],
    ]),
    cv.Scalar(241, 248, 251, 0),
  );
  for (var i = 0; i < 6; i++) {
    cv.line(m, cv.Point(70, 110 + i * 35), cv.Point(190 - (i % 3) * 20, 112 + i * 35), cv.Scalar(102, 53, 59, 0), thickness: 3);
  }
  final (ok, out) = cv.imencode('.jpg', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

/// The bundled fonts, so the golden shows the real text and not test boxes.
Future<void> _loadFonts() async {
  for (final (family, files) in [
    ('AtkinsonHyperlegible', ['AtkinsonHyperlegible-Regular.ttf', 'AtkinsonHyperlegible-Bold.ttf']),
    ('SourceSerif4', ['SourceSerif4-Semibold.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
}

void main() {
  testWidgets('Check corners, English, 390 x 844', (tester) async {
    setWindow(tester, width: 390, height: 844);
    await tester.runAsync(_loadFonts);
    final bytes = _receipt();
    final first = await tester.runAsync(() => CapturedPhoto.open(bytes));
    final second = await tester.runAsync(() => CapturedPhoto.open(bytes));
    final pages = [
      ReviewPage(first!, [40, 30, 250, 40, 240, 360, 30, 350]),
      ReviewPage(second!, [40, 30, 250, 40, 240, 360, 30, 350]),
    ];
    await tester.pumpWidget(
      testApp(
        home: CaptureReview(
          pages: pages,
          current: 1,
          busy: false,
          notice: null,
          onSelect: (_) {},
          onChanged: (_) {},
          onWholePhoto: () {},
          onRotate: () {},
          onAddPage: () {},
          onRetake: () {},
          onSave: () {},
          onCancel: () {},
        ),
      ),
    );
    await tester.pump();
    final context = tester.element(find.byType(CaptureReview));
    await tester.runAsync(() async {
      for (final p in pages) {
        await precacheImage(p.previewImage, context);
        await precacheImage(ResizeImage(p.previewImage, width: 92), context);
      }
    });
    await tester.pump();
    await expectLater(
      find.byType(CaptureReview),
      matchesGoldenFile('goldens/check_corners_en.png'),
    );
  });
}
