import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import 'export_service.dart';

/// Runs a system sheet (share or print) without the idle timer locking the app
/// mid-action (`SessionController.duringExternalActivity`).
typedef ExternalActivityRunner =
    Future<T> Function<T>(Future<T> Function() run);

/// Private cache folder used for short-lived decrypted share files (deviation D1):
/// `<cache>/share_export`.
Directory shareCacheDir(Directory cache) =>
    Directory('${cache.path}${Platform.pathSeparator}share_export');

/// Folder where `share_plus` copies shared files on Android before handing them
/// to the system share sheet (measured on emulator in Task 19, deviation D1):
/// `<cache>/share_plus`.
Directory sharePlusCacheDir(Directory cache) =>
    Directory('${cache.path}${Platform.pathSeparator}share_plus');

int _countFilesIn(Directory dir) {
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

void _clearDir(Directory dir) {
  try {
    if (!dir.existsSync()) return;
    for (final e in dir.listSync(followLinks: false)) {
      try {
        e.deleteSync(recursive: true);
      } catch (_) {}
    }
  } catch (_) {}
}

/// How many files exist inside `<cache>/share_export` and `<cache>/share_plus`.
/// Logs only the count, never a document or file name.
int countShareCacheFiles(Directory cache) =>
    _countFilesIn(shareCacheDir(cache)) +
    _countFilesIn(sharePlusCacheDir(cache));

/// Deletes every leftover file inside `<cache>/share_export` and
/// `<cache>/share_plus`. Called during unlock housekeeping so a crash mid-share
/// never leaves decrypted copies.
int sweepShareCache(Directory cache) {
  final n = countShareCacheFiles(cache);
  _clearDir(shareCacheDir(cache));
  _clearDir(sharePlusCacheDir(cache));
  return n;
}

/// Platform seam for sharing or saving decrypted export files (deviation D1).
abstract class SharePort {
  Future<void> shareFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  });

  /// Saves [files] to a user-chosen folder on the phone or USB via Android's
  /// Storage Access Framework (`ACTION_CREATE_DOCUMENT`), returning how many
  /// files were saved (0 if the user cancelled).
  Future<int> saveFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  });
}

/// Callback that opens the system "Save as" picker for one temp file path.
typedef ExportFileSaver =
    Future<bool> Function(String sourcePath, String fileName, String mimeType);

/// Production [SharePort] backed by `share_plus` and our streaming
/// `ACTION_CREATE_DOCUMENT` method channel (`dockeeper/backup`).
///
/// Writes decrypted files ONLY into a unique subfolder of `<cache>/share_export`,
/// shares or streams them, and deletes the subfolder in `try/finally` whether
/// the operation succeeds, cancels, or fails.
class PluginSharePort implements SharePort {
  PluginSharePort({
    Future<void> Function(List<XFile> files)? invoker,
    ExportFileSaver? saver,
  }) : _invoker = invoker ?? _defaultInvoke,
       _saver = saver ?? _defaultSave;

  static const MethodChannel _saveChannel = MethodChannel('dockeeper/backup');

  final Future<void> Function(List<XFile> files) _invoker;
  final ExportFileSaver _saver;
  static int _seq = 0;

  static Future<void> _defaultInvoke(List<XFile> files) async {
    await SharePlus.instance.share(ShareParams(files: files));
  }

  static Future<bool> _defaultSave(
    String sourcePath,
    String fileName,
    String mimeType,
  ) async {
    final saved = await _saveChannel.invokeMethod<bool>('saveFileFromPath', {
      'sourcePath': sourcePath,
      'fileName': fileName,
      'mimeType': mimeType,
    });
    return saved ?? false;
  }

  @override
  Future<void> shareFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    if (files.isEmpty) return;
    final base = shareCacheDir(cacheDir);
    if (!base.existsSync()) base.createSync(recursive: true);
    final runDir = Directory(
      '${base.path}${Platform.pathSeparator}'
      'run_${DateTime.now().microsecondsSinceEpoch}_${++_seq}',
    )..createSync(recursive: true);

    try {
      final xfiles = <XFile>[];
      for (final f in files) {
        final safeName = f.name.replaceAll(RegExp(r'[/\\]'), '_');
        final outFile = File('${runDir.path}${Platform.pathSeparator}$safeName');
        await outFile.writeAsBytes(f.bytes, flush: true);
        xfiles.add(XFile(outFile.path, mimeType: f.mime, name: safeName));
      }
      debugPrint(
        'share_export cache files before share: '
        '${countShareCacheFiles(cacheDir)}',
      );
      Future<void> call() => _invoker(xfiles);
      if (runExternal != null) {
        await runExternal(call);
      } else {
        await call();
      }
    } finally {
      try {
        if (runDir.existsSync()) runDir.deleteSync(recursive: true);
      } catch (e) {
        debugPrint('Could not delete share temp folder (${e.runtimeType})');
      }
      // share_plus on Android copies shared files into <cache>/share_plus and
      // does not remove them after the sheet closes. Clear them right away.
      _clearDir(sharePlusCacheDir(cacheDir));
      debugPrint(
        'share_export cache files after share: '
        '${countShareCacheFiles(cacheDir)}',
      );
    }
  }

  @override
  Future<int> saveFiles(
    List<ExportFile> files, {
    required Directory cacheDir,
    ExternalActivityRunner? runExternal,
  }) async {
    if (files.isEmpty) return 0;
    final base = shareCacheDir(cacheDir);
    if (!base.existsSync()) base.createSync(recursive: true);
    final runDir = Directory(
      '${base.path}${Platform.pathSeparator}'
      'save_${DateTime.now().microsecondsSinceEpoch}_${++_seq}',
    )..createSync(recursive: true);

    var savedCount = 0;
    try {
      for (final f in files) {
        final safeName = f.name.replaceAll(RegExp(r'[/\\]'), '_');
        final outFile = File('${runDir.path}${Platform.pathSeparator}$safeName');
        await outFile.writeAsBytes(f.bytes, flush: true);
        try {
          Future<bool> call() => _saver(outFile.path, safeName, f.mime);
          final saved = runExternal != null
              ? await runExternal(call)
              : await call();
          if (!saved) break;
          savedCount++;
        } finally {
          try {
            if (outFile.existsSync()) outFile.deleteSync();
          } catch (_) {}
        }
      }
      return savedCount;
    } finally {
      try {
        if (runDir.existsSync()) runDir.deleteSync(recursive: true);
      } catch (e) {
        debugPrint('Could not delete save temp folder (${e.runtimeType})');
      }
      debugPrint(
        'share_export cache files after save: '
        '${countShareCacheFiles(cacheDir)}',
      );
    }
  }
}

/// Platform seam for opening the Android system print screen (`printing`).
/// Always passes PDF bytes in memory — nothing is written to storage.
abstract class PrintPort {
  Future<void> printPdf({
    required String name,
    required FutureOr<Uint8List> Function() buildPdf,
    ExternalActivityRunner? runExternal,
  });
}

/// Production [PrintPort] backed by `Printing.layoutPdf`.
class PluginPrintPort implements PrintPort {
  const PluginPrintPort();

  @override
  Future<void> printPdf({
    required String name,
    required FutureOr<Uint8List> Function() buildPdf,
    ExternalActivityRunner? runExternal,
  }) async {
    Future<void> call() async {
      await Printing.layoutPdf(
        name: name,
        onLayout: (_) => buildPdf(),
      );
    }

    if (runExternal != null) {
      await runExternal(call);
    } else {
      await call();
    }
  }
}
