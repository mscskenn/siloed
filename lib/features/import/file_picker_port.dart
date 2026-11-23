import 'package:file_picker/file_picker.dart';

/// A file the picker left in the app's private cache (deviation D1). The
/// caller reads it, then deletes it.
class PickedPath {
  const PickedPath({required this.path, required this.name, required this.size});

  final String path;
  final String name;

  /// Size in bytes, as the picker reports it.
  final int size;
}

/// The system file picker, behind a seam so tests can use a fake.
abstract class FilePickerPort {
  /// Opens the system picker (several files, any type). Null when the user
  /// cancels. Files are not read into memory here.
  Future<List<PickedPath>?> pickFiles();

  /// Deletes the plugin's own temporary copies.
  Future<void> clearTemporaryFiles();
}

/// The real picker: Android's system document picker through `file_picker`.
/// It needs no storage permission.
class SystemFilePicker implements FilePickerPort {
  const SystemFilePicker();

  @override
  Future<List<PickedPath>?> pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      allowMultiple: true,
      type: FileType.any,
      withData: false,
      // Originals stay byte for byte (CLAUDE.md rule 1). 0 means the plugin
      // must not re-compress picked images; older file_picker releases
      // compressed by default, so this is pinned here and not left to the
      // default of a future version.
      compressionQuality: 0,
    );
    if (result == null) return null;
    return [
      for (final f in result.files)
        if (f.path != null)
          PickedPath(path: f.path!, name: f.name, size: f.size),
    ];
  }

  @override
  Future<void> clearTemporaryFiles() async {
    await FilePicker.platform.clearTemporaryFiles();
  }
}
