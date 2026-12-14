import 'dart:async';
import 'dart:isolate';

import 'local_inference.dart';

/// Runs a [LocalBackend] on its own isolate and speaks to it by messages, so
/// loading a 3 GB model or generating for a minute never blocks a frame.
/// The isolate starts on the first call and ends on [unload].
class IsolateLocalEngine implements LocalInferenceEngine {
  IsolateLocalEngine(this._factory);
  final LocalBackendFactory _factory;

  Isolate? _isolate;
  SendPort? _send;
  ReceivePort? _recv;
  final _pending = <int, Completer<Object?>>{};
  int _next = 0;
  bool _loaded = false;
  Future<void>? _starting;

  @override
  bool get isLoaded => _loaded;

  Future<void> _start() => _starting ??= () async {
    final recv = ReceivePort();
    final ready = Completer<SendPort>();
    recv.listen((m) {
      if (m is SendPort) {
        ready.complete(m);
      } else if (m is List && m.length == 3) {
        final c = _pending.remove(m[0] as int);
        if (m[1] == null) {
          c?.complete(m[2]);
        } else {
          c?.completeError(StateError(m[1] as String));
        }
      }
    });
    _recv = recv;
    _isolate = await Isolate.spawn(_entry, (recv.sendPort, _factory));
    _send = await ready.future;
  }();

  Future<Object?> _call(String op, [Object? arg]) async {
    await _start();
    final id = _next++;
    final c = _pending[id] = Completer<Object?>();
    _send!.send([id, op, arg]);
    return c.future;
  }

  @override
  Future<void> load(String weightsPath, String projectorPath) async {
    await _call('load', [weightsPath, projectorPath]);
    _loaded = true;
  }

  @override
  Future<String> generate(LocalRequest request) async =>
      (await _call('generate', request.toMap()))! as String;

  @override
  Future<void> releaseContext() async {
    if (_send == null) return;
    await _call('release');
  }

  @override
  Future<void> unload() async {
    if (_send == null) {
      _loaded = false;
      return;
    }
    try {
      await _call('dispose');
    } finally {
      _isolate?.kill(priority: Isolate.immediate);
      _recv?.close();
      _isolate = _send = _recv = null;
      _starting = null;
      _loaded = false;
      for (final c in _pending.values) {
        c.completeError(StateError('The built-in model was unloaded.'));
      }
      _pending.clear();
    }
  }
}

Future<void> _entry((SendPort, LocalBackendFactory) init) async {
  final (out, factory) = init;
  final inbox = ReceivePort();
  out.send(inbox.sendPort);
  final backend = factory();
  // One request at a time: a llama.cpp context is not re-entrant.
  var chain = Future<void>.value();
  await for (final m in inbox) {
    final msg = m as List;
    final id = msg[0] as int;
    final op = msg[1] as String;
    chain = chain.then((_) async {
      try {
        Object? result;
        switch (op) {
          case 'load':
            final a = msg[2] as List;
            await backend.load(a[0] as String, a[1] as String);
          case 'generate':
            result = await backend.generate(
              LocalRequest.fromMap(msg[2] as Map),
            );
          case 'release':
            await backend.releaseContext();
          case 'dispose':
            await backend.dispose();
        }
        out.send([id, null, result]);
      } catch (e) {
        out.send([id, '$e', null]);
      }
    });
  }
}
