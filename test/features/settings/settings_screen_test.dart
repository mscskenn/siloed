import 'dart:async';
import 'dart:typed_data';

import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/crypto/recovery_key.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/export/export_ports.dart';
import 'package:dockeeper/features/settings/categories_screen.dart';
import 'package:dockeeper/features/settings/change_password_screen.dart';
import 'package:dockeeper/features/settings/new_recovery_key_screen.dart';
import 'package:dockeeper/features/settings/settings_screen.dart';
import 'package:dockeeper/features/unlock/session_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../import/import_fakes.dart';
import '../library/library_support.dart';
import '../ui_helpers.dart';

class _FakePrintPort implements PrintPort {
  int printCalls = 0;

  @override
  Future<void> printPdf({
    required String name,
    required FutureOr<Uint8List> Function() buildPdf,
    ExternalActivityRunner? runExternal,
  }) async {
    await buildPdf();
    printCalls++;
  }
}

void main() {
  group('SettingsScreen via DocKeeperApp', () {
    late Harness h;

    setUp(() {
      h = Harness(queueFactory: (v, d) => StatusQueue(v, d));
    });

    tearDown(() => h.dispose());

    Future<void> openAppSettings(
      WidgetTester tester, {
      bool biometricAvailable = false,
      Locale? forceLocale,
    }) async {
      h.biometric.available = biometricAvailable;
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
        final vault = h.session.vault!;
        await SettingsRepository(vault).save(
          AppSettings(lastBackupMs: h.now),
        );
        final b = await vault.blobs.put(Uint8List.fromList([1, 2, 3]));
        await DocumentRepository(vault).save(
          KeeperDocument(
            id: 'd1',
            pages: [DocPage(originalBlobId: b, originalMime: 'image/jpeg')],
            source: "Fung's Garment",
            category: 'receipt',
            total: '100',
            documentDateMs: ms(2025, 1, 10),
            addedAtMs: ms(2026, 2, 20),
          ),
        );
        h.session.lock();
      });

      setWindow(tester, width: 360, height: 800);
      await tester.pumpWidget(
        DocKeeperApp(
          key: UniqueKey(),
          rootDir: h.root,
          cacheDir: h.cache,
          nowMs: () => h.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: forceLocale,
          biometric: h.biometric,
          filePicker: FakePicker(h.cache),
          cameraFactory: failingCamera,
          queueFactory: (v, d) => StatusQueue(v, d),
        ),
      );
      await tester.pumpAndSettle();
      await typeInto(tester, 'Master password', testPassword);
      await tapLabel(tester, 'Unlock');
      await waitFor(tester, () => find.text('Documents').evaluate().isNotEmpty);
      await tapLabel(tester, 'Settings');
      await waitFor(
        tester,
        () => find.text('6 kinds').evaluate().isNotEmpty,
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'switching language to Tagalog updates labels immediately and persists across restart',
      (tester) async {
        await openAppSettings(tester);
        expect(find.text('Security'), findsOneWidget);
        expect(find.text('3 minutes'), findsOneWidget);
        expect(find.text('Unlock with fingerprint'), findsNothing);

        await tapLabel(tester, 'Tagalog');
        await waitFor(
          tester,
          () => find.text('Seguridad').evaluate().isNotEmpty,
        );
        // Heading stays bilingual in both languages.
        expect(find.text('Language · Wika'), findsOneWidget);
        expect(find.text('3 minuto'), findsOneWidget);

        // Restart DocKeeperApp without forced locale: Tagalog persists.
        await tester.pumpWidget(
          DocKeeperApp(
            key: UniqueKey(),
            rootDir: h.root,
            cacheDir: h.cache,
            nowMs: () => h.now,
            kdf: fastKdf,
            runKdf: immediateRunner,
            biometric: h.biometric,
            filePicker: FakePicker(h.cache),
            cameraFactory: failingCamera,
            queueFactory: (v, d) => StatusQueue(v, d),
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Naka-lock. Ligtas ang mga dokumento mo.'),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'date basis switch updates Library immediately on return',
      (tester) async {
        await openAppSettings(tester, forceLocale: const Locale('en'));
        await tapLabel(tester, 'Date added to the app');
        await settleIo(tester);
        await tapLabel(tester, 'Back');
        await waitFor(
          tester,
          () => find.text('1 document · by date added').evaluate().isNotEmpty,
        );
        expect(find.text('Feb 20, 2026'), findsOneWidget);
      },
    );

    testWidgets(
      'auto-lock picker persists and drives AppLockController live',
      (tester) async {
        await openAppSettings(tester, forceLocale: const Locale('en'));
        await tapLabel(tester, 'Lock when not used for');
        await tester.pumpAndSettle();
        await tapLabel(tester, '30 seconds');
        await waitFor(
          tester,
          () => find.text('30 seconds').evaluate().isNotEmpty,
        );
        await settleIo(tester);

        // Advancing 31 seconds triggers inactivity auto-lock and shows notice!
        h.now += 31000;
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
        expect(find.text('Locked. Your documents are safe.'), findsOneWidget);
        expect(
          find.text(
            'Siloed locked automatically after being unused to keep your documents safe.',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets('Back up now opens BackupScreen', (tester) async {
      await openAppSettings(tester, forceLocale: const Locale('en'));
      await tapLabel(tester, 'Make a backup now');
      await tester.pumpAndSettle();
      expect(find.text('Back up your documents'), findsOneWidget);
    });

    testWidgets(
      'starts in English at 1.0x text size, switches to 1.3x Large in Settings, and persists across restart',
      (tester) async {
        await openAppSettings(tester);
        // Default on fresh app: English + 1.0x.
        expect(find.text('Text size'), findsOneWidget);
        final ctxBefore = tester.element(find.text('Text size'));
        expect(
          MediaQuery.textScalerOf(ctxBefore).scale(10),
          closeTo(10.0, 0.001),
        );

        await tapLabel(tester, 'Large');
        await waitFor(
          tester,
          () =>
              MediaQuery.textScalerOf(
                tester.element(find.text('Text size')),
              ).scale(10) >
              12.5,
        );
        await tester.pumpAndSettle();
        final ctxLarge = tester.element(find.text('Text size'));
        expect(
          MediaQuery.textScalerOf(ctxLarge).scale(10),
          closeTo(13.0, 0.001),
        );

        // Restart DocKeeperApp: 1.3x persists even on the Unlock screen.
        await tester.pumpWidget(
          DocKeeperApp(
            key: UniqueKey(),
            rootDir: h.root,
            cacheDir: h.cache,
            nowMs: () => h.now,
            kdf: fastKdf,
            runKdf: immediateRunner,
            biometric: h.biometric,
            filePicker: FakePicker(h.cache),
            cameraFactory: failingCamera,
            queueFactory: (v, d) => StatusQueue(v, d),
          ),
        );
        await tester.pumpAndSettle();
        final unlockCtx = tester.element(
          find.text('Locked. Your documents are safe.'),
        );
        expect(
          MediaQuery.textScalerOf(unlockCtx).scale(10),
          closeTo(13.0, 0.001),
        );

        // Unlock and switch back to Normal (1.0x).
        await typeInto(tester, 'Master password', testPassword);
        await tapLabel(tester, 'Unlock');
        await waitFor(
          tester,
          () => find.text('Documents').evaluate().isNotEmpty,
        );
        await tapLabel(tester, 'Settings');
        await waitFor(
          tester,
          () => find.text('Text size').evaluate().isNotEmpty,
        );
        await tapLabel(tester, 'Normal');
        await waitFor(
          tester,
          () =>
              MediaQuery.textScalerOf(
                tester.element(find.text('Text size')),
              ).scale(10) <
              10.5,
        );
        await tester.pumpAndSettle();
        final ctxNormal = tester.element(find.text('Text size'));
        expect(
          MediaQuery.textScalerOf(ctxNormal).scale(10),
          closeTo(10.0, 0.001),
        );
      },
    );
  });

  group('Security flows and Categories', () {
    late Harness h;

    setUp(() {
      h = Harness(queueFactory: (v, d) => StatusQueue(v, d));
    });

    tearDown(() => h.dispose());

    testWidgets(
      'ChangePasswordScreen requires current password and updates master password',
      (tester) async {
        await tester.runAsync(() async {
          await h.seed(hint: 'my hint');
          await h.session.unlock(testPassword);
        });

        await pumpScreen(
          tester,
          ChangePasswordScreen(session: h.session),
          width: 360,
          textScale: 1.3,
          lang: 'en',
        );
        expectLabelledAndBigEnough(tester);

        await typeInto(tester, 'Current master password', 'wrong password');
        await typeInto(tester, 'Master password', 'brand new secret');
        await typeInto(tester, 'Type it again', 'brand new secret');
        await tapLabel(tester, 'Save new password');
        await waitFor(
          tester,
          () => find.text("That password isn't right.").evaluate().isNotEmpty,
        );

        await typeInto(tester, 'Current master password', testPassword);
        await tapLabel(tester, 'Save new password');
        await waitIdle(tester);

        // New password now unlocks the vault.
        await tester.runAsync(() async {
          h.session.lock();
          await h.session.unlock('brand new secret');
        });
        expect(h.session.isUnlocked, isTrue);
      },
    );

    testWidgets(
      'NewRecoveryKeyScreen requires password, shows RecoveryKeyScreen with confirmation, and rotates key',
      (tester) async {
        late String oldKey;
        await tester.runAsync(() async {
          oldKey = (await h.seed()).recoveryKey;
          await h.session.unlock(testPassword);
        });
        final printer = _FakePrintPort();

        await pumpScreen(
          tester,
          NewRecoveryKeyScreen(session: h.session, printer: printer),
          width: 360,
          textScale: 1.3,
          lang: 'en',
        );
        expectLabelledAndBigEnough(tester);

        // Wrong password rejected.
        await typeInto(tester, 'Master password', 'bad-pass');
        await tapLabel(tester, 'Continue');
        await waitFor(
          tester,
          () => find.text("That password isn't right.").evaluate().isNotEmpty,
        );

        // Right password opens RecoveryKeyScreen.
        await typeInto(tester, 'Master password', testPassword);
        await tapLabel(tester, 'Continue');
        await waitFor(
          tester,
          () => find.text('Your recovery key').evaluate().isNotEmpty,
        );

        // Extract the displayed new key from the mono Text widgets.
        final keyParts = tester
            .widgetList<Text>(find.byType(Text))
            .map((t) => t.data ?? '')
            .where((s) => RegExp(r'^[0-9A-Z]{2,4}$').hasMatch(s))
            .toList();
        final newKeyCanonical = RecoveryKey.clean(keyParts.join());
        expect(newKeyCanonical.length, 26);
        final last6 = newKeyCanonical.substring(20);

        await tapLabel(tester, 'Print key');
        await settleIo(tester);
        expect(printer.printCalls, 1);

        await tapLabel(tester, 'I saved the recovery key in a safe place');
        await typeInto(tester, 'Type the last 6 characters of the key', last6);
        await tapLabel(tester, 'Done');
        await waitFor(
          tester,
          () => find.text('Your recovery key').evaluate().isEmpty,
        );
        await waitIdle(tester);

        // New recovery key works; old recovery key no longer works.
        await tester.runAsync(() async {
          h.session.lock();
          await expectLater(
            h.session.unlockWithRecoveryKey(oldKey),
            throwsA(isA<WrongSecret>()),
          );
          await h.session.unlockWithRecoveryKey(newKeyCanonical);
        });
        expect(h.session.isUnlocked, isTrue);
      },
    );

    testWidgets(
      'CategoriesScreen adds, renames (updating docs), deletes unused, and protects in-use kinds',
      (tester) async {
        await tester.runAsync(() async {
          await h.seed();
          await h.session.unlock(testPassword);
          final b = await h.session.vault!.blobs.put(Uint8List.fromList([5]));
          await DocumentRepository(h.session.vault!).save(
            KeeperDocument(
              id: 'doc-receipt',
              pages: [DocPage(originalBlobId: b, originalMime: 'image/jpeg')],
              source: 'Shop',
              category: 'receipt',
              total: '50',
              addedAtMs: h.now,
            ),
          );
        });

        await pumpScreen(
          tester,
          CategoriesScreen(session: h.session),
          width: 360,
          textScale: 1.3,
          lang: 'en',
        );
        await waitFor(
          tester,
          () => find.text('Used by 1 document').evaluate().isNotEmpty,
        );
        expectLabelledAndBigEnough(tester);

        // Receipt is in use (1 doc) so it has Rename, not Delete.
        final receiptRow = find.ancestor(
          of: find.text('Receipt'),
          matching: find.byType(Column),
        ).first;
        expect(
          find.descendant(of: receiptRow, matching: find.text('Delete')),
          findsNothing,
        );

        // Add custom kind "Medical".
        await tapLabel(tester, 'Add a kind');
        await tester.pumpAndSettle();
        await typeInto(tester, 'Kind name', 'Medical');
        await tapLabel(tester, 'Save');
        await waitFor(
          tester,
          () =>
              find.byType(Dialog).evaluate().isEmpty &&
              find.text('Medical').evaluate().isNotEmpty &&
              tester
                      .widget<FilledButton>(
                        find.ancestor(
                          of: find.text('Add a kind'),
                          matching: find.byType(FilledButton),
                        ),
                      )
                      .onPressed !=
                  null,
        );

        // Rename "Receipt" -> "Store Receipt" updates the document too.
        final renameBtn = find.descendant(
          of: receiptRow,
          matching: find.text('Rename'),
        );
        await tester.ensureVisible(renameBtn);
        await tester.pump();
        await tester.tap(renameBtn);
        await tester.pumpAndSettle();
        await typeInto(tester, 'Kind name', 'Store Receipt');
        await tapLabel(tester, 'Save');
        await waitFor(
          tester,
          () =>
              find.byType(Dialog).evaluate().isEmpty &&
              find.text('Store Receipt').evaluate().isNotEmpty &&
              tester
                      .widget<FilledButton>(
                        find.ancestor(
                          of: find.text('Add a kind'),
                          matching: find.byType(FilledButton),
                        ),
                      )
                      .onPressed !=
                  null,
        );
        final updatedDocs = await tester.runAsync(
          () => DocumentRepository(h.session.vault!).loadAll(),
        );
        expect(updatedDocs!.single.category, 'Store Receipt');

        // Delete unused "Medical".
        final medRow = find.ancestor(
          of: find.text('Medical'),
          matching: find.byType(Column),
        ).first;
        final delBtn = find.descendant(
          of: medRow,
          matching: find.text('Delete'),
        );
        await tester.ensureVisible(delBtn);
        await tester.pump();
        await tester.tap(delBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(of: find.byType(Dialog), matching: find.text('Delete')),
        );
        await waitFor(
          tester,
          () => find.text('Medical').evaluate().isEmpty,
        );
      },
    );

    testWidgets('SettingsScreen meets handoff rules at 360 dp 1.3x in en and tl', (
      tester,
    ) async {
      h.biometric.available = true;
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
      });

      for (final lang in ['en', 'tl']) {
        await pumpScreen(
          tester,
          SettingsScreen(session: h.session),
          width: 360,
          textScale: 1.3,
          lang: lang,
        );
        await waitFor(
          tester,
          () => find.text('Language · Wika').evaluate().isNotEmpty,
        );
        await settleIo(tester);
        expect(tester.takeException(), isNull);
        expectLabelledAndBigEnough(tester);
      }
    });
  });
}
