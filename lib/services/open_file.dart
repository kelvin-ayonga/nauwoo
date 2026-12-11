import 'dart:async';

import 'package:flutter/services.dart';

/// Hears about files the operating system hands to the app (double-clicking a
/// .woo in Finder, "Open with Nauwoo"). Only macOS sends these for now; on
/// other platforms the calls find nothing and do nothing.
class OpenFileChannel {
  static const _channel = MethodChannel('nauwoo/open_file');

  /// Calls [onOpen] with the path of each file opened, including one that
  /// opened the app before it was ready.
  static void listen(void Function(String path) onOpen) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'open' && call.arguments is String) {
        onOpen(call.arguments as String);
      }
      return null;
    });
    unawaited(
      _channel
          .invokeMethod<String>('initial')
          .then((path) {
            if (path != null) onOpen(path);
          })
          .catchError((Object _) {}),
    );
  }
}
