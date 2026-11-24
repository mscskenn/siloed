// Task 18c: Pages, Trash, the add sheet with its new title and both confirm
// dialogs at 360 dp wide and 1.3x text, in English and Tagalog: nothing
// overflows, every tappable element has words and is at least 48 dp.
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

const _day = 86400000;

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  const longName =
      'Fung Brothers Garment Repair and Alteration Services of Quezon City';

  for (final lang in ['en', 'tl']) {
    group('layout in $lang at 360 dp and 1.3x text', () {
      void expectFits(WidgetTester tester) {
        expect(tester.takeException(), isNull);
        for (final e in find.byType(Text).evaluate()) {
          final r = tester.getRect(find.byElementPredicate((x) => x == e));
          expect(r.left, greaterThanOrEqualTo(-0.5));
          expect(r.right, lessThanOrEqualTo(360.5));
        }
        expectLabelledAndBigEnough(tester);
      }

      testWidgets('Pages, its add sheet and the remove dialog', (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc('d1', pages: 3, source: longName);
        });
        await pumpPages(tester, rig, 'd1', lang: lang, textScale: 1.3);
        await waitFor(tester, () => find.byType(Image).evaluate().length == 3);
        expectFits(tester);

        final add = lang == 'en' ? 'Add page' : 'Magdagdag ng pahina';
        final remove = lang == 'en' ? 'Remove page' : 'Alisin ang pahina';
        await tester.ensureVisible(find.text(add));
        await tester.pump();
        await tester.tap(find.text(add));
        await tester.pumpAndSettle();
        expect(find.text(add), findsNWidgets(2), reason: 'the sheet title');
        expectFits(tester);
        await tester.tapAt(const Offset(5, 5));
        await tester.pumpAndSettle();

        await tester.ensureVisible(find.text(remove).first);
        await tester.pump();
        await tester.tap(find.text(remove).first);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expectFits(tester);
      });

      testWidgets('Trash and the delete forever dialog', (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          for (final (id, days) in [('a', 0), ('b', 29), ('c', 30)]) {
            await rig.addDoc(id, pages: 1, source: longName);
            final real = rig.h.now;
            rig.h.now = real - days * _day;
            await rig.docs.moveToTrash(id);
            rig.h.now = real;
          }
        });
        await pumpTrash(tester, rig, lang: lang, textScale: 1.3);
        await waitFor(tester, () => find.byType(Image).evaluate().length == 3);
        await tester.pumpAndSettle();
        expectFits(tester);
        final forever = lang == 'en'
            ? 'Delete forever'
            : 'Burahin nang tuluyan';
        await tester.ensureVisible(find.text(forever).first);
        await tester.pump();
        await tester.tap(find.text(forever).first);
        await tester.pumpAndSettle();
        expect(find.byType(Dialog), findsOneWidget);
        expectFits(tester);
      });
    });
  }
}
