// Task 18c ruling 35: the Trash row on the temporary settings screen. It
// shows how many documents are in the trash, opens the Trash screen, and
// counts again when it comes back. Real vault.
import 'package:dockeeper/features/settings/temporary_settings_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../document_view/document_support.dart';
import '../ui_helpers.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  Future<void> open(
    WidgetTester tester, {
    int trashed = 2,
    String lang = 'en',
    double textScale = 1.0,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc('kept', pages: 1);
      for (var i = 0; i < trashed; i++) {
        await rig.addDoc('t$i', pages: 1, source: 'Trashed $i');
        await rig.docs.moveToTrash('t$i');
      }
    });
    await pumpScreen(
      tester,
      TemporarySettingsScreen(session: rig.h.session),
      lang: lang,
      textScale: textScale,
    );
    final expectedCount = lang == 'en'
        ? (trashed == 1 ? '1 document' : '$trashed documents')
        : '$trashed dokumento';
    await waitFor(
      tester,
      () => find.text(expectedCount).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
  }

  testWidgets('the row shows the Trash name and the number of documents', (
    tester,
  ) async {
    await open(tester);
    expect(find.text('Trash'), findsOneWidget);
    expect(find.text('2 documents'), findsOneWidget);
    expect(find.byIcon(Icons.chevron_right_rounded), findsOneWidget);
  });

  testWidgets('with an empty trash it says 0', (tester) async {
    await open(tester, trashed: 0);
    expect(find.text('0 documents'), findsOneWidget);
  });

  testWidgets('it opens the Trash screen; the count follows what changed', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.text('Trash'));
    await tester.pump();
    await waitFor(
      tester,
      () => find
          .text('Documents in trash are deleted after 30 days.')
          .evaluate()
          .isNotEmpty,
    );
    await waitFor(tester, () => find.text('Bring back').evaluate().length == 2);
    await tester.tap(find.text('Bring back').first);
    await waitFor(tester, () => find.text('Bring back').evaluate().length == 1);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Back'));
    await tester.pumpAndSettle();
    await waitFor(tester, () => find.text('1 document').evaluate().isNotEmpty);
    expect(find.text('2 documents'), findsNothing);
  });

  testWidgets('in Tagalog: Basurahan', (tester) async {
    await open(tester, lang: 'tl');
    expect(find.text('Basurahan'), findsOneWidget);
  });

  testWidgets('the row is a big, labelled target at 1.3x text', (tester) async {
    final handle = tester.ensureSemantics();
    await open(tester, textScale: 1.3);
    expect(tester.takeException(), isNull);
    expect(
      find.bySemanticsLabel('Trash, 2 documents'),
      findsOneWidget,
      reason: 'read out with its count',
    );
    final row = find.ancestor(
      of: find.text('Trash'),
      matching: find.byType(InkWell),
    );
    expect(tester.getSize(row.first).height, greaterThanOrEqualTo(60));
    handle.dispose();
  });

  testWidgets('Tagalog trash count stays on a single line at 360 dp and 1.3x', (
    tester,
  ) async {
    await open(tester, trashed: 0, lang: 'tl', textScale: 1.3);
    expect(tester.takeException(), isNull);
    final countSize = tester.getSize(find.text('0 dokumento'));
    // A single line at 15 sp * 1.3x * 1.4 line-height is ~27 dp; 2 lines would be > 50 dp.
    expect(countSize.height, lessThan(40));
  });
}
