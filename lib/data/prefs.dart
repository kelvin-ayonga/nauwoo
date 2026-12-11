import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Small per-device UI settings (last page, sidebar open). Kept apart from
/// the study data so it never travels with a backup or sync.
abstract class Prefs {
  Object? operator [](String key);
  void operator []=(String key, Object? value);
}

/// In memory only; used in tests and until the file has loaded.
class MemoryPrefs implements Prefs {
  final Map<String, Object?> _values = {};

  @override
  Object? operator [](String key) => _values[key];

  @override
  void operator []=(String key, Object? value) => _values[key] = value;
}

/// Saved as JSON beside the study data. Errors are ignored: losing a
/// preference must never stop the app.
class FilePrefs extends MemoryPrefs {
  FilePrefs([this._override]);
  final File? _override;

  Future<File> _file() async =>
      _override ??
      File(
        '${(await getApplicationDocumentsDirectory()).path}/nauwoo_prefs.json',
      );

  Future<void> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return;
      final j = jsonDecode(await f.readAsString());
      if (j is Map<String, dynamic>) {
        for (final e in j.entries) {
          super[e.key] = e.value;
        }
      }
    } catch (_) {}
  }

  @override
  void operator []=(String key, Object? value) {
    super[key] = value;
    _save();
  }

  Future<void> _save() async {
    try {
      final f = await _file();
      await f.writeAsString(jsonEncode(_values));
    } catch (_) {}
  }
}
