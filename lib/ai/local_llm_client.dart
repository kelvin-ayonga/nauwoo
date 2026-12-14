import 'dart:async';
import 'dart:typed_data';

import 'llm_client.dart';
import 'local_inference.dart';
import 'local_model_manager.dart';

/// Frames and the audio track pulled out of a video, supplied by a platform
/// decoder. llama.cpp reads images and audio, not video containers.
typedef VideoSampler =
    Future<({List<Uint8List> frames, Uint8List? wav})> Function(
      Uint8List bytes,
      String fileName,
    );

/// The built-in model behind the same calls [LlmClient] makes to a cloud
/// provider. Loads the model on first use, runs one job at a time, and can
/// give memory back.
class LocalLlmClient {
  LocalLlmClient(this.manager, this.engine, {this.videoSampler});
  final LocalModelManager manager;
  final LocalInferenceEngine engine;
  final VideoSampler? videoSampler;

  /// Audio is sent in pieces of at most this long.
  static const maxAudioSeconds = 30;

  Future<void> _queue = Future.value();

  /// Jobs share one model context, so they take turns.
  Future<T> _serial<T>(Future<T> Function() job) {
    final next = _queue.then((_) => job());
    _queue = next.then((_) {}, onError: (_) {});
    return next;
  }

  Future<void> _ensureLoaded() async {
    if (engine.isLoaded) return;
    final p = await manager.paths();
    if (p == null) {
      throw LlmException(
        manager.pendingReason ??
            'The built-in AI model is not installed. Download it in '
                'Settings, AI models.',
      );
    }
    try {
      await engine.load(p.weights, p.projector);
    } catch (e) {
      throw LlmException(
        'The built-in AI model could not start. It may need more free '
        'memory; close other apps or choose Compact in Settings. ($e)',
      );
    }
  }

  Future<String> _run(LocalRequest r) => _serial(() async {
    await _ensureLoaded();
    try {
      final out = await engine.generate(r);
      if (out.trim().isEmpty) {
        throw LlmException('The built-in AI model sent back an empty reply.');
      }
      return out;
    } on LlmException {
      rethrow;
    } catch (e) {
      throw LlmException('The built-in AI model stopped: $e');
    }
  });

  Future<String> complete(
    String prompt, {
    int maxTokens = 4096,
    LlmFormat format = LlmFormat.text,
  }) => _run(
    LocalRequest(
      prompt,
      maxTokens: format == LlmFormat.text
          ? maxTokens
          : (maxTokens < format.maxTokens ? maxTokens : format.maxTokens),
      jsonSchema: format.schema,
    ),
  );

  Future<String> transcribe(
    Uint8List bytes,
    String fileName,
    String prompt,
  ) async {
    final mime = LlmClient.mimeFor(fileName, 'audio');
    final parts = <String>[];
    for (final chunk in splitWav(bytes, seconds: maxAudioSeconds) ?? [bytes]) {
      parts.add(
        (await _run(
          LocalRequest(
            prompt,
            media: [
              LocalMedia(
                'audio',
                chunk,
                identical(chunk, bytes) ? mime : 'audio/wav',
              ),
            ],
          ),
        )).trim(),
      );
    }
    return parts.join(' ');
  }

  Future<String> look(
    Uint8List bytes,
    String fileName,
    String prompt, {
    bool video = false,
  }) async {
    if (!video) {
      return _run(
        LocalRequest(
          prompt,
          media: [
            LocalMedia('image', bytes, LlmClient.mimeFor(fileName, 'image')),
          ],
        ),
      );
    }
    final sample = videoSampler;
    if (sample == null) {
      throw LlmException(
        'The built-in AI model cannot open video files on this device yet. '
        'Use a cloud model that watches video, or paste the transcript.',
      );
    }
    final s = await sample(bytes, fileName);
    final parts = <String>[];
    if (s.frames.isNotEmpty) {
      // Frames go together so the model sees the lecture as one sequence.
      parts.add(
        (await _run(
          LocalRequest(
            prompt,
            media: [
              for (final f in s.frames) LocalMedia('image', f, 'image/jpeg'),
            ],
          ),
        )).trim(),
      );
    }
    final wav = s.wav;
    if (wav != null) {
      parts.add(await transcribe(wav, 'audio.wav', prompt));
    }
    if (parts.isEmpty) {
      throw LlmException('Nothing could be read from that video.');
    }
    return parts.join('\n\n');
  }

  /// Gives memory back without forgetting the model, for a phone or tablet
  /// that is leaving the foreground.
  Future<void> releaseContext() => _serial(engine.releaseContext);

  /// Frees the model entirely. It loads again on the next request.
  Future<void> unloadModel() => _serial(engine.unload);

  /// Cuts [wav] (PCM) into pieces of at most [seconds]. Null when [wav] is
  /// not a WAV file Nauwoo can read, or already short enough: the caller then
  /// sends it whole.
  static List<Uint8List>? splitWav(Uint8List wav, {required int seconds}) {
    if (wav.length < 44) return null;
    final d = ByteData.sublistView(wav);
    String tag(int o) => String.fromCharCodes(wav.sublist(o, o + 4));
    if (tag(0) != 'RIFF' || tag(8) != 'WAVE') return null;
    int? fmtAt, dataAt, dataLen;
    var o = 12;
    while (o + 8 <= wav.length) {
      final id = tag(o);
      final len = d.getUint32(o + 4, Endian.little);
      if (id == 'fmt ') fmtAt = o + 8;
      if (id == 'data') {
        dataAt = o + 8;
        dataLen = (o + 8 + len > wav.length) ? wav.length - (o + 8) : len;
        break;
      }
      o += 8 + len + (len & 1);
    }
    if (fmtAt == null || dataAt == null || dataLen == null) return null;
    final format = d.getUint16(fmtAt, Endian.little);
    final channels = d.getUint16(fmtAt + 2, Endian.little);
    final rate = d.getUint32(fmtAt + 4, Endian.little);
    final bits = d.getUint16(fmtAt + 14, Endian.little);
    if (format != 1 || channels == 0 || bits == 0) return null;
    final frame = channels * bits ~/ 8;
    final perChunk = rate * seconds * frame;
    if (dataLen <= perChunk) return null;
    final out = <Uint8List>[];
    for (var s = 0; s < dataLen; s += perChunk) {
      final n = (s + perChunk > dataLen) ? dataLen - s : perChunk;
      final head = Uint8List.fromList(wav.sublist(0, dataAt));
      final h = ByteData.sublistView(head);
      h.setUint32(4, head.length - 8 + n, Endian.little);
      h.setUint32(dataAt - 4, n, Endian.little);
      out.add(
        Uint8List.fromList([
          ...head,
          ...wav.sublist(dataAt + s, dataAt + s + n),
        ]),
      );
    }
    return out;
  }
}
