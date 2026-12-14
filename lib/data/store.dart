import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:path_provider/path_provider.dart';

import '../domain/models.dart';

class StoreSnapshot {
  StoreSnapshot({
    this.materials = const [],
    this.cards = const [],
    this.reviewDays = const [],
    this.folders = const [],
    this.reviewCounts = const {},
    this.focusMinutes = const {},
    this.quizResults = const [],
    this.podcasts = const [],
    this.socratic = true,
  });
  final List<StudyMaterial> materials;
  final List<Folder> folders;
  final List<Flashcard> cards;

  /// Days (yyyy-MM-dd) on which at least one card was reviewed; drives streaks.
  final List<String> reviewDays;

  /// Cards reviewed per day (yyyy-MM-dd).
  final Map<String, int> reviewCounts;

  /// Minutes of completed focus sessions per day.
  final Map<String, int> focusMinutes;
  final List<QuizResult> quizResults;
  final List<Podcast> podcasts;

  /// Socratic guidance in study and quiz modes.
  final bool socratic;
}

/// Local-first persistence: a single portable JSON file.
abstract class Store {
  Future<StoreSnapshot> load();
  Future<void> save(StoreSnapshot snapshot);

  /// Copies the file at [sourcePath] into app storage and returns its stored name.
  Future<String> saveMedia(String sourcePath);

  /// Stores [bytes] as a new media file ending in [extension] (e.g. ".png")
  /// and returns its stored name.
  Future<String> saveMediaBytes(Uint8List bytes, String extension);

  /// The bytes of a stored media file, or null if it is gone.
  Future<Uint8List?> readMedia(String name);

  /// Absolute path of a stored media file (valid after [load]).
  String mediaPath(String name);

  Future<void> deleteMedia(String name);
}

class FileStore implements Store {
  FileStore([this._fileOverride]);
  final File? _fileOverride;

  Directory? _mediaDir;

  Future<File> _file() async {
    final f =
        _fileOverride ??
        File(
          '${(await getApplicationDocumentsDirectory()).path}/nauwoo_data.json',
        );
    _mediaDir ??= Directory('${f.parent.path}/media');
    return f;
  }

  @override
  Future<String> saveMedia(String sourcePath) async {
    await _file();
    final dir = _mediaDir!;
    await dir.create(recursive: true);
    final dot = sourcePath.lastIndexOf('.');
    final ext = dot > sourcePath.lastIndexOf('/') && dot != -1
        ? sourcePath.substring(dot)
        : '';
    final name = '${DateTime.now().microsecondsSinceEpoch}$ext';
    await File(sourcePath).copy('${dir.path}/$name');
    return name;
  }

  @override
  Future<String> saveMediaBytes(Uint8List bytes, String extension) async {
    await _file();
    final dir = _mediaDir!;
    await dir.create(recursive: true);
    final name =
        '${DateTime.now().microsecondsSinceEpoch}-${_counter++}$extension';
    await File('${dir.path}/$name').writeAsBytes(bytes);
    return name;
  }

  int _counter = 0;

  @override
  Future<Uint8List?> readMedia(String name) async {
    await _file();
    final f = File(mediaPath(name));
    return await f.exists() ? f.readAsBytes() : null;
  }

  @override
  String mediaPath(String name) => '${_mediaDir!.path}/$name';

  @override
  Future<void> deleteMedia(String name) async {
    final f = File(mediaPath(name));
    if (await f.exists()) await f.delete();
  }

  @override
  Future<StoreSnapshot> load() async {
    final f = await _file();
    if (!await f.exists()) return StoreSnapshot();
    try {
      final j = jsonDecode(await f.readAsString()) as Map<String, dynamic>;
      return StoreSnapshot(
        materials: (j['materials'] as List)
            .map((e) => StudyMaterial.fromJson(e as Map<String, dynamic>))
            .toList(),
        cards: (j['cards'] as List)
            .map((e) => Flashcard.fromJson(e as Map<String, dynamic>))
            .toList(),
        reviewDays: (j['reviewDays'] as List? ?? const []).cast<String>(),
        folders: ((j['folders'] as List?) ?? const [])
            .map((e) => Folder.fromJson(e as Map<String, dynamic>))
            .toList(),
        reviewCounts: {
          for (final e in ((j['reviewCounts'] as Map?) ?? const {}).entries)
            e.key as String: e.value as int,
        },
        focusMinutes: {
          for (final e in ((j['focusMinutes'] as Map?) ?? const {}).entries)
            e.key as String: e.value as int,
        },
        quizResults: ((j['quizResults'] as List?) ?? const [])
            .map((e) => QuizResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        podcasts: ((j['podcasts'] as List?) ?? const [])
            .map((e) => Podcast.fromJson(e as Map<String, dynamic>))
            .toList(),
        socratic: j['socratic'] as bool? ?? true,
      );
    } catch (_) {
      // Corrupt file: keep it for recovery and start fresh.
      await f.rename('${f.path}.corrupt');
      return StoreSnapshot();
    }
  }

  @override
  Future<void> save(StoreSnapshot s) async {
    final f = await _file();
    final tmp = File('${f.path}.tmp');
    await tmp.writeAsString(
      jsonEncode({
        'version': 1,
        'materials': s.materials.map((m) => m.toJson()).toList(),
        'cards': s.cards.map((c) => c.toJson()).toList(),
        'reviewDays': s.reviewDays,
        'folders': s.folders.map((f) => f.toJson()).toList(),
        'reviewCounts': s.reviewCounts,
        'focusMinutes': s.focusMinutes,
        'quizResults': s.quizResults.map((r) => r.toJson()).toList(),
        'podcasts': s.podcasts.map((p) => p.toJson()).toList(),
        'socratic': s.socratic,
      }),
    );
    await tmp.rename(f.path);
  }
}

class MemoryStore implements Store {
  StoreSnapshot _s = StoreSnapshot();
  final Map<String, String> _media = {};

  @override
  Future<String> saveMedia(String sourcePath) async {
    final name = 'media-${_media.length}-${sourcePath.split('/').last}';
    _media[name] = sourcePath;
    return name;
  }

  final Map<String, Uint8List> bytesOf = {};

  @override
  Future<Uint8List?> readMedia(String name) async => bytesOf[name];

  @override
  Future<String> saveMediaBytes(Uint8List bytes, String extension) async {
    final name = 'media-${_media.length}$extension';
    _media[name] = name;
    bytesOf[name] = bytes;
    return name;
  }

  @override
  String mediaPath(String name) => _media[name] ?? name;

  @override
  Future<void> deleteMedia(String name) async {
    _media.remove(name);
    bytesOf.remove(name);
  }

  @override
  Future<StoreSnapshot> load() async => _s;
  @override
  Future<void> save(StoreSnapshot snapshot) async => _s = snapshot;
}
