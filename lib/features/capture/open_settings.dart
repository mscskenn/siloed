import 'package:flutter/foundation.dart' show debugPrint;
import 'package:flutter/services.dart';

/// Opens this app's page in the phone's settings (to allow the camera again),
/// through the native device channel in `MainActivity.kt`. A failure is
/// reported locally and otherwise ignored: the button then does nothing.
Future<void> openAppSettings({MethodChannel? channel}) async {
  final c = channel ?? const MethodChannel(deviceChannelName);
  try {
    await c.invokeMethod<void>(openSettingsMethod);
  } on PlatformException catch (e) {
    debugPrint('Could not open the app settings (${e.code})');
  } on MissingPluginException {
    debugPrint('Could not open the app settings (no native side)');
  }
}

const String deviceChannelName = 'com.mscskenn.dockeeper/device';
const String openSettingsMethod = 'openAppSettings';
