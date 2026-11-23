import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:camera/camera.dart';
import 'package:material_ui/material_ui.dart';

/// Why the camera could not be used.
enum CameraProblemKind {
  /// The phone has not given the app the camera permission (denied, denied
  /// without a prompt, or restricted).
  permissionDenied,

  /// Anything else: no camera, the camera is busy, a failed shot.
  failed,
}

class CameraProblem implements Exception {
  const CameraProblem(this.kind, [this.detail = '']);

  final CameraProblemKind kind;

  /// A plugin error code only, never shown and never containing content.
  final String detail;

  @override
  String toString() => 'CameraProblem($kind, $detail)';
}

/// The camera, behind a seam so widget tests can use a fake (the same idea as
/// `FilePickerPort`). One port is one viewfinder visit: [open], then any
/// number of [takePicture] calls, then [dispose].
abstract class CameraPort {
  /// Opens the back camera. Throws [CameraProblem].
  Future<void> open();

  /// The live preview, sized by its own aspect ratio. Only valid after [open].
  Widget buildPreview(BuildContext context);

  /// Takes one photo at full resolution and returns the JPEG exactly as the
  /// camera made it. The plugin's temporary file is deleted before this
  /// returns (deviation D1). Throws [CameraProblem].
  Future<Uint8List> takePicture();

  /// Releases the camera. Safe to call more than once.
  Future<void> dispose();
}

/// Makes a camera port. [cacheDir] is where the plugin leaves its temporary
/// file.
typedef CameraPortFactory = CameraPort Function(Directory cacheDir);

/// The plugin's temporary photo: `<cache>/CAP<number>.jpg`, straight in the
/// app's cache folder (camera_android_camerax 0.7.6+2, ImageCaptureProxyApi:
/// `File.createTempFile("CAP", ".jpg", context.getCacheDir())`). The launch
/// sweep deletes every `.jpg` in the cache folder, so a leftover is removed
/// at the next unlock.
bool isCaptureTempFile(FileSystemEntity e) {
  if (e is! File) return false;
  final name = e.uri.pathSegments.last;
  return name.startsWith('CAP') && name.toLowerCase().endsWith('.jpg');
}

/// How many camera temporary files are in [cacheDir]. Only the number, never
/// a name (debug counts for the phone check).
int countCaptureTempFiles(Directory cacheDir) {
  try {
    if (!cacheDir.existsSync()) return 0;
    return cacheDir.listSync(followLinks: false).where(isCaptureTempFile).length;
  } catch (_) {
    return 0;
  }
}

/// Reads the plugin's temporary photo and deletes it, also when the read
/// fails (deviation D1). [read] is only for tests.
Future<Uint8List> readAndDeleteCapture(
  String path, {
  Future<Uint8List> Function(File file)? read,
}) async {
  final file = File(path);
  try {
    return await (read ?? (f) => f.readAsBytes())(file);
  } finally {
    try {
      if (file.existsSync()) file.deleteSync();
    } catch (e) {
      debugPrint('Could not delete the camera temp file (${e.runtimeType})');
    }
  }
}

/// Error codes the camera plugin uses for a missing permission.
const Set<String> cameraPermissionCodes = {
  'CameraAccessDenied',
  'CameraAccessDeniedWithoutPrompt',
  'CameraAccessRestricted',
};

/// The real camera: `camera` 0.12 (CameraX), the back lens, the largest photo
/// size (12 MP on the HONOR X9c), no audio, JPEG.
class SystemCameraPort implements CameraPort {
  SystemCameraPort(this.cacheDir);

  final Directory cacheDir;
  CameraController? _controller;

  @override
  Future<void> open() async {
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) {
        throw const CameraProblem(CameraProblemKind.failed, 'no camera');
      }
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final controller = CameraController(
        back,
        ResolutionPreset.max,
        enableAudio: false,
        imageFormatGroup: ImageFormatGroup.jpeg,
      );
      _controller = controller;
      await controller.initialize();
    } on CameraException catch (e) {
      await dispose();
      throw CameraProblem(
        cameraPermissionCodes.contains(e.code)
            ? CameraProblemKind.permissionDenied
            : CameraProblemKind.failed,
        e.code,
      );
    }
  }

  @override
  Widget buildPreview(BuildContext context) => CameraPreview(_controller!);

  @override
  Future<Uint8List> takePicture() async {
    final controller = _controller;
    if (controller == null || !controller.value.isInitialized) {
      throw const CameraProblem(CameraProblemKind.failed, 'not open');
    }
    debugPrint(
      'camera temp files before the shot: ${countCaptureTempFiles(cacheDir)}',
    );
    final XFile shot;
    try {
      shot = await controller.takePicture();
    } on CameraException catch (e) {
      throw CameraProblem(CameraProblemKind.failed, e.code);
    }
    try {
      return await readAndDeleteCapture(shot.path);
    } finally {
      debugPrint(
        'camera temp files after reading the shot: '
        '${countCaptureTempFiles(cacheDir)}',
      );
    }
  }

  @override
  Future<void> dispose() async {
    final c = _controller;
    _controller = null;
    try {
      await c?.dispose();
    } catch (e) {
      debugPrint('Closing the camera failed (${e.runtimeType})');
    }
  }
}
