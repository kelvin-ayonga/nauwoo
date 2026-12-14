import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

import 'device_probe.dart';
import 'kokoro_bundle_installer.dart';
import 'llm_settings.dart';
import 'local_model_catalog.dart';
import 'model_downloader.dart';

sealed class LocalModelState {
  const LocalModelState();
}

class NotInstalled extends LocalModelState {
  const NotInstalled();
}

class CheckingStorage extends LocalModelState {
  const CheckingStorage();
}

class Downloading extends LocalModelState {
  const Downloading({
    required this.bytesReceived,
    required this.totalBytes,
    required this.currentFile,
    this.paused = false,
  });
  final int bytesReceived;
  final int totalBytes;

  /// Name of the file being fetched.
  final String currentFile;
  final bool paused;

  double get progress => totalBytes == 0 ? 0 : bytesReceived / totalBytes;
}

class Verifying extends LocalModelState {
  const Verifying();
}

class Ready extends LocalModelState {
  const Ready();
}

class LocalModelError extends LocalModelState {
  const LocalModelError(this.message);
  final String message;
}

/// Where a ready model's files are.
class LocalModelPaths {
  const LocalModelPaths({
    required this.modelId,
    required this.weights,
    required this.projector,
  });
  final String modelId;
  final String weights;
  final String projector;
}

/// Downloads, verifies, stores and removes the on-device model.
///
/// Files live in `<application support>/nauwoo_models/<model id>/`, never in
/// Documents (they are not the person's files and must not sync or show up in
/// Files). Each file is fetched into `<name>.part`, hashed, and only once
/// both verify are they renamed into place and `ready.json` written, so a
/// crash or a cancel can never leave a half-installed model that looks ready.
class LocalModelManager extends ChangeNotifier {
  LocalModelManager({
    Future<Directory> Function()? rootDir,
    ModelDownloader? downloader,
    DeviceProbe? probe,
    this.settings,
    KokoroBundle? voicePack,
    this.includeVoices = true,
    KokoroBundleInstaller? voiceInstaller,
  }) : voicePack = voicePack ?? kKokoroBundle,
       _voiceInstaller = voiceInstaller ?? const KokoroBundleInstaller(),
       _rootDir = rootDir ?? getApplicationSupportDirectory,
       _downloader = downloader ?? HttpModelDownloader(),
       _probe = probe ?? const NativeDeviceProbe();

  /// The offline Kokoro voices, and whether the one-click setup installs
  /// them too (off in tests).
  final KokoroBundle voicePack;
  final bool includeVoices;
  final KokoroBundleInstaller _voiceInstaller;

  final Future<Directory> Function() _rootDir;
  final ModelDownloader _downloader;
  final DeviceProbe _probe;

  /// Switched to the built-in model once it is ready.
  final AiSettings? settings;

  LocalModelState _state = const NotInstalled();
  LocalModelState get state => _state;

  /// The model installed, downloading or chosen.
  LocalModel? _model;
  LocalModel? get model => _model;

  DeviceCapability _capability = const DeviceCapability();
  DeviceCapability get capability => _capability;

  /// The tier to offer first on this device.
  LocalModel get recommended => _capability.recommendedModelForDevice();

  bool get isReady => _state is Ready;

  DownloadControl? _control;
  Future<void>? _running;
  bool _cancelled = false;
  final _clock = Stopwatch();
  bool _disposed = false;

  @protected
  void emit(LocalModelState s) {
    _state = s;
    if (!_disposed) notifyListeners();
  }

  @override
  void dispose() {
    _disposed = true;
    _control?.stop();
    super.dispose();
  }

  Future<Directory> _models() async {
    final d = Directory('${(await _rootDir()).path}/nauwoo_models');
    await d.create(recursive: true);
    return d;
  }

  Future<Directory> _dir(LocalModel m) async =>
      Directory('${(await _models()).path}/${m.id}');

  /// Reads the device, finds an installed model, or an interrupted download
  /// to resume. Never starts a transfer by itself.
  Future<void> init({bool isTablet = false}) async {
    try {
      await _init(isTablet);
    } catch (_) {
      // No storage or no plugin (a test, a sandbox): there is simply no
      // installed model, and nothing is shown as broken.
      emit(const NotInstalled());
    }
  }

  Future<void> _init(bool isTablet) async {
    final root = await _models();
    _capability = await _probe.read(root.path, isTablet: isTablet);
    await _initVoices();
    for (final m in kLocalModels) {
      if (await _isInstalled(m)) {
        _model = m;
        emit(const Ready());
        return;
      }
    }
    for (final m in kLocalModels) {
      final got = await _partBytes(m);
      if (got > 0) {
        _model = m;
        emit(
          Downloading(
            bytesReceived: got,
            totalBytes: m.totalBytes,
            currentFile: _nextFile(m, got).name,
            paused: true,
          ),
        );
        return;
      }
    }
    emit(const NotInstalled());
  }

  Future<bool> _isInstalled(LocalModel m) async {
    final dir = await _dir(m);
    if (!await File('${dir.path}/ready.json').exists()) return false;
    for (final f in m.files) {
      final file = File('${dir.path}/${f.name}');
      if (!await file.exists() || await file.length() != f.bytes) return false;
    }
    return true;
  }

  Future<int> _partBytes(LocalModel m) async {
    final dir = await _dir(m);
    var n = 0;
    for (final f in m.files) {
      final p = File('${dir.path}/${f.name}.part');
      if (await p.exists()) n += await p.length();
    }
    return n;
  }

  /// The file a download of [m] would be on after [got] bytes.
  LocalModelFile _nextFile(LocalModel m, int got) =>
      got >= m.weights.bytes ? m.projector : m.weights;

  /// Paths for the engine; null unless the model is ready.
  Future<LocalModelPaths?> paths() async {
    final m = _model;
    if (m == null || !isReady) return null;
    final dir = await _dir(m);
    return LocalModelPaths(
      modelId: m.id,
      weights: '${dir.path}/${m.weights.name}',
      projector: '${dir.path}/${m.projector.name}',
    );
  }

  /// Why AI work is being done by the offline generator right now, or null
  /// when no download is in flight.
  String? get pendingReason => switch (_state) {
    Downloading(:final progress, :final paused) =>
      paused
          ? 'The built-in AI model download is paused '
                '(${(progress * 100).floor()}%).'
          : 'Downloading built-in AI model (${(progress * 100).floor()}%)…',
    CheckingStorage() || Verifying() => 'Setting up the built-in AI model…',
    _ => null,
  };

  /// Starts (or continues) installing [m]; the recommended model by default.
  Future<void> download([LocalModel? m]) async {
    final s = _state;
    if (_running != null) {
      // A paused transfer is still unwinding: let it finish, then go on.
      if (s is Downloading && s.paused) {
        await _running;
      } else if (s is! LocalModelError) {
        return _running;
      }
    }
    final target = m ?? _model ?? recommended;
    final run = _install(target).whenComplete(() => _running = null);
    _running = run;
    return run;
  }

  Future<void> resume() => download();

  /// Stops the transfer and keeps what arrived, to resume later.
  void pause() {
    final s = _state;
    if (s is! Downloading || s.paused) return;
    _control?.stop();
    emit(
      Downloading(
        bytesReceived: s.bytesReceived,
        totalBytes: s.totalBytes,
        currentFile: s.currentFile,
        paused: true,
      ),
    );
  }

  /// Stops and throws away the partial files.
  Future<void> cancel() async {
    _cancelled = true;
    _control?.stop();
    await _running;
    final m = _model;
    if (m != null && !isReady) {
      await _wipePartials(m);
      _model = null;
    }
    _cancelled = false;
    emit(isReady ? const Ready() : const NotInstalled());
  }

  /// Removes the installed model and goes back to the offline generator.
  Future<void> delete() async {
    final m = _model;
    if (m == null) return;
    _control?.stop();
    await _running;
    final dir = await _dir(m);
    if (await dir.exists()) await dir.delete(recursive: true);
    _model = null;
    settings?.disconnect(LlmProvider.builtInLocal);
    emit(const NotInstalled());
  }

  Future<void> _wipePartials(LocalModel m) async {
    final dir = await _dir(m);
    if (!await dir.exists()) return;
    await for (final e in dir.list()) {
      if (e is File && e.path.endsWith('.part')) await e.delete();
    }
    if (await dir.list().isEmpty) await dir.delete();
  }

  Future<void> _install(LocalModel m) async {
    final previous = isReady ? _model : null;
    _cancelled = false;
    _model = m;
    emit(const CheckingStorage());
    final dir = await _dir(m);
    await dir.create(recursive: true);

    final have = await _partBytes(m);
    final need = m.requiredFreeBytes - have;
    final free = _capability.freeDiskBytes == null
        ? null
        : (await _probe.read(
            dir.path,
            isTablet: _capability.isTablet,
          )).freeDiskBytes;
    if (free != null && free < need) {
      emit(
        LocalModelError(
          'Not enough space. ${m.name} needs ${formatBytes(need)} free to '
          'download and check, and this device has ${formatBytes(free)}. '
          'Free some space or choose a smaller model.',
        ),
      );
      return;
    }

    final control = _control = DownloadControl();
    _clock
      ..reset()
      ..start();
    var done = 0; // bytes of files already complete
    try {
      for (final f in m.files) {
        final part = File('${dir.path}/${f.name}.part');
        await _downloader.fetch(
          f.url,
          part,
          expectedBytes: f.bytes,
          control: control,
          onBytes: (onDisk) {
            final s = _state;
            final total = m.totalBytes;
            final received = done + onDisk;
            if (control.isStopped) return;
            if (_clock.elapsedMilliseconds < 200 &&
                s is Downloading &&
                onDisk < f.bytes) {
              return;
            }
            _clock.reset();
            emit(
              Downloading(
                bytesReceived: received,
                totalBytes: total,
                currentFile: f.name,
              ),
            );
          },
        );
        if (control.isStopped) return; // paused or cancelled
        if (await part.length() != f.bytes) {
          throw DownloadException(
            '${f.name} ended early. Check the connection and resume.',
          );
        }
        done += f.bytes;
        emit(
          Downloading(
            bytesReceived: done,
            totalBytes: m.totalBytes,
            currentFile: f.name,
          ),
        );
      }

      emit(const Verifying());
      for (final f in m.files) {
        final part = File('${dir.path}/${f.name}.part');
        final digest = await sha256.bind(part.openRead()).first;
        if (digest.toString() != f.sha256) {
          await _wipePartials(m);
          throw DownloadException(
            '${f.name} did not match its checksum, so it was discarded. '
            'Download it again.',
          );
        }
      }
      for (final f in m.files) {
        await File('${dir.path}/${f.name}.part')
            .rename('${dir.path}/${f.name}');
      }
      await File('${dir.path}/ready.json').writeAsString(
        jsonEncode({
          'id': m.id,
          'files': {for (final f in m.files) f.name: f.sha256},
        }),
      );
      if (previous != null && previous.id != m.id) {
        final old = await _dir(previous);
        if (await old.exists()) await old.delete(recursive: true);
      }
      emit(const Ready());
      settings?.useBuiltInLocal(m.id);
      // The one-click setup includes the natural voices. A failure here is
      // shown on the voices, never on the model that already works.
      if (includeVoices && !hasNaturalVoices) {
        await installNaturalVoicesOnly();
      }
    } on DownloadException catch (e) {
      if (!_cancelled && !control.isStopped) emit(LocalModelError(e.message));
    } on FileSystemException catch (e) {
      emit(LocalModelError('Could not write the model files. (${e.message})'));
    }
  }

  // ---- Natural voices (Kokoro) ---------------------------------------------
  //
  // Kept in nauwoo_models/kokoro/, apart from the Gemma folders, so changing
  // the Gemma tier never downloads the voices again.

  LocalModelState _voiceState = const NotInstalled();
  LocalModelState get voiceState => _voiceState;
  KokoroModelPaths? _kokoroPaths;

  bool get hasNaturalVoices => _kokoroPaths != null;

  /// Where the installed voice pack is, or null.
  KokoroModelPaths? get kokoroPaths => _kokoroPaths;

  DownloadControl? _voiceControl;
  Future<void>? _voiceRunning;

  /// "Downloading natural voices (42%)…" while the pack is on its way.
  String? get voicePendingReason => switch (_voiceState) {
    Downloading(:final progress) =>
      'Downloading natural voices (${(progress * 100).floor()}%)…',
    Verifying() || CheckingStorage() => 'Setting up natural voices…',
    _ => null,
  };

  @protected
  void emitVoices(LocalModelState s) {
    _voiceState = s;
    if (!_disposed) notifyListeners();
  }

  Future<Directory> _voiceDir() async =>
      Directory('${(await _models()).path}/kokoro');

  Future<void> _initVoices() async {
    _kokoroPaths = KokoroModelPaths.at((await _voiceDir()).path);
    emitVoices(_kokoroPaths != null ? const Ready() : const NotInstalled());
  }

  /// Downloads and unpacks the voice pack alone, for people who already have
  /// Gemma. Safe to call twice; the second call joins the first.
  Future<void> installNaturalVoicesOnly() {
    final running = _voiceRunning;
    if (running != null) return running;
    if (hasNaturalVoices) return Future.value();
    return _voiceRunning = _installVoices().whenComplete(
      () => _voiceRunning = null,
    );
  }

  Future<void> _installVoices() async {
    final pack = voicePack;
    emitVoices(const CheckingStorage());
    try {
      final target = await _voiceDir();
      final work = Directory('${target.parent.path}/.kokoro-download');
      await work.create(recursive: true);
      var have = 0;
      for (final f in pack.files) {
        final part = File('${work.path}/${f.name}.part');
        if (await part.exists()) have += await part.length();
      }
      final free = (await _probe.read(
        work.path,
        isTablet: _capability.isTablet,
      )).freeDiskBytes;
      final need = pack.requiredFreeBytes - have;
      if (free != null && free < need) {
        emitVoices(
          LocalModelError(
            'Not enough space for the natural voices. They need '
            '${formatBytes(need)} free and this device has '
            '${formatBytes(free)}.',
          ),
        );
        return;
      }
      final control = _voiceControl = DownloadControl();
      var done = 0;
      for (final f in pack.files) {
        final part = File('${work.path}/${f.name}.part');
        await _downloader.fetch(
          f.url,
          part,
          expectedBytes: f.bytes,
          control: control,
          onBytes: (onDisk) {
            if (control.isStopped) return;
            emitVoices(
              Downloading(
                bytesReceived: done + onDisk,
                totalBytes: pack.totalBytes,
                currentFile: f.name,
              ),
            );
          },
        );
        if (control.isStopped) return;
        if (await part.length() != f.bytes) {
          throw DownloadException('${f.name} ended early. Try again.');
        }
        done += f.bytes;
      }
      emitVoices(const Verifying());
      final arch = File('${work.path}/${pack.archive.name}');
      final lex = File('${work.path}/${pack.lexicon.name}');
      await File('${arch.path}.part').rename(arch.path);
      await File('${lex.path}.part').rename(lex.path);
      _kokoroPaths = await _voiceInstaller.install(
        archive: arch,
        lexicon: lex,
        target: target,
        bundle: pack,
      );
      if (await work.exists()) await work.delete(recursive: true);
      emitVoices(const Ready());
    } on DownloadException catch (e) {
      emitVoices(LocalModelError(e.message));
    } on KokoroInstallException catch (e) {
      emitVoices(LocalModelError(e.message));
    } on FileSystemException catch (e) {
      emitVoices(
        LocalModelError('Could not write the voice files. (${e.message})'),
      );
    }
  }

  /// Stops a voice download and keeps what arrived.
  void cancelNaturalVoices() {
    _voiceControl?.stop();
    if (_voiceState is! Ready) emitVoices(const NotInstalled());
  }

  Future<void> deleteNaturalVoices() async {
    _voiceControl?.stop();
    await _voiceRunning;
    final d = await _voiceDir();
    if (await d.exists()) await d.delete(recursive: true);
    _kokoroPaths = null;
    emitVoices(const NotInstalled());
  }
}
