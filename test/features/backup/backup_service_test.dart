import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:dockeeper/core/crypto/aead.dart';
import 'package:dockeeper/core/crypto/kdf.dart';
import 'package:dockeeper/core/crypto/key_hierarchy.dart';
import 'package:dockeeper/core/crypto/vault_header.dart';
import 'package:dockeeper/core/vault/vault.dart';
import 'package:dockeeper/core/vault/vault_files.dart';
import 'package:dockeeper/domain/document_repository.dart';
import 'package:dockeeper/domain/models.dart';
import 'package:dockeeper/domain/settings_repository.dart';
import 'package:dockeeper/features/backup/backup_service.dart';
import 'package:flutter_test/flutter_test.dart';

const _fastKdf = KdfParams(1024, 1, 1);

Future<T> _inlineKdf<T>(Future<T> Function() work) => work();

class _FixtureVault {
  _FixtureVault({
    required this.tmp,
    required this.root,
    required this.vault,
    required this.dataKey,
    required this.password,
    required this.recoveryKey,
    required this.header,
    required this.docs,
    required this.settings,
  });

  final Directory tmp;
  final Directory root;
  final Vault vault;
  final SecretKey dataKey;
  final String password;
  final String recoveryKey;
  final VaultHeader header;
  final DocumentRepository docs;
  final SettingsRepository settings;

  static Future<_FixtureVault> create({
    String password = 'correct horse battery',
    String? hint = 'four common words',
    int nowMs = 1_700_000_000_000,
  }) async {
    final tmp = Directory.systemTemp.createTempSync('backup_test_');
    final root = Directory('${tmp.path}${Platform.pathSeparator}vault')
      ..createSync();
    final created = await KeyHierarchy.create(
      password,
      hint: hint,
      kdf: _fastKdf,
    );
    await VaultFiles(root).writeHeader(created.header);
    final vault = Vault.open(
      root,
      created.dataKey,
      deviceId: created.header.deviceId,
    );
    final settings = SettingsRepository(vault, nowMs: () => nowMs);
    await settings.save(
      AppSettings(
        dateBasis: DateBasis.dateAdded,
        autoLockSeconds: 120,
        categories: ['receipt', 'bill', 'custom-cat'],
      ),
    );
    final docs = DocumentRepository(vault, nowMs: () => nowMs);
    return _FixtureVault(
      tmp: tmp,
      root: root,
      vault: vault,
      dataKey: created.dataKey,
      password: password,
      recoveryKey: created.recoveryKey,
      header: created.header,
      docs: docs,
      settings: settings,
    );
  }

  void dispose() {
    try {
      tmp.deleteSync(recursive: true);
    } catch (_) {}
  }
}

Map<String, String> _snapshotTreeHashes(Directory root) {
  final out = <String, String>{};
  final sep = Platform.pathSeparator;
  final header = File('${root.path}${sep}vault.json');
  if (header.existsSync()) {
    out['vault.json'] = sha256.convert(header.readAsBytesSync()).toString();
  }
  for (final sub in ['records', 'blobs']) {
    final dir = Directory('${root.path}$sep$sub');
    if (!dir.existsSync()) continue;
    for (final e in dir.listSync(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      out['$sub/$name'] = sha256.convert(e.readAsBytesSync()).toString();
    }
  }
  return out;
}

void main() {
  group('backupReminderDue', () {
    const now = 1_700_000_000_000;
    const dayMs = 24 * 60 * 60 * 1000;

    test('true when never backed up', () {
      expect(backupReminderDue(null, now), isTrue);
    });

    test('false at 29 days and 29d 23h 59m 59s', () {
      expect(backupReminderDue(now - 29 * dayMs, now), isFalse);
      expect(backupReminderDue(now - 30 * dayMs + 1000, now), isFalse);
    });

    test('true at 30 days and beyond', () {
      expect(backupReminderDue(now - 30 * dayMs, now), isTrue);
      expect(backupReminderDue(now - 45 * dayMs, now), isTrue);
    });

    test('false if clock moved backwards', () {
      expect(backupReminderDue(now + dayMs, now), isFalse);
    });
  });

  group('BackupService create and restore', () {
    late _FixtureVault fx;

    setUp(() async {
      fx = await _FixtureVault.create();
    });

    tearDown(() => fx.dispose());

    Future<({Uint8List orig1, Uint8List clean1, Uint8List orig2})>
    seedDocuments() async {
      // One multi-chunk blob (> 1 MiB) and two smaller blobs so chunked AEAD
      // preservation is exercised directly.
      final orig1 = Uint8List.fromList(
        List<int>.generate(1200 * 1024, (i) => (i * 31 + 7) & 0xFF),
      );
      final clean1 = Uint8List.fromList(utf8.encode('cleaned-page-1-payload'));
      final orig2 = Uint8List.fromList(utf8.encode('second-doc-secret-bytes'));

      final bOrig1 = await fx.vault.blobs.put(orig1);
      final bClean1 = await fx.vault.blobs.put(clean1);
      final bOrig2 = await fx.vault.blobs.put(orig2);

      await fx.docs.save(
        KeeperDocument(
          id: 'doc-1',
          pages: [
            DocPage(
              originalBlobId: bOrig1,
              originalMime: 'image/jpeg',
              cleanedBlobId: bClean1,
              ocrText: 'FUNG GARMENT SERVICE RECEIPT 20409 SECRET_OCR_TOKEN',
              quarterTurns: 1,
            ),
          ],
          source: "Fung's Garment",
          category: 'receipt',
          total: '1450.00',
          documentDateMs: 1_754_006_400_000,
          addedAtMs: 1_754_092_800_000,
        ),
      );
      await fx.docs.save(
        KeeperDocument(
          id: 'doc-2',
          pages: [
            DocPage(
              originalBlobId: bOrig2,
              originalMime: 'application/pdf',
              ocrText: 'MERALCO ELECTRIC BILL 998877',
            ),
          ],
          sourcePdfBlobId: bOrig2,
          pdfPageCount: 2,
          source: 'Meralco',
          category: 'bill',
          total: '2300.00',
          addedAtMs: 1_754_100_000_000,
        ),
      );
      return (orig1: orig1, clean1: clean1, orig2: orig2);
    }

    test(
      'round-trip with master password preserves every record, setting and blob byte-equally',
      () async {
        final seeded = await seedDocuments();
        final backupFile = File(
          '${fx.tmp.path}${Platform.pathSeparator}out.siloed',
        );
        const backupTime = 1_760_000_000_000;
        final svc = BackupService(
          vaultRoot: fx.root,
          dataKey: fx.dataKey,
          vault: fx.vault,
          nowMs: () => backupTime,
          runKdf: _inlineKdf,
        );

        // Snapshot before create updates lastBackupMs so we can compare exact
        // ciphertext files that went into the backup.
        final beforeHashes = _snapshotTreeHashes(fx.root);
        final createProgress = <double>[];
        await svc.create(backupFile, onProgress: createProgress.add);

        expect(backupFile.existsSync(), isTrue);
        expect(createProgress, isNotEmpty);
        expect(createProgress.last, 1.0);

        // Creating a backup updated lastBackupMs in the source vault.
        final updatedSettings = await fx.settings.load();
        expect(updatedSettings.lastBackupMs, backupTime);

        // Restore into a fresh empty directory.
        final fresh = Directory(
          '${fx.tmp.path}${Platform.pathSeparator}restored',
        )..createSync();
        final restoreProgress = <double>[];
        await svc.restore(
          backupFile,
          fx.password,
          fresh,
          onProgress: restoreProgress.add,
        );
        expect(restoreProgress, isNotEmpty);
        expect(restoreProgress.last, 1.0);

        // Every stored file (vault.json, records/*, blobs/*) is byte-equal to
        // what was backed up.
        expect(_snapshotTreeHashes(fresh), beforeHashes);

        // Open restored vault and verify decrypted docs, blobs, and settings.
        final restoredHeader = await VaultFiles(fresh).readHeader();
        final restoredKey = await KeyHierarchy.unlockWithPassword(
          restoredHeader,
          fx.password,
        );
        final restoredVault = Vault.open(
          fresh,
          restoredKey,
          deviceId: restoredHeader.deviceId,
        );
        final restoredDocs = await DocumentRepository(restoredVault).loadAll();
        expect(restoredDocs.map((d) => d.id).toSet(), {'doc-1', 'doc-2'});
        final doc1 = restoredDocs.firstWhere((d) => d.id == 'doc-1');
        expect(doc1.source, "Fung's Garment");
        expect(doc1.pages.single.quarterTurns, 1);
        expect(
          await restoredVault.blobs.get(doc1.pages.single.originalBlobId),
          seeded.orig1,
        );
        expect(
          await restoredVault.blobs.get(doc1.pages.single.cleanedBlobId!),
          seeded.clean1,
        );

        final doc2 = restoredDocs.firstWhere((d) => d.id == 'doc-2');
        expect(doc2.pdfPageCount, 2);
        expect(
          await restoredVault.blobs.get(doc2.sourcePdfBlobId!),
          seeded.orig2,
        );

        final restoredSettings = await SettingsRepository(restoredVault).load();
        expect(restoredSettings.dateBasis, DateBasis.dateAdded);
        expect(restoredSettings.autoLockSeconds, 120);
        expect(restoredSettings.categories, ['receipt', 'bill', 'custom-cat']);
      },
    );

    test('restore with recovery key works (with or without dashes)', () async {
      await seedDocuments();
      final backupFile = File(
        '${fx.tmp.path}${Platform.pathSeparator}rec.siloed',
      );
      final svc = BackupService(
        vaultRoot: fx.root,
        dataKey: fx.dataKey,
        vault: fx.vault,
        runKdf: _inlineKdf,
      );
      await svc.create(backupFile);

      final fresh = Directory(
        '${fx.tmp.path}${Platform.pathSeparator}restored_rec',
      )..createSync();
      // Lowercase without dashes.
      final keyInput = fx.recoveryKey.replaceAll('-', '').toLowerCase();
      await BackupService.restoreFile(
        backupFile,
        keyInput,
        fresh,
        runKdf: _inlineKdf,
      );

      final restoredHeader = await VaultFiles(fresh).readHeader();
      final restoredKey = await KeyHierarchy.unlockWithRecoveryKey(
        restoredHeader,
        fx.recoveryKey,
      );
      final restoredVault = Vault.open(
        fresh,
        restoredKey,
        deviceId: restoredHeader.deviceId,
      );
      final docs = await DocumentRepository(restoredVault).loadAll();
      expect(docs.length, 2);
    });

    test('wrong password throws AuthFailure and leaves target empty', () async {
      await seedDocuments();
      final backupFile = File(
        '${fx.tmp.path}${Platform.pathSeparator}wrong.siloed',
      );
      final svc = BackupService(
        vaultRoot: fx.root,
        dataKey: fx.dataKey,
        vault: fx.vault,
        runKdf: _inlineKdf,
      );
      await svc.create(backupFile);

      final fresh = Directory(
        '${fx.tmp.path}${Platform.pathSeparator}empty_target',
      )..createSync();
      await expectLater(
        svc.restore(backupFile, 'totally wrong password', fresh),
        throwsA(isA<AuthFailure>()),
      );
      expect(fresh.listSync(), isEmpty);
      // No leftover hidden staging folders in parent.
      final leftovers = fresh.parent
          .listSync()
          .where((e) => e.uri.pathSegments.last.startsWith('.siloed_restore_'))
          .toList();
      expect(leftovers, isEmpty);
    });

    test('backup file contains no document plaintext or fingerprint data', () async {
      await seedDocuments();
      final backupFile = File(
        '${fx.tmp.path}${Platform.pathSeparator}plaincheck.siloed',
      );
      final svc = BackupService(
        vaultRoot: fx.root,
        dataKey: fx.dataKey,
        vault: fx.vault,
        runKdf: _inlineKdf,
      );
      await svc.create(backupFile);

      final raw = backupFile.readAsBytesSync();
      final latin = latin1.decode(raw);
      for (final forbidden in [
        "Fung's Garment",
        'SECRET_OCR_TOKEN',
        '20409',
        '1450.00',
        'Meralco',
        'MERALCO',
        'cleaned-page-1-payload',
        'second-doc-secret-bytes',
        'custom-cat',
        'fingerprintEnabled',
        'biometric',
      ]) {
        expect(latin, isNot(contains(forbidden)), reason: 'leaked $forbidden');
      }
    });

    test(
      'flipping one byte in payload, header, manifest, truncation or trailing byte aborts cleanly',
      () async {
        await seedDocuments();
        final backupFile = File(
          '${fx.tmp.path}${Platform.pathSeparator}tamper.siloed',
        );
        final svc = BackupService(
          vaultRoot: fx.root,
          dataKey: fx.dataKey,
          vault: fx.vault,
          runKdf: _inlineKdf,
        );
        await svc.create(backupFile);
        final originalBytes = backupFile.readAsBytesSync();

        Future<void> expectTamperRejected(
          String label,
          Uint8List tampered,
        ) async {
          final badFile = File(
            '${fx.tmp.path}${Platform.pathSeparator}bad_$label.siloed',
          )..writeAsBytesSync(tampered);
          final fresh = Directory(
            '${fx.tmp.path}${Platform.pathSeparator}target_$label',
          )..createSync();
          await expectLater(
            svc.restore(badFile, fx.password, fresh),
            throwsA(
              anyOf(isA<AuthFailure>(), isA<BackupCorruptException>()),
            ),
            reason: 'Tamper "$label" must fail',
          );
          expect(
            fresh.listSync(),
            isEmpty,
            reason: 'Tamper "$label" left files in target',
          );
        }

        // 1. Flip a byte in the middle (inside blob ciphertext).
        final mid = Uint8List.fromList(originalBytes);
        mid[mid.length ~/ 2] ^= 0x01;
        await expectTamperRejected('middle', mid);

        // 2. Flip a byte inside the hint string in VaultHeader JSON (still valid JSON!).
        final headerEdit = Uint8List.fromList(originalBytes);
        final hintIdx = latin1.decode(headerEdit).indexOf('four common words');
        expect(hintIdx, greaterThan(0));
        headerEdit[hintIdx] = 'X'.codeUnitAt(0);
        await expectTamperRejected('header_hint', headerEdit);

        // 3. Flip a byte in the trailing sealed manifest.
        final tail = Uint8List.fromList(originalBytes);
        tail[tail.length - 5] ^= 0x80;
        await expectTamperRejected('manifest', tail);

        // 4. Truncate 10 bytes off the end.
        await expectTamperRejected(
          'truncated',
          Uint8List.sublistView(originalBytes, 0, originalBytes.length - 10),
        );

        // 5. Append 1 extra byte at the end.
        await expectTamperRejected(
          'trailing',
          Uint8List.fromList([...originalBytes, 0x00]),
        );

        // 6. Corrupt magic bytes.
        final badMagic = Uint8List.fromList(originalBytes);
        badMagic[0] ^= 0xFF;
        await expectTamperRejected('magic', badMagic);
      },
    );

    test(
      'streams in bounded chunks so 200 MB backup stays far below 50 MB RAM',
      () async {
        // Put a 3.5 MiB blob so multiple 1 MiB AEAD pieces and dozens of 64 KiB
        // streaming chunks are exercised.
        final bigPlain = Uint8List(3500 * 1024);
        for (var i = 0; i < bigPlain.length; i += 4096) {
          bigPlain[i] = (i ~/ 4096) & 0xFF;
        }
        await fx.vault.blobs.put(bigPlain);

        final chunkSizes = <int>[];
        final svc = BackupService(
          vaultRoot: fx.root,
          dataKey: fx.dataKey,
          vault: fx.vault,
          runKdf: _inlineKdf,
          onChunk: chunkSizes.add,
        );
        final backupFile = File(
          '${fx.tmp.path}${Platform.pathSeparator}stream.siloed',
        );
        await svc.create(backupFile);

        expect(chunkSizes, isNotEmpty);
        final maxWriteChunk = chunkSizes.reduce((a, b) => a > b ? a : b);
        expect(maxWriteChunk, lessThanOrEqualTo(BackupService.defaultChunkSize));
        expect(BackupService.defaultChunkSize, lessThan(50 * 1024 * 1024));
        // Confirm streaming actually split the 3.5 MiB blob into many chunks.
        expect(chunkSizes.length, greaterThan(50));

        // Now verify restore also streams in <= chunkSize chunks.
        chunkSizes.clear();
        final fresh = Directory(
          '${fx.tmp.path}${Platform.pathSeparator}stream_restored',
        )..createSync();
        await svc.restore(backupFile, fx.password, fresh);
        expect(chunkSizes, isNotEmpty);
        final maxReadChunk = chunkSizes.reduce((a, b) => a > b ? a : b);
        expect(maxReadChunk, lessThanOrEqualTo(BackupService.defaultChunkSize));
        expect(chunkSizes.length, greaterThan(50));
      },
    );

    test('updateLastBackup: false defers updating lastBackupMs until markBackupComplete', () async {
      final backupFile = File(
        '${fx.tmp.path}${Platform.pathSeparator}defer.siloed',
      );
      const t = 1_765_000_000_000;
      final svc = BackupService(
        vaultRoot: fx.root,
        dataKey: fx.dataKey,
        vault: fx.vault,
        nowMs: () => t,
        runKdf: _inlineKdf,
      );
      await svc.create(backupFile, updateLastBackup: false);
      expect((await fx.settings.load()).lastBackupMs, isNull);

      await svc.markBackupComplete();
      expect((await fx.settings.load()).lastBackupMs, t);
    });
  });
}
