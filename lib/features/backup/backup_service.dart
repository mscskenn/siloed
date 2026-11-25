import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../../core/crypto/aead.dart';
import '../../core/crypto/key_hierarchy.dart';
import '../../core/crypto/recovery_key.dart';
import '../../core/crypto/secure_random.dart';
import '../../core/crypto/vault_header.dart';
import '../../core/vault/vault.dart';
import '../../core/vault/vault_files.dart';
import '../../core/vault/vault_ids.dart';
import '../../domain/settings_repository.dart';

/// Runs slow key derivation (Argon2id). Defaults to [Isolate.run] so the UI
/// never freezes; tests inject an inline runner.
typedef BackupKdfRunner = Future<T> Function<T>(Future<T> Function() work);

Future<T> _defaultKdfRunner<T>(Future<T> Function() work) => Isolate.run(work);

/// True when no backup has been made yet or the last backup was at least 30
/// days ago.
bool backupReminderDue(int? lastBackupMs, int nowMs) {
  if (lastBackupMs == null) return true;
  return (nowMs - lastBackupMs) >= backupReminderIntervalMs;
}

/// 30 days in milliseconds.
const int backupReminderIntervalMs = 30 * 24 * 60 * 60 * 1000;

/// Thrown when a backup file is not a valid Siloed backup, is truncated, has
/// trailing garbage, or fails manifest integrity checks.
class BackupCorruptException implements Exception {
  const BackupCorruptException(this.message);
  final String message;

  @override
  String toString() => 'BackupCorruptException: $message';
}

/// Result of a verified restore into a fresh vault directory.
class RestoredVault {
  const RestoredVault({required this.header, required this.keyBytes});

  final VaultHeader header;
  final Uint8List keyBytes;
}

/// Creates and restores single-file encrypted `.siloed` backups.
///
/// Container format (version 1):
/// - 8-byte ASCII magic: `SILOEDBK`
/// - uint16 big-endian container version (`1`)
/// - uint32 big-endian `VaultHeader` JSON byte length, followed by exact JSON
///   bytes (only wrapped keys, KDF params, salt, hint — never any device-bound
///   fingerprint wrapper)
/// - Zero or more streamed entries:
///   - 1-byte tag (`0x01` = record, `0x02` = blob)
///   - uint16 big-endian id length + UTF-8 id
///   - uint64 big-endian payload length + raw ciphertext bytes as stored on
///     disk (including 1 MiB chunked AEAD blobs verbatim), streamed in
///     [chunkSize] pieces
/// - End-of-entries marker byte `0xFF`
/// - uint32 big-endian sealed manifest length + AES-256-GCM sealed manifest
///   JSON (`Aead.seal(dataKey, ..., aad: 'dockeeper/backup-manifest/v1')`)
///   binding the header SHA-256 and every record/blob id, byte size and
///   SHA-256 digest
/// - EOF (no trailing bytes)
class BackupService {
  BackupService({
    this._vaultRoot,
    this._dataKey,
    this._vault,
    int Function()? nowMs,
    this.chunkSize = defaultChunkSize,
    BackupKdfRunner? runKdf,
    @visibleForTesting this.onChunk,
  }) : _nowMs = nowMs ?? (() => DateTime.now().millisecondsSinceEpoch),
       _runKdf = runKdf ?? _defaultKdfRunner {
    if (chunkSize <= 0) {
      throw ArgumentError('chunkSize must be positive');
    }
  }

  /// 64 KiB streaming chunk size so even a 200 MB backup uses only a few MB
  /// of memory.
  static const int defaultChunkSize = 64 * 1024;
  static const int containerVersion = 1;
  static const String fileExtension = 'siloed';

  static final List<int> _magic = ascii.encode('SILOEDBK');
  static final Uint8List _manifestAad = Uint8List.fromList(
    utf8.encode('dockeeper/backup-manifest/v1'),
  );

  static const int _tagRecord = 0x01;
  static const int _tagBlob = 0x02;
  static const int _tagManifest = 0xFF;

  static const int _maxHeaderBytes = 1024 * 1024; // 1 MiB
  static const int _maxEntryBytes = 256 * 1024 * 1024; // 256 MiB
  static const int _maxManifestBytes = 64 * 1024 * 1024; // 64 MiB

  final Directory? _vaultRoot;
  final SecretKey? _dataKey;
  final Vault? _vault;
  final int Function() _nowMs;
  final int chunkSize;
  final BackupKdfRunner _runKdf;

  /// Optional test hook invoked with the length of every streamed chunk read
  /// or written during [create] or [restore].
  @visibleForTesting
  final void Function(int bytes)? onChunk;

  /// Streams the entire vault (`vault.json`, all stored records, all stored
  /// chunked blobs, and a sealed SHA-256 manifest) into [destination].
  ///
  /// Writes to a sibling `.tmp` file first and renames atomically on success.
  /// When [updateLastBackup] is true (the default), records `lastBackupMs` in
  /// `SettingsRepository` after the backup file is complete.
  Future<void> create(
    File destination, {
    void Function(double progress)? onProgress,
    bool updateLastBackup = true,
  }) async {
    final vaultRoot = _vaultRoot;
    final dataKey = _dataKey;
    final vault = _vault;
    if (vaultRoot == null || dataKey == null || vault == null) {
      throw StateError('BackupService.create requires an open vault');
    }

    final files = VaultFiles(vaultRoot);
    final header = await files.readHeader();
    final headerBytes = Uint8List.fromList(utf8.encode(jsonEncode(header.toJson())));
    final headerSha256 = sha256.convert(headerBytes).toString();

    final sep = Platform.pathSeparator;
    final recordsDir = Directory('${vaultRoot.path}${sep}records');
    final blobsDir = Directory('${vaultRoot.path}${sep}blobs');

    final recordFiles = _sortedStoredFiles(recordsDir);
    final blobFiles = _sortedStoredFiles(blobsDir);

    var totalBytes = headerBytes.length;
    final recordSizes = <int>[];
    for (final f in recordFiles) {
      final len = await f.length();
      recordSizes.add(len);
      totalBytes += len;
    }
    final blobSizes = <int>[];
    for (final f in blobFiles) {
      final len = await f.length();
      blobSizes.add(len);
      totalBytes += len;
    }

    await destination.parent.create(recursive: true);
    final tmp = File('${destination.path}.${_randomHex(8)}.tmp');

    final manifestRecords = <Map<String, dynamic>>[];
    final manifestBlobs = <Map<String, dynamic>>[];

    RandomAccessFile? out;
    try {
      out = await tmp.open(mode: FileMode.writeOnly);

      // Magic + version + header JSON.
      await out.writeFrom(_magic);
      await out.writeFrom(_u16(containerVersion));
      await out.writeFrom(_u32(headerBytes.length));
      await out.writeFrom(headerBytes);

      var doneBytes = headerBytes.length;
      onProgress?.call(totalBytes == 0 ? 0.9 : (doneBytes / totalBytes) * 0.95);

      // Stream records verbatim.
      for (var i = 0; i < recordFiles.length; i++) {
        final file = recordFiles[i];
        final id = file.uri.pathSegments.last;
        final expectedSize = recordSizes[i];
        final entry = await _writeEntry(
          out: out,
          tag: _tagRecord,
          id: id,
          source: file,
          expectedSize: expectedSize,
          onBytes: (n) {
            doneBytes += n;
            if (totalBytes > 0) {
              onProgress?.call(((doneBytes / totalBytes) * 0.95).clamp(0.0, 0.95));
            }
          },
        );
        manifestRecords.add(entry);
      }

      // Stream blobs verbatim (already 1 MiB chunked AEAD ciphertext).
      for (var i = 0; i < blobFiles.length; i++) {
        final file = blobFiles[i];
        final id = file.uri.pathSegments.last;
        final expectedSize = blobSizes[i];
        final entry = await _writeEntry(
          out: out,
          tag: _tagBlob,
          id: id,
          source: file,
          expectedSize: expectedSize,
          onBytes: (n) {
            doneBytes += n;
            if (totalBytes > 0) {
              onProgress?.call(((doneBytes / totalBytes) * 0.95).clamp(0.0, 0.95));
            }
          },
        );
        manifestBlobs.add(entry);
      }

      // Seal manifest with dataKey.
      final manifest = <String, dynamic>{
        'v': containerVersion,
        'headerSha256': headerSha256,
        'records': manifestRecords,
        'blobs': manifestBlobs,
      };
      final manifestPlain = Uint8List.fromList(utf8.encode(jsonEncode(manifest)));
      final sealedManifest = await Aead.seal(
        dataKey,
        manifestPlain,
        aad: _manifestAad,
      );

      await out.writeByte(_tagManifest);
      await out.writeFrom(_u32(sealedManifest.length));
      await _writeBytesInChunks(out, sealedManifest);
      await out.flush();
      await out.close();
      out = null;

      await tmp.rename(destination.path);
    } catch (_) {
      try {
        await out?.close();
      } catch (_) {}
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {}
      rethrow;
    }

    if (updateLastBackup) {
      await markBackupComplete();
    }
    onProgress?.call(1.0);
  }

  /// Updates `lastBackupMs` in the vault's encrypted settings to now.
  Future<void> markBackupComplete() async {
    final vault = _vault;
    if (vault == null) {
      throw StateError('markBackupComplete requires an open vault');
    }
    final repo = SettingsRepository(vault, nowMs: _nowMs);
    final current = await repo.load();
    current.lastBackupMs = _nowMs();
    await repo.save(current);
  }

  /// Verifies and restores [source] into an empty [freshVaultRoot] using either
  /// the master password or the recovery key.
  ///
  /// Throws [AuthFailure] for a wrong secret or tampered manifest, and
  /// [BackupCorruptException] for a damaged or invalid container. On any error,
  /// [freshVaultRoot] is left untouched/empty.
  Future<void> restore(
    File source,
    String masterPasswordOrRecoveryKey,
    Directory freshVaultRoot, {
    void Function(double progress)? onProgress,
  }) async {
    await restoreAndReturnKey(
      source,
      masterPasswordOrRecoveryKey,
      freshVaultRoot,
      onProgress: onProgress,
    );
  }

  /// Same as [restore], returning the verified [VaultHeader] and raw data key
  /// bytes so the session can open the restored vault without re-running KDF.
  Future<RestoredVault> restoreAndReturnKey(
    File source,
    String masterPasswordOrRecoveryKey,
    Directory freshVaultRoot, {
    void Function(double progress)? onProgress,
  }) => restoreFile(
    source,
    masterPasswordOrRecoveryKey,
    freshVaultRoot,
    onProgress: onProgress,
    chunkSize: chunkSize,
    runKdf: _runKdf,
    onChunk: onChunk,
  );

  /// Standalone restore entry point that needs no existing unlocked vault.
  static Future<RestoredVault> restoreFile(
    File source,
    String masterPasswordOrRecoveryKey,
    Directory freshVaultRoot, {
    void Function(double progress)? onProgress,
    int chunkSize = defaultChunkSize,
    BackupKdfRunner? runKdf,
    @visibleForTesting void Function(int bytes)? onChunk,
  }) async {
    if (chunkSize <= 0) {
      throw ArgumentError('chunkSize must be positive');
    }
    final kdfRunner = runKdf ?? _defaultKdfRunner;

    // Never overwrite an existing vault directly through restore().
    final sep = Platform.pathSeparator;
    if (freshVaultRoot.existsSync()) {
      for (final name in ['vault.json', 'records', 'blobs']) {
        final p = '${freshVaultRoot.path}$sep$name';
        if (FileSystemEntity.typeSync(p, followLinks: false) !=
            FileSystemEntityType.notFound) {
          throw StateError('Target vault directory is not empty');
        }
      }
    }

    if (!await source.exists()) {
      throw const BackupCorruptException('Backup file does not exist');
    }
    final totalFileSize = await source.length();

    RandomAccessFile? raf;
    Directory? staging;
    try {
      raf = await source.open(mode: FileMode.read);

      // 1. Magic and version.
      final magic = await _readExact(raf, _magic.length);
      for (var i = 0; i < _magic.length; i++) {
        if (magic[i] != _magic[i]) {
          throw const BackupCorruptException('Not a Siloed backup file');
        }
      }
      final version = _readU16(await _readExact(raf, 2));
      if (version != containerVersion) {
        throw BackupCorruptException('Unsupported backup version: $version');
      }

      // 2. VaultHeader JSON.
      final headerLen = _readU32(await _readExact(raf, 4));
      if (headerLen == 0 || headerLen > _maxHeaderBytes) {
        throw const BackupCorruptException('Invalid header length');
      }
      final headerBytes = await _readExact(raf, headerLen);
      final headerSha256 = sha256.convert(headerBytes).toString();
      final VaultHeader header;
      try {
        final decoded = jsonDecode(utf8.decode(headerBytes));
        if (decoded is! Map<String, dynamic>) {
          throw const FormatException('Header is not a JSON object');
        }
        header = VaultHeader.fromJson(decoded);
      } on FormatException {
        throw const BackupCorruptException('Malformed vault header');
      }

      // 3. Unwrap dataKey BEFORE writing anything to disk.
      final keyBytes = await _unwrapSecret(
        kdfRunner,
        header,
        masterPasswordOrRecoveryKey,
      );
      final dataKey = SecretKey(keyBytes);

      onProgress?.call(0.1);

      // 4. Create sibling staging directory so freshVaultRoot stays untouched
      //    until everything is verified 100%.
      await freshVaultRoot.parent.create(recursive: true);
      staging = Directory(
        '${freshVaultRoot.parent.path}$sep.siloed_restore_${_randomHex(8)}',
      )..createSync(recursive: true);
      final stagingRecords = Directory('${staging.path}${sep}records')
        ..createSync(recursive: true);
      final stagingBlobs = Directory('${staging.path}${sep}blobs')
        ..createSync(recursive: true);

      // 5. Stream every entry into staging, hashing on the fly.
      final seenRecords = <String, _EntryDigest>{};
      final seenBlobs = <String, _EntryDigest>{};

      while (true) {
        final tag = await raf.readByte();
        if (tag == -1) {
          throw const BackupCorruptException('Unexpected end of backup file');
        }
        if (tag == _tagManifest) break;
        if (tag != _tagRecord && tag != _tagBlob) {
          throw BackupCorruptException('Unknown entry tag: $tag');
        }

        final idLen = _readU16(await _readExact(raf, 2));
        if (idLen == 0 || idLen > 64) {
          throw const BackupCorruptException('Invalid entry id length');
        }
        final String id;
        try {
          id = utf8.decode(await _readExact(raf, idLen));
          checkSafeId(id);
        } on FormatException {
          throw const BackupCorruptException('Invalid entry id encoding');
        } on ArgumentError {
          throw const BackupCorruptException('Unsafe entry id');
        }

        final isRecord = tag == _tagRecord;
        final seenMap = isRecord ? seenRecords : seenBlobs;
        if (seenMap.containsKey(id)) {
          throw const BackupCorruptException('Duplicate entry id');
        }

        final payloadLen = _readU64(await _readExact(raf, 8));
        if (payloadLen < 0 || payloadLen > _maxEntryBytes) {
          throw const BackupCorruptException('Invalid entry length');
        }

        final targetDir = isRecord ? stagingRecords : stagingBlobs;
        final targetFile = File('${targetDir.path}$sep$id');
        final digest = await _streamPayloadToFile(
          raf: raf,
          target: targetFile,
          length: payloadLen,
          chunkSize: chunkSize,
          onChunk: onChunk,
          onPosition: () async {
            if (onProgress != null && totalFileSize > 0) {
              final pos = await raf!.position();
              onProgress(0.1 + (pos / totalFileSize).clamp(0.0, 1.0) * 0.8);
            }
          },
        );
        seenMap[id] = _EntryDigest(size: payloadLen, sha256Hex: digest);
      }

      // 6. Read sealed manifest & check EOF (no trailing bytes).
      final manifestLen = _readU32(await _readExact(raf, 4));
      if (manifestLen == 0 || manifestLen > _maxManifestBytes) {
        throw const BackupCorruptException('Invalid manifest length');
      }
      final sealedManifest = await _readExactInChunks(
        raf,
        manifestLen,
        chunkSize: chunkSize,
        onChunk: onChunk,
      );
      final endPos = await raf.position();
      if (endPos != totalFileSize) {
        throw const BackupCorruptException('Unexpected trailing bytes');
      }
      await raf.close();
      raf = null;

      // 7. Decrypt and verify manifest against header and streamed entries.
      final manifestPlain = await Aead.open(
        dataKey,
        sealedManifest,
        aad: _manifestAad,
      );
      _verifyManifest(
        manifestPlain: manifestPlain,
        expectedHeaderSha256: headerSha256,
        actualRecords: seenRecords,
        actualBlobs: seenBlobs,
      );

      // 8. Write header into staging and sanity-check settings decryption.
      final stagingHeader = File('${staging.path}${sep}vault.json');
      await stagingHeader.writeAsBytes(headerBytes, flush: true);
      final stagedVault = Vault.open(
        staging,
        dataKey,
        deviceId: header.deviceId,
      );
      try {
        await SettingsRepository(stagedVault).load();
      } on AuthFailure {
        rethrow;
      } catch (_) {
        throw const BackupCorruptException('Restored settings record is invalid');
      }

      onProgress?.call(0.95);

      // 9. Commit staging into freshVaultRoot (vault.json LAST).
      await freshVaultRoot.create(recursive: true);
      await stagingRecords.rename('${freshVaultRoot.path}${sep}records');
      await stagingBlobs.rename('${freshVaultRoot.path}${sep}blobs');
      await stagingHeader.rename('${freshVaultRoot.path}${sep}vault.json');

      try {
        await staging.delete(recursive: true);
      } catch (_) {}
      staging = null;

      onProgress?.call(1.0);
      return RestoredVault(header: header, keyBytes: keyBytes);
    } catch (_) {
      try {
        await raf?.close();
      } catch (_) {}
      if (staging != null) {
        try {
          if (staging.existsSync()) staging.deleteSync(recursive: true);
        } catch (_) {}
      }
      rethrow;
    }
  }

  Future<Map<String, dynamic>> _writeEntry({
    required RandomAccessFile out,
    required int tag,
    required String id,
    required File source,
    required int expectedSize,
    required void Function(int bytes) onBytes,
  }) async {
    checkSafeId(id);
    final idBytes = utf8.encode(id);
    await out.writeByte(tag);
    await out.writeFrom(_u16(idBytes.length));
    await out.writeFrom(idBytes);
    await out.writeFrom(_u64(expectedSize));

    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    final reader = await source.open(mode: FileMode.read);
    var written = 0;
    try {
      final buf = Uint8List(chunkSize);
      while (true) {
        final n = await reader.readInto(buf);
        if (n == 0) break;
        final slice = n == buf.length ? buf : Uint8List.sublistView(buf, 0, n);
        onChunk?.call(n);
        hashSink.add(slice);
        await out.writeFrom(slice);
        written += n;
        onBytes(n);
      }
    } finally {
      await reader.close();
    }
    hashSink.close();
    if (written != expectedSize) {
      throw const BackupCorruptException(
        'Vault file changed size while creating backup',
      );
    }
    return {
      'id': id,
      'size': written,
      'sha256': digestSink.value!.toString(),
    };
  }

  Future<void> _writeBytesInChunks(RandomAccessFile out, Uint8List data) async {
    var offset = 0;
    while (offset < data.length) {
      final end = (offset + chunkSize < data.length)
          ? offset + chunkSize
          : data.length;
      final view = Uint8List.sublistView(data, offset, end);
      onChunk?.call(view.length);
      await out.writeFrom(view);
      offset = end;
    }
  }

  static List<File> _sortedStoredFiles(Directory dir) {
    if (!dir.existsSync()) return const [];
    final files = <File>[];
    for (final e in dir.listSync(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (isStoredName(name)) files.add(e);
    }
    files.sort((a, b) => a.uri.pathSegments.last.compareTo(b.uri.pathSegments.last));
    return files;
  }

  static Future<Uint8List> _readExact(RandomAccessFile raf, int count) async {
    final buf = Uint8List(count);
    var offset = 0;
    while (offset < count) {
      final n = await raf.readInto(buf, offset, count);
      if (n == 0) {
        throw const BackupCorruptException('Unexpected end of backup file');
      }
      offset += n;
    }
    return buf;
  }

  static Future<Uint8List> _readExactInChunks(
    RandomAccessFile raf,
    int count, {
    required int chunkSize,
    void Function(int bytes)? onChunk,
  }) async {
    final buf = Uint8List(count);
    var offset = 0;
    while (offset < count) {
      final want = (count - offset) < chunkSize ? (count - offset) : chunkSize;
      final n = await raf.readInto(buf, offset, offset + want);
      if (n == 0) {
        throw const BackupCorruptException('Unexpected end of backup file');
      }
      onChunk?.call(n);
      offset += n;
    }
    return buf;
  }

  static Future<String> _streamPayloadToFile({
    required RandomAccessFile raf,
    required File target,
    required int length,
    required int chunkSize,
    void Function(int bytes)? onChunk,
    required Future<void> Function() onPosition,
  }) async {
    final digestSink = _DigestSink();
    final hashSink = sha256.startChunkedConversion(digestSink);
    final out = await target.open(mode: FileMode.writeOnly);
    try {
      final buf = Uint8List(chunkSize);
      var remaining = length;
      while (remaining > 0) {
        final want = remaining < chunkSize ? remaining : chunkSize;
        final n = await raf.readInto(buf, 0, want);
        if (n == 0) {
          throw const BackupCorruptException('Truncated entry in backup file');
        }
        final slice = n == buf.length ? buf : Uint8List.sublistView(buf, 0, n);
        onChunk?.call(n);
        hashSink.add(slice);
        await out.writeFrom(slice);
        remaining -= n;
        await onPosition();
      }
      await out.flush();
    } finally {
      await out.close();
    }
    hashSink.close();
    return digestSink.value!.toString();
  }

  static void _verifyManifest({
    required Uint8List manifestPlain,
    required String expectedHeaderSha256,
    required Map<String, _EntryDigest> actualRecords,
    required Map<String, _EntryDigest> actualBlobs,
  }) {
    final Object? decoded;
    try {
      decoded = jsonDecode(utf8.decode(manifestPlain));
    } on FormatException {
      throw const BackupCorruptException('Manifest is not valid JSON');
    }
    if (decoded is! Map<String, dynamic>) {
      throw const BackupCorruptException('Manifest is not a JSON object');
    }
    if (decoded['v'] != containerVersion) {
      throw const BackupCorruptException('Unsupported manifest version');
    }
    if (decoded['headerSha256'] != expectedHeaderSha256) {
      throw const BackupCorruptException('Backup header was modified');
    }

    _verifyManifestSection(decoded['records'], actualRecords, 'records');
    _verifyManifestSection(decoded['blobs'], actualBlobs, 'blobs');
  }

  static void _verifyManifestSection(
    Object? rawList,
    Map<String, _EntryDigest> actual,
    String label,
  ) {
    if (rawList is! List) {
      throw BackupCorruptException('Manifest $label section is malformed');
    }
    if (rawList.length != actual.length) {
      throw BackupCorruptException('Manifest $label count mismatch');
    }
    final matched = <String>{};
    for (final item in rawList) {
      if (item is! Map) {
        throw BackupCorruptException('Manifest $label entry is malformed');
      }
      final id = item['id'];
      final size = item['size'];
      final hash = item['sha256'];
      if (id is! String || size is! int || hash is! String) {
        throw BackupCorruptException('Manifest $label fields are malformed');
      }
      if (!matched.add(id)) {
        throw BackupCorruptException('Duplicate manifest $label id');
      }
      final got = actual[id];
      if (got == null || got.size != size || got.sha256Hex != hash) {
        throw BackupCorruptException('Backup $label integrity check failed');
      }
    }
  }

  static Uint8List _u16(int v) {
    final b = Uint8List(2);
    ByteData.view(b.buffer).setUint16(0, v, Endian.big);
    return b;
  }

  static Uint8List _u32(int v) {
    final b = Uint8List(4);
    ByteData.view(b.buffer).setUint32(0, v, Endian.big);
    return b;
  }

  static Uint8List _u64(int v) {
    final b = Uint8List(8);
    ByteData.view(b.buffer).setUint64(0, v, Endian.big);
    return b;
  }

  static int _readU16(Uint8List b) => ByteData.sublistView(b).getUint16(0, Endian.big);
  static int _readU32(Uint8List b) => ByteData.sublistView(b).getUint32(0, Endian.big);
  static int _readU64(Uint8List b) => ByteData.sublistView(b).getUint64(0, Endian.big);

  static String _randomHex(int byteLen) => secureRandomBytes(byteLen)
      .map((b) => b.toRadixString(16).padLeft(2, '0'))
      .join();
}

class _EntryDigest {
  const _EntryDigest({required this.size, required this.sha256Hex});
  final int size;
  final String sha256Hex;
}

class _DigestSink implements Sink<Digest> {
  Digest? value;

  @override
  void add(Digest data) => value = data;

  @override
  void close() {}
}

/// Top-level helper so the closure passed to [Isolate.run] captures only plain
/// data (never a [BackupService] instance or callbacks).
Future<Uint8List> _unwrapSecret(
  BackupKdfRunner run,
  VaultHeader header,
  String secret,
) {
  final headerJson = header.toJson();
  return run(() async {
    final h = VaultHeader.fromJson(headerJson);
    // Try recovery key first when formatted like one (<1 ms HKDF), then fall
    // back to Argon2id master password so even a 26-char password works.
    var triedRecovery = false;
    try {
      RecoveryKey.normalize(secret);
      triedRecovery = true;
    } on FormatException {
      triedRecovery = false;
    }
    if (triedRecovery) {
      try {
        final k = await KeyHierarchy.unlockWithRecoveryKey(h, secret);
        return Uint8List.fromList(await k.extractBytes());
      } on AuthFailure {
        // Fall through to master password.
      }
    }
    final k = await KeyHierarchy.unlockWithPassword(h, secret);
    return Uint8List.fromList(await k.extractBytes());
  });
}
