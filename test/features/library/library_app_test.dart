// Task 17 widget tests through the production startup path (DocKeeperApp):
// unlock, the library with documents, a filter, a search, an import that
// returns to the library, a lock and a new unlock. English and Tagalog.
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../import/import_fakes.dart';
import '../ui_helpers.dart';
import 'library_support.dart';

class _T {
  const _T({
    required this.lang,
    required this.documents,
    required this.add,
    required this.choose,
    required this.unlock,
    required this.lockBtn,
    required this.filters,
    required this.filtersOne,
    required this.show2,
    required this.line3,
    required this.line2,
    required this.line1,
    required this.line5,
    required this.augDate,
    required this.separate,
    required this.saved,
    required this.done,
    required this.noName,
    required this.search,
    required this.skipForNow,
  });

  final String lang,
      documents,
      add,
      choose,
      unlock,
      lockBtn,
      filters,
      filtersOne,
      show2,
      line3,
      line2,
      line1,
      line5,
      augDate,
      separate,
      saved,
      done,
      noName,
      search,
      skipForNow;
}

const _en = _T(
  lang: 'en',
  documents: 'Documents',
  add: 'Add document',
  choose: 'Choose from phone',
  unlock: 'Unlock',
  lockBtn: 'Lock',
  filters: 'Filters',
  filtersOne: 'Filters · 1',
  show2: 'Show 2 documents',
  line3: '3 documents · by date on document',
  line2: '2 documents · by date on document',
  line1: '1 document · by date on document',
  line5: '5 documents · by date on document',
  augDate: 'Aug 1, 2025',
  separate: 'Separate documents',
  saved: 'Saved',
  done: 'Done',
  noName: 'No name yet',
  search: 'Search words on any document',
  skipForNow: 'Skip for now',
);

const _tl = _T(
  lang: 'tl',
  documents: 'Mga Dokumento',
  add: 'Magdagdag ng dokumento',
  choose: 'Pumili mula sa telepono',
  unlock: 'Buksan',
  lockBtn: 'I-lock',
  filters: 'Salain',
  filtersOne: 'Salain · 1',
  show2: 'Ipakita ang 2 dokumento',
  line3: '3 dokumento · ayon sa petsa sa dokumento',
  line2: '2 dokumento · ayon sa petsa sa dokumento',
  line1: '1 dokumento · ayon sa petsa sa dokumento',
  line5: '5 dokumento · ayon sa petsa sa dokumento',
  augDate: 'Ago 1, 2025',
  separate: 'Magkakahiwalay na dokumento',
  saved: 'Na-save na',
  done: 'Tapos na',
  noName: 'Wala pang pangalan',
  search: 'Maghanap ng salita sa kahit anong dokumento',
  skipForNow: 'Laktawan muna',
);

Uint8List _jpeg(int seed) {
  final b = Uint8List(2000);
  for (var i = 0; i < b.length; i++) {
    b[i] = (i * 13 + seed) & 0xFF;
  }
  b.setRange(0, 3, [0xFF, 0xD8, 0xFF]);
  return b;
}

void main() {
  late Harness h;
  late SecretKey dataKey;
  late FakePicker picker;

  setUp(() {
    h = Harness();
    picker = FakePicker(h.cache);
  });
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, _T t) async {
    setWindow(tester);
    await tester.runAsync(() async {
      dataKey = (await h.seed()).dataKey;
      final vault = Vault.open(h.root, dataKey, deviceId: 'check');
      await SettingsRepository(vault).save(AppSettings(lastBackupMs: h.now));
      final repo = DocumentRepository(vault);
      await repo.save(doc('f1', date: ms(2025, 8, 1)));
      await repo.save(
        doc('m1', source: 'Mercury Drug', date: ms(2025, 3, 3), total: '120.5'),
      );
      await repo.save(
        doc('e1', source: 'Meralco', date: ms(2024, 6, 9), total: '2300'),
      );
    });
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: h.root,
        cacheDir: h.cache,
        nowMs: () => h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: Locale(t.lang),
        biometric: h.biometric,
        filePicker: picker,
        queueFactory: (v, d) => RecordingQueue(v, d),
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await typeInto(tester, 'Master password', testPassword);
    await tapLabel(tester, t.unlock);
    await waitFor(tester, () => find.text(t.documents).evaluate().isNotEmpty);
    await waitFor(tester, () => find.text(t.line3).evaluate().isNotEmpty);
    await tester.pumpAndSettle();
  }

  for (final t in [_en, _tl]) {
    group('library in ${t.lang}', () {
      testWidgets('unlock shows the documents; filter, search, lock, unlock '
          'again', (tester) async {
        await pumpApp(tester, t);
        expect(find.text('Fung\'s Garment'), findsOneWidget);
        expect(find.text('Mercury Drug'), findsOneWidget);
        expect(find.text('Meralco'), findsOneWidget);
        expect(find.text(t.augDate), findsOneWidget);
        expect(find.text('₱1,450.00'), findsOneWidget);
        expect(find.text(t.add), findsOneWidget);
        expectLabelledAndBigEnough(tester);

        // Filter: the year 2025, then close the sheet with its button.
        await tapLabel(tester, t.filters);
        await tester.pumpAndSettle();
        await tester.tap(find.text('2025 · 2'));
        await tester.pump();
        await tester.tap(find.text(t.show2));
        await tester.pumpAndSettle();
        expect(find.text(t.filtersOne), findsOneWidget);
        expect(find.text(t.line2), findsOneWidget);
        expect(find.text('Meralco'), findsNothing);

        // Search inside the year.
        await tester.enterText(find.byType(TextField), 'mercury');
        await tester.pump();
        expect(find.text(t.line1), findsOneWidget);
        expect(find.text('Fung\'s Garment'), findsNothing);

        // A lock asks for confirmation, then returns to the lock screen.
        await tapLabel(tester, t.lockBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(Dialog),
            matching: find.text(t.lockBtn),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text(t.documents), findsNothing);
        expect(find.byType(TextField), findsOneWidget); // the password box

        await typeInto(tester, 'Master password', testPassword);
        await tapLabel(tester, t.unlock);
        await waitFor(tester, () => find.text(t.line3).evaluate().isNotEmpty);
        await tester.pumpAndSettle();
        // A fresh library: no filter, no search words.
        expect(find.text(t.filters), findsOneWidget);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          '',
        );
      });

      testWidgets('documents imported meanwhile show up when the import '
          'returns (ruling 5)', (tester) async {
        await pumpApp(tester, t);
        picker.next = [for (var i = 0; i < 2; i++) ('p$i.jpg', _jpeg(i))];
        await tapLabel(tester, t.add);
        await tester.pumpAndSettle();
        await tapLabel(tester, t.choose);
        await tester.pump();
        await waitFor(
          tester,
          () => find.text(t.separate).evaluate().isNotEmpty,
        );
        await tester.tap(find.text(t.separate));
        await tester.pump();
        await waitFor(tester, () => find.text(t.skipForNow).evaluate().isNotEmpty);
        await tapLabel(tester, t.skipForNow);
        await waitFor(tester, () => find.text(t.saved).evaluate().isNotEmpty);
        await tapLabel(tester, t.done);
        await tester.pumpAndSettle();
        await waitFor(tester, () => find.text(t.line5).evaluate().isNotEmpty);
        // The new documents have no date: the oldest, at the end of the grid.
        await tester.drag(find.byType(ListView), const Offset(0, -900));
        await tester.pump();
        expect(find.text(t.noName), findsNWidgets(2));
      });
    });
  }
}
