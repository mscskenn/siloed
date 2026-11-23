// Task 17: the controller behind the library screen (rulings 1 to 5, 8, 9).
import 'package:dockeeper/ai/processing_queue.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/library/library_controller.dart';
import 'package:dockeeper/features/library/thumbnail_cache.dart';
import 'package:flutter_test/flutter_test.dart';

import '../ui_helpers.dart';
import 'library_support.dart';

List<String> ids(LibraryController c) => [for (final d in c.results) d.id];

void main() {
  late LibraryRig rig;

  setUp(() => rig = LibraryRig());
  tearDown(() => rig.dispose());

  /// An unlocked session with the sample library and a loaded controller.
  Future<LibraryController> loaded(
    WidgetTester tester, {
    Duration delay = const Duration(milliseconds: 5),
    ThumbnailCache? cache,
    Future<void> Function()? more,
  }) async {
    late LibraryController c;
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.seedSample();
      await more?.call();
      c = LibraryController(
        session: rig.h.session,
        reloadDelay: delay,
        thumbnails: cache,
      );
      await c.reload();
    });
    addTearDown(c.dispose);
    return c;
  }

  testWidgets('loads the documents newest first and counts them', (
    tester,
  ) async {
    final c = await loaded(tester);
    expect(c.loaded, isTrue);
    expect(c.isEmpty, isFalse);
    expect(ids(c), ['f1', 'f2', 'm1', 'f3', 'e1']);
    expect(c.yearCounts, {2025: 3, 2024: 2});
    expect(c.sourceCounts, {
      "Fung's Garment": 3,
      'Mercury Drug': 1,
      'Meralco': 1,
    });
    expect(c.activeFilterCount, 0);
  });

  group('category labels (18a ruling 14)', () {
    const tl = {'receipt': 'Resibo', 'bill': 'Bayarin', 'other': 'Iba pa'};

    Future<void> makeM1aBill() => rig.docs.update('m1', (d) => d.category = 'bill');

    testWidgets('set after the load: searching the Tagalog label finds the key, without notifying', (tester) async {
      final c = await loaded(tester, more: makeM1aBill);
      c.setText('Resibo');
      expect(ids(c), isEmpty, reason: 'the key is English, no label yet');
      var notified = 0;
      c.addListener(() => notified++);
      c.categoryLabels = tl;
      expect(notified, 0, reason: 'called from didChangeDependencies');
      expect(ids(c), ['f1', 'f2', 'f3', 'e1'], reason: 'the receipts, not the bill');
      c.setText('Bayarin');
      expect(ids(c), ['m1']);
      c.setText('receipt');
      expect(ids(c), ['f1', 'f2', 'f3', 'e1'], reason: 'the English key still finds it');
    });

    testWidgets('set before the first load and kept by reload()', (tester) async {
      late LibraryController c;
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.seedSample();
        await makeM1aBill();
        c = LibraryController(session: rig.h.session);
        c.categoryLabels = tl;
        await c.reload();
        c.setText('Resibo');
      });
      addTearDown(c.dispose);
      expect(ids(c), ['f1', 'f2', 'f3', 'e1']);
      await tester.runAsync(() => c.reload());
      expect(ids(c), ['f1', 'f2', 'f3', 'e1'], reason: 'reload passes the map too');
    });

    testWidgets('a new map replaces the old one', (tester) async {
      final c = await loaded(tester, more: makeM1aBill);
      c.categoryLabels = tl;
      c.categoryLabels = const {'receipt': 'Receipt', 'bill': 'Bill'};
      c.setText('Resibo');
      expect(ids(c), isEmpty);
      c.setText('Bill');
      expect(ids(c), ['m1']);
    });
  });

  testWidgets('two places match as OR, with the year as AND (ruling 1)', (
    tester,
  ) async {
    final c = await loaded(tester);
    c.toggleSource("Fung's Garment");
    expect(ids(c), ['f1', 'f2', 'f3']);
    c.toggleSource('Meralco');
    expect(c.query.sources, {"Fung's Garment", 'Meralco'});
    expect(ids(c), ['f1', 'f2', 'f3', 'e1']);
    c.setYear(2025);
    expect(ids(c), ['f1', 'f2']);
    c.toggleSource("Fung's Garment"); // chosen again: removed
    expect(c.query.sources, {'Meralco'});
    expect(ids(c), isEmpty);
    c.clearSources();
    expect(c.query.sources, isEmpty);
    expect(ids(c), ['f1', 'f2', 'm1']);
  });

  testWidgets('counts follow the other filters (ruling 2)', (tester) async {
    final c = await loaded(tester);
    c.setYear(2025);
    // Places count the chosen year; years do not.
    expect(c.sourceCounts, {"Fung's Garment": 2, 'Mercury Drug': 1});
    expect(c.yearCounts, {2025: 3, 2024: 2});
    expect(c.monthCounts, {8: 1, 7: 1, 3: 1});
    c.toggleSource("Fung's Garment");
    expect(c.yearCounts, {2025: 2, 2024: 1});
    expect(c.monthCounts, {8: 1, 7: 1});
    expect(c.sourceCounts, {"Fung's Garment": 2, 'Mercury Drug': 1});
    c.setText('mercury');
    expect(c.results, isEmpty);
    expect(c.yearCounts, isEmpty);
  });

  testWidgets('one year and one month at a time (ruling 3)', (tester) async {
    final c = await loaded(tester);
    c.toggleYear(2025);
    c.toggleMonth(8);
    expect((c.query.year, c.query.month), (2025, 8));
    expect(ids(c), ['f1']);
    c.toggleMonth(7); // another month replaces it
    expect(c.query.month, 7);
    c.toggleMonth(7); // the chosen month again: all months
    expect(c.query.month, isNull);
    c.toggleMonth(8);
    c.toggleYear(2024); // another year replaces it and drops the month
    expect((c.query.year, c.query.month), (2024, null));
    c.toggleYear(2024); // the chosen year again clears it
    expect(c.query.year, isNull);
    c.setMonth(3); // no year: ignored
    expect(c.query.month, isNull);
  });

  testWidgets('Clear all keeps the words; Clear filters drops them too '
      '(ruling 4)', (tester) async {
    final c = await loaded(tester);
    c.toggleYear(2025);
    c.toggleMonth(8);
    c.toggleSource("Fung's Garment");
    c.setText('fung');
    expect(c.activeFilterCount, 3);
    c.clearFilters();
    expect(c.query.year, isNull);
    expect(c.query.month, isNull);
    expect(c.query.sources, isEmpty);
    expect(c.query.text, 'fung');
    c.toggleYear(2025);
    c.clearEverything();
    expect(c.query.year, isNull);
    expect(c.query.text, '');
    expect(c.hasAnyFilter, isFalse);
  });

  testWidgets('the library has no document at all: isEmpty', (tester) async {
    late LibraryController c;
    await tester.runAsync(() async {
      await rig.unlock();
      c = LibraryController(session: rig.h.session);
      await c.reload();
    });
    addTearDown(c.dispose);
    expect(c.loaded, isTrue);
    expect(c.isEmpty, isTrue);
  });

  testWidgets('the number left is the waiting jobs plus the running one '
      '(ruling 9)', (tester) async {
    final c = await loaded(tester);
    expect(c.leftCount, 0);
    rig.queue.emit(const QueueStatus(2, 'f1'));
    await tester.pump();
    expect(c.leftCount, 3);
    rig.queue.emit(const QueueStatus(3, null));
    await tester.pump();
    expect(c.leftCount, 3);
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pump();
    expect(c.leftCount, 0);
  });

  testWidgets('a controller opened while work is queued starts from the '
      'current status', (tester) async {
    late LibraryController c;
    await tester.runAsync(() async {
      await rig.unlock();
      rig.queue.shown = const QueueStatus(1, 'x');
      c = LibraryController(session: rig.h.session);
    });
    addTearDown(c.dispose);
    expect(c.leftCount, 2);
  });

  testWidgets('a finished job reads the documents again; a started one does '
      'not (ruling 5)', (tester) async {
    final c = await loaded(tester, delay: const Duration(milliseconds: 20));
    expect(ids(c), hasLength(5));
    await tester.runAsync(() async {
      await rig.docs.save(doc('new', date: ms(2025, 9, 9)));
    });

    // Starting a job changes nothing yet.
    rig.queue.emit(const QueueStatus(0, 'new'));
    await tester.pump();
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 80)),
    );
    expect(ids(c), hasLength(5));

    // The job ends: the library reads again.
    rig.queue.emit(const QueueStatus(0, null));
    await tester.pump();
    await waitFor(tester, () => c.results.length == 6);
    expect(ids(c).first, 'new');
  });

  testWidgets('the picture of a page is read lazily and kept in memory only', (
    tester,
  ) async {
    final cache = ThumbnailCache();
    late String id;
    final c = await loaded(
      tester,
      cache: cache,
      more: () async => id = await rig.blob(tinyPng),
    );
    expect(cache.length, 0, reason: 'nothing is read before a card asks');
    expect(c.peekThumbnail(id), isNull);
    final bytes = await tester.runAsync(() => c.loadThumbnail(id));
    expect(bytes, tinyPng);
    expect(c.peekThumbnail(id), tinyPng);
    expect(cache.length, 1);
  });

  testWidgets('a lock drops every picture and nothing is read after it '
      '(ruling 8)', (tester) async {
    final cache = ThumbnailCache();
    late String id;
    final c = await loaded(
      tester,
      cache: cache,
      more: () async => id = await rig.blob(tinyPng),
    );
    await tester.runAsync(() => c.loadThumbnail(id));
    expect(cache.length, 1);

    rig.h.session.lock();
    expect(cache.length, 0);
    expect(c.peekThumbnail(id), isNull);
    final after = await tester.runAsync(() => c.loadThumbnail(id));
    expect(after, isNull);
    expect(cache.length, 0);

    final before = c.results.length;
    await tester.runAsync(c.reload); // does nothing after a lock
    expect(c.results.length, before);
  });

  testWidgets('a date basis from the settings sorts and groups by it', (
    tester,
  ) async {
    late LibraryController c;
    await tester.runAsync(() async {
      await rig.unlock();
      await rig.save([
        doc('a', date: ms(2024, 1, 1), added: ms(2026, 5, 1)),
        doc('b', date: ms(2025, 1, 1), added: ms(2026, 4, 1)),
      ]);
      await rig.saveSettings(AppSettings(dateBasis: DateBasis.dateAdded));
      c = LibraryController(session: rig.h.session);
      await c.reload();
    });
    addTearDown(c.dispose);
    expect(c.basis, DateBasis.dateAdded);
    expect(ids(c), ['a', 'b']);
    expect(c.yearCounts, {2026: 2});
  });
}
