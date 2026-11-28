import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/doc_card.dart';
import 'package:dockeeper/features/library/library_screen.dart';
import 'package:flutter/services.dart' show FontLoader, rootBundle;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../capture/capture_fakes.dart';
import '../ui_helpers.dart';
import 'library_support.dart';

void main() {
  late LibraryRig rig;

  setUp(() => rig = LibraryRig());
  tearDown(() => rig.dispose());

  Future<void> open(
    WidgetTester tester, {
    Future<void> Function()? seed,
    double width = 360,
    double height = 800,
    double scale = 1.0,
    String lang = 'en',
    void Function(String id)? onOpen,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
      if (seed != null) await seed();
    });
    await pumpLibrary(
      tester,
      rig,
      width: width,
      height: height,
      textScale: scale,
      lang: lang,
      onOpen: onOpen,
      camera: (_) => FakeCamera([]),
    );
  }

  OutlinedButton trashSelectedButton(WidgetTester tester, String label) =>
      tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(OutlinedButton),
        ),
      );

  DocCard cardWidget(WidgetTester tester, String id) =>
      tester.widget<DocCard>(find.byKey(ValueKey(id)));

  Future<void> tapCard(WidgetTester tester, String id) async {
    final f = find.byKey(ValueKey(id));
    await tester.ensureVisible(f);
    await tester.pump();
    await tester.tap(f);
    await tester.pump();
  }

  testWidgets(
    'Trash button is hidden on empty library and shown to the left of Add document when documents exist',
    (tester) async {
      await open(tester);
      expect(find.text('No documents yet'), findsOneWidget);
      expect(find.text('Trash'), findsNothing);

      await tester.runAsync(() async {
        await rig.save([
          doc('a', source: 'Alpha', date: ms(2025, 8, 2)),
          doc('b', source: 'Beta', date: ms(2025, 8, 1)),
        ]);
      });
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump();
      await pumpLibrary(tester, rig, camera: (_) => FakeCamera([]));
      expect(find.text('Trash'), findsOneWidget);
      expect(find.text('Add document'), findsOneWidget);
      // Trash button sits to the left of Add document and stays compact.
      final addRect = tester.getRect(
        find.ancestor(
          of: find.text('Add document'),
          matching: find.byType(FilledButton),
        ),
      );
      final trashRect = tester.getRect(
        find.ancestor(
          of: find.text('Trash'),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(trashRect.right, lessThan(addRect.left));
      expect(trashRect.width, lessThan(addRect.width));
    },
  );

  testWidgets(
    'Trash button enters selection mode, toggles cards, Select all / Clear work, and Cancel exits without trashing',
    (tester) async {
      final opened = <String>[];
      await open(
        tester,
        onOpen: opened.add,
        seed: () => rig.save([
          doc('a', source: 'Alpha', date: ms(2025, 8, 3)),
          doc('b', source: 'Beta', date: ms(2025, 8, 2)),
          doc('c', source: 'Gamma', date: ms(2025, 8, 1)),
        ]),
      );

      await tapLabel(tester, 'Trash');
      expect(find.text('Add document'), findsNothing);
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.text('Select all'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(trashSelectedButton(tester, 'Move to trash (0)').onPressed, isNull);

      await tapCard(tester, 'a');
      expect(find.text('1 selected'), findsOneWidget);
      expect(cardWidget(tester, 'a').selecting, isTrue);
      expect(cardWidget(tester, 'a').selected, isTrue);
      expect(cardWidget(tester, 'b').selected, isFalse);
      expect(
        trashSelectedButton(tester, 'Move to trash (1)').onPressed,
        isNotNull,
      );
      expect(opened, isEmpty);

      await tapLabel(tester, 'Select all');
      expect(find.text('3 selected'), findsOneWidget);
      expect(find.text('Select all'), findsNothing);
      expect(find.text('Clear'), findsOneWidget);
      expect(
        trashSelectedButton(tester, 'Move to trash (3)').onPressed,
        isNotNull,
      );

      await tapLabel(tester, 'Clear');
      expect(find.text('0 selected'), findsOneWidget);
      expect(find.text('Clear'), findsNothing);
      expect(find.text('Select all'), findsOneWidget);
      expect(trashSelectedButton(tester, 'Move to trash (0)').onPressed, isNull);

      await tapLabel(tester, 'Cancel');
      expect(find.text('Add document'), findsOneWidget);
      expect(find.text('0 selected'), findsNothing);
      expect(find.text('Trash'), findsOneWidget);

      late List<KeeperDocument> stored;
      await tester.runAsync(() async => stored = await rig.docs.loadAll());
      expect(stored.every((d) => !d.isTrashed), isTrue);
      expect(stored, hasLength(3));
    },
  );

  testWidgets('long-pressing a card enters selection mode with that card selected', (
    tester,
  ) async {
    final opened = <String>[];
    await open(
      tester,
      onOpen: opened.add,
      seed: () => rig.save([
        doc('a', source: 'Alpha', date: ms(2025, 8, 2)),
        doc('b', source: 'Beta', date: ms(2025, 8, 1)),
      ]),
    );

    await tester.longPress(find.byKey(const ValueKey('a')));
    await tester.pump();
    expect(find.text('1 selected'), findsOneWidget);
    expect(cardWidget(tester, 'a').selecting, isTrue);
    expect(cardWidget(tester, 'a').selected, isTrue);
    expect(cardWidget(tester, 'b').selected, isFalse);
    expect(opened, isEmpty);

    await tapCard(tester, 'b');
    expect(find.text('2 selected'), findsOneWidget);
    expect(cardWidget(tester, 'b').selected, isTrue);
    expect(opened, isEmpty);
  });

  testWidgets(
    'confirming Move to trash moves all selected documents to trash, reloads library, exits selection mode, and shows snackbar',
    (tester) async {
      await open(
        tester,
        seed: () => rig.save([
          doc('a', source: 'Alpha', date: ms(2025, 8, 3)),
          doc('b', source: 'Beta', date: ms(2025, 8, 2)),
          doc('c', source: 'Gamma', date: ms(2025, 8, 1)),
        ]),
      );

      await tapLabel(tester, 'Trash');
      await tapCard(tester, 'a');
      await tapCard(tester, 'b');
      expect(find.text('2 selected'), findsOneWidget);

      await tapLabel(tester, 'Move to trash (2)');
      await tester.pumpAndSettle();
      expect(find.text('Move 2 documents to trash?'), findsOneWidget);
      expect(
        find.text('You can bring it back from Trash in Settings.'),
        findsOneWidget,
      );

      // Cancelling the dialog stays in selection mode with 2 selected.
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Cancel'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('2 selected'), findsOneWidget);
      expect(find.text('Move to trash (2)'), findsOneWidget);

      // Confirming moves the 2 selected docs to trash.
      await tapLabel(tester, 'Move to trash (2)');
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Move to trash'),
        ),
      );
      await waitFor(
        tester,
        () => find.text('Moved 2 documents to trash.').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(find.text('Add document'), findsOneWidget);
      expect(find.byType(DocCard), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);
      expect(find.text('1 document · by date on document'), findsOneWidget);

      late List<KeeperDocument> stored;
      await tester.runAsync(() async => stored = await rig.docs.loadAll());
      final byId = {for (final d in stored) d.id: d};
      expect(byId['a']!.isTrashed, isTrue);
      expect(byId['b']!.isTrashed, isTrue);
      expect(byId['c']!.isTrashed, isFalse);
    },
  );

  testWidgets(
    'searching or filtering prunes hidden selected IDs so hidden docs are never trashed',
    (tester) async {
      await open(
        tester,
        seed: () => rig.save([
          doc('a', source: 'Mercury Drug', date: ms(2025, 8, 2)),
          doc('b', source: 'Meralco', date: ms(2025, 8, 1)),
        ]),
      );

      await tapLabel(tester, 'Trash');
      await tapCard(tester, 'a');
      await tapCard(tester, 'b');
      expect(find.text('2 selected'), findsOneWidget);

      // Filtering via search prunes Meralco ('b').
      await tester.enterText(find.byType(TextField), 'Mercury');
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      expect(find.text('Move to trash (1)'), findsOneWidget);

      // Clearing search confirms 'b' was genuinely pruned, not just hidden.
      await tester.enterText(find.byType(TextField), '');
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);
      expect(cardWidget(tester, 'a').selected, isTrue);
      expect(cardWidget(tester, 'b').selected, isFalse);

      // Re-select 'b', filter back to Mercury, and trash only 'a'.
      await tapCard(tester, 'b');
      expect(find.text('2 selected'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'Mercury');
      await tester.pump();
      expect(find.text('1 selected'), findsOneWidget);

      await tapLabel(tester, 'Move to trash (1)');
      await tester.pumpAndSettle();
      expect(find.text('Move 1 document to trash?'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Move to trash'),
        ),
      );
      await waitFor(
        tester,
        () => find.text('Moved 1 document to trash.').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      // Clear search and confirm Meralco ('b') is still intact and untrashed.
      await tapLabel(tester, 'Clear filters');
      expect(find.text('Meralco'), findsOneWidget);
      expect(find.text('Mercury Drug'), findsNothing);

      late List<KeeperDocument> stored;
      await tester.runAsync(() async => stored = await rig.docs.loadAll());
      final byId = {for (final d in stored) d.id: d};
      expect(byId['a']!.isTrashed, isTrue);
      expect(byId['b']!.isTrashed, isFalse);
    },
  );

  testWidgets(
    'Android Back button exits selection mode without popping screen',
    (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
        await rig.save([
          doc('a', source: 'Alpha', date: ms(2025, 8, 2)),
          doc('b', source: 'Beta', date: ms(2025, 8, 1)),
        ]);
      });

      setWindow(tester, width: 360, height: 800);
      await tester.pumpWidget(
        testApp(
          home: Builder(
            builder: (context) => Scaffold(
              body: Center(
                child: FilledButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => LibraryScreen(
                        session: rig.h.session,
                        picker: rig.picker,
                        cameraFactory: failingCamera,
                      ),
                    ),
                  ),
                  child: const Text('Root'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.tap(find.text('Root'));
      await tester.pumpAndSettle();
      await waitFor(
        tester,
        () => find.byType(DocCard).evaluate().isNotEmpty,
      );

      await tapLabel(tester, 'Trash');
      await tapCard(tester, 'a');
      expect(find.text('1 selected'), findsOneWidget);

      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.text('Root'), findsNothing);
      expect(find.text('Add document'), findsOneWidget);
      expect(find.text('1 selected'), findsNothing);

      // Re-enter selection mode and verify Navigator.maybePop handles Back in selection mode.
      await tapLabel(tester, 'Trash');
      await tapCard(tester, 'b');
      expect(find.text('1 selected'), findsOneWidget);
      final handled = await Navigator.of(
        tester.element(find.byType(LibraryScreen)),
      ).maybePop();
      await tester.pumpAndSettle();
      expect(handled, isTrue);
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.text('Root'), findsNothing);
      expect(find.text('Add document'), findsOneWidget);

      // In normal mode, Back pops LibraryScreen back to Root.
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsNothing);
      expect(find.text('Root'), findsOneWidget);
    },
  );

  testWidgets(
    'missing document (StateError) during bulk trash is skipped cleanly and remaining docs still trash',
    (tester) async {
      await open(
        tester,
        seed: () => rig.save([
          doc('a', source: 'Alpha', date: ms(2025, 8, 3)),
          doc('b', source: 'Beta', date: ms(2025, 8, 2)),
          doc('c', source: 'Gamma', date: ms(2025, 8, 1)),
        ]),
      );

      await tapLabel(tester, 'Trash');
      await tapCard(tester, 'a');
      await tapCard(tester, 'b');
      expect(find.text('2 selected'), findsOneWidget);

      await tapLabel(tester, 'Move to trash (2)');
      await tester.pumpAndSettle();
      expect(find.text('Move 2 documents to trash?'), findsOneWidget);

      await tester.runAsync(
        () => rig.vault.records.tombstone(
          'a',
          nowMs: rig.h.now,
          deviceId: 'dev-test',
        ),
      );

      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.text('Move to trash'),
        ),
      );
      await waitFor(
        tester,
        () => find.text('Moved 1 document to trash.').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text('Add document'), findsOneWidget);
      expect(find.byType(DocCard), findsOneWidget);
      expect(find.text('Gamma'), findsOneWidget);

      late List<KeeperDocument> stored;
      await tester.runAsync(() async => stored = await rig.docs.loadAll());
      final byId = {for (final d in stored) d.id: d};
      expect(byId.containsKey('a'), isFalse);
      expect(byId['b']!.isTrashed, isTrue);
      expect(byId['c']!.isTrashed, isFalse);
    },
  );

  Future<void> loadFonts() async {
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

  testWidgets(
    '360 dp + 1.3x Tagalog layout has zero overflow and >= 48 dp tap targets',
    (tester) async {
      await tester.runAsync(loadFonts);
      await open(
        tester,
        width: 360,
        height: 800,
        scale: 1.3,
        lang: 'tl',
        seed: () => rig.save([
          doc(
            'a',
            source: 'A very long place name for a repair shop that wraps',
            date: ms(2025, 8, 3),
            total: '123456.00',
          ),
          doc('b', source: 'Mercury Drug', date: ms(2025, 8, 2)),
          doc('c', source: 'Meralco', date: ms(2025, 8, 1)),
        ]),
      );

      expect(find.text('Basurahan'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expectLabelledAndBigEnough(tester);

      await tapLabel(tester, 'Basurahan');
      await tapCard(tester, 'a');
      await tapCard(tester, 'b');

      expect(find.text('2 napili'), findsOneWidget);
      expect(find.text('Piliin lahat'), findsOneWidget);
      expect(find.text('Ilipat sa basurahan (2)'), findsOneWidget);
      expect(find.text('Kanselahin'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expectLabelledAndBigEnough(tester);

      await tapLabel(tester, 'Piliin lahat');
      expect(find.text('3 napili'), findsOneWidget);
      expect(find.text('Alisin'), findsOneWidget);
      expect(find.text('Ilipat sa basurahan (3)'), findsOneWidget);
      expect(tester.takeException(), isNull);
      expectLabelledAndBigEnough(tester);
    },
  );
}
