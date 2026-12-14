import 'dart:io';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/kokoro_bundle_installer.dart';
import 'package:nauwoo/ai/local_model_catalog.dart';
import 'package:nauwoo/ai/local_model_manager.dart';
import 'package:nauwoo/ai/device_probe.dart';
import 'package:nauwoo/ai/llm_settings.dart';
import 'package:nauwoo/data/prefs.dart';

import 'support/local_fakes.dart';

Uint8List _tarBz2(
  Map<String, List<int>> files, {
  List<String> dirs = const [],
  Map<String, String> links = const {},
}) {
  final a = Archive();
  for (final d in dirs) {
    a.add(ArchiveFile('$d/', 0, <int>[])..isFile = false);
  }
  files.forEach((n, c) => a.add(ArchiveFile(n, c.length, c)));
  links.forEach((n, t) {
    final f = ArchiveFile(n, 0, <int>[])..symbolicLink = t;
    a.add(f);
  });
  return Uint8List.fromList(
    BZip2Encoder().encodeBytes(TarEncoder().encodeBytes(a)),
  );
}

Map<String, List<int>> _pack({
  String model = 'model.onnx',
  bool voices = true,
  bool tokens = true,
  bool espeak = true,
}) => {
  'kokoro-en-v0_19/$model': List.filled(64, 1),
  if (voices) 'kokoro-en-v0_19/voices.bin': List.filled(32, 2),
  if (tokens) 'kokoro-en-v0_19/tokens.txt': 'a 1\n'.codeUnits,
  if (espeak) 'kokoro-en-v0_19/espeak-ng-data/en_dict': [9, 9],
};

String _sha(List<int> b) => sha256.convert(b).toString();

void main() {
  late Directory tmp;
  late File lexicon;
  setUp(() async {
    tmp = await Directory.systemTemp.createTemp('kokoro');
    lexicon = File('${tmp.path}/lexicon-en-us.txt')
      ..writeAsStringSync('hello HH AH L OW\n');
  });
  tearDown(() => tmp.delete(recursive: true));

  Future<KokoroModelPaths> run(
    Uint8List archive, {
    String? archiveSha,
    String? lexiconSha,
    Directory? target,
  }) async {
    final f = File('${tmp.path}/kokoro-en-v0_19.tar.bz2')
      ..writeAsBytesSync(archive);
    final bundle = KokoroBundle(
      name: 't',
      archive: LocalModelFile(
        name: 'a',
        url: Uri.parse('https://x.test/a'),
        bytes: archive.length,
        sha256: archiveSha ?? _sha(archive),
      ),
      lexicon: LocalModelFile(
        name: 'l',
        url: Uri.parse('https://x.test/l'),
        bytes: lexicon.lengthSync(),
        sha256: lexiconSha ?? _sha(lexicon.readAsBytesSync()),
      ),
    );
    return const KokoroBundleInstaller().install(
      archive: f,
      lexicon: lexicon,
      target: target ?? Directory('${tmp.path}/nauwoo_models/kokoro'),
      bundle: bundle,
    );
  }

  test('real bundle metadata is pinned and the speakers are right', () {
    expect(kKokoroBundle.archive.name, 'kokoro-en-v0_19.tar.bz2');
    expect(kKokoroBundle.archive.sha256, hasLength(64));
    expect(kKokoroBundle.lexicon.sha256, hasLength(64));
    expect(kKokoroBundle.archive.url.host, 'github.com');
    // Id 8 is bf_isabella (a woman); Jack must be a man.
    expect(jillSpeakerId, 0);
    expect(jackSpeakerId, 5);
    expect(jackSpeakerId, lessThan(kokoroSpeakerCount));
  });

  test('extracts into nauwoo_models/kokoro, strips the root folder', () async {
    final paths = await run(_tarBz2(_pack()));
    final dir = '${tmp.path}/nauwoo_models/kokoro';
    expect(paths.dir, dir);
    expect(File('$dir/model.onnx').existsSync(), isTrue);
    expect(File('$dir/voices.bin').readAsBytesSync(), List.filled(32, 2));
    expect(File('$dir/tokens.txt').existsSync(), isTrue);
    expect(File('$dir/espeak-ng-data/en_dict').existsSync(), isTrue);
    expect(File('$dir/lexicon-en-us.txt').existsSync(), isTrue);
    expect(KokoroModelPaths.at(dir), isNotNull);
  });

  test('the archive is deleted and no staging folder is left', () async {
    await run(_tarBz2(_pack()));
    expect(File('${tmp.path}/kokoro-en-v0_19.tar.bz2').existsSync(), isFalse);
    final left = Directory('${tmp.path}/nauwoo_models')
        .listSync()
        .map((e) => e.path.split('/').last);
    expect(left, ['kokoro']);
  });

  test('the int8 model name is accepted too', () async {
    final paths = await run(_tarBz2(_pack(model: 'model.int8.onnx')));
    expect(paths.model, endsWith('model.int8.onnx'));
  });

  test('a wrong SHA-256 is refused and the file discarded', () async {
    final a = _tarBz2(_pack());
    await expectLater(
      run(a, archiveSha: _sha([1, 2, 3])),
      throwsA(
        isA<KokoroInstallException>().having(
          (e) => e.message,
          'm',
          contains('checksum'),
        ),
      ),
    );
    expect(File('${tmp.path}/kokoro-en-v0_19.tar.bz2').existsSync(), isFalse);
    expect(Directory('${tmp.path}/nauwoo_models/kokoro').existsSync(), isFalse);
  });

  test('a wrong lexicon hash is refused', () async {
    await expectLater(
      run(_tarBz2(_pack()), lexiconSha: _sha([0])),
      throwsA(isA<KokoroInstallException>()),
    );
  });

  test('zip-slip: ../ entries are refused and nothing escapes', () async {
    final evil = _tarBz2({
      ..._pack(),
      'kokoro-en-v0_19/../../escaped.txt': [1],
    });
    await expectLater(run(evil), throwsA(isA<KokoroInstallException>()));
    expect(File('${tmp.parent.path}/escaped.txt').existsSync(), isFalse);
    expect(File('${tmp.path}/escaped.txt').existsSync(), isFalse);
    expect(Directory('${tmp.path}/nauwoo_models/kokoro').existsSync(), isFalse);
  });

  test('zip-slip: absolute paths are refused', () async {
    final evil = _tarBz2({
      ..._pack(),
      '/tmp/nauwoo_abs_evil.txt': [1],
    });
    await expectLater(run(evil), throwsA(isA<KokoroInstallException>()));
    expect(File('/tmp/nauwoo_abs_evil.txt').existsSync(), isFalse);
  });

  test('links are refused', () async {
    final evil = _tarBz2(_pack(), links: {'kokoro-en-v0_19/link': '/etc'});
    await expectLater(run(evil), throwsA(isA<KokoroInstallException>()));
  });

  for (final c in [
    ('model', _pack(model: 'other.onnx'), 'model.onnx'),
    ('voices', _pack(voices: false), 'voices.bin'),
    ('tokens', _pack(tokens: false), 'tokens.txt'),
    ('espeak-ng-data', _pack(espeak: false), 'espeak-ng-data'),
  ]) {
    test(
      'a pack without ${c.$1} is rejected and nothing is installed',
      () async {
        await expectLater(
          run(_tarBz2(c.$2)),
          throwsA(
            isA<KokoroInstallException>().having(
              (e) => e.message,
              'm',
              contains(c.$3),
            ),
          ),
        );
        expect(
          Directory('${tmp.path}/nauwoo_models/kokoro').existsSync(),
          isFalse,
        );
      },
    );
  }

  test('installing again replaces the old pack in one step', () async {
    final dir = Directory('${tmp.path}/nauwoo_models/kokoro');
    await run(_tarBz2(_pack()));
    File('${dir.path}/stale.txt').writeAsStringSync('old');
    lexicon.writeAsStringSync('hello HH AH L OW\n'); // same content
    await run(_tarBz2(_pack()));
    expect(File('${dir.path}/stale.txt').existsSync(), isFalse);
    expect(File('${dir.path}/model.onnx').existsSync(), isTrue);
  });

  group('manager installs natural voices', () {
    late Uint8List archive;
    late KokoroBundle bundle;
    late Directory root;
    late Map<String, Uint8List> files;
    setUp(() {
      archive = _tarBz2(_pack());
      final lex = Uint8List.fromList('hello HH AH L OW\n'.codeUnits);
      LocalModelFile f(String n, Uint8List b) => LocalModelFile(
        name: n,
        url: Uri.parse('https://x.test/$n'),
        bytes: b.length,
        sha256: _sha(b),
      );
      bundle = KokoroBundle(
        name: 'tiny',
        archive: f('k.tar.bz2', archive),
        lexicon: f('lexicon-en-us.txt', lex),
      );
      root = Directory.systemTemp.createTempSync('vm');
      files = {'k.tar.bz2': archive, 'lexicon-en-us.txt': lex};
    });
    tearDown(() => root.deleteSync(recursive: true));
    LocalModelManager make({int? free}) => LocalModelManager(
      includeVoices: false,
      voicePack: bundle,
      rootDir: () async => root,
      downloader: FakeDownloader(files),
      probe: FakeDeviceProbe(
        ramBytes: 8 << 30,
        freeDiskBytes: free ?? 100 << 30,
      ),
      settings: AiSettings(MemoryPrefs()),
    );

    test(
      'downloads, verifies, installs; survives a relaunch; can be deleted',
      () async {
        final m = make();
        await m.init();
        expect(m.hasNaturalVoices, isFalse);
        await m.installNaturalVoicesOnly();
        expect(m.voiceState, isA<Ready>());
        expect(m.kokoroPaths, isNotNull);
        expect(File(m.kokoroPaths!.model).existsSync(), isTrue);
        expect(
          File('${root.path}/nauwoo_models/.kokoro-download').existsSync(),
          isFalse,
        );

        final again = make();
        await again.init();
        expect(again.hasNaturalVoices, isTrue);

        await again.deleteNaturalVoices();
        expect(again.hasNaturalVoices, isFalse);
        expect(
          Directory('${root.path}/nauwoo_models/kokoro').existsSync(),
          isFalse,
        );
      },
    );

    test('not enough space says so and downloads nothing', () async {
      final m = make(free: 1000);
      await m.init();
      await m.installNaturalVoicesOnly();
      final s = m.voiceState;
      expect(s, isA<LocalModelError>());
      expect((s as LocalModelError).message, contains('space'));
    });

    test('a corrupted download is refused with a clear error', () async {
      files['k.tar.bz2'] = Uint8List.fromList(archive.reversed.toList());
      final m = make();
      await m.init();
      await m.installNaturalVoicesOnly();
      expect(m.voiceState, isA<LocalModelError>());
      expect(m.hasNaturalVoices, isFalse);
    });
  });
}
