import 'dart:async';

import 'package:flutter/services.dart';

/// Errors reported by the Android share bridge before bytes reach Dart.
enum IncomingShareError { tooLarge, unreadable }

/// A file shared into Siloed from another app, held in memory only.
class IncomingShare {
  const IncomingShare({
    required this.fileName,
    this.bytes,
    this.extraText,
    this.error,
  });

  final String fileName;
  final Uint8List? bytes;
  final String? extraText;
  final IncomingShareError? error;
}

/// Platform seam for receiving PDFs shared via Android `ACTION_SEND`.
abstract class IncomingSharePort {
  Future<IncomingShare?> takeInitial();
  Stream<IncomingShare> get onShare;
  void dispose();
}

/// MethodChannel-backed [IncomingSharePort] over `dockeeper/incoming_share`.
class PlatformIncomingSharePort implements IncomingSharePort {
  PlatformIncomingSharePort({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(_channelName) {
    _channel.setMethodCallHandler(_onMethodCall);
  }

  static const String _channelName = 'dockeeper/incoming_share';
  static const String _fallbackFileName = 'shared.pdf';

  final MethodChannel _channel;
  final StreamController<IncomingShare> _controller =
      StreamController<IncomingShare>.broadcast();
  bool _disposed = false;

  @override
  Stream<IncomingShare> get onShare => _controller.stream;

  @override
  Future<IncomingShare?> takeInitial() async {
    if (_disposed) return null;
    try {
      final raw = await _channel.invokeMethod<Object?>('takePendingShare');
      if (_disposed || raw is! Map<Object?, Object?>) return null;
      return _decodeMap(raw);
    } on MissingPluginException {
      return null;
    }
  }

  Future<dynamic> _onMethodCall(MethodCall call) async {
    if (_disposed) return null;
    if (call.method == 'onIncomingShare') {
      final args = call.arguments;
      if (args is Map<Object?, Object?> && !_controller.isClosed) {
        _controller.add(_decodeMap(args));
      }
    }
    return null;
  }

  IncomingShare _decodeMap(Map<Object?, Object?> map) {
    final rawName = map['fileName'];
    final fileName = rawName is String && rawName.trim().isNotEmpty
        ? rawName
        : _fallbackFileName;

    final rawBytes = map['bytes'];
    final Uint8List? bytes;
    if (rawBytes is Uint8List) {
      bytes = rawBytes;
    } else if (rawBytes is List<int>) {
      bytes = Uint8List.fromList(rawBytes);
    } else {
      bytes = null;
    }

    final rawExtra = map['extraText'];
    final extraText = rawExtra is String ? rawExtra : null;

    final error = switch (map['error']) {
      'too_large' => IncomingShareError.tooLarge,
      'unreadable' => IncomingShareError.unreadable,
      String() => IncomingShareError.unreadable,
      _ => null,
    };

    return IncomingShare(
      fileName: fileName,
      bytes: bytes,
      extraText: extraText,
      error: error,
    );
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _channel.setMethodCallHandler(null);
    unawaited(_controller.close());
  }
}
