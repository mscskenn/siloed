import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:share_plus/share_plus.dart';

import '../export/export_ports.dart'
    show ExternalActivityRunner, sharePlusCacheDir;

/// Private cache folder holding the short-lived `.siloed` ciphertext container
/// while it is being saved to Files or shared: `<cache>/backup_export`.
///
/// The container is already encrypted (zero plaintext), and is deleted in
/// `try/finally` and swept on unlock so it never wastes phone storage.
Directory backupCacheDir(Directory cache) =>
    Directory('${cache.path}${Platform.pathSeparator}backup_export');

/// How many files exist inside `<cache>/backup_export`.
int countBackupCacheFiles(Directory cache) {
  final dir = backupCacheDir(cache);
  try {
    if (!dir.existsSync()) return 0;
    return dir
        .listSync(recursive: true, followLinks: false)
        .whereType<File>()
        .length;
  } catch (_) {
    return 0;
  }
}

/// Deletes every leftover file inside `<cache>/backup_export`. Called during
/// unlock housekeeping.
int sweepBackupCache(Directory cache) {
  final n = countBackupCacheFiles(cache);
  final dir = backupCacheDir(cache);
  try {
    if (!dir.existsSync()) return n;
    for (final e in dir.listSync(followLinks: false)) {
      try {
        e.deleteSync(recursive: true);
      } catch (_) {}
    }
  } catch (_) {}
  return n;
}

/// Default filename for a backup made on [localDate]:
/// `siloed-backup-YYYY-MM-DD.siloed`.
String suggestedBackupFileName(DateTime localDate) {
  final y = localDate.year.toString().padLeft(4, '0');
  final m = localDate.month.toString().padLeft(2, '0');
  final d = localDate.day.toString().padLeft(2, '0');
  return 'siloed-backup-$y-$m-$d.siloed';
}

/// One picked backup file from the phone's document picker.
class PickedBackupFile {
  const PickedBackupFile({
    required this.path,
    required this.name,
    required this.cleanup,
  });

  final String path;
  final String name;
  final Future<void> Function() cleanup;
}

/// Platform seam for saving, sharing, and picking `.siloed` backup files.
abstract class BackupFilePort {
  /// Opens the system "Save as" picker and streams [sourceFile] to the chosen
  /// location. Returns true if saved, false if cancelled.
  Future<bool> saveBackupFile({
    required File sourceFile,
    required String suggestedName,
    ExternalActivityRunner? runExternal,
  });

  /// Shares [sourceFile] via the Android share sheet. Returns true unless the
  /// user explicitly dismissed the sheet.
  Future<bool> shareBackupFile({
    required File sourceFile,
    required String suggestedName,
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  });

  /// Opens the system document picker to pick one `.siloed` backup file.
  /// Returns null when the user cancels.
  Future<PickedBackupFile?> pickBackupFile({
    ExternalActivityRunner? runExternal,
  });
}

/// Production [BackupFilePort] using our streaming `ACTION_CREATE_DOCUMENT`
/// method channel for Save to Files, `share_plus` for Share, and `file_picker`
/// for Restore.
class PluginBackupFilePort implements BackupFilePort {
  const PluginBackupFilePort();

  static const MethodChannel _channel = MethodChannel('dockeeper/backup');

  @override
  Future<bool> saveBackupFile({
    required File sourceFile,
    required String suggestedName,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<bool> call() async {
      final saved = await _channel.invokeMethod<bool>('saveFileFromPath', {
        'sourcePath': sourceFile.path,
        'fileName': suggestedName,
        'mimeType': 'application/octet-stream',
      });
      return saved ?? false;
    }

    return runExternal != null ? runExternal(call) : call();
  }

  @override
  Future<bool> shareBackupFile({
    required File sourceFile,
    required String suggestedName,
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    try {
      final xfile = XFile(
        sourceFile.path,
        mimeType: 'application/octet-stream',
        name: suggestedName,
      );
      Future<ShareResult> call() =>
          SharePlus.instance.share(ShareParams(files: [xfile]));
      final res = await (runExternal != null ? runExternal(call) : call());
      return res.status != ShareResultStatus.dismissed;
    } finally {
      _clearDir(sharePlusCacheDir(cacheDir));
    }
  }

  @override
  Future<PickedBackupFile?> pickBackupFile({
    ExternalActivityRunner? runExternal,
  }) async {
    Future<FilePickerResult?> call() => FilePicker.platform.pickFiles(
      allowMultiple: false,
      type: FileType.any,
      withData: false,
      compressionQuality: 0,
    );
    final result = await (runExternal != null ? runExternal(call) : call());
    if (result == null || result.files.isEmpty) return null;
    final picked = result.files.first;
    final path = picked.path;
    if (path == null) return null;
    return PickedBackupFile(
      path: path,
      name: picked.name,
      cleanup: () async {
        try {
          final f = File(path);
          if (f.existsSync()) f.deleteSync();
        } catch (e) {
          debugPrint('Could not delete picked backup copy (${e.runtimeType})');
        }
        try {
          await FilePicker.platform.clearTemporaryFiles();
        } catch (_) {}
      },
    );
  }

  static void _clearDir(Directory dir) {
    try {
      if (!dir.existsSync()) return;
      for (final e in dir.listSync(followLinks: false)) {
        try {
          e.deleteSync(recursive: true);
        } catch (_) {}
      }
    } catch (_) {}
  }
}
