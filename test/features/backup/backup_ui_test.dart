import 'dart:io';
import 'dart:typed_data';

import 'package:dockeeper/app.dart';
import 'package:dockeeper/core/security/biometric_unlock.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/backup/backup_ports.dart';
import 'package:dockeeper/features/backup/backup_screen.dart';
import 'package:dockeeper/features/backup/backup_service.dart';
import 'package:dockeeper/features/backup/restore_screen.dart';
import 'package:dockeeper/features/export/export_ports.dart'
    show ExternalActivityRunner, sharePlusCacheDir;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../import/import_fakes.dart';
import '../library/library_support.dart';
import '../ui_helpers.dart';

class FakeBackupPort implements BackupFilePort {
  FakeBackupPort(this.destDir);

  final Directory destDir;
  bool saveResult = true;
  bool shareResult = true;
  File? savedCopy;
  File? sharedCopy;
  String? lastSuggestedName;
  File? fileToPick;
  String pickedName = 'my-backup.siloed';
  int pickCleanups = 0;

  @override
  Future<bool> saveBackupFile({
    required File sourceFile,
    required String suggestedName,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<bool> run() async {
      lastSuggestedName = suggestedName;
      if (!saveResult) return false;
      final out = File('${destDir.path}${Platform.pathSeparator}$suggestedName');
      await sourceFile.copy(out.path);
      savedCopy = out;
      return true;
    }

    return runExternal != null ? runExternal(run) : run();
  }

  @override
  Future<bool> shareBackupFile({
    required File sourceFile,
    required String suggestedName,
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<bool> run() async {
      lastSuggestedName = suggestedName;
      // Simulate Android share_plus leaving a copy in <cache>/share_plus.
      final spDir = sharePlusCacheDir(cacheDir)..createSync(recursive: true);
      final spCopy = File(
        '${spDir.path}${Platform.pathSeparator}$suggestedName',
      );
      await sourceFile.copy(spCopy.path);
      if (!shareResult) return false;
      final out = File(
        '${destDir.path}${Platform.pathSeparator}shared_$suggestedName',
      );
      await sourceFile.copy(out.path);
      sharedCopy = out;
      return true;
    }

    try {
      return await (runExternal != null ? runExternal(run) : run());
    } finally {
      final spDir = sharePlusCacheDir(cacheDir);
      if (spDir.existsSync()) {
        for (final e in spDir.listSync()) {
          e.deleteSync(recursive: true);
        }
      }
    }
  }

  @override
  Future<PickedBackupFile?> pickBackupFile({
    ExternalActivityRunner? runExternal,
  }) async {
    Future<PickedBackupFile?> run() async {
      final f = fileToPick;
      if (f == null) return null;
      return PickedBackupFile(
        path: f.path,
        name: pickedName,
        cleanup: () async {
          pickCleanups++;
        },
      );
    }

    return runExternal != null ? runExternal(run) : run();
  }
}

void main() {
  group('BackupScreen', () {
    late Harness h;
    late Directory exports;
    late FakeBackupPort port;

    setUp(() {
      h = Harness(queueFactory: (v, d) => StatusQueue(v, d));
      exports = Directory('${h.tmp.path}${Platform.pathSeparator}exports')
        ..createSync();
      port = FakeBackupPort(exports);
    });

    tearDown(() => h.dispose());

    testWidgets('Save to phone or USB updates lastBackupMs and cleans cache', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
      });

      await pumpScreen(
        tester,
        BackupScreen(session: h.session, backupPort: port),
        width: 360,
        textScale: 1.3,
        lang: 'en',
      );
      await waitFor(
        tester,
        () => find.text('Last backup: never').evaluate().isNotEmpty,
      );
      expectLabelledAndBigEnough(tester);

      await tapLabel(tester, 'Save to phone or USB');
      await waitFor(
        tester,
        () => find.textContaining('Backup saved.').evaluate().isNotEmpty,
      );

      expect(port.savedCopy, isNotNull);
      expect(port.savedCopy!.existsSync(), isTrue);
      expect(port.lastSuggestedName, endsWith('.siloed'));
      expect(countBackupCacheFiles(h.cache), 0);

      final s = await tester.runAsync(
        () => SettingsRepository(h.session.vault!).load(),
      );
      expect(s!.lastBackupMs, h.now);
      expect(find.text('Last backup: never'), findsNothing);
    });

    testWidgets('Cancelling save does not update lastBackupMs and cleans cache', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
      });
      port.saveResult = false;

      await pumpScreen(
        tester,
        BackupScreen(session: h.session, backupPort: port),
      );
      await waitFor(
        tester,
        () => find.text('Last backup: never').evaluate().isNotEmpty,
      );

      await tapLabel(tester, 'Save to phone or USB');
      await waitFor(
        tester,
        () => find.text('No backup was saved.').evaluate().isNotEmpty,
      );

      expect(countBackupCacheFiles(h.cache), 0);
      final s = await tester.runAsync(
        () => SettingsRepository(h.session.vault!).load(),
      );
      expect(s!.lastBackupMs, isNull);
    });

    testWidgets('Share backup works in Tagalog at 1.3x and cleans caches', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await h.seed();
        await h.session.unlock(testPassword);
      });

      await pumpScreen(
        tester,
        BackupScreen(session: h.session, backupPort: port),
        width: 360,
        textScale: 1.3,
        lang: 'tl',
      );
      await waitFor(
        tester,
        () => find.text('Huling backup: wala pa').evaluate().isNotEmpty,
      );
      expectLabelledAndBigEnough(tester);

      await tapLabel(tester, 'Ibahagi ang backup file');
      await waitFor(
        tester,
        () => find.textContaining('Na-save na ang backup.').evaluate().isNotEmpty,
      );
      expect(port.sharedCopy, isNotNull);
      expect(countBackupCacheFiles(h.cache), 0);
      expect(sharePlusCacheDir(h.cache).listSync(), isEmpty);
    });
  });

  group('Library backup reminder banner', () {
    late LibraryRig rig;

    setUp(() => rig = LibraryRig());
    tearDown(() => rig.dispose());

    testWidgets('hidden when library is empty even if never backed up', (
      tester,
    ) async {
      await tester.runAsync(rig.unlock);
      await pumpLibrary(tester, rig);
      expect(find.text('No documents yet'), findsOneWidget);
      expect(find.text('Time to back up your documents'), findsNothing);
    });

    testWidgets('shown when docs exist and never backed up; Later dismisses', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.seedSample();
      });

      await pumpLibrary(tester, rig, width: 360, textScale: 1.3, lang: 'en');
      expect(find.text('Time to back up your documents'), findsOneWidget);
      expectLabelledAndBigEnough(tester);

      await tapLabel(tester, 'Later');
      await tester.pump();
      expect(find.text('Time to back up your documents'), findsNothing);
    });

    testWidgets('hidden when backed up recently, shown again at 30+ days (Tagalog 1.3x)', (
      tester,
    ) async {
      await tester.runAsync(() async {
        await rig.unlock();
        await rig.seedSample();
        await rig.saveSettings(AppSettings(lastBackupMs: rig.h.now));
      });

      await pumpLibrary(tester, rig, width: 360, textScale: 1.3, lang: 'tl');
      expect(find.text('Oras na para mag-backup'), findsNothing);

      // Move clock forward 30 days and reopen library.
      rig.h.now += backupReminderIntervalMs;
      await pumpLibrary(tester, rig, width: 360, textScale: 1.3, lang: 'tl');
      expect(
        find.text('Mahigit 30 araw na mula noong huli mong backup.'),
        findsOneWidget,
      );
      expectLabelledAndBigEnough(tester);
    });
  });

  group('DocKeeperApp end-to-end backup and restore', () {
    testWidgets('fresh install restores from backup via SetupFlow (en + tl)', (
      tester,
    ) async {
      // 1. Create a source vault with one document and make a real backup file.
      final src = Harness(queueFactory: (v, d) => StatusQueue(v, d));
      addTearDown(src.dispose);
      late File backupFile;
      late String recoveryKey;
      await tester.runAsync(() async {
        final seeded = await src.seed();
        recoveryKey = seeded.recoveryKey;
        await src.session.unlock(testPassword);
        final blobId = await src.session.vault!.blobs.put(
          Uint8List.fromList([1, 2, 3, 4]),
        );
        await DocumentRepository(src.session.vault!).save(
          KeeperDocument(
            id: 'restored-doc-1',
            pages: [
              DocPage(originalBlobId: blobId, originalMime: 'image/jpeg'),
            ],
            source: "Fung's Garment",
            category: 'receipt',
            total: '500.00',
            addedAtMs: src.now,
          ),
        );
        backupFile = File(
          '${src.tmp.path}${Platform.pathSeparator}portable.siloed',
        );
        await src.session.newBackupService()!.create(backupFile);
      });

      // 2. Fresh DocKeeperApp on an empty vault dir (simulates reinstall).
      final dstTmp = Directory.systemTemp.createTempSync('fresh_app_');
      addTearDown(() {
        try {
          dstTmp.deleteSync(recursive: true);
        } catch (_) {}
      });
      final dstRoot = Directory('${dstTmp.path}${Platform.pathSeparator}vault');
      final dstCache = Directory('${dstTmp.path}${Platform.pathSeparator}cache')
        ..createSync();
      final port = FakeBackupPort(dstTmp)..fileToPick = backupFile;

      setWindow(tester, width: 360, height: 800);
      await tester.pumpWidget(
        DocKeeperApp(
          rootDir: dstRoot,
          cacheDir: dstCache,
          nowMs: () => src.now,
          kdf: fastKdf,
          runKdf: immediateRunner,
          locale: const Locale('en'),
          biometric: FakeBiometricUnlock(),
          filePicker: FakePicker(dstCache),
          cameraFactory: failingCamera,
          queueFactory: (v, d) => StatusQueue(v, d),
          backupPort: port,
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Choose a master password'), findsOneWidget);

      await tapLabel(tester, 'Restore from a backup');
      await tester.pumpAndSettle();
      expect(find.text('Restore from a backup'), findsOneWidget);
      expectLabelledAndBigEnough(tester);

      // Pick backup file.
      await tapLabel(tester, 'Choose backup file');
      await waitFor(
        tester,
        () => find.text('File: my-backup.siloed').evaluate().isNotEmpty,
      );

      // Wrong password fails cleanly and keeps vault absent.
      await typeInto(tester, 'Master password or recovery key', 'wrong-pass');
      await tapLabel(tester, 'Restore documents');
      await waitFor(
        tester,
        () => find
            .text("That password or recovery key didn't unlock this backup.")
            .evaluate()
            .isNotEmpty,
      );
      expect(
        File('${dstRoot.path}${Platform.pathSeparator}vault.json').existsSync(),
        isFalse,
      );

      // Recovery key succeeds and opens the restored Library with the document!
      await typeInto(tester, 'Master password or recovery key', recoveryKey);
      await tapLabel(tester, 'Restore documents');
      await waitFor(
        tester,
        () => find.text("Fung's Garment").evaluate().isNotEmpty,
      );
      expect(port.pickCleanups, greaterThanOrEqualTo(1));
    });

    testWidgets(
      'restoring from Settings warns, preserves existing vault on wrong password, and replaces on confirm',
      (tester) async {
        // Build backup from vault A ("Old Backup Source").
        final a = Harness(queueFactory: (v, d) => StatusQueue(v, d));
        addTearDown(a.dispose);
        late File backupA;
        await tester.runAsync(() async {
          await a.seed(password: 'password alpha one');
          await a.session.unlock('password alpha one');
          final b = await a.session.vault!.blobs.put(Uint8List.fromList([9]));
          await DocumentRepository(a.session.vault!).save(
            KeeperDocument(
              id: 'from-backup-a',
              pages: [DocPage(originalBlobId: b, originalMime: 'image/jpeg')],
              source: 'Restored Bakery',
              category: 'receipt',
              total: '120.00',
              addedAtMs: a.now,
            ),
          );
          backupA = File('${a.tmp.path}${Platform.pathSeparator}a.siloed');
          await a.session.newBackupService()!.create(backupA);
        });

        // Build current vault B ("Current Pharmacy") with fingerprint enabled.
        final b = Harness(queueFactory: (v, d) => StatusQueue(v, d));
        addTearDown(b.dispose);
        b.biometric.available = true;
        await tester.runAsync(() async {
          await b.seed(password: 'password beta two');
          await b.session.unlock('password beta two');
          await b.session.enableFingerprint('password beta two');
          final blob = await b.session.vault!.blobs.put(
            Uint8List.fromList([7]),
          );
          await DocumentRepository(b.session.vault!).save(
            KeeperDocument(
              id: 'current-doc-b',
              pages: [
                DocPage(originalBlobId: blob, originalMime: 'image/jpeg'),
              ],
              source: 'Current Pharmacy',
              category: 'receipt',
              total: '300.00',
              addedAtMs: b.now,
            ),
          );
        });

        final port = FakeBackupPort(b.tmp)..fileToPick = backupA;
        await pumpScreen(
          tester,
          RestoreScreen(
            session: b.session,
            replacingExisting: true,
            backupPort: port,
          ),
          width: 360,
          textScale: 1.3,
          lang: 'tl',
        );
        expectLabelledAndBigEnough(tester);

        await tapLabel(tester, 'Pumili ng backup file');
        await waitFor(
          tester,
          () => find.text('File: my-backup.siloed').evaluate().isNotEmpty,
        );

        // Wrong password after confirming warning must leave vault B intact.
        await typeInto(tester, 'Master password o recovery key', 'wrong-secret');
        await tapLabel(tester, 'Ibalik ang mga dokumento');
        await tester.pumpAndSettle();
        expect(
          find.text('Palitan ang mga kasalukuyang dokumento?'),
          findsOneWidget,
        );
        await tapLabel(tester, 'Palitan at ibalik');
        await waitFor(
          tester,
          () => find
              .text(
                'Hindi mabuksan ang backup na ito gamit ang password o recovery key na iyan.',
              )
              .evaluate()
              .isNotEmpty,
        );
        // Existing vault B is still unlocked with its original document.
        expect(b.session.isUnlocked, isTrue);
        final stillB = await tester.runAsync(
          () => DocumentRepository(b.session.vault!).loadAll(),
        );
        expect(stillB!.single.source, 'Current Pharmacy');

        // Now use vault A's real password -> replaces vault B and turns off fingerprint.
        await typeInto(
          tester,
          'Master password o recovery key',
          'password alpha one',
        );
        await tapLabel(tester, 'Ibalik ang mga dokumento');
        await tester.pumpAndSettle();
        await tapLabel(tester, 'Palitan at ibalik');
        await waitFor(
          tester,
          () => b.session.isUnlocked && !b.session.fingerprintEnabled,
        );
        await settleIo(tester);

        expect(b.session.isUnlocked, isTrue);
        expect(b.session.fingerprintEnabled, isFalse);
        final nowDocs = await tester.runAsync(
          () => DocumentRepository(b.session.vault!).loadAll(),
        );
        expect(nowDocs!.single.source, 'Restored Bakery');
      },
    );

    testWidgets('unlock housekeeping sweeps leftover backup_export cache files', (
      tester,
    ) async {
      final h = Harness(queueFactory: (v, d) => StatusQueue(v, d));
      addTearDown(h.dispose);
      await tester.runAsync(() async {
        await h.seed();
        final dir = backupCacheDir(h.cache)..createSync(recursive: true);
        File('${dir.path}${Platform.pathSeparator}leftover.siloed')
            .writeAsBytesSync([1, 2, 3]);
        expect(countBackupCacheFiles(h.cache), 1);

        await h.session.unlock(testPassword);
        expect(countBackupCacheFiles(h.cache), 0);
      });
    });
  });
}
