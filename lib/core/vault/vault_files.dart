import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../crypto/vault_header.dart';
import 'atomic_file.dart';

/// The plaintext vault header file, `<root>/vault.json`. It holds only salts,
/// KDF settings and wrapped keys.
class VaultFiles {
  final Directory root;

  VaultFiles(this.root);

  File get _file => File('${root.path}${Platform.pathSeparator}vault.json');

  bool get exists => _file.existsSync();

  /// Throws [FormatException] for bad JSON or an invalid header.
  Future<VaultHeader> readHeader() async {
    final text = await _file.readAsString();
    final Object? json;
    try {
      json = jsonDecode(text);
    } on FormatException {
      throw const FormatException('Vault header is not valid JSON');
    }
    if (json is! Map<String, dynamic>) {
      throw const FormatException('Vault header is not a JSON object');
    }
    return VaultHeader.fromJson(json);
  }

  Future<void> writeHeader(VaultHeader h) async {
    await root.create(recursive: true);
    await AtomicFile.write(
        _file, Uint8List.fromList(utf8.encode(jsonEncode(h.toJson()))));
  }
}
