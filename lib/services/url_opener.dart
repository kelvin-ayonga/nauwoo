import 'dart:io';

import 'package:flutter/services.dart';

/// Opens a web address in the person's browser.
///
/// iOS and macOS answer on the `nauwoo/open_url` channel (see their
/// AppDelegate); other desktop platforms use the system's open command.
abstract class UrlOpener {
  static const _channel = MethodChannel('nauwoo/open_url');

  /// Swap in a fake in tests.
  static Future<bool> Function(String url) open = _open;

  static Future<bool> _open(String url) async {
    final u = Uri.tryParse(url);
    if (u == null || !(u.scheme == 'http' || u.scheme == 'https')) return false;
    try {
      if (Platform.isIOS || Platform.isMacOS) {
        return await _channel.invokeMethod<bool>('open', url) ?? false;
      }
      final r = Platform.isWindows
          ? await Process.run('rundll32', ['url.dll,FileProtocolHandler', url])
          : await Process.run('xdg-open', [url]);
      return r.exitCode == 0;
    } catch (_) {
      return false;
    }
  }
}
