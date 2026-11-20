import 'dart:io';
import 'dart:typed_data';

import '../crypto/secure_random.dart';

/// Crash-safe file replacement: write a uniquely named `<target>.<random>.tmp`
/// (so concurrent writes never share a temp file), flush it to disk, then
/// rename it over the target. A reader sees the old file or the new file,
/// never half of one. If anything fails, the `.tmp` is removed and the old
/// target is left as it was.
class AtomicFile {
  AtomicFile._();

  static Future<void> write(File target, Uint8List bytes) async {
    final suffix = secureRandomBytes(8)
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    final tmp = File('${target.path}.$suffix.tmp');
    try {
      await tmp.writeAsBytes(bytes, flush: true);
      await tmp.rename(target.path);
    } catch (_) {
      try {
        if (await tmp.exists()) await tmp.delete();
      } catch (_) {
        // Best effort; Vault.open also removes leftover .tmp files.
      }
      rethrow;
    }
  }
}
