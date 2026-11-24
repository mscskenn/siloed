// Task 18b ruling 26: the shared AppDialog, DangerButton and SettingsList.
import 'package:dockeeper/features/common/app_dialog.dart';
import 'package:dockeeper/features/common/danger_button.dart';
import 'package:dockeeper/features/common/settings_list.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';

void main() {
  bool? answer;

  Future<void> openDialog(
    WidgetTester tester, {
    bool danger = false,
    double textScale = 1.0,
    String lang = 'en',
  }) async {
    answer = null;
    await pumpScreen(
      tester,
      Builder(
        builder: (context) => Scaffold(
          body: Center(
            child: TextButton(
              onPressed: () async {
                answer = await showConfirmDialog(
                  context,
                  icon: Icons.delete_outline,
                  iconColor: AppColors.danger,
                  title: 'Move to trash?',
                  body: 'You can bring it back from Trash in Settings.',
                  confirmLabel: 'Move to trash',
                  danger: danger,
                );
              },
              child: const Text('open'),
            ),
          ),
        ),
      ),
      textScale: textScale,
      lang: lang,
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
  }

  testWidgets('layout: 52 circle, 16 gaps, stacked 56 dp buttons 10 apart', (
    tester,
  ) async {
    await openDialog(tester, danger: true);
    final circle = find.byWidgetPredicate(
      (w) =>
          w is Container &&
          w.decoration is BoxDecoration &&
          (w.decoration as BoxDecoration).shape == BoxShape.circle,
    );
    expect(tester.getSize(circle), const Size(52, 52));
    expect(
      (tester.widget<Container>(circle).decoration as BoxDecoration).color,
      AppColors.warnBg,
    );
    final title = find.text('Move to trash?');
    final body = find.text('You can bring it back from Trash in Settings.');
    final confirm = find.widgetWithText(OutlinedButton, 'Move to trash');
    final cancel = find.widgetWithText(OutlinedButton, 'Cancel');
    expect(tester.getTopLeft(title).dy - tester.getBottomLeft(circle).dy, 16);
    expect(tester.getTopLeft(body).dy - tester.getBottomLeft(title).dy, 16);
    expect(tester.getTopLeft(confirm).dy - tester.getBottomLeft(body).dy, 16);
    expect(tester.getTopLeft(cancel).dy - tester.getBottomLeft(confirm).dy, 10);
    expect(tester.getSize(confirm).height, 56);
    expect(tester.getSize(cancel).height, 56);
    expect(tester.getSize(confirm).width, tester.getSize(cancel).width);
    expect(tester.widget<Text>(title).style!.fontSize, 25);
    // Danger style: a 1.5 dp danger border; Cancel: 1.5 dp borderStrong.
    final confirmStyle = tester.widget<OutlinedButton>(confirm).style!;
    expect(confirmStyle.side!.resolve({})!.color, AppColors.danger);
    expect(confirmStyle.side!.resolve({})!.width, 1.5);
    expect(
      tester.widget<OutlinedButton>(cancel).style!.side!.resolve({})!.color,
      AppColors.borderStrong,
    );
    expectLabelledAndBigEnough(tester);
    // The barrier is ink at 55%.
    final barrier = tester.widget<ModalBarrier>(find.byType(ModalBarrier).last);
    expect(barrier.color, AppTheme.barrier);
  });

  testWidgets('a primary confirm when not dangerous', (tester) async {
    await openDialog(tester);
    expect(find.widgetWithText(FilledButton, 'Move to trash'), findsOneWidget);
    expect(find.widgetWithText(OutlinedButton, 'Move to trash'), findsNothing);
    await tester.tap(find.widgetWithText(FilledButton, 'Move to trash'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('Cancel and the barrier answer false', (tester) async {
    await openDialog(tester, danger: true);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(answer, isFalse);

    await openDialog(tester, danger: true);
    await tester.tapAt(const Offset(4, 4));
    await tester.pumpAndSettle();
    expect(answer, isFalse);
  });

  testWidgets('a danger confirm answers true', (tester) async {
    await openDialog(tester, danger: true);
    await tester.tap(find.widgetWithText(OutlinedButton, 'Move to trash'));
    await tester.pumpAndSettle();
    expect(answer, isTrue);
  });

  testWidgets('it scrolls at a large text size instead of overflowing', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(360, 400);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);
    await openDialog(tester, danger: true, textScale: 2.0);
    expect(tester.takeException(), isNull);
    expect(find.byType(SingleChildScrollView), findsWidgets);
  });

  testWidgets(
    'DangerButton: danger border and text, radius 14, 52 dp, full width, disabled grey',
    (tester) async {
      await pumpScreen(
        tester,
        Scaffold(
          body: Column(
            children: [
              DangerButton(label: 'Delete', onPressed: () {}),
              const DangerButton(label: 'Off', onPressed: null),
            ],
          ),
        ),
      );
      final b = find.widgetWithText(OutlinedButton, 'Delete');
      expect(tester.getSize(b), const Size(360, 52));
      final style = tester.widget<OutlinedButton>(b).style!;
      expect(style.foregroundColor!.resolve({}), AppColors.danger);
      expect(style.side!.resolve({})!.color, AppColors.danger);
      expect(
        style.shape!.resolve({}),
        isA<RoundedRectangleBorder>().having(
          (s) => s.borderRadius,
          'radius',
          BorderRadius.circular(14),
        ),
      );
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      expect(
        tester
            .widget<OutlinedButton>(find.widgetWithText(OutlinedButton, 'Off'))
            .onPressed,
        isNull,
      );
    },
  );

  testWidgets('SettingsList: a 1.5 border box, 1 dp dividers between rows', (
    tester,
  ) async {
    await pumpScreen(
      tester,
      const Scaffold(
        body: SettingsList(
          children: [
            SizedBox(height: 60, child: Text('One')),
            SizedBox(height: 60, child: Text('Two')),
            SizedBox(height: 60, child: Text('Three')),
          ],
        ),
      ),
    );
    expect(find.byType(Divider), findsNWidgets(2));
    final box = tester.widget<DecoratedBox>(find.byType(DecoratedBox).first);
    final deco = box.decoration as BoxDecoration;
    expect(deco.color, AppColors.surface);
    expect((deco.border as Border).top.width, 1.5);
    expect((deco.border as Border).top.color, AppColors.border);
    expect(deco.borderRadius, BorderRadius.circular(12));
    expect(tester.getSize(find.byType(SettingsList)).height, 3 * 60 + 2 + 3);
  });
}
