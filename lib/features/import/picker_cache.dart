import 'dart:io';

/// The folder where the file picker plugin leaves its short-lived copies of
/// picked files (deviation D1): `<cache>/file_picker`.
Directory pickerCacheDir(Directory cache) =>
    Directory('${cache.path}${Platform.pathSeparator}file_picker');

/// How many files are in the picker's cache folder. Only the number, never a
/// name; used for the debug counts that show the copies are deleted.
int countPickerCacheFiles(Directory cache) {
  final dir = pickerCacheDir(cache);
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

/// Deletes everything in the picker's cache folder (any file type). Returns
/// how many files were there. A file that cannot be deleted is skipped.
int sweepPickerCache(Directory cache) {
  final dir = pickerCacheDir(cache);
  final n = countPickerCacheFiles(cache);
  try {
    if (!dir.existsSync()) return 0;
    for (final e in dir.listSync(followLinks: false)) {
      try {
        e.deleteSync(recursive: true);
      } catch (_) {}
    }
  } catch (_) {}
  return n;
}
