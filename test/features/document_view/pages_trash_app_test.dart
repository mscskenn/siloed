// Task 18c through the production startup path (DocKeeperApp), English and
// Tagalog: trash a document, find it in Settings -> Trash with its days left,
// bring it back; Change pages -> add a photo from the phone. And the lock while
// the Pages screen, the Trash screen and a confirm dialog are open.
import 'package:dockeeper/app.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart' show jpegOf;
import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  AppLocalizations l10n(String lang) => lookupAppLocalizations(Locale(lang));

  Future<void> pumpApp(WidgetTester tester, String lang) async {
    setWindow(tester);
    final l = l10n(lang);
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.addDoc('f1', pages: 2);
      await rig.addDoc('m1', pages: 1, source: 'Mercury Drug');
      rig.h.session.lock();
    });
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: rig.h.root,
        cacheDir: rig.h.cache,
        nowMs: () => rig.h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: Locale(lang),
        biometric: rig.h.biometric,
        filePicker: rig.picker,
        queueFactory: (v, d) => rig.queue = DocQueue(v, d),
      ),
    );
    await tester.pump();
    await settleView(tester);
    await typeInto(tester, l.masterPassword, testPassword);
    await tapLabel(tester, l.unlock);
    await waitFor(
      tester,
      () => find.text("Fung's Garment").evaluate().isNotEmpty,
    );
    await settleView(tester);
  }

  for (final lang in ['en', 'tl']) {
    group('in $lang', () {
      testWidgets(
        'trash a document, find it in Settings -> Trash, bring it back',
        (tester) async {
          final l = l10n(lang);
          await pumpApp(tester, lang);
          await tester.tap(find.text("Fung's Garment"));
          await tester.pump();
          await waitFor(
            tester,
            () => find.text(l.wordsFound).evaluate().isNotEmpty,
          );
          await settleView(tester);
          await tapLabel(tester, l.moveToTrash);
          await settleView(tester);
          await tester.tap(
            find.descendant(
              of: find.byType(Dialog),
              matching: find.text(l.moveToTrash),
            ),
          );
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text("Fung's Garment").evaluate().isEmpty,
          );

          await tester.tap(find.text(l.settings));
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text(l.docCount(1)).evaluate().isNotEmpty,
          );
          await tester.pumpAndSettle();
          await tapLabel(tester, l.trash);
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text("Fung's Garment").evaluate().isNotEmpty,
          );
          expect(find.text(l.daysLeft(30)), findsOneWidget);
          expectLabelledAndBigEnough(tester);

          await tester.tap(find.text(l.bringBack));
          await waitFor(
            tester,
            () => find.text(l.broughtBack).evaluate().isNotEmpty,
          );
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text("Fung's Garment").evaluate().isEmpty,
          );
          await tester.tap(find.text(l.back));
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text(l.docCount(0)).evaluate().isNotEmpty,
          );
          await tester.tap(find.text(l.back));
          await settleView(tester);
          await waitFor(
            tester,
            () => find.text("Fung's Garment").evaluate().isNotEmpty,
          );
          expect(find.text('Mercury Drug'), findsOneWidget);
        },
      );

      testWidgets('Change pages -> add a photo from the phone -> 2 pages', (
        tester,
      ) async {
        final l = l10n(lang);
        await pumpApp(tester, lang);
        rig.queue.processOnEnqueue = true;
        await tester.tap(find.text('Mercury Drug'));
        await tester.pump();
        await waitFor(
          tester,
          () => find.text(l.wordsFound).evaluate().isNotEmpty,
        );
        await settleView(tester);
        expect(find.text(l.onePage), findsOneWidget);
        await tapLabel(tester, l.changePages);
        await settleView(tester);
        await waitFor(
          tester,
          () => find.text(l.pageN(1)).evaluate().isNotEmpty,
        );
        rig.picker.next = [('one.jpg', jpegOf(120, 160, seed: 31))];
        await tester.tap(find.text(l.addPage).last);
        await settleView(tester);
        expectLabelledAndBigEnough(tester);
        await tester.tap(find.text(l.chooseFromPhone));
        await waitFor(
          tester,
          () => find.text(l.pagesAdded(1)).evaluate().isNotEmpty,
        );
        await settleView(tester);
        await tester.tap(find.text(l.importDone));
        await settleView(tester);
        await waitFor(
          tester,
          () => find.text(l.pageN(2)).evaluate().isNotEmpty,
        );
        await tester.tap(find.text(l.back));
        await settleView(tester);
        await waitFor(
          tester,
          () => find.text(l.swipeNext(1, 2)).evaluate().isNotEmpty,
        );
      });
    });
  }

  group('a lock while a screen of Task 18c is open', () {
    Future<void> expectLocked(WidgetTester tester) async {
      rig.h.now += 181000;
      await tester.pump(const Duration(seconds: 5));
      await settleView(tester);
      expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
      expect(find.byType(Dialog), findsNothing);
      expect(find.textContaining('Fung'), findsNothing);
      expect(find.textContaining('Mercury'), findsNothing);
      expect(find.byType(Image), findsNothing);
    }

    testWidgets('the Pages screen', (tester) async {
      await pumpApp(tester, 'en');
      await tester.tap(find.text("Fung's Garment"));
      await tester.pump();
      await waitFor(
        tester,
        () => find.text('Words found on it').evaluate().isNotEmpty,
      );
      await settleView(tester);
      await tapLabel(tester, 'Change pages');
      await settleView(tester);
      await waitFor(tester, () => find.text('Page 1').evaluate().isNotEmpty);
      await expectLocked(tester);
    });

    testWidgets('the remove page dialog', (tester) async {
      await pumpApp(tester, 'en');
      await tester.tap(find.text("Fung's Garment"));
      await tester.pump();
      await waitFor(
        tester,
        () => find.text('Words found on it').evaluate().isNotEmpty,
      );
      await settleView(tester);
      await tapLabel(tester, 'Change pages');
      await settleView(tester);
      await waitFor(tester, () => find.text('Page 1').evaluate().isNotEmpty);
      await tester.tap(find.text('Remove page').first);
      await settleView(tester);
      expect(find.byType(Dialog), findsOneWidget);
      await expectLocked(tester);
      await tester.runAsync(() async {
        await rig.h.session.unlock(testPassword);
        expect((await rig.docs.get('f1')).pages, hasLength(2));
        rig.h.session.lock();
      });
    });

    testWidgets('the Trash screen and its delete forever dialog', (
      tester,
    ) async {
      await pumpApp(tester, 'en');
      await tester.runAsync(() async {
        await rig.h.session.unlock(testPassword);
        await rig.docs.moveToTrash('f1');
      });
      await tester.tap(find.text('Settings'));
      await settleView(tester);
      await tester.pumpAndSettle();
      await tapLabel(tester, 'Trash');
      await settleView(tester);
      await waitFor(
        tester,
        () => find.text('Delete forever').evaluate().isNotEmpty,
      );
      await tester.tap(find.text('Delete forever'));
      await settleView(tester);
      expect(find.byType(Dialog), findsOneWidget);
      await expectLocked(tester);
      await tester.runAsync(() async {
        await rig.h.session.unlock(testPassword);
        expect((await rig.docs.get('f1')).isTrashed, isTrue);
        rig.h.session.lock();
      });
    });
  });
}
