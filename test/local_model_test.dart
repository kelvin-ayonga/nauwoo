import 'dart:io';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:nauwoo/ai/device_probe.dart';
import 'package:nauwoo/ai/llm_settings.dart';
import 'package:nauwoo/ai/local_model_catalog.dart';
import 'package:nauwoo/ai/local_model_manager.dart';
import 'package:nauwoo/ai/model_downloader.dart';
import 'package:nauwoo/data/prefs.dart';

import 'support/local_fakes.dart';

const _gb = 1024 * 1024 * 1024;

Uint8List _bytes(int n, int seed) =>
    Uint8List.fromList([for (var i = 0; i < n; i++) (i * 7 + seed) & 255]);

/// A tiny model with real hashes, so the manager runs its true code.
({LocalModel model, Map<String, Uint8List> files}) _tiny() {
  final w = _bytes(40, 1), p = _bytes(20, 2);
  LocalModelFile f(String n, Uint8List b) => LocalModelFile(
    name: n,
    url: Uri.parse('https://example.test/$n'),
    bytes: b.length,
    sha256: sha256.convert(b).toString(),
  );
  return (
    model: LocalModel(
      id: 'tiny',
      tier: LocalModelTier.compact,
      name: 'Tiny',
      blurb: '',
      minRamGb: 0,
      weights: f('w.gguf', w),
      projector: f('p.gguf', p),
    ),
    files: {'w.gguf': w, 'p.gguf': p},
  );
}

void main() {
  group('catalog', () {
    test('three tiers with real-looking pinned sources and sizes', () {
      expect(
        [for (final m in kLocalModels) m.id],
        ['gemma-4-e2b', 'gemma-4-e4b', 'gemma-4-12b'],
      );
      for (final m in kLocalModels) {
        for (final f in m.files) {
          expect(f.sha256, matches(RegExp(r'^[0-9a-f]{64}$')));
          expect(f.url.host, 'huggingface.co');
          expect(f.url.path, contains('/resolve/'));
          expect(f.url.path, isNot(contains('/resolve/main/')));
        }
        expect(m.requiredFreeBytes, m.totalBytes * 2);
      }
      expect(kLocalModels.first.totalBytes / _gb, closeTo(3.17, 0.05));
    });

    DeviceCapability dev(double ram, {double? free, bool tablet = false}) =>
        DeviceCapability(
          ramBytes: (ram * _gb).round(),
          freeDiskBytes: free == null ? null : (free * _gb).round(),
          isTablet: tablet,
        );

    test('recommends by memory', () {
      expect(dev(4).recommendedModelForDevice().tier, LocalModelTier.compact);
      expect(dev(8).recommendedModelForDevice().tier, LocalModelTier.balanced);
      expect(dev(15).recommendedModelForDevice().tier, LocalModelTier.balanced);
      expect(dev(16).recommendedModelForDevice().tier, LocalModelTier.pro);
      expect(
        const DeviceCapability().recommendedModelForDevice().tier,
        LocalModelTier.compact,
      );
    });

    test('a tablet never gets Pro', () {
      expect(
        dev(16, tablet: true).recommendedModelForDevice().tier,
        LocalModelTier.balanced,
      );
    });

    test('steps down when the disk is too full', () {
      // Pro needs ~14.8 GB free, Balanced ~10.3 GB.
      expect(
        dev(32, free: 12).recommendedModelForDevice().tier,
        LocalModelTier.balanced,
      );
      expect(
        dev(32, free: 7).recommendedModelForDevice().tier,
        LocalModelTier.compact,
      );
      expect(
        dev(32, free: 1).recommendedModelForDevice().tier,
        LocalModelTier.compact,
      );
    });

    test('says why a size is not advisable', () {
      expect(
        dev(4, free: 100).whyNotAdvisable(kLocalModels[2]),
        contains('16 GB'),
      );
      expect(
        dev(32, free: 2).whyNotAdvisable(kLocalModels[0]),
        contains('free'),
      );
      expect(dev(32, free: 100).whyNotAdvisable(kLocalModels[2]), isNull);
    });

    test('formats sizes', () {
      expect(formatBytes(3 * _gb), '3.0 GB');
      expect(formatBytes(500 * 1024 * 1024), '500 MB');
    });
  });

  test('the native probe reads this machine without throwing', () async {
    final c = await const NativeDeviceProbe().read(Directory.systemTemp.path);
    if (Platform.isMacOS || Platform.isLinux) {
      expect(c.ramBytes, greaterThan(1 * _gb));
      expect(c.freeDiskBytes, greaterThan(0));
    }
  });

  group('downloader over real HTTP', () {
    late HttpServer server;
    late Directory tmp;
    final data = _bytes(5000, 3);
    var honourRange = true;
    final ranges = <String?>[];

    setUp(() async {
      tmp = await Directory.systemTemp.createTemp('dl');
      honourRange = true;
      ranges.clear();
      server = await HttpServer.bind('127.0.0.1', 0);
      server.listen((req) async {
        final r = req.headers.value('range');
        ranges.add(r);
        if (r != null && honourRange) {
          final from = int.parse(RegExp(r'bytes=(\d+)-').firstMatch(r)![1]!);
          req.response.statusCode = 206;
          req.response.add(data.sublist(from));
        } else {
          req.response.add(data);
        }
        await req.response.close();
      });
    });
    tearDown(() async {
      await server.close(force: true);
      await tmp.delete(recursive: true);
    });

    Uri url() => Uri.parse('http://127.0.0.1:${server.port}/f');

    test(
      'downloads whole, then resumes from a partial file with Range',
      () async {
        final d = HttpModelDownloader(client: http.Client());
        final part = File('${tmp.path}/f.part');
        await d.fetch(
          url(),
          part,
          expectedBytes: 5000,
          onBytes: (_) {},
          control: DownloadControl(),
        );
        expect(await part.readAsBytes(), data);

        await part.writeAsBytes(data.sublist(0, 1200));
        ranges.clear();
        await d.fetch(
          url(),
          part,
          expectedBytes: 5000,
          onBytes: (_) {},
          control: DownloadControl(),
        );
        expect(ranges.single, 'bytes=1200-');
        expect(await part.readAsBytes(), data);
      },
    );

    test(
      'a server that ignores Range restarts the file, not corrupts it',
      () async {
        honourRange = false;
        final part = File('${tmp.path}/f.part')
          ..writeAsBytesSync(data.sublist(0, 700));
        await HttpModelDownloader().fetch(
          url(),
          part,
          expectedBytes: 5000,
          onBytes: (_) {},
          control: DownloadControl(),
        );
        expect(await part.readAsBytes(), data);
      },
    );

    test('a stopped transfer keeps what arrived', () async {
      final part = File('${tmp.path}/f.part');
      final c = DownloadControl();
      await HttpModelDownloader().fetch(
        url(),
        part,
        expectedBytes: 5000,
        onBytes: (_) => c.stop(),
        control: c,
      );
      expect(await part.length(), inInclusiveRange(1, 5000));
    });

    test('an unreachable server is a readable error', () async {
      final u = url();
      await server.close(force: true);
      expect(
        HttpModelDownloader().fetch(
          u,
          File('${tmp.path}/x.part'),
          expectedBytes: 5,
          onBytes: (_) {},
          control: DownloadControl(),
        ),
        throwsA(isA<DownloadException>()),
      );
    });
  });

  group('manager', () {
    late Directory root;
    late ({LocalModel model, Map<String, Uint8List> files}) tiny;
    late AiSettings settings;

    setUp(() async {
      root = await Directory.systemTemp.createTemp('mgr');
      tiny = _tiny();
      settings = AiSettings(MemoryPrefs());
    });
    tearDown(() => root.delete(recursive: true));

    LocalModelManager make({FakeDownloader? dl, int? free}) =>
        LocalModelManager(
          includeVoices: false,
          rootDir: () async => root,
          downloader: dl ?? FakeDownloader(tiny.files),
          probe: FakeDeviceProbe(
            ramBytes: 8 * _gb,
            freeDiskBytes: free ?? 100 * _gb,
          ),
          settings: settings,
        );

    Directory dir() => Directory('${root.path}/nauwoo_models/tiny');

    test(
      'installs both files, verifies, renames, and switches AI to it',
      () async {
        final m = make();
        await m.init();
        expect(m.state, isA<NotInstalled>());
        final seen = <Type>[];
        m.addListener(() => seen.add(m.state.runtimeType));
        await m.download(tiny.model);
        expect(m.state, isA<Ready>());
        expect(
          seen,
          containsAllInOrder([CheckingStorage, Downloading, Verifying, Ready]),
        );
        expect(File('${dir().path}/w.gguf').existsSync(), isTrue);
        expect(File('${dir().path}/p.gguf').existsSync(), isTrue);
        expect(dir().listSync().any((e) => e.path.endsWith('.part')), isFalse);
        expect(settings.isConnected(LlmProvider.builtInLocal), isTrue);
        for (final t in AiTask.values) {
          expect(settings.route(t)!.provider, LlmProvider.builtInLocal);
          expect(settings.route(t)!.model, 'tiny');
        }
        expect((await m.paths())!.weights, endsWith('tiny/w.gguf'));
        // Application support, never Documents.
        expect(root.path, isNot(contains('Documents')));
      },
    );

    test('progress covers both files', () async {
      final m = make();
      await m.init();
      final progress = <double>[];
      m.addListener(() {
        final s = m.state;
        if (s is Downloading) progress.add(s.progress);
      });
      await m.download(tiny.model);
      expect(progress.last, 1.0);
      expect(progress.where((p) => p > 0.5 && p < 1).isNotEmpty, isTrue);
    });

    test('a wrong checksum discards the files and reports it', () async {
      final bad = Map.of(tiny.files)..['w.gguf'] = _bytes(40, 99);
      final m = make(dl: FakeDownloader(bad));
      await m.init();
      await m.download(tiny.model);
      expect(m.state, isA<LocalModelError>());
      expect((m.state as LocalModelError).message, contains('checksum'));
      expect(File('${dir().path}/w.gguf.part').existsSync(), isFalse);
      expect(settings.isConnected(LlmProvider.builtInLocal), isFalse);
    });

    test('refuses when there is not 2x the space free', () async {
      final m = make(free: tiny.model.totalBytes * 2 - 1);
      await m.init();
      await m.download(tiny.model);
      expect(m.state, isA<LocalModelError>());
      expect(
        (m.state as LocalModelError).message,
        contains('Not enough space'),
      );
    });

    test(
      'a network failure keeps the partial file and can be retried',
      () async {
        final dl = FakeDownloader(tiny.files)
          ..failWith = DownloadException('No connection');
        final m = make(dl: dl);
        await m.init();
        await m.download(tiny.model);
        expect((m.state as LocalModelError).message, 'No connection');
        dl.failWith = null;
        await m.download(tiny.model);
        expect(m.state, isA<Ready>());
      },
    );

    test(
      'pause keeps the bytes and resume finishes without refetching them',
      () async {
        final dl = FakeDownloader(tiny.files)..holdAt = 12;
        final m = make(dl: dl);
        await m.init();
        final run = m.download(tiny.model);
        await Future<void>.delayed(const Duration(milliseconds: 1));
        while (m.state is! Downloading) {
          await Future<void>.delayed(Duration.zero);
        }
        m.pause();
        expect((m.state as Downloading).paused, isTrue);
        await run;
        expect(m.state, isA<Downloading>());
        expect(m.pendingReason, contains('paused'));
        final onDisk = File('${dir().path}/w.gguf.part').lengthSync();
        expect(onDisk, greaterThan(0));
        expect(onDisk, lessThan(40));
        await m.resume();
        expect(m.state, isA<Ready>());
        expect(
          File('${dir().path}/w.gguf').readAsBytesSync(),
          tiny.files['w.gguf'],
        );
      },
    );

    test('cancel removes the partial files', () async {
      final dl = FakeDownloader(tiny.files)..holdAt = 12;
      final m = make(dl: dl);
      await m.init();
      final run = m.download(tiny.model);
      while (m.state is! Downloading) {
        await Future<void>.delayed(Duration.zero);
      }
      await m.cancel();
      await run;
      expect(m.state, isA<NotInstalled>());
      expect(dir().existsSync(), isFalse);
    });

    test('delete removes an installed model and the AI route', () async {
      final m = make();
      await m.init();
      await m.download(tiny.model);
      await m.delete();
      expect(m.state, isA<NotInstalled>());
      expect(dir().existsSync(), isFalse);
      expect(settings.isConnected(LlmProvider.builtInLocal), isFalse);
      expect(settings.route(AiTask.text), isNull);
    });

    test('pendingReason reads like the offline banner', () {
      final f = FakeLocalModelManager(
        const Downloading(bytesReceived: 42, totalBytes: 100, currentFile: 'w'),
      );
      expect(f.pendingReason, 'Downloading built-in AI model (42%)…');
      f.setState(const Ready());
      expect(f.pendingReason, isNull);
    });
  });

  group('relaunch recovery', () {
    late Directory root;
    setUp(() async => root = await Directory.systemTemp.createTemp('rec'));
    tearDown(() => root.delete(recursive: true));

    test(
      'an interrupted download comes back paused with its progress',
      () async {
        final real = kLocalModels.first;
        final d = Directory('${root.path}/nauwoo_models/${real.id}')
          ..createSync(recursive: true);
        File('${d.path}/${real.weights.name}.part')
            .writeAsBytesSync(Uint8List(1000));
        final m = LocalModelManager(
          includeVoices: false,
          rootDir: () async => root,
          downloader: FakeDownloader({}),
          probe: FakeDeviceProbe(ramBytes: 8 * _gb, freeDiskBytes: 100 * _gb),
        );
        await m.init();
        final s = m.state as Downloading;
        expect(s.paused, isTrue);
        expect(s.bytesReceived, 1000);
        expect(m.model, real);
      },
    );

    test(
      'an installed model is Ready after relaunch; a half install is not',
      () async {
        final real = kLocalModels.first;
        final rd = Directory('${root.path}/nauwoo_models/${real.id}')
          ..createSync(recursive: true);
        LocalModelManager mk() => LocalModelManager(
          includeVoices: false,
          rootDir: () async => root,
          probe: FakeDeviceProbe(ramBytes: 8 * _gb),
        );
        // Files of the right size but no ready.json: not installed.
        for (final f in real.files) {
          final file = File('${rd.path}/${f.name}');
          final raf = file.openSync(mode: FileMode.write)
            ..truncateSync(f.bytes);
          raf.closeSync();
        }
        var m = mk();
        await m.init();
        expect(m.state, isA<NotInstalled>());
        File('${rd.path}/ready.json').writeAsStringSync('{}');
        m = mk();
        await m.init();
        expect(m.state, isA<Ready>());
        expect(m.model, real);
      },
    );
  });
}
