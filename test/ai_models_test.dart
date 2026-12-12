import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/ai/llm_ai_service.dart';
import 'package:nauwoo/ai/llm_client.dart';
import 'package:nauwoo/ai/llm_settings.dart';
import 'package:nauwoo/ai/prompts.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/services/pickers.dart';
import 'package:nauwoo/services/sources.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/toast.dart';
import 'package:nauwoo/ui/settings_page.dart';
import 'package:provider/provider.dart';

AiSettings _settings([MemoryPrefs? prefs]) =>
    AiSettings(prefs ?? MemoryPrefs());

http.Response _json(Object body, [int status = 200]) =>
    http.Response(jsonEncode(body), status);

void main() {
  group('settings', () {
    test('connecting a provider routes text to it and survives a restart', () {
      final prefs = MemoryPrefs();
      final a = _settings(prefs)
        ..connect(LlmProvider.anthropic, apiKey: ' sk-1 ');
      expect(a.isConnected(LlmProvider.anthropic), isTrue);
      expect(a.config(LlmProvider.anthropic)!.apiKey, 'sk-1');
      expect(a.route(AiTask.text)!.provider, LlmProvider.anthropic);
      expect(a.route(AiTask.text)!.model, 'claude-sonnet-5-5');

      final b = _settings(prefs);
      expect(b.isConnected(LlmProvider.anthropic), isTrue);
      expect(b.route(AiTask.text)!.model, 'claude-sonnet-5-5');
    });

    test('a local server needs an address, not a key', () {
      final a = _settings();
      a.connect(LlmProvider.custom, apiKey: '');
      expect(a.isConnected(LlmProvider.custom), isFalse);
      a.connect(LlmProvider.custom, apiKey: '', baseUrl: 'http://h:1/v1/');
      expect(a.isConnected(LlmProvider.custom), isTrue);
      expect(a.baseUrl(LlmProvider.custom), 'http://h:1/v1');
    });

    test('disconnecting drops the routes that used the provider', () {
      final a = _settings()
        ..connect(LlmProvider.openai, apiKey: 'k')
        ..connect(LlmProvider.gemini, apiKey: 'g')
        ..setRoute(AiTask.audio, LlmProvider.openai, 'whisper-1')
        ..setRoute(AiTask.video, LlmProvider.gemini, 'gemini-2.0-flash');
      a.disconnect(LlmProvider.openai);
      expect(a.route(AiTask.audio), isNull);
      expect(a.route(AiTask.text), isNull);
      expect(a.route(AiTask.video)!.provider, LlmProvider.gemini);
    });

    test('an edited prompt is kept, and reset or default text clears it', () {
      final prefs = MemoryPrefs();
      final a = _settings(prefs);
      expect(a.prompt(PromptKind.quiz), PromptKind.quiz.defaultTemplate);
      a.setPrompt(PromptKind.quiz, 'Write {{count}} hard questions.');
      expect(a.isEdited(PromptKind.quiz), isTrue);
      expect(_settings(prefs).prompt(PromptKind.quiz), contains('hard'));
      a.resetPrompt(PromptKind.quiz);
      expect(a.isEdited(PromptKind.quiz), isFalse);
      a.setPrompt(PromptKind.quiz, PromptKind.quiz.defaultTemplate);
      expect(a.isEdited(PromptKind.quiz), isFalse);
    });

    test('every default prompt only uses placeholders it documents', () {
      for (final k in PromptKind.values) {
        final used = RegExp(r'\{\{(\w+)\}\}')
            .allMatches(k.defaultTemplate)
            .map((m) => m[1]!)
            .toSet();
        expect(k.variables.toSet().containsAll(used), isTrue, reason: k.name);
      }
    });

    test('placeholders fill in and cloze markers are left alone', () {
      expect(
        fillTemplate('{{title}}: {{c1::x}} {{nope}}', {'title': 'T'}),
        'T: {{c1::x}} {{nope}}',
      );
    });
  });

  group('client', () {
    test('Anthropic request and reply', () async {
      late http.Request seen;
      final ai = _settings()..connect(LlmProvider.anthropic, apiKey: 'sk-a');
      final c = LlmClient(
        ai,
        client: MockClient((r) async {
          seen = r;
          return _json({
            'content': [
              {'type': 'text', 'text': 'hello'},
            ],
          });
        }),
      );
      final out = await c.complete(ai.route(AiTask.text)!, 'hi');
      expect(out, 'hello');
      expect(seen.url.toString(), 'https://api.anthropic.com/v1/messages');
      expect(seen.headers['x-api-key'], 'sk-a');
      expect(seen.headers['anthropic-version'], isNotEmpty);
      expect(jsonDecode(seen.body)['model'], 'claude-sonnet-5-5');
    });

    test('OpenAI-style request and reply', () async {
      late http.Request seen;
      final ai = _settings()
        ..connect(LlmProvider.custom, apiKey: '', baseUrl: 'http://h/v1')
        ..setRoute(AiTask.text, LlmProvider.custom, 'llama3');
      final c = LlmClient(
        ai,
        client: MockClient((r) async {
          seen = r;
          return _json({
            'choices': [
              {
                'message': {'content': 'yo'},
              },
            ],
          });
        }),
      );
      expect(await c.complete(ai.route(AiTask.text)!, 'hi'), 'yo');
      expect(seen.url.toString(), 'http://h/v1/chat/completions');
      expect(seen.headers.containsKey('authorization'), isFalse);
    });

    test('Gemini request and reply', () async {
      late http.Request seen;
      final ai = _settings()..connect(LlmProvider.gemini, apiKey: 'g');
      final c = LlmClient(
        ai,
        client: MockClient((r) async {
          seen = r;
          return _json({
            'candidates': [
              {
                'content': {
                  'parts': [
                    {'text': 'a'},
                    {'text': 'b'},
                  ],
                },
              },
            ],
          });
        }),
      );
      expect(await c.complete(ai.route(AiTask.text)!, 'hi'), 'ab');
      expect(seen.url.path, endsWith(':generateContent'));
      expect(seen.headers['x-goog-api-key'], 'g');
    });

    test('bad keys and server errors become readable messages', () async {
      final ai = _settings()..connect(LlmProvider.openai, apiKey: 'k');
      Future<Object?> run(int status, Object body) async {
        final c = LlmClient(
          ai,
          client: MockClient((_) async => _json(body, status)),
        );
        try {
          return await c.complete(ai.route(AiTask.text)!, 'x');
        } on LlmException catch (e) {
          return e.message;
        }
      }

      expect(await run(401, {}), contains('did not accept the API key'));
      expect(await run(429, {}), contains('rate limiting'));
      expect(
        await run(500, {
          'error': {'message': 'boom'},
        }),
        allOf(contains('500'), contains('boom')),
      );
    });
  });

  group('service', () {
    test('without a chosen model it uses the offline fallback', () async {
      var called = false;
      final ai = _settings();
      final svc = LlmAiService(
        ai,
        MockAiService(delay: Duration.zero),
        client: LlmClient(
          ai,
          client: MockClient((_) async {
            called = true;
            return _json({});
          }),
        ),
      );
      final g = await svc.generateFromText(
        'Cells',
        'Cells are the basic unit of life. Mitochondria make energy for cells.',
      );
      expect(called, isFalse);
      expect(g.cards, isNotEmpty);
    });

    test('notes and cards come from the model, using the saved prompts', () async {
      final prompts = <String>[];
      final ai = _settings()
        ..connect(LlmProvider.anthropic, apiKey: 'k')
        ..setPrompt(PromptKind.notes, 'NOTES for {{title}}: {{material}}');
      final svc = LlmAiService(
        ai,
        MockAiService(delay: Duration.zero),
        client: LlmClient(
          ai,
          client: MockClient((r) async {
            final p = jsonDecode(r.body)['messages'][0]['content'] as String;
            prompts.add(p);
            final isNotes = p.startsWith('NOTES');
            return _json({
              'content': [
                {
                  'type': 'text',
                  'text': isNotes
                      ? '## Core Concept\n\nCells are tiny.'
                      : 'Here you go:\n```json\n[{"front":"Q?","back":"A"},'
                            '{"cloze":"The {{c1::nucleus}} holds DNA."}]\n```',
                },
              ],
            });
          }),
        ),
      );
      final g = await svc.generateFromText('Cells', 'body text');
      expect(prompts.first, 'NOTES for Cells: body text');
      expect(g.notes, startsWith('## Core Concept'));
      expect(g.summary, 'Cells are tiny.');
      expect(g.cards, hasLength(2));
      expect(g.cards.last.clozeText, 'The {{c1::nucleus}} holds DNA.');
      expect(ai.lastError, isNull);
    });

    test('a failing call falls back and reports why', () async {
      final ai = _settings()..connect(LlmProvider.openai, apiKey: 'bad');
      final svc = LlmAiService(
        ai,
        MockAiService(delay: Duration.zero),
        client: LlmClient(ai, client: MockClient((_) async => _json({}, 401))),
      );
      final q = await svc.generateQuiz('T', [
        (question: 'One?', answer: 'a'),
        (question: 'Two?', answer: 'b'),
      ]);
      expect(q, isNotEmpty);
      expect(ai.lastError, contains('API key'));
    });

    test('quiz and podcast replies are parsed and checked', () async {
      final ai = _settings()..connect(LlmProvider.openai, apiKey: 'k');
      String reply = '';
      final svc = LlmAiService(
        ai,
        MockAiService(delay: Duration.zero),
        client: LlmClient(
          ai,
          client: MockClient(
            (_) async => _json({
              'choices': [
                {
                  'message': {'content': reply},
                },
              ],
            }),
          ),
        ),
      );
      reply =
          '[{"question":"Q?","options":["a","b","c","d"],"correctIndex":2,'
          '"explanation":"because"},'
          '{"question":"Bad","options":["a"],"correctIndex":5}]';
      final qs = await svc.generateQuiz('T', [(question: 'x', answer: 'y')]);
      expect(qs, hasLength(1));
      expect(qs.single.correctIndex, 2);

      reply = '[{"speaker":"jack","text":"Hi"},{"speaker":"Jill","text":"Yo"}]';
      final lines = await svc.generatePodcast('T', 'n', const []);
      expect([for (final l in lines) l.speaker], ['Jack', 'Jill']);
    });
  });

  group('errors and model lists', () {
    test(
      'a 404 for a retired model says what to do and quotes the provider',
      () async {
        final ai = _settings()..connect(LlmProvider.gemini, apiKey: 'g');
        final c = LlmClient(
          ai,
          client: MockClient(
            (_) async => _json({
              'error': {
                'message': 'models/gemini-2.0-flash is no longer available',
              },
            }, 404),
          ),
        );
        await expectLater(
          c.complete(TaskRoute(LlmProvider.gemini, 'gemini-2.0-flash'), 'x'),
          throwsA(
            isA<LlmException>().having(
              (e) => e.message,
              'message',
              allOf(
                contains('404'),
                contains('retired'),
                contains('no longer available'),
                contains('Test connection'),
              ),
            ),
          ),
        );
      },
    );

    test('Gemini lists only models that can generate text, without the models/ prefix', () async {
      late Uri seen;
      final ai = _settings()..connect(LlmProvider.gemini, apiKey: 'g');
      final c = LlmClient(
        ai,
        client: MockClient((r) async {
          seen = r.url;
          return _json({
            'models': [
              {
                'name': 'models/gemini-3.8-flash',
                'supportedGenerationMethods': ['generateContent'],
              },
              {
                'name': 'models/embedding-001',
                'supportedGenerationMethods': ['embedContent'],
              },
            ],
          });
        }),
      );
      expect(await c.listModels(LlmProvider.gemini), ['gemini-3.8-flash']);
      expect(seen.path, '/v1beta/models');
    });

    test('OpenAI-style and Anthropic lists read data[].id', () async {
      final ai = _settings()
        ..connect(LlmProvider.openai, apiKey: 'k')
        ..connect(LlmProvider.anthropic, apiKey: 'a');
      final c = LlmClient(
        ai,
        client: MockClient(
          (_) async => _json({
            'data': [
              {'id': 'm1'},
              {'id': 'm2'},
            ],
          }),
        ),
      );
      expect(await c.listModels(LlmProvider.openai), ['m1', 'm2']);
      expect(await c.listModels(LlmProvider.anthropic), ['m1', 'm2']);
    });

    testWidgets(
      'a failed request shows an error naming the provider and model',
      (tester) async {
        final ai = _settings()
          ..connect(LlmProvider.gemini, apiKey: 'g')
          ..setRoute(AiTask.text, LlmProvider.gemini, 'gemini-2.0-flash');
        final svc = LlmAiService(
          ai,
          MockAiService(delay: Duration.zero),
          client: LlmClient(
            ai,
            client: MockClient(
              (_) async => _json({
                'error': {'message': 'gone'},
              }, 404),
            ),
          ),
        );
        await tester.pumpWidget(
          NauwooApp(ai: svc, aiSettings: ai, store: MemoryStore()),
        );
        await tester.pumpAndSettle();
        await tester.runAsync(
          () => svc.tutorReply('Cells are small.', 'what?'),
        );
        await tester.pump();
        final bar = find.byKey(const ValueKey('model-error'));
        expect(bar, findsOneWidget);
        expect(
          find.descendant(
            of: bar,
            matching: find.textContaining('Google Gemini (gemini-2.0-flash)'),
          ),
          findsOneWidget,
        );
        expect(find.textContaining('gone'), findsOneWidget);
      },
    );
  });

  group('not generated by AI', () {
    const body =
        'Cells are the basic unit of life. Mitochondria make energy for cells.';

    http.Response ok(String text) => _json({
      'content': [
        {'type': 'text', 'text': text},
      ],
    });

    test('the service says why it used the offline generator, and clears it on success', () async {
      final ai = _settings();
      var fail = true;
      final svc = LlmAiService(
        ai,
        MockAiService(delay: Duration.zero),
        client: LlmClient(
          ai,
          client: MockClient(
            (r) async => fail
                ? _json({
                    'error': {'message': 'overloaded'},
                  }, 500)
                : ok(
                    r.body.contains('flashcard')
                        ? '[{"front":"Q?","back":"A"}]'
                        : '## Core Concept\n\nFine.',
                  ),
          ),
        ),
      );
      await svc.generateFromText('Cells', body);
      expect(svc.offlineReason, kNoModelReason);

      ai.connect(LlmProvider.anthropic, apiKey: 'k');
      await svc.generateFromText('Cells', body);
      expect(
        svc.offlineReason,
        allOf(contains('Anthropic'), contains('overloaded')),
      );

      fail = false;
      await svc.generateFromText('Cells', body);
      expect(svc.offlineReason, isNull);
    });

    test(
      'a deck made offline is marked, then retried with AI and unmarked',
      () async {
        final ai = _settings()..connect(LlmProvider.anthropic, apiKey: 'k');
        var fail = true;
        final svc = LlmAiService(
          ai,
          MockAiService(delay: Duration.zero),
          client: LlmClient(
            ai,
            client: MockClient(
              (r) async => fail
                  ? _json({}, 401)
                  : ok(
                      r.body.contains('study-card author')
                          ? '[{"front":"AI question?","back":"AI answer"}]'
                          : '## Core Concept\n\nFrom the model.',
                    ),
            ),
          ),
        );
        final s = AppState(store: MemoryStore(), ai: svc);
        await s.init();
        final m = await s.addTextNote('Cells', body);
        await Future<void>.delayed(const Duration(milliseconds: 50));
        expect(m.offline['notes'], contains('API key'));
        expect(m.offline['cards'], contains('API key'));
        final offlineCards = s.cardsFor(m.id).map((c) => c.id).toSet();
        expect(offlineCards, isNotEmpty);
        expect(m.offlineCardIds, offlineCards);

        // The person's own card survives a retry.
        await s.addCard(m.id, 'Mine?', 'Yes');

        expect(await s.retryWithAi(m.id, 'cards'), contains('API key'));
        expect(m.offline.containsKey('cards'), isTrue);

        fail = false;
        expect(await s.retryWithAi(m.id, 'cards'), isNull);
        expect(m.offline, isEmpty);
        expect(m.offlineCardIds, isEmpty);
        expect(m.notes, contains('From the model'));
        final fronts = s.cardsFor(m.id).map((c) => c.front).toList();
        expect(fronts, containsAll(['AI question?', 'Mine?']));
        expect(
          s.cardsFor(m.id).every((c) => !offlineCards.contains(c.id)),
          isTrue,
        );
      },
    );

    testWidgets(
      'the deck page says it is not AI, shows the error and retries',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final ai = _settings()..connect(LlmProvider.anthropic, apiKey: 'k');
        var fail = true;
        final svc = LlmAiService(
          ai,
          MockAiService(delay: Duration.zero),
          client: LlmClient(
            ai,
            client: MockClient(
              (r) async => fail
                  ? _json({
                      'error': {'message': 'model exploded'},
                    }, 500)
                  : ok(
                      r.body.contains('study-card author')
                          ? '[{"front":"Q?","back":"A"}]'
                          : '## Core Concept\n\nFrom the model.',
                    ),
            ),
          ),
        );
        final s = AppState(store: MemoryStore(), ai: svc);
        late String id;
        await tester.runAsync(() async {
          await s.init();
          final m = await s.addTextNote('Cells', body);
          id = m.id;
          await Future<void>.delayed(const Duration(milliseconds: 50));
        });
        await tester.pumpWidget(
          MultiProvider(
            providers: [
              ChangeNotifierProvider.value(value: s),
              ChangeNotifierProvider.value(value: ai),
            ],
            child: MaterialApp(home: MaterialDetailScreen(materialId: id)),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('NOT GENERATED BY AI'), findsOneWidget);
        expect(find.textContaining('model exploded'), findsOneWidget);

        fail = false;
        await tester.runAsync(() async {
          await tester.tap(find.text('Retry with AI'));
          await Future<void>.delayed(const Duration(milliseconds: 100));
        });
        await tester.pumpAndSettle();
        expect(find.text('NOT GENERATED BY AI'), findsNothing);
        expect(find.textContaining('From the model'), findsOneWidget);
      },
    );

    test('flags survive saving and loading', () {
      final m = StudyMaterial(
        id: 'a',
        title: 'T',
        kind: MaterialKind.textNote,
        createdAt: DateTime(2026),
        offline: {'quiz': 'why'},
        offlineCardIds: {'c1'},
      );
      final back = StudyMaterial.fromJson(
        jsonDecode(jsonEncode(m.toJson())) as Map<String, dynamic>,
      );
      expect(back.offline, {'quiz': 'why'});
      expect(back.offlineCardIds, {'c1'});
    });
  });

  group('error notice position', () {
    test('defaults to bottom right and a choice is remembered', () {
      final prefs = MemoryPrefs();
      final a = _settings(prefs);
      expect(a.toastPosition, ToastPosition.bottomRight);
      a.connect(LlmProvider.openai, apiKey: 'k');
      expect(_settings(prefs).toastPosition, ToastPosition.bottomRight);
      a.setToastPosition(ToastPosition.topRight);
      final b = _settings(prefs);
      expect(b.toastPosition, ToastPosition.topRight);
      b.connect(LlmProvider.openai, apiKey: 'k'); // a later save keeps it
      expect(_settings(prefs).toastPosition, ToastPosition.topRight);
    });

    test('it is a quarter of a wide window, and fits a phone', () {
      expect(ToastHost.widthFor(1600), 380);
      expect(ToastHost.widthFor(1280), 320);
      expect(ToastHost.widthFor(800), 300);
      expect(ToastHost.widthFor(390), 390 - 32);
    });

    testWidgets('it appears small, in the corner chosen in Settings', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(1280, 800);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final ai = _settings();
      await tester.pumpWidget(NauwooApp(aiSettings: ai, store: MemoryStore()));
      await tester.pumpAndSettle();
      final toast = find.byKey(const ValueKey('model-error'));

      ai.reportError('Boom');
      await tester.pumpAndSettle();
      var r = tester.getRect(toast);
      expect(r.width, lessThanOrEqualTo(380));
      expect(r.height, lessThan(120));
      expect(r.right, greaterThan(1240));
      expect(r.bottom, greaterThan(700));

      ai.setToastPosition(ToastPosition.topRight);
      ai.reportError('Boom again');
      await tester.pumpAndSettle();
      r = tester.getRect(toast);
      expect(r.right, greaterThan(1240));
      expect(r.top, lessThan(40));

      await tester.tap(
        find.descendant(of: toast, matching: find.byIcon(Icons.close)),
      );
      await tester.pumpAndSettle();
      expect(toast, findsNothing);
    });
  });

  group('media', () {
    final bytes = Uint8List.fromList([1, 2, 3, 4]);
    late Future<Uint8List> Function(String) saved;
    setUp(() {
      saved = readFileBytes;
      readFileBytes = (_) async => bytes;
    });
    tearDown(() => readFileBytes = saved);

    LlmAiService svc(AiSettings ai, MockClient c) => LlmAiService(
      ai,
      MockAiService(delay: Duration.zero),
      client: LlmClient(ai, client: c),
    );

    test('with no model chosen, audio, image and video explain what to do', () {
      final s = svc(_settings(), MockClient((_) async => _json({})));
      expect(s.transcribeAudio('a.mp3'), throwsA(isA<SourceException>()));
      expect(s.readImage('a.png'), throwsA(isA<SourceException>()));
      expect(s.transcribeVideo('a.mp4'), throwsA(isA<SourceException>()));
    });

    test(
      'OpenAI transcribes audio through the transcription endpoint',
      () async {
        late http.BaseRequest seen;
        final ai = _settings()
          ..connect(LlmProvider.openai, apiKey: 'k')
          ..setRoute(AiTask.audio, LlmProvider.openai, 'whisper-1');
        final s = svc(
          ai,
          MockClient((r) async {
            seen = r;
            return _json({'text': ' Hello class. '});
          }),
        );
        expect(await s.transcribeAudio('/x/lecture.mp3'), 'Hello class.');
        expect(seen.url.path, '/v1/audio/transcriptions');
        expect(seen.headers['authorization'], 'Bearer k');
      },
    );

    test(
      'Gemini listens to audio and watches video with the saved prompt',
      () async {
        final bodies = <Map>[];
        final ai = _settings()
          ..connect(LlmProvider.gemini, apiKey: 'g')
          ..setRoute(AiTask.audio, LlmProvider.gemini, 'gemini-2.0-flash')
          ..setRoute(AiTask.video, LlmProvider.gemini, 'gemini-2.0-flash')
          ..setPrompt(PromptKind.video, 'Summarise the video.');
        final s = svc(
          ai,
          MockClient((r) async {
            bodies.add(jsonDecode(r.body) as Map);
            return _json({
              'candidates': [
                {
                  'content': {
                    'parts': [
                      {'text': 'done'},
                    ],
                  },
                },
              ],
            });
          }),
        );
        expect(await s.transcribeAudio('a.m4a'), 'done');
        expect(await s.transcribeVideo('talk.mov'), 'done');
        final audio = bodies[0]['contents'][0]['parts'] as List;
        expect(audio[1]['inline_data']['mime_type'], 'audio/mp4');
        expect(audio[1]['inline_data']['data'], base64Encode(bytes));
        final video = bodies[1]['contents'][0]['parts'] as List;
        expect(video[0]['text'], 'Summarise the video.');
        expect(video[1]['inline_data']['mime_type'], 'video/quicktime');
      },
    );

    test('images go to Anthropic and OpenAI in their own formats', () async {
      final seen = <Map>[];
      final ai = _settings()
        ..connect(LlmProvider.anthropic, apiKey: 'a')
        ..setRoute(AiTask.vision, LlmProvider.anthropic, 'claude-sonnet-5-5');
      final client = MockClient((r) async {
        seen.add(jsonDecode(r.body) as Map);
        return seen.length == 1
            ? _json({
                'content': [
                  {'type': 'text', 'text': 'from claude'},
                ],
              })
            : _json({
                'choices': [
                  {
                    'message': {'content': 'from gpt'},
                  },
                ],
              });
      });
      expect(await svc(ai, client).readImage('n.PNG'), 'from claude');
      final block = seen[0]['messages'][0]['content'][0];
      expect(block['source']['media_type'], 'image/png');

      ai
        ..connect(LlmProvider.openai, apiKey: 'o')
        ..setRoute(AiTask.vision, LlmProvider.openai, 'gpt-4o');
      expect(await svc(ai, client).readImage('n.jpg'), 'from gpt');
      final url = seen[1]['messages'][0]['content'][1]['image_url']['url'];
      expect(url, startsWith('data:image/jpeg;base64,'));
    });

    test(
      'providers that cannot do a job say so, and big files are refused',
      () async {
        final ai = _settings()
          ..connect(LlmProvider.anthropic, apiKey: 'a')
          ..setRoute(AiTask.audio, LlmProvider.anthropic, 'm')
          ..setRoute(AiTask.video, LlmProvider.anthropic, 'm');
        final s = svc(ai, MockClient((_) async => _json({})));
        await expectLater(
          s.transcribeAudio('a.mp3'),
          throwsA(
            isA<SourceException>().having(
              (e) => e.message,
              'message',
              contains('cannot listen'),
            ),
          ),
        );
        await expectLater(
          s.transcribeVideo('a.mp4'),
          throwsA(
            isA<SourceException>().having(
              (e) => e.message,
              'message',
              contains('Gemini'),
            ),
          ),
        );
        expect(ai.lastError, contains('Gemini'));

        readFileBytes = (_) async => Uint8List(26 * 1024 * 1024);
        ai
          ..connect(LlmProvider.openai, apiKey: 'o')
          ..setRoute(AiTask.audio, LlmProvider.openai, 'whisper-1');
        await expectLater(
          svc(
            ai,
            MockClient((_) async => _json({})),
          ).transcribeAudio('big.wav'),
          throwsA(
            isA<SourceException>().having(
              (e) => e.message,
              'message',
              contains('25 MB'),
            ),
          ),
        );
      },
    );
  });

  group('settings page', () {
    Future<AiSettings> pump(WidgetTester tester, {AiSettings? ai}) async {
      tester.view.physicalSize = const Size(1280, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final settings = ai ?? _settings();
      final s = AppState(
        store: MemoryStore(),
        ai: MockAiService(delay: Duration.zero),
      );
      await tester.runAsync(s.init);
      await tester.pumpWidget(
        MultiProvider(
          providers: [
            ChangeNotifierProvider.value(value: s),
            ChangeNotifierProvider.value(value: settings),
          ],
          child: MaterialApp(
            home: Scaffold(body: SettingsPage(prefs: MemoryPrefs())),
          ),
        ),
      );
      await tester.pumpAndSettle();
      return settings;
    }

    testWidgets('connect a provider and choose its model', (tester) async {
      final ai = await pump(tester);
      await tester.tap(find.text('AI models'));
      await tester.pumpAndSettle();
      // Anthropic is selected first; the other providers are in the list.
      expect(find.text('Not connected'), findsOneWidget);
      for (final name in [
        'Anthropic',
        'OpenAI',
        'Google Gemini',
        'Custom endpoint',
      ]) {
        expect(find.text(name), findsWidgets, reason: name);
      }

      await tester.enterText(
        find.byKey(const ValueKey('key-anthropic')),
        'sk-test',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Connect').first);
      await tester.pumpAndSettle();
      expect(ai.isConnected(LlmProvider.anthropic), isTrue);
      expect(find.text('Connected'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('list-detail-routing')));
      await tester.pumpAndSettle();
      Finder picker() => find.byWidgetPredicate(
        (w) =>
            w.key is ValueKey &&
            '${(w.key as ValueKey).value}'.startsWith('model-text'),
      );
      expect(picker(), findsOneWidget);

      // The list is a dropdown, and a model can be changed again and again.
      ai.setModels(LlmProvider.anthropic, ['model-a', 'model-b', 'model-c']);
      await tester.pumpAndSettle();
      for (final m in ['model-b', 'model-c', 'model-a']) {
        await tester.tap(picker());
        await tester.pumpAndSettle();
        await tester.tap(find.text(m).last);
        await tester.pumpAndSettle();
        expect(ai.route(AiTask.text)!.model, m);
      }

      // A name that is not on the list can still be typed.
      await tester.tap(picker());
      await tester.pumpAndSettle();
      await tester.tap(find.textContaining('Other'));
      await tester.pumpAndSettle();
      await tester.enterText(picker(), 'my-model');
      await tester.pump();
      expect(ai.route(AiTask.text)!.model, 'my-model');
    });

    testWidgets('prompts can be edited, previewed and reset', (tester) async {
      final ai = await pump(tester);
      await tester.tap(find.text('Prompts'));
      await tester.pumpAndSettle();

      final preview = find.byKey(const ValueKey('prompt-preview'));
      expect(
        find.descendant(
          of: preview,
          matching: find.textContaining('Photosynthesis'),
        ),
        findsWidgets,
      );

      await tester.enterText(
        find.byKey(const ValueKey('prompt-notes')),
        'Explain {{title}} briefly.',
      );
      await tester.pump();
      expect(
        find.descendant(
          of: preview,
          matching: find.text('Explain Photosynthesis briefly.'),
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Save prompt'));
      await tester.pumpAndSettle();
      expect(ai.prompt(PromptKind.notes), 'Explain {{title}} briefly.');

      await tester.tap(find.text('Reset to default'));
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Reset'),
        ),
      );
      await tester.pumpAndSettle();
      expect(ai.isEdited(PromptKind.notes), isFalse);
      expect(
        find.descendant(of: preview, matching: find.textContaining('Feynman')),
        findsWidgets,
      );
    });
  });
}
