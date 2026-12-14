import 'dart:io';

import 'package:llamadart/llamadart.dart';

import 'local_inference.dart';

/// True: llama.cpp (through `llamadart`) is linked into the app.
const bool kLocalEngineBundled = true;

/// Top-level so it can be sent to the worker isolate.
LocalBackend createLocalBackend() => LlamaCppBackend();

/// The llama.cpp side of the built-in AI, running inside the worker isolate.
/// Text goes through the chat template; images and audio go to the Gemma
/// projector; structured replies are held to a grammar built from a JSON
/// schema, so they always parse.
class LlamaCppBackend implements LocalBackend {
  LlamaEngine? _engine;
  String? _weights;
  String? _projector;

  @override
  Future<void> load(String weightsPath, String projectorPath) async {
    _weights = weightsPath;
    _projector = projectorPath;
    await _ensure();
  }

  Future<LlamaEngine> _ensure() async {
    final have = _engine;
    if (have != null) return have;
    final w = _weights, p = _projector;
    if (w == null || p == null) {
      throw StateError('The built-in AI model has not been loaded.');
    }
    return _engine = await LlamaEngine.load(
      LlamaModel(ModelSource.path(w), projector: ModelSource.path(p)),
      // The prompt (a whole article) and the reply share this window.
      params: ModelParams(
        contextSize: (Platform.isIOS || Platform.isAndroid) ? 8192 : 16384,
      ),
    );
  }

  @override
  Future<String> generate(LocalRequest request) async {
    final engine = await _ensure();
    final parts = <LlamaContentPart>[
      for (final m in request.media)
        if (m.kind == 'audio')
          LlamaAudioContent(bytes: m.bytes)
        else
          LlamaImageContent(bytes: m.bytes),
      LlamaTextContent(request.prompt),
    ];
    final schema = request.jsonSchema;
    final done = await engine
        .create(
          [
            LlamaChatMessage.withContent(
              role: LlamaChatRole.user,
              content: parts,
            ),
          ],
          params: GenerationParams(
            maxTokens: request.maxTokens,
            temp: schema == null ? 0.7 : 0.3,
          ),
          enableThinking: false,
          responseFormat: schema == null
              ? null
              : {
                  'type': 'json_schema',
                  'json_schema': {'schema': schema},
                },
        )
        .collect();
    // Some templates route the answer to the reasoning channel.
    return done.text.trim().isEmpty ? done.thinking : done.text;
  }

  /// Frees the context and weights; the next [generate] reloads from the
  /// same files.
  @override
  Future<void> releaseContext() async {
    final e = _engine;
    _engine = null;
    await e?.dispose();
  }

  @override
  Future<void> dispose() async {
    await releaseContext();
    _weights = _projector = null;
  }
}
