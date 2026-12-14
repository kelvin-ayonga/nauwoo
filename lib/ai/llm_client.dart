import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'llm_settings.dart';
import 'local_inference.dart';
import 'local_llm_client.dart';

/// A model call that failed; [message] is safe to show as it is.
class LlmException implements Exception {
  LlmException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Sends one prompt to a provider and returns the reply text. Anthropic,
/// Gemini and OpenAI-style servers each speak a different dialect; this hides
/// that.
class LlmClient {
  LlmClient(this.settings, {http.Client? client, this.local})
    : _http = client ?? http.Client();
  final AiSettings settings;

  /// The on-device model, used for [LlmProvider.builtInLocal] routes.
  final LocalLlmClient? local;

  LocalLlmClient _local(TaskRoute r) =>
      local ??
      (throw LlmException(
        '${r.provider.label} is not available on this device.',
      ));
  final http.Client _http;

  static const _timeout = Duration(seconds: 90);

  Future<String> complete(
    TaskRoute route,
    String prompt, {
    int maxTokens = 4096,
    LlmFormat format = LlmFormat.text,
  }) async {
    final p = route.provider;
    if (p.isLocal) {
      return _local(route)
          .complete(prompt, maxTokens: maxTokens, format: format);
    }
    final cfg = settings.config(p);
    final base = settings.baseUrl(p);
    final key = cfg?.apiKey.trim() ?? '';
    if (route.model.trim().isEmpty) {
      throw LlmException('Choose a model for ${p.label} in Settings.');
    }
    final model = route.model.trim();

    final Uri url;
    final Map<String, String> headers = {'content-type': 'application/json'};
    final Map<String, dynamic> body;
    switch (p) {
      case LlmProvider.anthropic:
        url = Uri.parse('$base/v1/messages');
        headers['x-api-key'] = key;
        headers['anthropic-version'] = '2023-06-01';
        body = {
          'model': model,
          'max_tokens': maxTokens,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
        };
      case LlmProvider.gemini:
        url = Uri.parse('$base/v1beta/models/$model:generateContent');
        headers['x-goog-api-key'] = key;
        body = {
          'contents': [
            {
              'parts': [
                {'text': prompt},
              ],
            },
          ],
        };
      case LlmProvider.builtInLocal:
        throw StateError('handled above');
      case LlmProvider.openai || LlmProvider.custom:
        url = Uri.parse('$base/chat/completions');
        if (key.isNotEmpty) headers['authorization'] = 'Bearer $key';
        body = {
          'model': model,
          'messages': [
            {'role': 'user', 'content': prompt},
          ],
        };
    }

    final res = await _post(p, url, headers, body);
    return _text(p, res);
  }

  Future<http.Response> _post(
    LlmProvider p,
    Uri url,
    Map<String, String> headers,
    Object body,
  ) async {
    final base = settings.baseUrl(p);
    final http.Response res;
    try {
      res = await _http
          .post(
            url,
            headers: headers,
            body: body is String ? body : jsonEncode(body),
          )
          .timeout(_timeout);
    } on Exception catch (e) {
      throw LlmException(
        'Could not reach ${p.label} at $base. Check your connection and '
        'the address. (${_short('$e')})',
      );
    }
    _check(p, res);
    return res;
  }

  void _check(LlmProvider p, http.Response res) {
    if (res.statusCode == 401 || res.statusCode == 403) {
      throw LlmException('${p.label} did not accept the API key.');
    }
    if (res.statusCode == 429) {
      throw LlmException('${p.label} is rate limiting you. Try again shortly.');
    }
    if (res.statusCode == 404) {
      throw LlmException(
        '${p.label} could not find that model or address (404). The model '
        'may have been retired or misspelt. Use Test connection in Settings '
        'to load the current model list. ${p.label} said: '
        '${_errorDetail(res.body)}',
      );
    }
    if (res.statusCode >= 400) {
      throw LlmException(
        '${p.label} returned an error (${res.statusCode}): '
        '${_errorDetail(res.body)}',
      );
    }
  }

  String _text(LlmProvider p, http.Response res) {
    final text = _replyText(p, res.body);
    if (text.trim().isEmpty) {
      throw LlmException('${p.label} sent back an empty reply.');
    }
    return text;
  }

  Map<String, String> _auth(LlmProvider p) {
    final key = settings.config(p)?.apiKey.trim() ?? '';
    return switch (p) {
      LlmProvider.anthropic => {
        'x-api-key': key,
        'anthropic-version': '2023-06-01',
      },
      LlmProvider.gemini => {'x-goog-api-key': key},
      _ => {if (key.isNotEmpty) 'authorization': 'Bearer $key'},
    };
  }

  void _size(LlmProvider p, Uint8List bytes, int maxMb, String what) {
    if (bytes.length > maxMb * 1024 * 1024) {
      throw LlmException(
        'This $what is ${(bytes.length / 1048576).toStringAsFixed(0)} MB. '
        '${p.label} takes up to $maxMb MB here. Trim or compress it, then try again.',
      );
    }
  }

  void _needsModel(TaskRoute r) {
    if (r.model.trim().isEmpty) {
      throw LlmException('Choose a model for ${r.provider.label} in Settings.');
    }
  }

  /// The words spoken in [bytes]. OpenAI-style servers have a transcription
  /// endpoint; Gemini listens to the audio directly using [prompt].
  Future<String> transcribe(
    TaskRoute route,
    Uint8List bytes,
    String fileName,
    String prompt,
  ) async {
    final p = route.provider;
    if (p.isLocal) return _local(route).transcribe(bytes, fileName, prompt);
    _needsModel(route);
    final base = settings.baseUrl(p);
    switch (p) {
      case LlmProvider.builtInLocal:
        throw StateError('handled above');
      case LlmProvider.anthropic:
        throw LlmException(
          'Anthropic cannot listen to audio. Choose OpenAI, Gemini or a '
          'custom server for audio in Settings.',
        );
      case LlmProvider.gemini:
        _size(p, bytes, 18, 'audio file');
        return _gemini(route, prompt, bytes, mimeFor(fileName, 'audio'));
      case LlmProvider.openai || LlmProvider.custom:
        _size(p, bytes, 25, 'audio file');
        final req =
            http.MultipartRequest(
                'POST',
                Uri.parse('$base/audio/transcriptions'),
              )
              ..headers.addAll(_auth(p))
              ..fields['model'] = route.model.trim()
              ..files.add(
                http.MultipartFile.fromBytes('file', bytes, filename: fileName),
              );
        final http.Response res;
        try {
          res = await http.Response.fromStream(
            await _http.send(req).timeout(_timeout),
          );
        } on Exception catch (e) {
          throw LlmException(
            'Could not reach ${p.label} at $base. Check your connection and '
            'the address. (${_short('$e')})',
          );
        }
        _check(p, res);
        try {
          final t = (jsonDecode(res.body) as Map)['text'] as String;
          if (t.trim().isEmpty) throw const FormatException();
          return t.trim();
        } catch (_) {
          throw LlmException('${p.label} returned no transcript.');
        }
    }
  }

  /// What [prompt] asks about a picture ([video] false) or a video clip.
  Future<String> look(
    TaskRoute route,
    Uint8List bytes,
    String fileName,
    String prompt, {
    bool video = false,
  }) async {
    final p = route.provider;
    if (p.isLocal) {
      return _local(route).look(bytes, fileName, prompt, video: video);
    }
    _needsModel(route);
    final base = settings.baseUrl(p);
    final mime = mimeFor(fileName, video ? 'video' : 'image');
    if (video && p != LlmProvider.gemini) {
      throw LlmException(
        '${p.label} cannot watch video. Choose Google Gemini for video in Settings.',
      );
    }
    final b64 = base64Encode(bytes);
    switch (p) {
      case LlmProvider.builtInLocal:
        throw StateError('handled above');
      case LlmProvider.gemini:
        _size(p, bytes, 18, video ? 'video' : 'image');
        return _gemini(route, prompt, bytes, mime);
      case LlmProvider.anthropic:
        _size(p, bytes, 5, 'image');
        return _text(
          p,
          await _post(
            p,
            Uri.parse('$base/v1/messages'),
            {'content-type': 'application/json', ..._auth(p)},
            {
              'model': route.model.trim(),
              'max_tokens': 4096,
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {
                      'type': 'image',
                      'source': {
                        'type': 'base64',
                        'media_type': mime,
                        'data': b64,
                      },
                    },
                    {'type': 'text', 'text': prompt},
                  ],
                },
              ],
            },
          ),
        );
      case LlmProvider.openai || LlmProvider.custom:
        _size(p, bytes, 18, 'image');
        return _text(
          p,
          await _post(
            p,
            Uri.parse('$base/chat/completions'),
            {'content-type': 'application/json', ..._auth(p)},
            {
              'model': route.model.trim(),
              'messages': [
                {
                  'role': 'user',
                  'content': [
                    {'type': 'text', 'text': prompt},
                    {
                      'type': 'image_url',
                      'image_url': {'url': 'data:$mime;base64,$b64'},
                    },
                  ],
                },
              ],
            },
          ),
        );
    }
  }

  Future<String> _gemini(
    TaskRoute route,
    String prompt,
    Uint8List bytes,
    String mime,
  ) async => _text(
    LlmProvider.gemini,
    await _post(
      LlmProvider.gemini,
      Uri.parse(
        '${settings.baseUrl(LlmProvider.gemini)}/v1beta/models/${route.model.trim()}:generateContent',
      ),
      {'content-type': 'application/json', ..._auth(LlmProvider.gemini)},
      {
        'contents': [
          {
            'parts': [
              {'text': prompt},
              {
                'inline_data': {'mime_type': mime, 'data': base64Encode(bytes)},
              },
            ],
          },
        ],
      },
    ),
  );

  /// Media type from a file name; [kind] ('audio', 'video', 'image') is the
  /// guess when the extension is unknown.
  static String mimeFor(String fileName, String kind) {
    final ext = fileName.contains('.')
        ? fileName.split('.').last.toLowerCase()
        : '';
    const known = {
      'mp3': 'audio/mpeg',
      'm4a': 'audio/mp4',
      'wav': 'audio/wav',
      'aac': 'audio/aac',
      'flac': 'audio/flac',
      'ogg': 'audio/ogg',
      'mp4': 'video/mp4',
      'm4v': 'video/mp4',
      'mov': 'video/quicktime',
      'webm': 'video/webm',
      'png': 'image/png',
      'jpg': 'image/jpeg',
      'jpeg': 'image/jpeg',
      'gif': 'image/gif',
      'webp': 'image/webp',
      'heic': 'image/heic',
    };
    return known[ext] ?? '$kind/*';
  }

  String _replyText(LlmProvider p, String raw) {
    try {
      final j = jsonDecode(raw) as Map<String, dynamic>;
      switch (p) {
        case LlmProvider.builtInLocal:
          throw StateError('handled above');
        case LlmProvider.anthropic:
          return [
            for (final b in j['content'] as List)
              if (b is Map && b['type'] == 'text') b['text'] as String,
          ].join();
        case LlmProvider.gemini:
          final parts = (j['candidates'] as List).first['content']['parts'];
          return [
            for (final part in parts as List) (part['text'] as String?) ?? '',
          ].join();
        case LlmProvider.openai || LlmProvider.custom:
          return (j['choices'] as List).first['message']['content'] as String;
      }
    } catch (_) {
      throw LlmException('${p.label} sent a reply Nauwoo could not read.');
    }
  }

  String _errorDetail(String body) {
    try {
      final j = jsonDecode(body);
      final e = j is Map ? j['error'] : null;
      if (e is Map && e['message'] is String) return _short(e['message']);
      if (e is String) return _short(e);
    } catch (_) {}
    return _short(body);
  }

  static String _short(String s) {
    final t = s.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.length > 160 ? '${t.substring(0, 160)}…' : t;
  }

  /// The model names this account can use, as the provider lists them now.
  /// Also proves the key and address work.
  Future<List<String>> listModels(LlmProvider p) async {
    if (p.isLocal) return const [];
    final base = settings.baseUrl(p);
    final url = switch (p) {
      LlmProvider.anthropic => Uri.parse('$base/v1/models?limit=100'),
      LlmProvider.gemini => Uri.parse('$base/v1beta/models?pageSize=200'),
      _ => Uri.parse('$base/models'),
    };
    final http.Response res;
    try {
      res = await _http.get(url, headers: _auth(p)).timeout(_timeout);
    } on Exception catch (e) {
      throw LlmException(
        'Could not reach ${p.label} at $base. Check your connection and '
        'the address. (${_short('$e')})',
      );
    }
    _check(p, res);
    try {
      final j = jsonDecode(res.body) as Map<String, dynamic>;
      final names = <String>[];
      if (p == LlmProvider.gemini) {
        for (final m in j['models'] as List) {
          final methods = (m['supportedGenerationMethods'] as List?) ?? [];
          if (methods.isNotEmpty && !methods.contains('generateContent')) {
            continue;
          }
          names.add((m['name'] as String).replaceFirst('models/', ''));
        }
      } else {
        for (final m in j['data'] as List) {
          names.add(m['id'] as String);
        }
      }
      return names;
    } catch (_) {
      throw LlmException('${p.label} sent a model list Nauwoo could not read.');
    }
  }

  /// A tiny request that proves the key, address and model work.
  Future<void> test(TaskRoute route) async {
    await complete(route, 'Reply with the single word: ok', maxTokens: 16);
  }
}
