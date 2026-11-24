// Task 18c ruling 29: "Change pages" on the document view opens the Pages
// screen (photo documents only); the document view reads the document again
// when it comes back.
import 'dart:typed_data';

import 'package:dockeeper/features/document_view/pages_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    String lang = 'en',
    bool picture = true,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await seed();
    });
    await pumpDocument(tester, rig, 'd1', lang: lang, waitForView: picture);
    if (picture) await waitForPicture(tester);
    await tester.pump();
  }

  testWidgets('a photo document offers "Change pages"', (tester) async {
    await open(tester, () => rig.addDoc('d1', pages: 2));
    expect(find.text('Change pages'), findsOneWidget);
    expect(find.text('Adjust corners'), findsOneWidget);
  });

  testWidgets(
    'another kind of file does not (only photo documents have pages to change)',
    (tester) async {
      await open(
        tester,
        () => rig.addFileDoc(
          'd1',
          Uint8List.fromList([1, 2, 3]),
          'application/zip',
        ),
        picture: false,
      );
      expect(find.text('Change pages'), findsNothing);
    },
  );

  testWidgets('in Tagalog the button has its Tagalog words', (tester) async {
    await open(tester, () => rig.addDoc('d1', pages: 2), lang: 'tl');
    expect(find.text('Baguhin ang mga pahina'), findsOneWidget);
  });

  testWidgets(
    'it opens the Pages screen; a reorder shows in the view when it comes back',
    (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 2));
      final pics = rig.pics['d1']!;
      expect(sameBytes(shownPictures(tester).single, pics[0].cleaned), isTrue);
      await tester.tap(find.text('Change pages'));
      await settleView(tester);
      expect(find.byType(PagesScreen), findsOneWidget);
      await waitFor(tester, () => find.text('Page 1').evaluate().isNotEmpty);
      await tester.tap(find.text('Move down').first);
      await tester.pump();
      await waitFor(tester, () {
        final images = tester.widgetList<Image>(find.byType(Image)).toList();
        return images.length == 2 &&
            sameBytes(bytesOf(images[0].image)!, pics[1].thumb);
      });
      await tester.tap(find.text('Back'));
      await settleView(tester);
      expect(find.byType(PagesScreen), findsNothing);
      // The view shows page 1 again: now the old second page.
      await waitFor(tester, () {
        final s = shownPictures(tester);
        return s.length == 1 && sameBytes(s.single, pics[1].cleaned);
      });
    },
  );

  testWidgets(
    'removing the page being looked at: the view is back on a page that exists',
    (tester) async {
      await open(tester, () => rig.addDoc('d1', pages: 2));
      await tester.drag(find.byType(PageView), const Offset(-400, 0));
      await settleView(tester);
      expect(find.text('Page 2 of 2'), findsOneWidget);
      await tester.tap(find.text('Change pages'));
      await settleView(tester);
      await waitFor(tester, () => find.text('Page 2').evaluate().isNotEmpty);
      await tester.tap(find.text('Remove page').last);
      await settleView(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Remove page'),
        ),
      );
      await tester.pump();
      await waitFor(
        tester,
        () => find.byKey(const ValueKey('page-card-1')).evaluate().isEmpty,
      );
      await settleView(tester);
      await tester.tap(find.text('Back'));
      await settleView(tester);
      await waitFor(tester, () => find.text('1 page').evaluate().isNotEmpty);
      await waitForPicture(tester);
      expect(tester.takeException(), isNull);
      expect(
        sameBytes(shownPictures(tester).single, rig.pics['d1']![0].cleaned),
        isTrue,
      );
    },
  );
}
