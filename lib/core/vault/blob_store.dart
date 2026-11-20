import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;

import '../crypto/aead.dart';
import '../crypto/secure_random.dart';
import 'atomic_file.dart';
import 'vault_ids.dart';

/// Plaintext is larger than [BlobStore.maxBytes]. The UI localizes the text.
class FileTooLarge implements Exception {
  final int limit;
  final int size;
  const FileTooLarge({required this.limit, required this.size});

  @override
  String toString() => 'FileTooLarge(limit: $limit, size: $size)';
}

class BlobNotFound implements Exception {
  const BlobNotFound();

  @override
  String toString() => 'BlobNotFound';
}

/// Encrypted file blobs under one directory, one file per blob.
///
/// A blob is cut into [pieceSize] plaintext pieces (1 MiB by default), each
/// sealed on its own with [Aead.seal]; the file is the sealed pieces back to
/// back. Each piece's AAD binds the blob id, the piece index and a last-piece
/// flag, so reordering, dropping, duplicating, truncating, appending or
/// renaming fails with [AuthFailure].
class BlobStore {
  static const int defaultPieceSize = 1048576;
  static const int maxBytes = 104857600;

  static const int _overhead = Aead.nonceLength + Aead.tagLength;
  static final List<int> _aadPrefix = utf8.encode('dockeeper/blob/v1');

  final Directory _dir;
  final SecretKey _key;
  final int _pieceSize;

  BlobStore(Directory dir, SecretKey key,
      {@visibleForTesting int pieceSize = defaultPieceSize})
      : _dir = dir,
        _key = key,
        _pieceSize = pieceSize {
    if (pieceSize <= 0) throw ArgumentError('pieceSize must be positive');
  }

  File _file(String id) => File('${_dir.path}${Platform.pathSeparator}$id');

  Uint8List _aad(String id, int index, bool last) {
    final idBytes = utf8.encode(id);
    final out = Uint8List(_aadPrefix.length + 1 + idBytes.length + 1 + 4 + 1);
    var o = 0;
    out.setRange(o, o += _aadPrefix.length, _aadPrefix);
    out[o++] = 0;
    out.setRange(o, o += idBytes.length, idBytes);
    out[o++] = 0;
    ByteData.view(out.buffer).setUint32(o, index, Endian.big);
    o += 4;
    out[o] = last ? 1 : 0;
    return out;
  }

  /// Encrypts [plaintext] under a new random id and returns the id.
  /// Throws [FileTooLarge] over [maxBytes].
  Future<String> put(Uint8List plaintext) async {
    if (plaintext.length > maxBytes) {
      throw FileTooLarge(limit: maxBytes, size: plaintext.length);
    }
    final id = newUuidV4();
    final pieces = plaintext.isEmpty
        ? 1
        : (plaintext.length + _pieceSize - 1) ~/ _pieceSize;
    final out = Uint8List(plaintext.length + pieces * _overhead);
    var o = 0;
    for (var i = 0; i < pieces; i++) {
      final from = i * _pieceSize;
      final to = from + _pieceSize < plaintext.length
          ? from + _pieceSize
          : plaintext.length;
      final sealed = await Aead.seal(
          _key, Uint8List.sublistView(plaintext, from, to),
          aad: _aad(id, i, i == pieces - 1));
      out.setRange(o, o += sealed.length, sealed);
    }
    await AtomicFile.write(_file(id), out);
    return id;
  }

  /// Throws [BlobNotFound] for an unknown id and [AuthFailure] for a wrong
  /// key or any damaged, reordered, shortened, extended or renamed blob.
  Future<Uint8List> get(String blobId) async {
    checkSafeId(blobId);
    final Uint8List disk;
    try {
      disk = await _file(blobId).readAsBytes();
    } on PathNotFoundException {
      throw const BlobNotFound();
    }
    if (disk.isEmpty) throw const AuthFailure();
    final stride = _pieceSize + _overhead;
    final pieces = (disk.length + stride - 1) ~/ stride;
    final plainLength = disk.length - pieces * _overhead;
    if (plainLength < 0) throw const AuthFailure();
    final out = Uint8List(plainLength);
    var o = 0;
    for (var i = 0; i < pieces; i++) {
      final from = i * stride;
      final to = from + stride < disk.length ? from + stride : disk.length;
      final clear = await Aead.open(_key, Uint8List.sublistView(disk, from, to),
          aad: _aad(blobId, i, i == pieces - 1));
      out.setRange(o, o += clear.length, clear);
    }
    return out;
  }

  /// Removes the blob; a missing blob is not an error.
  Future<void> delete(String blobId) async {
    checkSafeId(blobId);
    try {
      await _file(blobId).delete();
    } on PathNotFoundException {
      // already gone
    }
  }

  /// Ids of all stored blobs (leftover `.tmp` files and other names ignored).
  Future<List<String>> listIds() async {
    final ids = <String>[];
    await for (final e in _dir.list(followLinks: false)) {
      if (e is! File) continue;
      final name = e.uri.pathSegments.last;
      if (isStoredName(name)) ids.add(name);
    }
    return ids;
  }

  /// Last-modified time of a blob file, or null if it vanished.
  Future<DateTime?> modifiedAt(String blobId) async {
    checkSafeId(blobId);
    try {
      return await _file(blobId).lastModified();
    } on FileSystemException {
      return null;
    }
  }
}
