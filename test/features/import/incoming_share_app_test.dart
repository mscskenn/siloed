import 'dart:async';
import 'dart:typed_data';

import 'package:dockeeper/app.dart';
import 'package:dockeeper/features/details/details_screen.dart';
import 'package:dockeeper/features/import/incoming_share_port.dart';
import 'package:dockeeper/features/import/shared_import_screen.dart';
import 'package:dockeeper/features/library/doc_card.dart';
import 'package:dockeeper/features/library/library_screen.dart';
import 'package:dockeeper/features/onboarding/setup_flow.dart';
import 'package:dockeeper/features/unlock/unlock_screen.dart';
import 'package:dockeeper/l10n/app_localizations.dart';
import 'package:dockeeper/theme/app_theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../ui_helpers.dart';
import 'import_fakes.dart';

const _pw = 'sunny morning walk';

Uint8List _resibilisPdf({
  String source = 'Resibilis',
  String total = '450.00',
  String date = '2026-11-25',
}) {
  final keywords =
      'siloed:v1 {"source":"$source","total":"$total","category":"receipt","date":"$date"}';
  final body =
      '%PDF-1.4\n1 0 obj\n<< /Keywords ($keywords) >>\nendobj\n%%EOF\n';
  return Uint8List.fromList(body.codeUnits);
}

class FakeIncomingSharePort implements IncomingSharePort {
  FakeIncomingSharePort({this.initial});

  IncomingShare? initial;
  final StreamController<IncomingShare> _controller =
      StreamController<IncomingShare>.broadcast();
  bool disposed = false;

  void emit(IncomingShare share) {
    if (!_controller.isClosed) _controller.add(share);
  }

  @override
  Future<IncomingShare?> takeInitial() async {
    final share = initial;
    initial = null;
    return share;
  }

  @override
  Stream<IncomingShare> get onShare => _controller.stream;

  @override
  void dispose() {
    disposed = true;
    unawaited(_controller.close());
  }
}

void main() {
  late Harness h;
  late AppLocalizations l10n;

  setUp(() {
    h = Harness();
    l10n = lookupAppLocalizations(const Locale('en'));
  });

  tearDown(() => h.dispose());

  Future<FakeIncomingSharePort> pumpApp(
    WidgetTester tester, {
    IncomingShare? initialShare,
    FakeIncomingSharePort? port,
  }) async {
    final sharePort = port ?? FakeIncomingSharePort(initial: initialShare);
    addTearDown(sharePort.dispose);
    setWindow(tester);
    await tester.pumpWidget(
      DocKeeperApp(
        key: UniqueKey(),
        rootDir: h.root,
        cacheDir: h.cache,
        nowMs: () => h.now,
        kdf: fastKdf,
        runKdf: immediateRunner,
        locale: const Locale('en'),
        biometric: h.biometric,
        queueFactory: (vault, docs) => RecordingQueue(vault, docs),
        incomingShare: sharePort,
      ),
    );
    await tester.pump();
    return sharePort;
  }

  Future<void> unlockWithPassword(WidgetTester tester, String password) async {
    await typeInto(tester, l10n.masterPassword, password);
    await tapLabel(tester, l10n.unlock);
    await waitIdle(tester);
  }

  Future<void> confirmSaveAndDone(
    WidgetTester tester, {
    required String expectedSource,
  }) async {
    await waitFor(
      tester,
      () => find.byType(SharedImportScreen).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    final addBtn = find.widgetWithText(FilledButton, l10n.importAddOne);
    await tester.ensureVisible(addBtn);
    await tester.pump();
    await tester.tap(addBtn);
    await tester.pump();
    await waitFor(
      tester,
      () => find.byType(DetailsScreen).evaluate().isNotEmpty,
    );
    await waitFor(
      tester,
      () => find.byType(CircularProgressIndicator).evaluate().isEmpty,
    );
    await tester.pumpAndSettle();

    expect(
      tester.widget<TextField>(find.byType(TextField).first).controller!.text,
      expectedSource,
    );

    await tapLabel(tester, l10n.save);
    await waitFor(
      tester,
      () => find.text(l10n.importDoneTitle).evaluate().isNotEmpty,
    );
    await tester.pumpAndSettle();

    await tapLabel(tester, l10n.importDone);
    await waitFor(
      tester,
      () => find.byType(SharedImportScreen).evaluate().isEmpty,
    );
    await settleIo(tester);
    await tester.pumpAndSettle();
  }

  List<String> shownKeyGroups(WidgetTester tester) => [
    for (final t in tester.widgetList<Text>(find.byType(Text)))
      if (t.style?.fontFamily == AppText.monoFont) t.data!,
  ];

  Future<void> completeSetup(WidgetTester tester) async {
    await typeInto(tester, 'Master password', _pw);
    await typeInto(tester, 'Type it again', _pw);
    await typeInto(tester, 'Password hint', 'a walk');
    await tapLabel(tester, 'Continue');
    await waitFor(
      tester,
      () => find.text('Your recovery key').evaluate().isNotEmpty,
    );
    final key = shownKeyGroups(tester).join();
    await tapLabel(tester, 'I saved the recovery key in a safe place');
    await typeInto(
      tester,
      'Type the last 6 characters of the key',
      key.substring(20),
    );
    await tapLabel(tester, 'Finish setup');
    await waitFor(
      tester,
      () => find.byType(LibraryScreen).evaluate().isNotEmpty,
    );
    await settleIo(tester);
    await tester.pumpAndSettle();
  }

  testWidgets(
    '1. cold start while locked shows waiting banner, unlocks via password, confirms + saves prefilled DetailsScreen, and reloads LibraryScreen',
    (tester) async {
      await tester.runAsync(() => h.seed(password: _pw));
      final sharePort = await pumpApp(
        tester,
        initialShare: IncomingShare(
          fileName: 'resibilis-001.pdf',
          bytes: _resibilisPdf(source: 'Resibilis'),
        ),
      );

      await waitFor(
        tester,
        () => find.text(l10n.sharedPdfWaiting).evaluate().isNotEmpty,
      );
      expect(find.byType(UnlockScreen), findsOneWidget);

      await unlockWithPassword(tester, _pw);
      await confirmSaveAndDone(tester, expectedSource: 'Resibilis');

      expect(find.byType(LibraryScreen), findsOneWidget);
      await waitFor(
        tester,
        () => find.byType(DocCard).evaluate().isNotEmpty,
      );
      expect(find.text('Resibilis'), findsOneWidget);
      expect(sharePort.disposed, isFalse);
    },
  );

  testWidgets(
    '2. warm share while already unlocked pushes SharedImportScreen immediately and reloads library on return',
    (tester) async {
      await tester.runAsync(() => h.seed(password: _pw));
      final sharePort = await pumpApp(tester);
      await tester.pumpAndSettle();

      await unlockWithPassword(tester, _pw);
      await waitFor(
        tester,
        () => find.byType(LibraryScreen).evaluate().isNotEmpty,
      );
      await settleIo(tester);
      expect(find.byType(DocCard), findsNothing);

      // Cancel path returns to LibraryScreen with 0 new cards.
      sharePort.emit(
        IncomingShare(
          fileName: 'cancelled.pdf',
          bytes: _resibilisPdf(source: 'Cancelled Store'),
        ),
      );
      await waitFor(
        tester,
        () => find.byType(SharedImportScreen).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();

      await tapLabel(tester, l10n.cancel);
      await waitFor(
        tester,
        () => find.byType(SharedImportScreen).evaluate().isEmpty,
      );
      await settleIo(tester);
      await tester.pumpAndSettle();
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.byType(DocCard), findsNothing);

      // Confirmed save path reloads LibraryScreen immediately on Done.
      sharePort.emit(
        IncomingShare(
          fileName: 'resibilis-002.pdf',
          bytes: _resibilisPdf(source: 'Resibilis Warm'),
        ),
      );
      await confirmSaveAndDone(tester, expectedSource: 'Resibilis Warm');

      expect(find.byType(LibraryScreen), findsOneWidget);
      await waitFor(
        tester,
        () => find.byType(DocCard).evaluate().isNotEmpty,
      );
      expect(find.text('Resibilis Warm'), findsOneWidget);
    },
  );

  testWidgets(
    '3a. pending share survives AppLifecycleState.inactive (fingerprint prompt) and opens on unlock',
    (tester) async {
      await tester.runAsync(() async {
        await h.seed(password: _pw);
        await h.session.unlock(_pw);
        await h.session.enableFingerprint(_pw);
        h.session.lock();
        h.biometric.unlockCalls = 0;
      });

      final gate = Completer<void>();
      h.biometric.unlockGate = gate.future;

      await pumpApp(
        tester,
        initialShare: IncomingShare(
          fileName: 'resibilis-bio.pdf',
          bytes: _resibilisPdf(source: 'Resibilis Bio'),
        ),
      );

      await waitFor(
        tester,
        () =>
            h.biometric.unlockCalls == 1 &&
            find.text(l10n.sharedPdfWaiting).evaluate().isNotEmpty,
      );

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.text(l10n.sharedPdfWaiting), findsOneWidget);

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.text(l10n.sharedPdfWaiting), findsOneWidget);

      gate.complete();
      await waitFor(
        tester,
        () => find.byType(SharedImportScreen).evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
      expect(find.text('resibilis-bio.pdf'), findsOneWidget);
    },
  );

  testWidgets(
    '3b. pending share clears on AppLifecycleState.paused while locked',
    (tester) async {
      await tester.runAsync(() => h.seed(password: _pw));
      await pumpApp(
        tester,
        initialShare: IncomingShare(
          fileName: 'resibilis-paused.pdf',
          bytes: _resibilisPdf(source: 'Resibilis Paused'),
        ),
      );

      await waitFor(
        tester,
        () => find.text(l10n.sharedPdfWaiting).evaluate().isNotEmpty,
      );

      for (final state in const [
        AppLifecycleState.inactive,
        AppLifecycleState.hidden,
        AppLifecycleState.paused,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      for (final state in const [
        AppLifecycleState.hidden,
        AppLifecycleState.inactive,
        AppLifecycleState.resumed,
      ]) {
        tester.binding.handleAppLifecycleStateChanged(state);
      }
      await tester.pump();
      expect(find.text(l10n.sharedPdfWaiting), findsNothing);

      await unlockWithPassword(tester, _pw);
      await waitFor(
        tester,
        () => find.byType(LibraryScreen).evaluate().isNotEmpty,
      );
      await settleIo(tester);
      await tester.pumpAndSettle();

      expect(find.byType(SharedImportScreen), findsNothing);
      expect(find.byType(DocCard), findsNothing);
    },
  );

  testWidgets(
    '4. no vault set up yet discards shared PDF and shows setup notice',
    (tester) async {
      await pumpApp(
        tester,
        initialShare: IncomingShare(
          fileName: 'resibilis-early.pdf',
          bytes: _resibilisPdf(source: 'Stale Share'),
        ),
      );

      await waitFor(
        tester,
        () => find.text(l10n.sharedSetupFirst).evaluate().isNotEmpty,
      );
      expect(find.byType(SetupFlow), findsOneWidget);
      expect(find.byType(SharedImportScreen), findsNothing);
      expect(tester.takeException(), isNull);

      await completeSetup(tester);
      expect(find.byType(LibraryScreen), findsOneWidget);
      expect(find.byType(SharedImportScreen), findsNothing);
      expect(find.byType(DocCard), findsNothing);
    },
  );

  testWidgets(
    '5. newer share arriving while locked replaces older pending share',
    (tester) async {
      await tester.runAsync(() => h.seed(password: _pw));
      final sharePort = await pumpApp(tester);
      await tester.pumpAndSettle();
      expect(find.byType(UnlockScreen), findsOneWidget);

      sharePort.emit(
        IncomingShare(
          fileName: 'first.pdf',
          bytes: _resibilisPdf(source: 'Source A'),
        ),
      );
      await waitFor(
        tester,
        () => find.text(l10n.sharedPdfWaiting).evaluate().isNotEmpty,
      );

      sharePort.emit(
        IncomingShare(
          fileName: 'second.pdf',
          bytes: _resibilisPdf(source: 'Source B'),
        ),
      );
      await tester.pump();
      expect(find.text(l10n.sharedPdfWaiting), findsOneWidget);

      await unlockWithPassword(tester, _pw);
      await confirmSaveAndDone(tester, expectedSource: 'Source B');

      await waitFor(
        tester,
        () => find.byType(DocCard).evaluate().isNotEmpty,
      );
      expect(find.byType(DocCard), findsOneWidget);
      expect(find.text('Source B'), findsOneWidget);
      expect(find.text('Source A'), findsNothing);
    },
  );
}
