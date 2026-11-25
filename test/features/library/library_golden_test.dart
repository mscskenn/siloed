// Task 17 / handoff section 10: goldens of the Library and the Filters sheet in
// English at 390 x 844, so later changes do not drift from the design.
import 'dart:typed_data';

import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/filter_sheet.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:opencv_dart/opencv_dart.dart' as cv;

import '../ui_helpers.dart';
import 'library_support.dart';

/// A 200 x 112 "receipt on a table" picture for a card.
Uint8List _picture(int seed) {
  final m = cv.Mat.zeros(112, 200, cv.MatType.CV_8UC3);
  m.setTo(cv.Scalar(99, 122, 140, 0));
  cv.fillPoly(
    m,
    cv.VecVecPoint.fromList([
      [
        cv.Point(50, 6),
        cv.Point(150, 8),
        cv.Point(146, 106),
        cv.Point(54, 104),
      ],
    ]),
    cv.Scalar(241, 248, 251, 0),
  );
  for (var i = 0; i < 5; i++) {
    cv.line(
      m,
      cv.Point(66, 24 + i * 16),
      cv.Point(130 - ((i + seed) % 3) * 14, 25 + i * 16),
      cv.Scalar(102, 53, 59, 0),
      thickness: 2,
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
  ]) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(rootBundle.load('assets/fonts/$file'));
    }
    await loader.load();
  }
}

void main() {
  late LibraryRig rig;

  setUp(() => rig = LibraryRig());
  tearDown(() => rig.dispose());

  Future<void> openLibrary(WidgetTester tester) async {
    await tester.runAsync(_loadFonts);
    await tester.runAsync(() async {
      await rig.unlock();
      // Baseline library golden shows a recently backed-up vault (no overdue
      // backup reminder banner).
      await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
      final t1 = await rig.blob(_picture(0));
      final t2 = await rig.blob(_picture(1));
      final t3 = await rig.blob(_picture(2));
      await rig.save([
        doc('a', date: ms(2025, 8, 1), total: '1450', thumb: t1),
        doc('b', date: ms(2025, 7, 18), total: '980', thumb: t2),
        doc(
          'c',
          date: ms(2025, 6, 30),
          total: '2300',
          thumb: t3,
          needsCheck: true,
        ),
        doc('d', date: ms(2025, 5, 12), total: '650'),
        doc('e', source: 'Mercury Drug', date: ms(2025, 3, 3), total: '120.5'),
        doc('f', source: 'Meralco', date: ms(2024, 6, 9), total: '2300'),
        doc('g', source: 'Puregold', date: ms(2024, 2, 1), total: ''),
      ]);
    });
    await pumpLibrary(tester, rig, width: 390, height: 844);
    // Let the first pictures decrypt and decode.
    for (var i = 0; i < 20; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      await tester.pump(const Duration(milliseconds: 50));
    }
    // Last, so the spinner is at the same angle in every run.
    rig.queue.emit(const QueueStatus(2, 'd'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 10));
    expect(find.textContaining('Reading documents'), findsOneWidget);
  }

  testWidgets('Library, English, 390 x 844', (tester) async {
    await openLibrary(tester);
    await expectLater(
      find.byType(Scaffold).first,
      matchesGoldenFile('goldens/library_en.png'),
    );
  });

  testWidgets('Filters sheet, English, 390 x 844', (tester) async {
    await openLibrary(tester);
    await tapLabel(tester, 'Filters');
    await tester.pump(const Duration(milliseconds: 600));
    await tester.tap(
      find.descendant(
        of: find.byType(FilterSheet),
        matching: find.text('2025 · 5'),
      ),
    );
    await tester.pump();
    await expectLater(
      find.byType(MaterialApp),
      matchesGoldenFile('goldens/filters_en.png'),
    );
  });
}
