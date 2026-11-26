// Task 15 widget tests through the production startup path (DocKeeperApp):
// unlock, Add document, Choose from phone, a fake picker, the result.
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/import/picker_cache.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'import_fakes.dart';

Uint8List _jpeg(int seed) {
  final b = Uint8List(2000);
  for (var i = 0; i < b.length; i++) {
    b[i] = (i * 13 + seed) & 0xFF;
  }
  b.setRange(0, 3, [0xFF, 0xD8, 0xFF]);
  return b;
}

Uint8List _pdf() =>
    Uint8List.fromList([...'%PDF-1.4\n'.codeUnits, ...List.filled(300, 9)]);

class _Texts {
  const _Texts({
    required this.lang,
    required this.documents,
    required this.add,
    required this.choose,
    required this.unlock,
    required this.password,
    required this.separate,
    required this.one,
    required this.saved,
    required this.reminder,
    required this.cancel,
    required this.done,
    required this.skipForNow,
  });

  final String lang,
      documents,
      add,
      choose,
      unlock,
      password,
      separate,
      one,
      saved,
      reminder,
      cancel,
      done,
      skipForNow;
}

const _en = _Texts(
  lang: 'en',
  documents: 'Documents',
  add: 'Add document',
  choose: 'Choose from phone',
  unlock: 'Unlock',
  password: 'Master password',
  separate: 'Separate documents',
  one: 'One document',
  saved: 'Saved',
  reminder:
      'Your photos are now saved in this app. The copies in your phone '
      'gallery or Google Photos are still there until you delete them.',
  cancel: 'Cancel',
  done: 'Done',
  skipForNow: 'Skip for now',
);

const _tl = _Texts(
  lang: 'tl',
  documents: 'Mga Dokumento',
  add: 'Magdagdag ng dokumento',
  choose: 'Pumili mula sa telepono',
  unlock: 'Buksan',
  password: 'Master password',
  separate: 'Magkakahiwalay na dokumento',
  one: 'Isang dokumento',
  saved: 'Na-save na',
  reminder:
      'Naka-save na ang mga larawan mo sa app na ito. Nasa gallery ng '
      'telepono o sa Google Photos pa rin ang mga kopya hanggang burahin '
      'mo ang mga ito.',
  cancel: 'Kanselahin',
  done: 'Tapos na',
  skipForNow: 'Laktawan muna',
);

void main() {
  late Harness h;
  late SecretKey dataKey;
  late FakePicker picker;
  late List<RecordingQueue> queues;

  setUp(() {
    h = Harness();
    picker = FakePicker(h.cache);
    queues = [];
  });
  tearDown(() => h.dispose());

  Future<void> pumpApp(WidgetTester tester, _Texts t) async {
    setWindow(tester);
    await tester.runAsync(() async => dataKey = (await h.seed()).dataKey);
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
        queueFactory: (v, d) {
          final q = RecordingQueue(v, d);
          queues.add(q);
          return q;
        },
      ),
    );
    await tester.pump();
    await tester.pumpAndSettle();
    await typeInto(tester, t.password, testPassword);
    await tapLabel(tester, t.unlock);
    await waitFor(
      tester,
      () => find.text(t.documents).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
  }

  Future<void> openPicker(WidgetTester tester, _Texts t) async {
    await tapLabel(tester, t.add);
    await tester.pumpAndSettle();
    expect(find.text(t.choose), findsOneWidget);
    await tapLabel(tester, t.choose);
    await tester.pump();
  }

  /// The documents of the vault on disk (the app's session wrote them).
  Future<List<KeeperDocument>> storedDocs(WidgetTester tester) =>
      tester.runAsync(() async {
        final vault = Vault.open(h.root, dataKey, deviceId: 'check');
        return DocumentRepository(vault).loadAll();
      }).then((v) => v!);

  for (final t in [_en, _tl]) {
    group('import screen in ${t.lang}', () {
      testWidgets('three photos, separate documents, then the gallery '
          'reminder', (tester) async {
        await pumpApp(tester, t);
        picker.next = [for (var i = 0; i < 3; i++) ('p$i.jpg', _jpeg(i))];
        await openPicker(tester, t);
        await waitFor(
          tester,
          () => find.text(t.separate).evaluate().isNotEmpty,
        );
        expect(find.text(t.one), findsOneWidget);
        expect(find.text('p0.jpg'), findsOneWidget);
        expect(find.text('p1.jpg'), findsOneWidget);
        expect(find.text('p2.jpg'), findsOneWidget);
        expect(find.text(t.cancel), findsOneWidget);

        await tester.tap(find.text(t.separate));
        await tester.pump();
        await waitFor(tester, () => find.text(t.skipForNow).evaluate().isNotEmpty);
        await tapLabel(tester, t.skipForNow);
        await waitFor(tester, () => find.text(t.saved).evaluate().isNotEmpty);

        expect(find.text(t.reminder), findsOneWidget);
        expectLabelledAndBigEnough(tester);
        final docs = await storedDocs(tester);
        expect(docs, hasLength(3));
        expect(queues.last.enqueued.toSet(), docs.map((d) => d.id).toSet());
        expect(countPickerCacheFiles(h.cache), 0);
        expect(picker.cleared, greaterThanOrEqualTo(1));

        await tapLabel(tester, t.done);
        await tester.pumpAndSettle();
        expect(find.text(t.documents), findsOneWidget);
      });

      testWidgets('three photos, one document with three pages', (
        tester,
      ) async {
        await pumpApp(tester, t);
        picker.next = [for (var i = 0; i < 3; i++) ('p$i.jpg', _jpeg(i))];
        await openPicker(tester, t);
        await waitFor(tester, () => find.text(t.one).evaluate().isNotEmpty);
        await tester.tap(find.text(t.one));
        await tester.pump();
        await waitFor(tester, () => find.text(t.skipForNow).evaluate().isNotEmpty);
        await tapLabel(tester, t.skipForNow);
        await waitFor(tester, () => find.text(t.saved).evaluate().isNotEmpty);

        final docs = await storedDocs(tester);
        expect(docs, hasLength(1));
        expect(docs.single.pages, hasLength(3));
        expect(find.text(t.reminder), findsOneWidget);
        expect(countPickerCacheFiles(h.cache), 0);
      });
    });
  }

  testWidgets('a single PDF shows confirmation with file name and Cancel, '
      'then saves with no gallery reminder', (tester) async {
    await pumpApp(tester, _en);
    picker.next = [('bill.pdf', _pdf())];
    await openPicker(tester, _en);
    await waitFor(
      tester,
      () => find.text('Are you sure you want to add this document to Siloed?')
          .evaluate()
          .isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('bill.pdf'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('One document'), findsNothing);
    // Confirm adds it and opens Add details.
    await tester.tap(find.widgetWithText(FilledButton, 'Add document'));
    await tester.pump();
    await waitFor(tester, () => find.text(_en.skipForNow).evaluate().isNotEmpty);
    await tapLabel(tester, _en.skipForNow);
    await waitFor(tester, () => find.text('Saved').evaluate().isNotEmpty);
    expect(find.text('One document'), findsNothing);
    expect(find.text(_en.reminder), findsNothing);
    expect(find.text('1 document was saved.'), findsOneWidget);
    final docs = await storedDocs(tester);
    expect(docs.single.sourcePdfBlobId, isNotNull);
  });

  testWidgets('cancelling confirmation of a single picked file deletes copy '
      'and saves nothing', (tester) async {
    await pumpApp(tester, _en);
    picker.next = [('accident.jpg', _jpeg(7))];
    await openPicker(tester, _en);
    await waitFor(
      tester,
      () => find.text('accident.jpg').evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();
    expect(countPickerCacheFiles(h.cache), 1);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(countPickerCacheFiles(h.cache), 0);
    expect(find.text('Documents'), findsOneWidget);
    expect(await storedDocs(tester), isEmpty);
  });

  testWidgets('cancelling the picker returns to the documents, nothing '
      'saved', (tester) async {
    await pumpApp(tester, _en);
    picker.next = null;
    await openPicker(tester, _en);
    await waitFor(
      tester,
      () => find.text('Add document').evaluate().length == 1 &&
          find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();
    expect(find.text('Documents'), findsOneWidget);
    expect(await storedDocs(tester), isEmpty);
  });

  testWidgets('backing out of the choice deletes the copies', (tester) async {
    await pumpApp(tester, _en);
    picker.next = [for (var i = 0; i < 2; i++) ('p$i.jpg', _jpeg(i))];
    await openPicker(tester, _en);
    await waitFor(
      tester,
      () => find.text('Separate documents').evaluate().isNotEmpty,
    );
    expect(countPickerCacheFiles(h.cache), 2);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(countPickerCacheFiles(h.cache), 0);
    expect(find.text('Documents'), findsOneWidget);
    expect(await storedDocs(tester), isEmpty);
  });

  testWidgets('locking while the choice is open leaves no copies', (
    tester,
  ) async {
    await pumpApp(tester, _en);
    picker.next = [for (var i = 0; i < 2; i++) ('p$i.jpg', _jpeg(i))];
    await openPicker(tester, _en);
    await waitFor(
      tester,
      () => find.text('Separate documents').evaluate().isNotEmpty,
    );
    h.now += 181 * 1000;
    // The app's idle timer runs on the fake clock; let it fire.
    await tester.pump(const Duration(seconds: 6));
    await tester.pumpAndSettle();
    await settleIo(tester);
    expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
    expect(countPickerCacheFiles(h.cache), 0);
  });
}
