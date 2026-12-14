import 'dart:io';
import 'dart:typed_data';

import 'package:nauwoo/ai/device_probe.dart';
import 'package:nauwoo/ai/local_inference.dart';
import 'package:nauwoo/ai/local_model_catalog.dart';
import 'package:nauwoo/ai/local_model_manager.dart';
import 'package:nauwoo/ai/model_downloader.dart';

/// A manager whose state is set by the test: no disk, network or native code.
class FakeLocalModelManager extends LocalModelManager {
  FakeLocalModelManager([LocalModelState initial = const NotInstalled()])
    : super(probe: FakeDeviceProbe()) {
    emit(initial);
  }

  int downloads = 0;

  void setState(LocalModelState s) => emit(s);

  @override
  Future<void> init({bool isTablet = false}) async {}

  @override
  Future<LocalModelPaths?> paths() async => isReady
      ? const LocalModelPaths(
          modelId: 'fake',
          weights: '/fake/w.gguf',
          projector: '/fake/p.gguf',
        )
      : null;

  @override
  Future<void> download([LocalModel? m]) async => downloads++;
}

/// Answers from a script and records every request.
class FakeLocalEngine implements LocalInferenceEngine {
  FakeLocalEngine([this.reply = 'ok']);
  String Function(LocalRequest)? script;
  String reply;
  final requests = <LocalRequest>[];
  int loads = 0, releases = 0, unloads = 0;
  bool _loaded = false;
  Object? failLoad;

  @override
  bool get isLoaded => _loaded;

  @override
  Future<void> load(String weightsPath, String projectorPath) async {
    if (failLoad != null) throw failLoad!;
    loads++;
    _loaded = true;
  }

  @override
  Future<String> generate(LocalRequest request) async {
    requests.add(request);
    return script?.call(request) ?? reply;
  }

  @override
  Future<void> releaseContext() async => releases++;

  @override
  Future<void> unload() async {
    unloads++;
    _loaded = false;
  }
}

/// Serves bytes from memory, honouring resume, and can be held mid-file.
class FakeDownloader implements ModelDownloader {
  FakeDownloader(this.content);

  /// File name -> content.
  final Map<String, Uint8List> content;

  /// Stop after this many bytes of the first file, until [release] is called.
  int? holdAt;
  Object? failWith;
  int calls = 0;

  @override
  Future<void> fetch(
    Uri url,
    File part, {
    required int expectedBytes,
    required void Function(int bytesOnDisk) onBytes,
    required DownloadControl control,
  }) async {
    calls++;
    if (failWith != null) throw failWith!;
    final name = url.pathSegments.last;
    final data = content[name]!;
    await part.parent.create(recursive: true);
    var have = await part.exists() ? await part.length() : 0;
    const step = 4;
    final sink = part.openWrite(mode: FileMode.append);
    while (have < data.length) {
      final n = (have + step > data.length) ? data.length - have : step;
      sink.add(data.sublist(have, have + n));
      have += n;
      await sink.flush();
      onBytes(have);
      await Future<void>.delayed(Duration.zero);
      if (control.isStopped) break;
      if (holdAt != null && have >= holdAt!) {
        holdAt = null;
        // Simulate the person pressing pause right here.
        await Future<void>.delayed(const Duration(milliseconds: 5));
        if (control.isStopped) break;
      }
    }
    await sink.close();
  }
}
