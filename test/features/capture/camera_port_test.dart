// Task 16 (rulings 7 and 8): the camera's temporary file is deleted after the
// read, also when the read fails; the launch sweep removes leftovers.
import 'dart:io';

import 'package:dockeeper/features/capture/camera_port.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  late Directory tmp;
  final sep = Platform.pathSeparator;

  setUp(() => tmp = Directory.systemTemp.createTempSync('camera_port'));
  tearDown(() => tmp.deleteSync(recursive: true));

  File shot(String name, [List<int> bytes = const [0xFF, 0xD8, 0xFF, 1, 2]]) =>
      File('${tmp.path}$sep$name')..writeAsBytesSync(bytes);

  test('reads the bytes and deletes the temporary file', () async {
    final f = shot('CAP1234.jpg');
    final bytes = await readAndDeleteCapture(f.path);
    expect(bytes, [0xFF, 0xD8, 0xFF, 1, 2]);
    expect(f.existsSync(), isFalse);
  });

  test('deletes the file when the read throws, and rethrows', () async {
    final f = shot('CAP1234.jpg');
    await expectLater(
      readAndDeleteCapture(
        f.path,
        read: (_) async => throw const FileSystemException('read failed (test)'),
      ),
      throwsA(isA<FileSystemException>()),
    );
    expect(f.existsSync(), isFalse);
  });

  test('a missing file is an error and leaves nothing behind', () async {
    await expectLater(
      readAndDeleteCapture('${tmp.path}${sep}CAP9.jpg'),
      throwsA(isA<FileSystemException>()),
    );
  });

  test('the count sees only the plugin temporary photos, in the cache root', () {
    expect(countCaptureTempFiles(tmp), 0);
    shot('CAP1.jpg');
    shot('CAP22.jpg');
    shot('other.jpg');
    shot('CAP3.png');
    Directory('${tmp.path}${sep}sub').createSync();
    File('${tmp.path}${sep}sub${sep}CAP4.jpg').writeAsBytesSync([1]);
    expect(countCaptureTempFiles(tmp), 2);
    expect(countCaptureTempFiles(Directory('${tmp.path}${sep}nope')), 0);
  });

  test('permission errors are told apart by the plugin error code', () {
    expect(
      cameraPermissionCodes,
      containsAll(<String>[
        'CameraAccessDenied',
        'CameraAccessDeniedWithoutPrompt',
        'CameraAccessRestricted',
      ]),
    );
    expect(cameraPermissionCodes, isNot(contains('cameraNotFound')));
  });
}
