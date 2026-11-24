// Task 18b / handoff section 10: a golden of the Document view in English at
// 390 x 844, so later changes do not drift from the design. Task 19 adds the
// Print / Share bar and regenerates it.
import 'dart:typed_data';

import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../library/library_support.dart' show ms;
import 'document_support.dart';

/// A 440 x 500 "handwritten receipt": pale page, dark blue strokes.
Uint8List _receipt() {
  final m = cv.Mat.zeros(500, 440, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(248, 253, 255, 0));
  cv.rectangle(
    m,
    cv.Rect(2, 2, 436, 496),
    cv.Scalar(203, 220, 230, 0),
    thickness: 2,
  );
  final ink = cv.Scalar(102, 53, 59, 0);
  cv.putText(
    m,
    'FUNG GARMENT',
    cv.Point(48, 76),
    cv.FONT_HERSHEY_SIMPLEX,
    1.0,
    ink,
    thickness: 3,
  );
  cv.putText(
    m,
    'Repair and Alteration',
    cv.Point(48, 112),
    cv.FONT_HERSHEY_SIMPLEX,
    0.6,
    cv.Scalar(65, 81, 94, 0),
  );
  cv.putText(
    m,
    'C No 20409',
    cv.Point(280, 148),
    cv.FONT_HERSHEY_SIMPLEX,
    0.6,
    cv.Scalar(42, 54, 176, 0),
  );
  for (var i = 0; i < 5; i++) {
    cv.line(
      m,
      cv.Point(48, 192 + i * 52),
      cv.Point(300 - (i % 3) * 40, 188 + i * 52),
      ink,
      thickness: 4,
    );
  }
  final (ok, out) = cv.imencode('.jpg', m);
  m.dispose();
  expect(ok, isTrue);
  return out;
}

Future<void> _loadFonts() async {
  for (final (family, files) in [
    (
      'AtkinsonHyperlegible',
      ['AtkinsonHyperlegible-Regular.ttf', 'AtkinsonHyperlegible-Bold.ttf'],
    ),
    ('SourceSerif4', ['SourceSerif4-Semibold.ttf']),
    ('JetBrainsMono', ['JetBrainsMono-Medium.ttf']),
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
}

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  testWidgets('Document view, English, 390 x 844', (tester) async {
    await tester.runAsync(_loadFonts);
    final picture = _receipt();
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc(
        'd1',
        pages: 2,
        added: ms(2026, 11, 21),
        total: '1450.00',
        ocr: [
          "FUNG'S GARMENT\nRepair & Alteration\nC No 20409 · Date 8-1-25\nTotal 1,450.00",
          '',
        ],
        suggestedIso: '2025-08-01',
        suggestedText: '8-1-25',
        ambiguous: true,
      );
      // The same synthetic receipt for every picture of both pages.
      final original = await rig.vault.blobs.put(picture);
      final cleaned = await rig.vault.blobs.put(picture);
      final thumb = await rig.vault.blobs.put(picture);
      await rig.docs.update('d1', (x) {
        for (final p in x.pages) {
          p.originalBlobId = original;
          p.cleanedBlobId = cleaned;
          p.thumbBlobId = thumb;
        }
      });
    });
    await pumpDocument(tester, rig, 'd1', width: 390, height: 844);
    await waitForPicture(tester);
    for (var i = 0; i < 10; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/document_view.png'),
    );

    // The same screen scrolled to its end: the details, the words found and
    // "Move to trash", which do not fit in the first 844 dp.
    await tester.drag(
      find.byType(SingleChildScrollView).first,
      const Offset(0, -3000),
    );
    await tester.pump();
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/document_view_end.png'),
    );
  });
}
