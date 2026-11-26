import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show debugPrint;

import 'file_picker_port.dart';
import 'import_service.dart';
import 'mime_sniffer.dart';
import 'picker_cache.dart';

/// Runs the picker inside the "outside the app on purpose" mode of the lock
/// (see `AppLockController.duringExternalActivity`).
typedef ExternalRunner = Future<T> Function<T>(Future<T> Function() run);

/// A picked file that passed the size check, with its type from its bytes.
class PickedItem {
  const PickedItem(this.file, this.mime);

  final PickedPath file;
  final String mime;

  bool get isImage => isImageMime(mime);
}

/// What the picker returned: the files that can be imported, and how many
/// were refused for being over the limit (already deleted from the cache).
class PickOutcome {
  const PickOutcome(this.items, this.tooBig);

  final List<PickedItem> items;
  final int tooBig;

  /// More than one file and every one an image: the user may choose "one
  /// document".
  bool get canCombine => items.length > 1 && items.every((i) => i.isImage);
}

/// The result of [ImportFlow.run].
class ImportOutcome {
  const ImportOutcome({
    required this.saved,
    required this.total,
    required this.photos,
    this.savedIds = const [],
    this.error,
  });

  /// Documents saved.
  final int saved;

  /// Documents the run meant to save.
  final int total;

  /// True when at least one saved document is made of photos.
  final bool photos;

  /// Ids of the documents created by [ImportFlow.run], in order. Empty for
  /// [ImportFlow.runAppend] (no new document was created).
  final List<String> savedIds;

  /// Why it stopped early, or null.
  final Object? error;
}

/// Picks files and imports them, keeping the picker's private cache copies
/// (deviation D1) only as long as needed: each copy is deleted in a `finally`
/// right after it was read, and the plugin's own cleanup runs at the end.
class ImportFlow {
  ImportFlow({
    required this.importer,
    required this.picker,
    required this.cacheDir,
    required this.runExternal,
  });

  final ImportService importer;
  final FilePickerPort picker;
  final Directory cacheDir;
  final ExternalRunner runExternal;

  /// Opens the picker. Null when the user cancels. Files over the limit are
  /// refused here and deleted at once; the others stay in the cache until
  /// [run] or [discard] handles them.
  Future<PickOutcome?> pick() async {
    List<PickedPath>? picked;
    try {
      picked = await runExternal(picker.pickFiles);
      if (picked == null || picked.isEmpty) {
        await _clearPlugin();
        return null;
      }
      debugPrint(
        'file_picker cache files after picking: '
        '${countPickerCacheFiles(cacheDir)}',
      );
      final items = <PickedItem>[];
      var tooBig = 0;
      for (final p in picked) {
        final file = File(p.path);
        if (await file.length() > importLimitBytes) {
          tooBig++;
          _deleteCopy(p);
          continue;
        }
        items.add(PickedItem(p, await _sniff(file, fileName: p.name)));
      }
      return PickOutcome(items, tooBig);
    } catch (_) {
      for (final p in picked ?? const <PickedPath>[]) {
        _deleteCopy(p);
      }
      await _clearPlugin();
      rethrow;
    }
  }

  /// Imports [items]: one document made of all of them ([oneDocument], images
  /// only) or one document per file, one by one, calling [onProgress] with
  /// the number started and the total. Never throws for an import failure:
  /// the outcome carries it. The cache copy of each file is deleted right
  /// after it was read.
  Future<ImportOutcome> run(
    List<PickedItem> items, {
    bool oneDocument = false,
    void Function(int current, int total)? onProgress,
  }) async {
    debugPrint(
      'file_picker cache files before import: '
      '${countPickerCacheFiles(cacheDir)}',
    );
    var saved = 0;
    var photos = false;
    final savedIds = <String>[];
    Object? error;
    final total = oneDocument ? 1 : items.length;
    try {
      if (oneDocument) {
        onProgress?.call(1, 1);
        final files = <PickedFile>[];
        try {
          for (final i in items) {
            files.add(await _read(i));
          }
        } finally {
          for (final i in items) {
            _deleteCopy(i.file);
          }
        }
        final ids = await importer.importFiles(files, asOneDocument: true);
        savedIds.addAll(ids);
        saved = ids.length;
        photos = ids.isNotEmpty;
      } else {
        for (var n = 0; n < items.length; n++) {
          onProgress?.call(n + 1, total);
          final item = items[n];
          try {
            final file = await _read(item);
            final ids = await importer.importFiles([file]);
            savedIds.addAll(ids);
            saved += ids.length;
            if (ids.isNotEmpty && item.isImage) photos = true;
          } finally {
            _deleteCopy(item.file);
          }
        }
      }
    } catch (e) {
      // Each call imports one document, so a failure never carries earlier
      // ones; [saved] already counts them.
      error = e;
    } finally {
      // Whatever is left (after a failure or a cancel), and the plugin's own.
      for (final i in items) {
        _deleteCopy(i.file);
      }
      await _clearPlugin();
      debugPrint(
        'file_picker cache files after import: '
        '${countPickerCacheFiles(cacheDir)}',
      );
    }
    return ImportOutcome(
      saved: saved,
      total: total,
      photos: photos,
      savedIds: savedIds,
      error: error,
    );
  }

  /// Adds [items] (images) as new pages at the end of the document
  /// [documentId] with one [ImportService.appendPages] call. Never throws for
  /// an import failure: the outcome carries it (`saved` is then 0). The cache
  /// copy of each file is deleted right after it was read (D1), and the
  /// plugin's own cleanup runs at the end.
  Future<ImportOutcome> runAppend(
    String documentId,
    List<PickedItem> items,
  ) async {
    debugPrint(
      'file_picker cache files before append: '
      '${countPickerCacheFiles(cacheDir)}',
    );
    var saved = 0;
    Object? error;
    try {
      final files = <PickedFile>[];
      try {
        for (final i in items) {
          files.add(await _read(i));
        }
      } finally {
        for (final i in items) {
          _deleteCopy(i.file);
        }
      }
      await importer.appendPages(documentId, files);
      saved = items.length;
    } catch (e) {
      error = e;
    } finally {
      for (final i in items) {
        _deleteCopy(i.file);
      }
      await _clearPlugin();
      debugPrint(
        'file_picker cache files after append: '
        '${countPickerCacheFiles(cacheDir)}',
      );
    }
    return ImportOutcome(
      saved: saved,
      total: items.length,
      photos: saved > 0,
      error: error,
    );
  }

  /// The user backed out after picking: deletes every cache copy.
  Future<void> discard(List<PickedItem> items) async {
    for (final i in items) {
      _deleteCopy(i.file);
    }
    await _clearPlugin();
  }

  Future<PickedFile> _read(PickedItem item) async => PickedFile(
    name: item.file.name,
    bytes: await File(item.file.path).readAsBytes(),
  );

  Future<String> _sniff(File file, {String? fileName}) async {
    final raf = await file.open();
    try {
      final Uint8List head = await raf.read(sniffLength);
      return sniffMime(head, fileName: fileName);
    } finally {
      await raf.close();
    }
  }

  void _deleteCopy(PickedPath p) {
    try {
      final f = File(p.path);
      if (f.existsSync()) f.deleteSync();
      // The plugin puts each copy in its own numbered folder.
      final parent = f.parent;
      if (parent.path != pickerCacheDir(cacheDir).path &&
          parent.path.startsWith(pickerCacheDir(cacheDir).path) &&
          parent.existsSync() &&
          parent.listSync().isEmpty) {
        parent.deleteSync();
      }
    } catch (e) {
      debugPrint('Could not delete a picked copy (${e.runtimeType})');
    }
  }

  Future<void> _clearPlugin() async {
    try {
      await picker.clearTemporaryFiles();
    } catch (e) {
      debugPrint('Could not clear the picker cache (${e.runtimeType})');
    }
  }
}
