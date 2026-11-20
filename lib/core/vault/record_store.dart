import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';

import '../crypto/aead.dart';
import 'atomic_file.dart';
import 'vault_ids.dart';

/// One metadata record. [deletedAtMs] set means a tombstone (empty [body]).
class VaultRecord {
  final String id;
  final String kind;
  final String deviceId;
  final int updatedAtMs;
  final int? deletedAtMs;
  final Map<String, dynamic> body;

  const VaultRecord({
    required this.id,
    required this.kind,
    required this.deviceId,
    required this.updatedAtMs,
    this.deletedAtMs,
    required this.body,
  });

  Map<String, dynamic> toJson() => {
        'id': id,
        'kind': kind,
        'deviceId': deviceId,
        'updatedAtMs': updatedAtMs,
        'deletedAtMs': deletedAtMs,
        'body': body,
      };

  factory VaultRecord.fromJson(Map<String, dynamic> j) {
    final id = j['id'], kind = j['kind'], deviceId = j['deviceId'];
    final updated = j['updatedAtMs'], deleted = j['deletedAtMs'];
    final body = j['body'];
    if (id is! String ||
        kind is! String ||
        deviceId is! String ||
        updated is! int ||
        (deleted != null && deleted is! int) ||
        body is! Map) {
      throw const FormatException('Record is malformed');
    }
    return VaultRecord(
      id: id,
      kind: kind,
      deviceId: deviceId,
      updatedAtMs: updated,
      deletedAtMs: deleted as int?,
      body: Map<String, dynamic>.from(body),
    );
  }
}

/// Encrypted records, one file per record under one directory. The whole
/// record (including its kind) is sealed in the file; the AAD binds the file
/// id, and a mismatch between the id inside and the file id is [AuthFailure].
class RecordStore {
  final Directory _dir;
  final SecretKey _key;

  RecordStore(Directory dir, SecretKey key)
      : _dir = dir,
        _key = key;

  static final List<int> _aadPrefix = utf8.encode('dockeeper/record/v1');

  File _file(String id) => File('${_dir.path}${Platform.pathSeparator}$id');

  Uint8List _aad(String id) =>
      Uint8List.fromList([..._aadPrefix, 0, ...utf8.encode(id)]);

  Future<void> put(VaultRecord r) async {
    checkSafeId(r.id);
    final sealed = await Aead.seal(
        _key, Uint8List.fromList(utf8.encode(jsonEncode(r.toJson()))),
        aad: _aad(r.id));
    await AtomicFile.write(_file(r.id), sealed);
  }

  /// Null when there is no such record; [AuthFailure] when it cannot be opened.
  Future<VaultRecord?> get(String id) async {
    checkSafeId(id);
    final Uint8List disk;
    try {
      disk = await _file(id).readAsBytes();
    } on PathNotFoundException {
      return null;
    }
    return _open(id, disk);
  }

  Future<VaultRecord> _open(String id, Uint8List disk) async {
    final clear = await Aead.open(_key, disk, aad: _aad(id));
    final Object? json;
    try {
      json = jsonDecode(utf8.decode(clear));
    } on FormatException {
      throw const AuthFailure();
    }
    if (json is! Map<String, dynamic>) throw const AuthFailure();
    final r = VaultRecord.fromJson(json);
    if (r.id != id) throw const AuthFailure();
    return r;
  }

  /// Every record, tombstones included. A record that cannot be opened makes
  /// this throw [AuthFailure]; corruption is never silently skipped.
  Future<List<VaultRecord>> all() async {
    final out = <VaultRecord>[];
    await for (final e in _dir.list(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (!isStoredName(name)) continue; // .tmp and anything foreign
      out.add(await _open(name, await e.readAsBytes()));
    }
    return out;
  }

  /// Replaces the record with a tombstone: same id and kind, empty body.
  /// Unknown id or already a tombstone: nothing changes.
  Future<void> tombstone(String id,
      {required int nowMs, required String deviceId}) async {
    final r = await get(id);
    if (r == null || r.deletedAtMs != null) return;
    await put(VaultRecord(
      id: r.id,
      kind: r.kind,
      deviceId: deviceId,
      updatedAtMs: nowMs,
      deletedAtMs: nowMs,
      body: const {},
    ));
  }

  /// Deletes tombstones with `deletedAtMs < cutoffMs`; returns how many.
  Future<int> purgeTombstonesBefore(int cutoffMs) async {
    var n = 0;
    for (final r in await all()) {
      final d = r.deletedAtMs;
      if (d != null && d < cutoffMs) {
        try {
          await _file(r.id).delete();
          n++;
        } on PathNotFoundException {
          // already gone
        }
      }
    }
    return n;
  }
}
