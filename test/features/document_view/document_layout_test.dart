// Task 18b: the document view, its edit sheets and its dialog at 360 dp wide
// and 1.3x text, in English and Tagalog: nothing overflows, every tappable
// element has words and is at least 48 dp (handoff 2 and 8.5).
import 'package:dockeeper/features/common/segmented_choice.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  const longName =
      'Fung Brothers Garment Repair and Alteration Services of Quezon City';

  for (final lang in ['en', 'tl']) {
    group('layout in $lang at 360 dp and 1.3x text', () {
      final cancel = lang == 'en' ? 'Cancel' : 'Kanselahin';
      final trash = lang == 'en' ? 'Move to trash' : 'Ilipat sa basurahan';

      Future<void> openIt(WidgetTester tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc(
            'd1',
            pages: 2,
            source: longName,
            ocr: [
              [
                for (var i = 1; i <= 6; i++)
                  'A long line of words found on the first page, number $i, that wraps',
              ].join('\n'),
              'Second page, line one\nSecond page, line two\nSecond page, line three',
            ],
            suggestedIso: '2025-08-01',
            suggestedText: '8-1-25',
            ambiguous: true,
          );
          await rig.addDoc('m1', pages: 1, source: 'Mercury Drug');
        });
        await pumpDocument(tester, rig, 'd1', textScale: 1.3, lang: lang);
        await waitForPicture(tester);
        await tester.pump(const Duration(milliseconds: 200));
      }

      testWidgets('the screen', (tester) async {
        await openIt(tester);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        // Nothing sticks out sideways.
        for (final e in find.byType(Text).evaluate()) {
          final r = tester.getRect(find.byElementPredicate((x) => x == e));
          expect(r.left, greaterThanOrEqualTo(-0.5));
          expect(r.right, lessThanOrEqualTo(360.5));
        }
        // The two switch labels fit inside the 1.3x segmented box.
        final seg = tester.getSize(find.byType(SegmentedChoice<bool>));
        for (final e
            in find
                .descendant(
                  of: find.byType(SegmentedChoice<bool>),
                  matching: find.byType(Text),
                )
                .evaluate()) {
          final r = tester.getSize(find.byElementPredicate((x) => x == e));
          expect(
            r.height,
            lessThanOrEqualTo(seg.height),
            reason: 'a switch label is cut',
          );
        }
        // The end of the page is reachable.
        for (var i = 0; i < 3; i++) {
          await tester.drag(
            find.byType(SingleChildScrollView).first,
            const Offset(0, -3000),
          );
          await tester.pump();
        }
        expect(tester.takeException(), isNull);
        final trashButton = find.widgetWithText(OutlinedButton, trash);
        expect(trashButton, findsOneWidget);
        expect(tester.getRect(trashButton).bottom, lessThanOrEqualTo(800));
      });

      testWidgets('the edit sheets and the confirm dialog', (tester) async {
        final handle = tester.ensureSemantics();
        await openIt(tester);
        final edit = lang == 'en' ? 'Edit' : 'Baguhin';
        final rows = lang == 'en'
            ? ['From', 'Total', 'Kind', 'Date on document']
            : ['Mula sa', 'Kabuuan', 'Uri', 'Petsa sa dokumento'];
        for (final row in rows) {
          if (row == rows.last) {
            await tapSemantics(tester, '$edit $row');
            await tester.pumpAndSettle();
          } else {
            await openSheet(tester, '$edit $row');
          }
          expect(tester.takeException(), isNull, reason: row);
          if (find.byType(BottomSheet).evaluate().isNotEmpty) {
            expectLabelledAndBigEnough(tester);
          }
          await tester.tap(find.text(cancel).last);
          await tester.pumpAndSettle();
        }
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -3000),
        );
        await tester.pump();
        await tester.tap(find.text(trash));
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        handle.dispose();
      });

      testWidgets('a source sheet with suggestions', (tester) async {
        final handle = tester.ensureSemantics();
        await openIt(tester);
        await openSheet(tester, lang == 'en' ? 'Edit From' : 'Baguhin Mula sa');
        await tester.enterText(find.byType(TextField), '');
        await tester.pump();
        expect(
          find.text(lang == 'en' ? 'Used before' : 'Nagamit na dati'),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
        handle.dispose();
      });
    });
  }
}
