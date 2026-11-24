// Task 18c rulings 33, 34 and 36: the Trash screen. Real vault, real blobs.
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/common/info_box.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'document_support.dart';

const _day = 86400000;

void main() {
  late DocRig rig;

  setUp(() => rig = DocRig());
  tearDown(() => rig.dispose());

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<Set<String>> blobIds(WidgetTester tester) => tester
      .runAsync(() async => (await rig.vault.blobs.listIds()).toSet())
      .then((v) => v!);

  /// A document that was moved to the trash [daysAgo] days before "now".
  Future<void> trashed(
    String id, {
    required int daysAgo,
    String source = "Fung's Garment",
    int pages = 1,
  }) async {
    await rig.addDoc(id, pages: pages, source: source);
    final real = rig.h.now;
    rig.h.now = real - daysAgo * _day;
    await rig.docs.moveToTrash(id);
    rig.h.now = real;
  }

  Finder card(String id) => find.byKey(ValueKey('trash-card-$id'));

  Future<void> open(
    WidgetTester tester,
    Future<void> Function() seed, {
    String lang = 'en',
    double textScale = 1.0,
  }) async {
    await tester.runAsync(() async {
      await rig.unlock();
      await seed();
    });
    await pumpTrash(tester, rig, lang: lang, textScale: textScale);
    await waitFor(tester, () => find.byType(InfoBox).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
  }

  group('what is listed', () {
    testWidgets('only trashed documents, newest first, with the days left', (
      tester,
    ) async {
      await open(tester, () async {
        await trashed('old', daysAgo: 29, source: 'Old shop');
        await trashed('new', daysAgo: 0, source: 'New shop');
        await trashed('mid', daysAgo: 10, source: 'Mid shop');
        await rig.addDoc('kept', pages: 1, source: 'Kept shop');
      });
      expect(find.text('Trash'), findsOneWidget);
      expect(
        find.text('Documents in trash are deleted after 30 days.'),
        findsOneWidget,
      );
      expect(find.text('Kept shop'), findsNothing);
      // Newest first: new, mid, old.
      final tops = [
        for (final s in ['New shop', 'Mid shop', 'Old shop'])
          tester.getTopLeft(find.text(s)).dy,
      ];
      expect(tops, [...tops]..sort());
      expect(
        find.descendant(of: card('new'), matching: find.text('30 days left')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card('mid'), matching: find.text('20 days left')),
        findsOneWidget,
      );
      expect(
        find.descendant(of: card('old'), matching: find.text('1 day left')),
        findsOneWidget,
        reason: 'trashed 29 days ago: one day left',
      );
    });

    testWidgets(
      '30 days or more: "Deleted the next time the app is unlocked"',
      (tester) async {
        await open(tester, () async {
          await trashed('due', daysAgo: 30);
        });
        expect(
          find.text('Deleted the next time the app is unlocked'),
          findsOneWidget,
        );
        expect(find.textContaining('days left'), findsNothing);
      },
    );

    testWidgets(
      'a source-less document shows "No name yet"; the card shows its date',
      (tester) async {
        await open(tester, () async {
          await trashed('x', daysAgo: 1, source: '');
        });
        expect(find.text('No name yet'), findsOneWidget);
        // The default basis is the date on the document; the added date is
        // 21 Nov 2026 when the document has none.
        expect(find.text('Nov 21, 2026'), findsOneWidget);
      },
    );

    testWidgets('empty: says so', (tester) async {
      await open(tester, () async {
        await rig.addDoc('kept', pages: 1);
      });
      expect(find.text('Trash is empty'), findsOneWidget);
      expect(find.text('Bring back'), findsNothing);
    });

    testWidgets(
      'a card shows the first page picture, and tapping it does nothing',
      (tester) async {
        await open(tester, () async {
          await trashed('x', daysAgo: 1);
        });
        await waitFor(tester, () => find.byType(Image).evaluate().length == 1);
        final shown = tester.widget<Image>(find.byType(Image));
        expect(
          sameBytes(bytesOf(shown.image)!, rig.pics['x']!.first.thumb),
          isTrue,
        );
        await tester.tap(find.text("Fung's Garment"));
        await tester.pumpAndSettle();
        expect(
          find.text('Trash'),
          findsOneWidget,
          reason: 'still on the Trash screen',
        );
        expect(find.byType(TextField), findsNothing);
      },
    );

    testWidgets('the days left use the session clock', (tester) async {
      await open(tester, () async {
        await trashed('x', daysAgo: 5);
      });
      expect(find.text('25 days left'), findsOneWidget);
    });
  });

  group('bring back (ruling 34)', () {
    testWidgets('the document is back, the card leaves, a message says so', (
      tester,
    ) async {
      await open(tester, () async {
        await trashed('a', daysAgo: 1, source: 'A shop');
        await trashed('b', daysAgo: 2, source: 'B shop');
      });
      await tester.tap(
        find.descendant(of: card('a'), matching: find.text('Bring back')),
      );
      await tester.pump();
      await waitFor(tester, () => card('a').evaluate().isEmpty);
      await tester.pumpAndSettle();
      expect(find.text('It is back in Documents.'), findsOneWidget);
      expect((await stored(tester, 'a')).isTrashed, isFalse);
      expect((await stored(tester, 'b')).isTrashed, isTrue);
      expect(card('b'), findsOneWidget);
    });
  });

  group('delete forever (ruling 34)', () {
    testWidgets('it asks first; Cancel keeps everything', (tester) async {
      late Set<String> before;
      await open(tester, () async {
        await trashed('a', daysAgo: 1, pages: 2);
      });
      before = await blobIds(tester);
      await tester.tap(
        find.descendant(of: card('a'), matching: find.text('Delete forever')),
      );
      await tester.pumpAndSettle();
      expect(find.text('Delete forever?'), findsOneWidget);
      expect(
        find.text(
          'It is removed from this phone for good. Nobody can bring it back.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Delete forever?'), findsNothing);
      expect((await stored(tester, 'a')).isTrashed, isTrue);
      expect(await blobIds(tester), before);
      expect(card('a'), findsOneWidget);
    });

    testWidgets('the barrier does not delete it either', (tester) async {
      await open(tester, () async {
        await trashed('a', daysAgo: 1);
      });
      await tester.tap(
        find.descendant(of: card('a'), matching: find.text('Delete forever')),
      );
      await tester.pumpAndSettle();
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect((await stored(tester, 'a')).isTrashed, isTrue);
    });

    testWidgets(
      'confirming removes the record and every blob of it, and only it',
      (tester) async {
        late KeeperDocument a;
        await open(tester, () async {
          await trashed('a', daysAgo: 1, pages: 2, source: 'A shop');
          await trashed('b', daysAgo: 2, source: 'B shop');
          await rig.addDoc('kept', pages: 2);
          a = await rig.docs.get('a');
        });
        // Wait for the pictures: on Windows a blob being read cannot be deleted.
        await waitFor(tester, () => find.byType(Image).evaluate().length == 2);
        final mine = referencedBlobIds(a);
        expect(
          mine,
          hasLength(6),
          reason: '2 pages x original, cleaned, thumbnail',
        );
        final before = await blobIds(tester);
        expect(before, containsAll(mine));
        await tester.tap(
          find.descendant(of: card('a'), matching: find.text('Delete forever')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text('Delete forever'),
          ),
        );
        await tester.pump();
        await waitFor(tester, () => card('a').evaluate().isEmpty);
        await tester.pumpAndSettle();
        expect(card('b'), findsOneWidget);
        // The record is a tombstone: it is no longer listed or readable.
        final all = await tester
            .runAsync(() => rig.docs.loadAll())
            .then((v) => v!);
        expect(all.map((d) => d.id).toSet(), {'b', 'kept'});
        final readable = await tester.runAsync(() async {
          try {
            await rig.docs.get('a');
            return true;
          } on StateError {
            return false;
          }
        });
        expect(readable, isFalse);
        final after = await blobIds(tester);
        expect(before.difference(after), mine);
        expect(after.difference(before), isEmpty);
      },
    );
  });

  testWidgets('the screen ends cleanly', (tester) async {
    await open(tester, () async {
      await trashed('a', daysAgo: 1);
    });
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 1));
    expect(tester.takeException(), isNull);
  });
}
