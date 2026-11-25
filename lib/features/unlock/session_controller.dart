import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart';

import '../../core/crypto/aead.dart';
import '../../core/crypto/kdf.dart';
import '../../core/crypto/key_hierarchy.dart';
import '../../core/crypto/secure_random.dart';
import '../../core/crypto/vault_header.dart';
import '../../core/security/app_lock_controller.dart';
import '../../core/security/biometric_unlock.dart';
import '../../core/security/pre_unlock_prefs.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_files.dart';
import '../../domain/document_repository.dart';
import '../../domain/models.dart';
import '../../domain/settings_repository.dart';
import '../backup/backup_ports.dart' show sweepBackupCache;
import '../backup/backup_service.dart';
import '../export/export_ports.dart' show sweepShareCache;
import '../import/picker_cache.dart';
import 'unlocked_services.dart';

/// The password or recovery key was wrong.
class WrongSecret implements Exception {
  const WrongSecret();
  @override
  String toString() => 'WrongSecret';
}

/// Too many wrong attempts; try again in [msLeft] milliseconds.
class TooManyAttempts implements Exception {
  final int msLeft;
  const TooManyAttempts(this.msLeft);
  @override
  String toString() => 'TooManyAttempts';
}

/// The typed recovery key is not in the right format (not a failed attempt).
class MalformedRecoveryKey implements Exception {
  const MalformedRecoveryKey();
  @override
  String toString() => 'MalformedRecoveryKey';
}

/// Another session call (create, unlock, password change) is still running.
class SessionBusy implements Exception {
  const SessionBusy();
  @override
  String toString() => 'SessionBusy';
}

/// Runs slow key derivation. The default runs it in a separate isolate so the
/// Argon2id work never blocks the UI.
typedef KdfRunner = Future<T> Function<T>(Future<T> Function() work);

Future<T> _runInIsolate<T>(Future<T> Function() work) => Isolate.run(work);

/// Holds the unlocked session: the data key and the open vault. Creating the
/// vault, the three ways of unlocking, password changes, locking and the
/// clean-up after unlocking all live here.
class SessionController extends ChangeNotifier {
  SessionController({
    required this._root,
    required this._cacheDir,
    required this._lock,
    required this._nowMs,
    required this._biometric,
    this._kdf = KdfParams.standard,
    KdfRunner? runKdf,
    QueueFactory? queueFactory,
    this._edgeDetectorFactory,
  }) : _runKdf = runKdf ?? _runInIsolate,
       _queueFactory = queueFactory ?? productionQueue {
    _files = VaultFiles(_root);
    _prefs = PreUnlockPrefs.load(_root);
    _lock.addListener(_onLockChanged);
  }

  final Directory _root;
  final Directory _cacheDir;
  final AppLockController _lock;
  final int Function() _nowMs;
  final BiometricUnlock _biometric;
  final KdfParams _kdf;
  final KdfRunner _runKdf;
  final QueueFactory _queueFactory;
  final EdgeDetectorFactory? _edgeDetectorFactory;
  late final VaultFiles _files;

  late PreUnlockPrefs _prefs;
  Vault? _vault;
  SecretKey? _dataKey;
  _UnlockedBy? _unlockedBy;
  UnlockedServices? _services;

  // Set the moment a lock starts. The session counts as locked from then on
  // (nothing outside can reach the vault or the key), but the key and vault
  // objects stay in memory until the processing queue has closed, because the
  // queue's running job still uses them. Reset when they are dropped.
  bool _released = false;

  // True after fingerprint unlock turned itself off because its key was no
  // longer usable; cleared by the next successful unlock. Memory only.
  bool _fingerprintWasTurnedOff = false;

  // Every write of prefs.json goes through [_writePrefs]: one writer at a
  // time, always saving the latest in-memory snapshot.
  final List<Completer<void>> _prefsWaiters = [];
  bool _prefsDraining = false;

  // One session call at a time. A second call throws [SessionBusy] without
  // running the KDF, so a double tap cannot get around the throttle.
  bool _busy = false;

  // Raised by every lock (and dispose). A call that was started before a lock
  // must not publish its key afterwards.
  int _epoch = 0;
  bool _disposed = false;

  /// Test hook: awaited before the housekeeping steps.
  @visibleForTesting
  Future<void> Function()? debugHousekeepingHook;

  Future<T> _exclusive<T>(Future<T> Function() body) async {
    if (_busy) throw const SessionBusy();
    _busy = true;
    try {
      return await body();
    } finally {
      _busy = false;
      final waiter = _idleSignal;
      _idleSignal = null;
      if (waiter != null && !waiter.isCompleted) waiter.complete();
    }
  }

  // Completed when the running exclusive call ends; see [disableFingerprint].
  Completer<void>? _idleSignal;

  void _notify() {
    if (!_disposed) notifyListeners();
  }

  bool get hasVault => _files.exists;
  Vault? get vault => _released ? null : _vault;
  SecretKey? get dataKey => _released ? null : _dataKey;
  bool get isUnlocked => _vault != null && _dataKey != null && !_released;

  /// The shared repository, queue and importer of the unlocked session; null
  /// while locked (also while a lock is still closing the queue).
  UnlockedServices? get services => _released ? null : _services;

  /// True while the session still holds the data key object (also while a
  /// lock waits for the processing queue to close).
  @visibleForTesting
  bool get holdsKeyForTest => _dataKey != null;
  PreUnlockPrefs get prefs => _prefs;

  /// The session's clock in milliseconds (the fake one in tests).
  int nowMs() => _nowMs();

  /// The private cache folder plugins leave short-lived files in (D1).
  Directory get cacheDir => _cacheDir;

  /// Creates a [BackupService] bound to the current unlocked vault, or null
  /// while locked.
  BackupService? newBackupService() {
    final v = vault;
    final k = dataKey;
    if (v == null || k == null) return null;
    return BackupService(
      vaultRoot: _root,
      dataKey: k,
      vault: v,
      nowMs: _nowMs,
      runKdf: _runKdf,
    );
  }

  /// Restores an encrypted `.siloed` backup file into this app's vault.
  ///
  /// - When no vault exists yet (first-run Setup / reinstall), populates the
  ///   empty vault root and unlocks it.
  /// - When a vault already exists, requires the current session to be
  ///   unlocked; verifies the entire backup in a staging folder BEFORE
  ///   touching the existing vault (so a wrong password or damaged file leaves
  ///   the current vault and session untouched), then swaps atomically, turns
  ///   off fingerprint unlock, and opens the restored vault.
  ///
  /// Throws [AuthFailure] for a wrong password/recovery key and
  /// [BackupCorruptException] for a damaged or invalid backup file.
  Future<void> restoreFromBackup(
    File backupFile,
    String masterPasswordOrRecoveryKey, {
    void Function(double progress)? onProgress,
  }) => _exclusive(() async {
    final replacing = hasVault;
    if (replacing) _requireUnlocked();
    final epoch = _epoch;

    final sep = Platform.pathSeparator;
    await _root.parent.create(recursive: true);
    final hex = secureRandomBytes(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final staging = Directory('${_root.parent.path}$sep.siloed_swap_$hex');
    Directory? backupOld;

    try {
      // 1. Fully verify and unpack into staging BEFORE modifying _root.
      final restored = await BackupService.restoreFile(
        backupFile,
        masterPasswordOrRecoveryKey,
        staging,
        onProgress: onProgress,
        runKdf: _runKdf,
      );
      if (_disposed || epoch != _epoch) return;

      // 2. If replacing an existing vault, stop its background services first.
      if (replacing) {
        final oldServices = _services;
        _services = null;
        _vault = null;
        _dataKey = null;
        _unlockedBy = null;
        _released = false;
        if (oldServices != null) {
          try {
            await oldServices.close();
          } catch (e) {
            debugPrint(
              'Could not close services before restore (${e.runtimeType})',
            );
          }
        }
      }

      // 3. Fingerprint keys are device-bound and excluded from backups.
      await _removeStoredKey();
      _prefs = _prefs.copyWith(fingerprintEnabled: false);
      try {
        await _writePrefs();
      } catch (e) {
        debugPrint(
          'Could not save prefs after restore (${e.runtimeType})',
        );
      }

      // 4. Swap staging into _root (with rollback if replacing).
      await _root.create(recursive: true);
      if (replacing) {
        backupOld = Directory('${_root.parent.path}$sep.siloed_old_$hex')
          ..createSync(recursive: true);
        _moveVaultParts(_root, backupOld);
      }
      try {
        _moveVaultParts(staging, _root);
      } catch (_) {
        if (backupOld != null) {
          _clearVaultParts(_root);
          _moveVaultParts(backupOld, _root);
        }
        rethrow;
      }

      if (backupOld != null) {
        try {
          backupOld.deleteSync(recursive: true);
        } catch (_) {}
        backupOld = null;
      }
      try {
        if (staging.existsSync()) staging.deleteSync(recursive: true);
      } catch (_) {}

      // 5. Open the restored vault and run standard unlock housekeeping.
      await _finishUnlock(
        restored.header,
        SecretKey(restored.keyBytes),
        _UnlockedBy.password,
        epoch,
      );
    } finally {
      try {
        if (staging.existsSync()) staging.deleteSync(recursive: true);
      } catch (_) {}
      if (backupOld != null) {
        try {
          if (backupOld.existsSync()) backupOld.deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  });

  static void _moveVaultParts(Directory from, Directory to) {
    final sep = Platform.pathSeparator;
    // Move records and blobs before vault.json so hasVault only flips true
    // once all encrypted data is in place.
    for (final name in ['records', 'blobs']) {
      final src = Directory('${from.path}$sep$name');
      if (src.existsSync()) {
        src.renameSync('${to.path}$sep$name');
      }
    }
    final hdr = File('${from.path}${sep}vault.json');
    if (hdr.existsSync()) {
      hdr.renameSync('${to.path}${sep}vault.json');
    }
  }

  static void _clearVaultParts(Directory dir) {
    final sep = Platform.pathSeparator;
    for (final name in ['vault.json', 'records', 'blobs']) {
      final path = '${dir.path}$sep$name';
      final type = FileSystemEntity.typeSync(path, followLinks: false);
      if (type == FileSystemEntityType.file) {
        try {
          File(path).deleteSync();
        } catch (_) {}
      } else if (type == FileSystemEntityType.directory) {
        try {
          Directory(path).deleteSync(recursive: true);
        } catch (_) {}
      }
    }
  }

  /// Runs the file picker (or the camera) without the auto-lock counting the
  /// time spent outside the app. See [AppLockController.duringExternalActivity].
  Future<T> duringExternalActivity<T>(Future<T> Function() run) =>
      _lock.duringExternalActivity(run);

  bool get fingerprintEnabled => _prefs.fingerprintEnabled;

  /// True once fingerprint unlock turned itself off (the phone's fingerprints
  /// changed, or the stored key no longer opens this vault) and no unlock has
  /// succeeded since. The lock screen then explains it.
  bool get fingerprintWasTurnedOff => _fingerprintWasTurnedOff;

  /// Writes the latest in-memory prefs. Callers change [_prefs] first, then
  /// call this. Only one write runs at a time, and each saves the snapshot as
  /// it is when its turn comes (calls that arrive meanwhile share the next
  /// write), so an older snapshot can never land last. The returned future
  /// completes when a write that includes the caller's change has finished.
  Future<void> _writePrefs() {
    final waiter = Completer<void>();
    _prefsWaiters.add(waiter);
    if (!_prefsDraining) unawaited(_drainPrefs());
    return waiter.future;
  }

  Future<void> _drainPrefs() async {
    _prefsDraining = true;
    try {
      while (_prefsWaiters.isNotEmpty) {
        final batch = List<Completer<void>>.of(_prefsWaiters);
        _prefsWaiters.clear();
        try {
          await _prefs.save(_root);
          for (final w in batch) {
            w.complete();
          }
        } catch (e, st) {
          for (final w in batch) {
            w.completeError(e, st);
          }
        }
      }
    } finally {
      _prefsDraining = false;
    }
  }

  /// The password hint, read from the plain header without unlocking.
  String? get hint {
    try {
      final file = File('${_root.path}${Platform.pathSeparator}vault.json');
      final json = jsonDecode(file.readAsStringSync());
      if (json is! Map<String, dynamic>) return null;
      return VaultHeader.fromJson(json).hint;
    } catch (_) {
      return null;
    }
  }

  /// Rebuilds the lock controller after an app restart, so killing the app
  /// does not reset the slow-down after wrong passwords.
  static AppLockController restoreLockController(
    PreUnlockPrefs p, {
    required int Function() nowMs,
    required int Function() autoLockSeconds,
  }) {
    final last = p.failedAttempts > 0 ? (p.lastFailureMs ?? nowMs()) : null;
    return AppLockController(
      nowMs: nowMs,
      autoLockSeconds: autoLockSeconds,
      failedAttempts: p.failedAttempts,
      lastFailureMs: last,
    );
  }

  Future<void> setLanguage(String? code) async {
    _prefs = code == null
        ? _prefs.copyWith(clearLanguage: true)
        : _prefs.copyWith(languageCode: code);
    await _writePrefs();
    notifyListeners();
  }

  // ---- Create ------------------------------------------------------------

  /// Creates the vault. Nothing is written unless [confirmRecoveryKey]
  /// returns true; then false is returned and a new attempt makes a new key.
  /// Throws [StateError] if a vault exists (the recovery key is shown only
  /// once) and [ArgumentError] for a bad password or hint.
  Future<bool> createVault(
    String password, {
    String? hint,
    required Future<bool> Function(String recoveryKeyDisplay)
    confirmRecoveryKey,
  }) => _exclusive(() async {
    if (hasVault) throw StateError('A vault already exists');
    KeyHierarchy.validateNewPassword(password, hint: hint);
    final epoch = _epoch;

    final created = await _create(_runKdf, password, hint, _kdf);
    if (!await confirmRecoveryKey(created.recoveryKey)) return false;
    // The user may have been in the dialog for a while; re-check.
    if (hasVault) throw StateError('A vault already exists');

    final header = VaultHeader.fromJson(created.headerJson);
    final dataKey = SecretKey(created.keyBytes);
    final sep = Platform.pathSeparator;
    final recordsPath = '${_root.path}${sep}records';
    final blobsPath = '${_root.path}${sep}blobs';
    final recordsExisted = _exists(recordsPath);
    final blobsExisted = _exists(blobsPath);
    var headerWritten = false;
    final Vault vault;
    try {
      await _files.writeHeader(header);
      headerWritten = true;
      vault = Vault.open(_root, dataKey, deviceId: header.deviceId);
      await SettingsRepository(vault, nowMs: _nowMs).save(AppSettings());
    } catch (_) {
      _rollbackCreate(
        headerWritten: headerWritten,
        recordsPath: recordsExisted ? null : recordsPath,
        blobsPath: blobsExisted ? null : blobsPath,
      );
      rethrow;
    }
    // The written vault is valid. If the app was locked meanwhile, it stays
    // locked and the key is dropped.
    if (_disposed || epoch != _epoch) return true;
    _publish(vault, dataKey, _UnlockedBy.created, _newServices(vault));
    _lock.unlocked();
    _notify();
    return true;
  });

  static bool _exists(String path) =>
      FileSystemEntity.typeSync(path, followLinks: false) !=
      FileSystemEntityType.notFound;

  /// A failed first write must not leave a header that blocks a new setup.
  /// Deletes only what this call wrote: the header if its write completed, and
  /// the folders this call created (never ones that existed before).
  void _rollbackCreate({
    required bool headerWritten,
    String? recordsPath,
    String? blobsPath,
  }) {
    if (headerWritten) {
      try {
        final f = File('${_root.path}${Platform.pathSeparator}vault.json');
        if (f.existsSync()) f.deleteSync();
      } catch (_) {}
    }
    for (final path in [recordsPath, blobsPath]) {
      if (path == null) continue;
      try {
        final d = Directory(path);
        if (d.existsSync()) d.deleteSync(recursive: true);
      } catch (_) {}
    }
  }

  // ---- Unlock ------------------------------------------------------------

  void _checkThrottle() {
    final left = _lock.msUntilNextAttempt();
    if (left > 0) throw TooManyAttempts(left);
  }

  Future<void> unlock(String password) => _exclusive(() async {
    _checkThrottle();
    final epoch = _epoch;
    final header = await _files.readHeader();
    final Uint8List keyBytes;
    try {
      keyBytes = await _unwrapWithPassword(_runKdf, header, password);
    } on AuthFailure {
      await _recordFailure();
      throw const WrongSecret();
    }
    await _finishUnlock(
      header,
      SecretKey(keyBytes),
      _UnlockedBy.password,
      epoch,
    );
  });

  Future<void> unlockWithRecoveryKey(String key) => _exclusive(() async {
    _checkThrottle();
    final epoch = _epoch;
    final header = await _files.readHeader();
    final Uint8List keyBytes;
    try {
      keyBytes = await _unwrapWithRecovery(_runKdf, header, key);
    } on FormatException {
      throw const MalformedRecoveryKey();
    } on AuthFailure {
      await _recordFailure();
      throw const WrongSecret();
    }
    await _finishUnlock(
      header,
      SecretKey(keyBytes),
      _UnlockedBy.recovery,
      epoch,
    );
  });

  /// For fingerprint unlock: the key is checked by decrypting the vault's
  /// settings record, which must exist. A wrong key is [WrongSecret] and is
  /// not counted; a right one resets the wrong-password counters.
  Future<void> unlockWithDataKey(SecretKey dataKey) =>
      _exclusive(() => _unlockWithDataKey(dataKey, _epoch));

  Future<void> _unlockWithDataKey(SecretKey dataKey, int epoch) async {
    final header = await _files.readHeader();
    try {
      final vault = Vault.open(_root, dataKey, deviceId: header.deviceId);
      final r = await vault.records.get(SettingsRepository.recordId);
      if (r == null || r.deletedAtMs != null) throw const WrongSecret();
    } on AuthFailure {
      throw const WrongSecret();
    }
    await _finishUnlock(
      header,
      dataKey,
      _UnlockedBy.dataKey,
      epoch,
    );
  }

  // ---- Fingerprint -------------------------------------------------------

  Future<bool> fingerprintAvailable() => _biometric.isAvailable();

  /// Turns fingerprint unlock on. Needs the session to be unlocked and the
  /// master password: someone holding an unlocked phone with their own finger
  /// enrolled must not be able to do it. A wrong password is [WrongSecret]
  /// and is not counted (same as [changePassword]). [FingerprintNotSetUp] and
  /// [FingerprintCancelled] come from the prompt; the flag then stays off.
  Future<void> enableFingerprint(String password) => _exclusive(() async {
    _requireUnlocked();
    final epoch = _epoch;
    await _verifiedHeader(password);
    if (_disposed || epoch != _epoch) return; // locked while checking
    await _biometric.enable(_dataKey!);
    if (_disposed || epoch != _epoch) {
      // Locked while the prompt was open: leave no key and no flag behind.
      await _removeStoredKey();
      return;
    }
    _prefs = _prefs.copyWith(fingerprintEnabled: true);
    try {
      await _writePrefs();
    } catch (_) {
      // The flag could not be saved: do not leave a key nobody will ask for.
      _prefs = _prefs.copyWith(fingerprintEnabled: false);
      await _removeStoredKey();
      rethrow;
    }
    _notify();
  });

  /// Turns fingerprint unlock off. No password needed; never throws because
  /// the store is missing or cannot be removed.
  ///
  /// Runs inside the same serializer as the other state-changing calls, but
  /// waits for a running one to finish instead of throwing [SessionBusy]
  /// (turning it off must always work, and must not be overtaken by an
  /// enable whose prompt is still open). Inside [unlockWithFingerprint], which
  /// already holds the serializer, [_disableFingerprintNow] is used instead.
  Future<void> disableFingerprint() async {
    while (_busy) {
      await (_idleSignal ??= Completer<void>()).future;
    }
    await _exclusive(_disableFingerprintNow);
  }

  Future<void> _disableFingerprintNow() async {
    await _removeStoredKey();
    _prefs = _prefs.copyWith(fingerprintEnabled: false);
    try {
      await _writePrefs();
    } catch (e) {
      debugPrint('Could not save the fingerprint setting (${e.runtimeType})');
    }
    _notify();
  }

  Future<void> _removeStoredKey() async {
    try {
      await _biometric.disable();
    } catch (e) {
      debugPrint('Could not remove the fingerprint key (${e.runtimeType})');
    }
  }

  /// Shows the fingerprint prompt and opens the vault with the stored key.
  /// A cancel or a failed finger leaves the app locked and returns normally.
  /// Not throttled (Android limits fingerprint tries itself) and never a
  /// failed password attempt; a success resets the wrong-password counters,
  /// a cancel, a gone key or a null result leave them alone. When the stored key can no longer open the
  /// vault, fingerprint unlock is turned off ([fingerprintWasTurnedOff]) and
  /// the app stays locked.
  Future<void> unlockWithFingerprint() => _exclusive(() async {
    final epoch = _epoch;
    final SecretKey? key;
    try {
      key = await _biometric.unlock();
    } on FingerprintKeyGone {
      await _turnOffBecauseKeyIsUnusable();
      return;
    }
    if (key == null) return;
    try {
      await _unlockWithDataKey(key, epoch);
    } on WrongSecret {
      await _turnOffBecauseKeyIsUnusable();
    }
  });

  Future<void> _turnOffBecauseKeyIsUnusable() async {
    _fingerprintWasTurnedOff = true;
    await _disableFingerprintNow();
  }

  Future<void> _recordFailure() async {
    _lock.recordFailure();
    await _persistCounters();
  }

  Future<void> _persistCounters() async {
    _prefs = _prefs.copyWith(
      failedAttempts: _lock.failedAttempts,
      lastFailureMs: _lock.lastFailureMs,
      clearLastFailure: _lock.lastFailureMs == null,
    );
    try {
      await _writePrefs();
    } catch (e) {
      debugPrint('Could not save attempt counters (${e.runtimeType})');
    }
  }

  Future<void> _finishUnlock(
    VaultHeader header,
    SecretKey dataKey,
    _UnlockedBy how,
    int epoch,
  ) async {
    // Every successful unlock (password, recovery key, fingerprint) resets the
    // wrong-password counters.
    _lock.recordSuccess();
    await _persistCounters();
    final vault = Vault.open(_root, dataKey, deviceId: header.deviceId);
    // Before reporting unlocked, so no screen can restore a document while it
    // is being purged.
    await _housekeeping(vault);
    // Locked (or disposed) while this ran: drop everything, stay locked.
    if (_disposed || epoch != _epoch) return;
    final services = _newServices(vault);
    // Work a lock or a crash cut short is queued again.
    await _step('queue unprocessed', services.enqueueUnprocessed);
    if (_disposed || epoch != _epoch) {
      await services.close();
      return;
    }
    _publish(vault, dataKey, how, services);
    _fingerprintWasTurnedOff = false;
    _lock.unlocked();
    _notify();
  }

  // ---- Housekeeping ------------------------------------------------------

  static const Set<String> _cacheExtensions = {
    'jpg', 'jpeg', 'png', 'heic', 'heif', 'webp', 'gif', 'bmp', 'pdf', //
  };

  Future<void> _housekeeping(Vault vault) async {
    await debugHousekeepingHook?.call();
    final repo = DocumentRepository(vault, nowMs: _nowMs);
    await _step('purge trash', () => repo.purgeTrash(nowMs: _nowMs()));
    await _step(
      'purge tombstones',
      () => repo.purgeOldTombstones(nowMs: _nowMs()),
    );
    await _step('orphan blobs', () async {
      final referenced = <String>{
        for (final d in await repo.loadAll()) ...referencedBlobIds(d),
      };
      return vault.deleteOrphanBlobs(
        referenced,
        minAge: const Duration(hours: 1),
      );
    });
    await _step('cache files', () async => _clearCache());
  }

  /// A failing step never blocks the unlock. Only the error type is logged.
  Future<void> _step(String name, Future<Object?> Function() run) async {
    try {
      await run();
    } catch (e) {
      debugPrint('Housekeeping step "$name" failed (${e.runtimeType})');
    }
  }

  void _clearCache() {
    if (!_cacheDir.existsSync()) return;
    // Everything the file picker, share sheet, or backup export left, then the
    // extension rule for the rest of the cache.
    sweepPickerCache(_cacheDir);
    sweepShareCache(_cacheDir);
    sweepBackupCache(_cacheDir);
    for (final e in _cacheDir.listSync(recursive: true, followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      final dot = name.lastIndexOf('.');
      if (dot < 0) continue;
      if (!_cacheExtensions.contains(name.substring(dot + 1).toLowerCase())) {
        continue;
      }
      try {
        e.deleteSync();
      } catch (err) {
        debugPrint('Could not delete a cache file (${err.runtimeType})');
      }
    }
  }

  // ---- Password and recovery key ----------------------------------------

  void _requireUnlocked() {
    if (!isUnlocked) throw StateError('The vault is locked');
  }

  /// A wrong current password is [WrongSecret] and is not counted.
  Future<VaultHeader> _verifiedHeader(String currentPassword) async {
    final header = await _files.readHeader();
    try {
      await _unwrapWithPassword(_runKdf, header, currentPassword);
    } on AuthFailure {
      throw const WrongSecret();
    }
    return header;
  }

  Future<void> changePassword(String currentPassword, String newPassword) =>
      _exclusive(() async {
        _requireUnlocked();
        final header = await _verifiedHeader(currentPassword);
        await _rewrap(header, newPassword);
      });

  /// Only for a session opened with the recovery key or the fingerprint (the
  /// user does not know the current password); otherwise [StateError].
  Future<void> resetPasswordUnlocked(String newPassword) =>
      _exclusive(() async {
        _requireUnlocked();
        if (_unlockedBy != _UnlockedBy.recovery &&
            _unlockedBy != _UnlockedBy.dataKey) {
          throw StateError('Not unlocked with the recovery key or fingerprint');
        }
        await _rewrap(await _files.readHeader(), newPassword);
      });

  Future<void> _rewrap(VaultHeader header, String newPassword) async {
    KeyHierarchy.validateNewPassword(newPassword, hint: header.hint);
    final keyBytes = await _dataKey!.extractBytes();
    final updated = await _rewrapIn(_runKdf, header, keyBytes, newPassword);
    await _files.writeHeader(updated);
  }

  /// Replaces the recovery key and returns the new one (shown once).
  Future<String> newRecoveryKey(String currentPassword) => _exclusive(() async {
    _requireUnlocked();
    final header = await _verifiedHeader(currentPassword);
    final keyBytes = await _dataKey!.extractBytes();
    final rotated = await _rotateIn(_runKdf, header, keyBytes);
    await _files.writeHeader(rotated.header);
    return rotated.recoveryKey;
  });

  // ---- Lock --------------------------------------------------------------

  void lock() {
    final was = isUnlocked;
    _epoch++;
    _release();
    _lock.lock();
    if (was) _notify();
  }

  /// One shared repository, queue and importer per unlocked vault.
  UnlockedServices _newServices(Vault vault) => UnlockedServices.create(
    vault,
    queueFactory: _queueFactory,
    nowMs: _nowMs,
    edgeDetectorFactory: _edgeDetectorFactory,
  );

  void _publish(
    Vault vault,
    SecretKey dataKey,
    _UnlockedBy how,
    UnlockedServices services,
  ) {
    _vault = vault;
    _dataKey = dataKey;
    _unlockedBy = how;
    _services = services;
    _released = false;
  }

  /// Starts a lock: the session counts as locked at once, the importer and
  /// the queue stop taking work and are awaited, and only then the session lets go of the
  /// vault and the key (a running job may still be using them). A session
  /// opened in the meantime is left alone.
  void _release() {
    final vault = _vault;
    if (vault == null || _released) return;
    _released = true;
    final services = _services;
    _services = null;
    final closing = services == null
        ? Future<void>.value()
        : services.close().catchError((Object e) {
            debugPrint('Could not close the services (${e.runtimeType})');
          });
    unawaited(
      closing.whenComplete(() {
        if (identical(_vault, vault)) _drop();
      }),
    );
  }

  void _drop() {
    _vault = null;
    _dataKey = null;
    _unlockedBy = null;
    _services = null;
    _released = false;
  }

  void _onLockChanged() {
    if (_lock.state != LockState.locked) return;
    _epoch++;
    if (!isUnlocked) return;
    _release();
    _notify();
  }

  @override
  void dispose() {
    _disposed = true;
    _epoch++;
    // The queue must not keep working after the owner is gone. The session's
    // state is left as it is (a disposed controller no longer follows locks).
    unawaited(
      _services?.close().catchError((Object e) {
        debugPrint('Could not close the services (${e.runtimeType})');
      }),
    );
    _lock.removeListener(_onLockChanged);
    super.dispose();
  }
}

enum _UnlockedBy { created, password, recovery, dataKey }

// The functions below build their closures outside the class, so the work
// sent to another isolate captures only plain data (headers, strings, key
// bytes), never the controller or its listeners. Keys cross the boundary as
// bytes and are rebuilt on the other side.

typedef _Created = ({
  Map<String, dynamic> headerJson,
  String recoveryKey,
  Uint8List keyBytes,
});

Future<_Created> _create(
  KdfRunner run,
  String password,
  String? hint,
  KdfParams kdf,
) {
  return run(() async {
    final v = await KeyHierarchy.create(password, hint: hint, kdf: kdf);
    final bytes = Uint8List.fromList(await v.dataKey.extractBytes());
    return (
      headerJson: v.header.toJson(),
      recoveryKey: v.recoveryKey,
      keyBytes: bytes,
    );
  });
}

Future<Uint8List> _unwrapWithPassword(
  KdfRunner run,
  VaultHeader header,
  String password,
) {
  return run(() async {
    final k = await KeyHierarchy.unlockWithPassword(header, password);
    return Uint8List.fromList(await k.extractBytes());
  });
}

Future<Uint8List> _unwrapWithRecovery(
  KdfRunner run,
  VaultHeader header,
  String key,
) {
  return run(() async {
    final k = await KeyHierarchy.unlockWithRecoveryKey(header, key);
    return Uint8List.fromList(await k.extractBytes());
  });
}

Future<VaultHeader> _rewrapIn(
  KdfRunner run,
  VaultHeader header,
  List<int> keyBytes,
  String newPassword,
) {
  final bytes = Uint8List.fromList(keyBytes);
  return run(
    () => KeyHierarchy.rewrapPassword(header, SecretKey(bytes), newPassword),
  );
}

Future<({VaultHeader header, String recoveryKey})> _rotateIn(
  KdfRunner run,
  VaultHeader header,
  List<int> keyBytes,
) {
  final bytes = Uint8List.fromList(keyBytes);
  return run(() => KeyHierarchy.rotateRecoveryKey(header, SecretKey(bytes)));
}
