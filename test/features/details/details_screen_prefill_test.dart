import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/features/common/info_box.dart';
import 'package:dockeeper/features/details/details_change.dart';
import 'package:dockeeper/features/details/details_screen.dart';
import 'package:dockeeper/features/library/filter_contents.dart';
import 'package:dockeeper/features/library/library_format.dart';
import 'package:dockeeper/l10n/app_delegates.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../document_view/document_support.dart';
import '../ui_helpers.dart';

void main() {
  late DocRig rig;
  final todayNoon = DateTime(2026, 11, 27, 12);
  final validDateMs = DateTime(2026, 11, 20).millisecondsSinceEpoch;
  final tomorrowMs = DateTime(2026, 11, 28).millisecondsSinceEpoch;

  setUp(() {
    rig = DocRig();
    rig.h.now = todayNoon.millisecondsSinceEpoch;
  });

  tearDown(() => rig.dispose());

  Future<KeeperDocument> stored(WidgetTester tester, String id) =>
      tester.runAsync(() => rig.docs.get(id)).then((v) => v!);

  Future<void> pumpPrefillDetails(
    WidgetTester tester,
    String id, {
    DetailsChange? prefill,
    List<bool?>? results,
  }) async {
    setWindow(tester, width: 360, height: 800);
    await tester.pumpWidget(
      MediaQuery(
        data: const MediaQueryData(size: Size(360, 800)),
        child: MaterialApp(
          theme: AppTheme.warmPaper(),
          locale: const Locale('en'),
          localizationsDelegates: appLocalizationsDelegates,
          supportedLocales: AppLocalizations.supportedLocales,
          home: results == null
              ? DetailsScreen(
                  session: rig.h.session,
                  documentIds: [id],
                  prefill: prefill,
                )
              : _PrefillLauncher(
                  session: rig.h.session,
                  ids: [id],
                  prefill: prefill,
                  results: results,
                ),
        ),
      ),
    );
    await tester.pump();
    if (results != null) {
      await tester.tap(find.text('open'));
      await settleView(tester);
    }
    await waitFor(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pump();
  }

  group('DetailsScreen prefill support', () {
    testWidgets(
      'prefill populates inputs and shows notice without writing before Save',
      (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc(
            'p1',
            pages: 1,
            source: '',
            total: '',
            category: 'other',
          );
        });

        await pumpPrefillDetails(
          tester,
          'p1',
          prefill: DetailsChange(
            source: 'Resibilis',
            total: '1450.00',
            category: 'receipt',
            documentDateMs: validDateMs,
          ),
        );

        final l10n = lookupAppLocalizations(const Locale('en'));
        expect(
          find.widgetWithText(InfoBox, l10n.detailsPrefilledNote),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          'Resibilis',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
          '1450.00',
        );
        expect(
          tester
              .widget<FilterChipButton>(
                find.widgetWithText(FilterChipButton, 'Receipt'),
              )
              .selected,
          isTrue,
        );
        expect(
          find.text(formatDocDate(const Locale('en'), validDateMs)),
          findsOneWidget,
        );

        final doc = await stored(tester, 'p1');
        expect(doc.source, '');
        expect(doc.total, '');
        expect(doc.category, 'other');
        expect(doc.documentDateMs, isNull);
      },
    );

    testWidgets('tapping Skip for now leaves prefilled values unsaved', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc(
          'p1',
          pages: 1,
          source: '',
          total: '',
          category: 'other',
        );
      });

      final results = <bool?>[];
      await pumpPrefillDetails(
        tester,
        'p1',
        results: results,
        prefill: DetailsChange(
          source: 'Resibilis',
          total: '1450.00',
          category: 'receipt',
          documentDateMs: validDateMs,
        ),
      );

      await tapLabel(tester, 'Skip for now');
      await settleView(tester);

      expect(results, [false]);
      final doc = await stored(tester, 'p1');
      expect(doc.source, '');
      expect(doc.total, '');
      expect(doc.category, 'other');
      expect(doc.documentDateMs, isNull);
    });

    testWidgets('tapping Save writes all prefilled values', (tester) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.addDoc(
          'p1',
          pages: 1,
          source: '',
          total: '',
          category: 'other',
        );
      });

      final results = <bool?>[];
      await pumpPrefillDetails(
        tester,
        'p1',
        results: results,
        prefill: DetailsChange(
          source: 'Resibilis',
          total: '1450.00',
          category: 'receipt',
          documentDateMs: validDateMs,
        ),
      );

      await tapLabel(tester, 'Save');
      await waitFor(tester, () => results.isNotEmpty);
      await settleView(tester);

      expect(results, [true]);
      final doc = await stored(tester, 'p1');
      expect(doc.source, 'Resibilis');
      expect(doc.total, '1450.00');
      expect(doc.category, 'receipt');
      expect(doc.documentDateMs, validDateMs);
    });

    testWidgets(
      'unknown category, future date, and bad total in prefill are ignored safely',
      (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc(
            'p1',
            pages: 1,
            source: '',
            total: '',
            category: 'other',
          );
        });

        final results = <bool?>[];
        await pumpPrefillDetails(
          tester,
          'p1',
          results: results,
          prefill: DetailsChange(
            source: 'Resibilis',
            total: 'not-a-number',
            category: 'nonexistent',
            documentDateMs: tomorrowMs,
          ),
        );

        expect(
          tester.widget<TextField>(find.byType(TextField).first).controller!.text,
          'Resibilis',
        );
        expect(
          tester.widget<TextField>(find.byType(TextField).at(1)).controller!.text,
          '',
        );
        expect(find.text('Not set yet'), findsOneWidget);
        for (final chip in tester.widgetList<FilterChipButton>(
          find.byType(FilterChipButton),
        )) {
          expect(chip.selected, isFalse);
        }

        await tapLabel(tester, 'Save');
        await waitFor(tester, () => results.isNotEmpty);
        await settleView(tester);

        expect(results, [true]);
        final doc = await stored(tester, 'p1');
        expect(doc.source, 'Resibilis');
        expect(doc.total, '');
        expect(doc.category, 'other');
        expect(doc.documentDateMs, isNull);
      },
    );

    testWidgets(
      'case-insensitive category match maps to vault category key',
      (tester) async {
        await tester.runAsync(() async {
          await rig.unlock();
          await rig.addDoc(
            'p1',
            pages: 1,
            source: '',
            total: '',
            category: 'other',
          );
        });

        final results = <bool?>[];
        await pumpPrefillDetails(
          tester,
          'p1',
          results: results,
          prefill: const DetailsChange(category: 'RECEIPT'),
        );

        expect(
          tester
              .widget<FilterChipButton>(
                find.widgetWithText(FilterChipButton, 'Receipt'),
              )
              .selected,
          isTrue,
        );

        await tapLabel(tester, 'Save');
        await waitFor(tester, () => results.isNotEmpty);
        await settleView(tester);

        expect(results, [true]);
        expect((await stored(tester, 'p1')).category, 'receipt');
      },
    );
  });
}

class _PrefillLauncher extends StatelessWidget {
  const _PrefillLauncher({
    required this.session,
    required this.ids,
    required this.prefill,
    required this.results,
  });

  final dynamic session;
  final List<String> ids;
  final DetailsChange? prefill;
  final List<bool?> results;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () async => results.add(
            await Navigator.of(context).push<bool>(
              MaterialPageRoute<bool>(
                builder: (_) => DetailsScreen(
                  session: session,
                  documentIds: ids,
                  prefill: prefill,
                ),
              ),
            ),
          ),
          child: const Text('open'),
        ),
      ),
    );
  }
}
