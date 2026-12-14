/// The offline "Natural Voices" pack: Kokoro-82M (English, v0.19) for
/// sherpa-onnx, Apache-2.0.
///
/// URLs, sizes and SHA-256 hashes are those published on the sherpa-onnx
/// `tts-models` GitHub release (read on 2026-12-14); the lexicon's hash was
/// also recomputed from the downloaded file. sherpa-onnx 2.x no longer
/// bundles espeak-ng, so English Kokoro needs `lexicon-en-us.txt` from the
/// same release next to the archive; the `espeak-ng-data/` folder inside the
/// archive is checked for but not used.
library;

import 'dart:io';
import 'dart:isolate';

import 'package:archive/archive_io.dart';
import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'local_model_catalog.dart';

const _release =
    'https://github.com/k2-fsa/sherpa-onnx/releases/download/tts-models';

class KokoroBundle {
  const KokoroBundle({
    required this.name,
    required this.archive,
    required this.lexicon,
  });
  final String name;
  final LocalModelFile archive;
  final LocalModelFile lexicon;

  List<LocalModelFile> get files => [archive, lexicon];
  int get totalBytes => archive.bytes + lexicon.bytes;

  /// Free space needed: the archive, the unpacked files, and headroom.
  int get requiredFreeBytes => totalBytes * 2 + 64 * 1024 * 1024;
}

final KokoroBundle kKokoroBundle = KokoroBundle(
  name: 'Natural voices (Kokoro)',
  archive: LocalModelFile(
    name: 'kokoro-en-v0_19.tar.bz2',
    url: Uri.parse('$_release/kokoro-en-v0_19.tar.bz2'),
    bytes: 319625534,
    sha256: '912804855a04745fa77a30be545b3f9a5d15c4d66db00b88cbcd4921df605ac7',
  ),
  lexicon: LocalModelFile(
    name: 'lexicon-en-us.txt',
    url: Uri.parse('$_release/lexicon-en-us.txt'),
    bytes: 6305773,
    sha256: '8b67ae549a465eee78f92ecb74644ad90c3c58ce65f19c68baf85878a10ef73a',
  ),
);

/// Speaker ids in kokoro-en-v0_19 (11 voices): 0 af, 1 af_bella,
/// 2 af_nicole, 3 af_sarah, 4 af_sky, 5 am_adam, 6 am_michael, 7 bf_emma,
/// 8 bf_isabella, 9 bm_george, 10 bm_lewis. Id 8 is a British woman, so Jack
/// is 5 (am_adam), not 8.
const int jillSpeakerId = 0;
const int jackSpeakerId = 5;
const int kokoroSpeakerCount = 11;

/// Where an installed voice pack's files are.
class KokoroModelPaths {
  const KokoroModelPaths({
    required this.dir,
    required this.model,
    required this.voices,
    required this.tokens,
    required this.lexicon,
  });
  final String dir;
  final String model;
  final String voices;
  final String tokens;
  final String lexicon;

  /// The pack at [dir] if it is complete, else null.
  static KokoroModelPaths? at(String dir) {
    String? first(List<String> names) {
      for (final n in names) {
        if (File(p.join(dir, n)).existsSync()) return p.join(dir, n);
      }
      return null;
    }

    final model = first(['model.int8.onnx', 'model.onnx']);
    final voices = first(['voices.bin']);
    final tokens = first(['tokens.txt']);
    final lexicon = first(['lexicon-en-us.txt']);
    if (model == null || voices == null || tokens == null || lexicon == null) {
      return null;
    }
    if (!Directory(p.join(dir, 'espeak-ng-data')).existsSync()) return null;
    return KokoroModelPaths(
      dir: dir,
      model: model,
      voices: voices,
      tokens: tokens,
      lexicon: lexicon,
    );
  }
}

class KokoroInstallException implements Exception {
  KokoroInstallException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Unpacks a downloaded Kokoro archive. Runs in its own isolate so
/// decompressing 300 MB never stalls the UI.
class KokoroBundleInstaller {
  const KokoroBundleInstaller();

  /// Checks [archive] and [lexicon] against [bundle]'s hashes, unpacks the
  /// archive into a staging folder beside [target], checks the contents, and
  /// moves it into place in one step. The archive file is deleted on success.
  Future<KokoroModelPaths> install({
    required File archive,
    required File lexicon,
    required Directory target,
    required KokoroBundle bundle,
  }) async {
    try {
      await Isolate.run(
        () => installSync(
          archivePath: archive.path,
          lexiconPath: lexicon.path,
          targetPath: target.path,
          archiveSha: bundle.archive.sha256,
          lexiconSha: bundle.lexicon.sha256,
        ),
      );
    } on KokoroInstallException {
      rethrow;
    } on RemoteError catch (e) {
      throw KokoroInstallException(
        'The voice pack could not be unpacked. ($e)',
      );
    }
    return KokoroModelPaths.at(target.path)!;
  }

  /// The work of [install], callable directly.
  static Future<void> installSync({
    required String archivePath,
    required String lexiconPath,
    required String targetPath,
    required String archiveSha,
    required String lexiconSha,
  }) async {
    if (await _sha(archivePath) != archiveSha) {
      File(archivePath).deleteSync();
      throw KokoroInstallException(
        'The voice pack did not match its checksum, so it was discarded. '
        'Download it again.',
      );
    }
    if (await _sha(lexiconPath) != lexiconSha) {
      File(lexiconPath).deleteSync();
      throw KokoroInstallException(
        'The pronunciation file did not match its checksum, so it was '
        'discarded. Download it again.',
      );
    }
    final target = Directory(targetPath);
    final parent = target.parent..createSync(recursive: true);
    final staging = Directory(
      p.join(parent.path, '.${p.basename(targetPath)}.staging'),
    );
    if (staging.existsSync()) staging.deleteSync(recursive: true);
    staging.createSync(recursive: true);
    try {
      _extract(archivePath, staging);
      File(lexiconPath).copySync(p.join(staging.path, 'lexicon-en-us.txt'));
      final missing = _missing(staging.path);
      if (missing != null) {
        throw KokoroInstallException(
          'The voice pack is incomplete: $missing is missing.',
        );
      }
      // One move into place; the old copy, if any, is set aside first.
      final old = Directory('${target.path}.old');
      if (old.existsSync()) old.deleteSync(recursive: true);
      if (target.existsSync()) target.renameSync(old.path);
      staging.renameSync(target.path);
      if (old.existsSync()) old.deleteSync(recursive: true);
    } finally {
      if (staging.existsSync()) staging.deleteSync(recursive: true);
    }
    File(archivePath).deleteSync();
  }

  static String? _missing(String dir) {
    bool has(String n) => File(p.join(dir, n)).existsSync();
    if (!has('model.int8.onnx') && !has('model.onnx')) {
      return 'model.onnx';
    }
    for (final n in ['voices.bin', 'tokens.txt', 'lexicon-en-us.txt']) {
      if (!has(n)) return n;
    }
    if (!Directory(p.join(dir, 'espeak-ng-data')).existsSync()) {
      return 'espeak-ng-data';
    }
    return null;
  }

  static Future<String> _sha(String path) async =>
      (await sha256.bind(File(path).openRead()).first).toString();

  /// Streams the .tar.bz2 to disk. Every entry's path is resolved against
  /// the staging folder and refused if it leaves it (zip-slip), is absolute,
  /// or is a link. A single top-level folder in the archive is dropped.
  static void _extract(String archivePath, Directory staging) {
    final root = p.canonicalize(staging.path);
    final input = BZip2Decoder().decodeLazy(InputFileStream(archivePath));
    String? top;
    try {
      TarDecoder().decodeStream(
        input,
        keepEntries: false,
        callback: (entry) {
          if (entry.isSymbolicLink) {
            throw KokoroInstallException(
              'The voice pack contains a link, which is not allowed.',
            );
          }
          final raw = entry.name.replaceAll('\\', '/');
          if (raw.isEmpty || raw.startsWith('/') || p.isAbsolute(raw)) {
            throw KokoroInstallException('The voice pack has an unsafe path.');
          }
          final parts = raw.split('/').where((s) => s.isNotEmpty && s != '.');
          if (parts.contains('..')) {
            throw KokoroInstallException('The voice pack has an unsafe path.');
          }
          var rel = parts.toList();
          if (rel.isEmpty) return;
          top ??= rel.first;
          // A lone root folder (kokoro-en-v0_19/) is stripped.
          if (rel.first == top && (rel.length > 1 || !entry.isFile)) {
            rel = rel.sublist(1);
          }
          if (rel.isEmpty) return;
          final dest = p.canonicalize(p.joinAll([staging.path, ...rel]));
          if (dest != root && !p.isWithin(root, dest)) {
            throw KokoroInstallException('The voice pack has an unsafe path.');
          }
          if (!entry.isFile) {
            Directory(dest).createSync(recursive: true);
            return;
          }
          File(dest).parent.createSync(recursive: true);
          final out = OutputFileStream(dest);
          try {
            entry.writeContent(out);
          } finally {
            out.closeSync();
          }
        },
      );
    } finally {
      input.closeSync();
    }
  }
}
