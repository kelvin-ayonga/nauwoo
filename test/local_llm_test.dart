import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/ai/isolate_local_engine.dart';
import 'package:nauwoo/ai/llm_ai_service.dart';
import 'package:nauwoo/ai/llm_client.dart';
import 'package:nauwoo/ai/llm_settings.dart';
import 'package:nauwoo/ai/local_inference.dart';
import 'package:nauwoo/ai/local_llm_client.dart';
import 'package:nauwoo/ai/local_model_manager.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/domain/models.dart';

import 'support/local_fakes.dart';

/// 16-bit mono PCM WAV of [seconds] at 1 kHz (small, still valid).
Uint8List wav(int seconds, {int rate = 1000}) {
  final n = seconds * rate * 2;
  final b = BytesBuilder();
  final h = ByteData(44);
  void tag(int o, String s) {
    for (var i = 0; i < 4; i++) {
      h.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  h.setUint32(4, 36 + n, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  h.setUint32(16, 16, Endian.little);
  h.setUint16(20, 1, Endian.little);
  h.setUint16(22, 1, Endian.little);
  h.setUint32(24, rate, Endian.little);
  h.setUint32(28, rate * 2, Endian.little);
  h.setUint16(32, 2, Endian.little);
  h.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  h.setUint32(40, n, Endian.little);
  b
    ..add(h.buffer.asUint8List())
    ..add(Uint8List(n));
  return b.toBytes();
}

// Top level so it can run in the worker isolate.
class _EchoBackend implements LocalBackend {
  String? _w;
  @override
  Future<void> load(String w, String p) async => _w = w;
  @override
  Future<String> generate(LocalRequest r) async {
    if (r.prompt == 'boom') throw StateError('out of memory');
    return '$_w|${r.prompt}|${r.media.length}|${r.jsonSchema != null}';
  }

  @override
  Future<void> releaseContext() async {}
  @override
  Future<void> dispose() async => _w = null;
}

LocalBackend _makeEcho() => _EchoBackend();

void main() {
  group('formats', () {
    test('every structured format has a schema, text has none', () {
      expect(LlmFormat.text.schema, isNull);
      for (final f in [LlmFormat.cards, LlmFormat.quiz, LlmFormat.podcast]) {
        expect(f.schema!['type'], 'array');
        jsonEncode(f.schema); // must be plain JSON for the grammar
      }
      final q = LlmFormat.quiz.schema!['items'] as Map;
      expect((q['required'] as List), contains('correctIndex'));
      final speakers =
          (((LlmFormat.podcast.schema!['items'] as Map)['properties']
                  as Map)['speaker']
              as Map)['enum'];
      expect(speakers, ['Jill', 'Jack']);
    });

    test('requests survive the trip to the isolate', () {
      final r = LocalRequest.fromMap(
        LocalRequest(
          'p',
          maxTokens: 9,
          jsonSchema: LlmFormat.quiz.schema,
          media: [
            LocalMedia('audio', Uint8List.fromList([1, 2]), 'audio/wav'),
          ],
        ).toMap(),
      );
      expect(r.maxTokens, 9);
      expect(r.media.single.bytes, [1, 2]);
      expect(r.jsonSchema, isNotNull);
    });
  });

  group('LocalLlmClient', () {
    late FakeLocalEngine engine;
    late FakeLocalModelManager mgr;
    late LocalLlmClient client;
    setUp(() {
      engine = FakeLocalEngine();
      mgr = FakeLocalModelManager(const Ready());
      client = LocalLlmClient(mgr, engine);
    });

    test('loads lazily, once, and sends the schema', () async {
      expect(engine.loads, 0);
      await client.complete('a', format: LlmFormat.quiz);
      await client.complete('b');
      expect(engine.loads, 1);
      expect(engine.requests[0].jsonSchema, isNotNull);
      expect(engine.requests[1].jsonSchema, isNull);
    });

    test('while downloading it throws the progress as its reason', () async {
      mgr.setState(
        const Downloading(bytesReceived: 42, totalBytes: 100, currentFile: 'w'),
      );
      expect(
        client.complete('a'),
        throwsA(
          isA<LlmException>().having((e) => e.message, 'm', contains('42%')),
        ),
      );
      expect(engine.loads, 0);
    });

    test('not installed explains where to get it', () {
      mgr.setState(const NotInstalled());
      expect(client.complete('a'), throwsA(isA<LlmException>()));
    });

    test('a failed start is a readable message', () {
      engine.failLoad = 'no memory';
      expect(
        client.complete('a'),
        throwsA(
          isA<LlmException>().having((e) => e.message, 'm', contains('memory')),
        ),
      );
    });

    test('unloadModel frees it and the next call reloads', () async {
      await client.complete('a');
      await client.unloadModel();
      expect(engine.unloads, 1);
      await client.complete('b');
      expect(engine.loads, 2);
    });

    test('releaseContext hands memory back', () async {
      await client.releaseContext();
      expect(engine.releases, 1);
    });

    test('an image goes with the prompt', () async {
      await client.look(Uint8List(3), 'n.png', 'read');
      final m = engine.requests.single.media.single;
      expect([m.kind, m.mime], ['image', 'image/png']);
    });

    test('audio over 30 s is chunked and stitched in order', () async {
      var i = 0;
      engine.script = (_) => 'part${i++}';
      final out = await client.transcribe(wav(70), 'a.wav', 'go');
      expect(engine.requests, hasLength(3)); // 30 + 30 + 10
      expect(out, 'part0 part1 part2');
      for (final r in engine.requests) {
        expect(r.media.single.mime, 'audio/wav');
      }
      // Each piece is itself a valid WAV of at most 30 s.
      final first = engine.requests.first.media.single.bytes;
      expect(String.fromCharCodes(first.sublist(0, 4)), 'RIFF');
      expect(first.length, 44 + 30 * 1000 * 2);
      expect(
        engine.requests.last.media.single.bytes.length,
        44 + 10 * 1000 * 2,
      );
    });

    test('short or non-WAV audio goes whole', () async {
      await client.transcribe(wav(5), 'a.wav', 'go');
      await client.transcribe(Uint8List.fromList([1, 2, 3]), 'a.mp3', 'go');
      expect(engine.requests, hasLength(2));
      expect(engine.requests.last.media.single.mime, 'audio/mpeg');
    });

    test(
      'video needs a sampler; with one it reads frames then audio',
      () async {
        expect(
          client.look(Uint8List(1), 'v.mp4', 'p', video: true),
          throwsA(isA<LlmException>()),
        );
        final c = LocalLlmClient(
          mgr,
          engine,
          videoSampler: (b, n) async =>
              (frames: [Uint8List(1), Uint8List(2)], wav: wav(2)),
        );
        engine.script = (r) => r.media.first.kind;
        final out = await c.look(Uint8List(1), 'v.mp4', 'p', video: true);
        expect(engine.requests.first.media, hasLength(2));
        expect(out, 'image\n\naudio');
      },
    );

    test('jobs run one at a time', () async {
      final slow = _SlowEngine();
      final c = LocalLlmClient(mgr, slow);
      await Future.wait([for (var i = 0; i < 4; i++) c.complete('p$i')]);
      expect(slow.peak, 1);
    });
  });

  group('IsolateLocalEngine', () {
    test(
      'runs the backend on another isolate and reports its errors',
      () async {
        final e = IsolateLocalEngine(_makeEcho);
        expect(e.isLoaded, isFalse);
        await e.load('/w', '/p');
        expect(e.isLoaded, isTrue);
        expect(
          await e.generate(LocalRequest('hi', jsonSchema: {'type': 'array'})),
          '/w|hi|0|true',
        );
        expect(e.generate(const LocalRequest('boom')), throwsStateError);
        await e.releaseContext();
        await e.unload();
        expect(e.isLoaded, isFalse);
        // Starts again on demand.
        await e.load('/w2', '/p');
        expect(await e.generate(const LocalRequest('x')), '/w2|x|0|false');
        await e.unload();
      },
    );
  });

  group('through LlmAiService', () {
    late AiSettings settings;
    late FakeLocalEngine engine;
    late FakeLocalModelManager mgr;
    LlmAiService build({String? Function()? pending}) => LlmAiService(
      settings,
      MockAiService(),
      client: LlmClient(settings, local: LocalLlmClient(mgr, engine)),
      pendingReason: pending,
    );

    setUp(() {
      settings = AiSettings(MemoryPrefs());
      engine = FakeLocalEngine();
      mgr = FakeLocalModelManager(const Ready());
      settings.useBuiltInLocal('gemma-4-e2b');
    });

    test('decks, quiz and podcast come from the local model and parse', () async {
      engine.script = (r) {
        final s = r.jsonSchema;
        if (s == null) return '# Notes\n\nCells are the unit of life.';
        final item = s['items'] as Map;
        if ((item['properties'] as Map?)?.containsKey('speaker') ?? false) {
          return '[{"speaker":"Jack","text":"Hi"},{"speaker":"Jill","text":"Hello"}]';
        }
        if ((item['properties'] as Map?)?.containsKey('options') ?? false) {
          return '[{"question":"Q?","options":["a","b"],"correctIndex":1,"explanation":"e"}]';
        }
        return '[{"front":"F","back":"B"},{"cloze":"The {{c1::cell}} divides"}]';
      };
      final ai = build();
      final m = await ai.generateFromText('Bio', 'text');
      expect(ai.offlineReason, isNull);
      expect(m.cards.map((c) => c.type), [CardType.basic, CardType.cloze]);
      expect(m.cards.last.clozeText, contains('{{c1::cell}}'));
      final q = await ai.generateQuiz('Bio', [(question: 'Q', answer: 'A')]);
      expect(q.single.correctIndex, 1);
      final p = await ai.generatePodcast('Bio', 'n', [
        (question: 'Q', answer: 'A'),
      ]);
      expect(p.map((l) => l.speaker), ['Jack', 'Jill']);
      expect(engine.requests.where((r) => r.jsonSchema != null), hasLength(3));
    });

    test('while downloading, work falls back to the offline generator with the progress', () async {
      settings.disconnect(LlmProvider.builtInLocal);
      mgr.setState(
        const Downloading(bytesReceived: 42, totalBytes: 100, currentFile: 'w'),
      );
      final ai = build(pending: () => mgr.pendingReason);
      final m = await ai.generateFromText('Bio', 'Cells divide. Cells grow.');
      expect(m.summary, isNotNull);
      expect(ai.offlineReason, 'Downloading built-in AI model (42%)…');
      expect(engine.requests, isEmpty);
    });

    test('a failing local model falls back and says why', () async {
      engine.failLoad = 'no memory';
      final ai = build();
      final m = await ai.generateFromText('Bio', 'Cells divide. Cells grow.');
      expect(m.summary, isNotNull);
      expect(ai.offlineReason, contains('Built-in Local AI'));
    });

    test(
      'a reply cut off at the token limit keeps its complete cards',
      () async {
        engine.script = (r) => r.jsonSchema == null ? '# Notes\n\nBody.' : '[{"front":"F","back":"B"},{"front":"F2","back":"B2"},{"front":"cut';
        final ai = build();
        final m = await ai.generateFromText('Bio', 'text');
        expect(ai.offlineReason, isNull);
        expect(m.cards, hasLength(2));
      },
    );

    test('a cut inside a cloze marker still keeps the whole cards', () async {
      engine.script = (r) => r.jsonSchema == null ? '# Notes\n\nBody.' : '[{"front":"F","back":"B"},\n{"cloze": "The server uses {{c1::streaming HTML}}';
      final m = await build().generateFromText('Bio', 'text');
      expect(m.cards, hasLength(1));
    });

    test(
      'structured replies are capped so the prompt keeps its room',
      () async {
        await LocalLlmClient(
          mgr,
          engine,
        ).complete('p', format: LlmFormat.cards);
        expect(engine.requests.single.maxTokens, LlmFormat.cards.maxTokens);
        expect(LlmFormat.cards.maxTokens, lessThan(4096));
      },
    );

    test('a malformed reply falls back instead of crashing', () async {
      engine.reply = 'not json at all';
      final ai = build();
      await ai.generateQuiz('Bio', [(question: 'Q', answer: 'A')]);
      expect(ai.offlineReason, isNotNull);
    });
  });

  group('settings', () {
    test('built-in routing persists and clears', () {
      final prefs = MemoryPrefs();
      final a = AiSettings(prefs)..useBuiltInLocal('gemma-4-e4b');
      final b = AiSettings(prefs);
      expect(b.isConnected(LlmProvider.builtInLocal), isTrue);
      expect(b.route(AiTask.video)!.model, 'gemma-4-e4b');
      b.disconnect(LlmProvider.builtInLocal);
      expect(AiSettings(prefs).route(AiTask.text), isNull);
      expect(a.connected, contains(LlmProvider.builtInLocal));
    });

    test('a cloud key set later does not displace the built-in routes', () {
      final a = AiSettings(MemoryPrefs())..useBuiltInLocal('m');
      a.connect(LlmProvider.openai, apiKey: 'k');
      expect(a.route(AiTask.text)!.provider, LlmProvider.builtInLocal);
    });
  });
}

class _SlowEngine extends FakeLocalEngine {
  int live = 0, peak = 0;
  @override
  Future<String> generate(LocalRequest r) async {
    live++;
    if (live > peak) peak = live;
    await Future<void>.delayed(const Duration(milliseconds: 2));
    live--;
    return 'x';
  }
}
