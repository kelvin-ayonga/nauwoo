import 'dart:convert';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/data/woo.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/services/pickers.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:provider/provider.dart';

Uint8List zip(Map<String, Object> files) {
  final a = Archive();
  files.forEach((name, content) {
    final bytes = content is String
        ? utf8.encode(content)
        : content as List<int>;
    a.addFile(ArchiveFile(name, bytes.length, bytes));
  });
  return Uint8List.fromList(ZipEncoder().encode(a));
}

String deckJson(Map<String, Object?> extra) =>
    jsonEncode({'title': 'T', ...extra});

final png = Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]);

Future<AppState> richState() async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    imageAspect: (_) async => 1.5,
  );
  await s.init();
  final m = await s.addTextNote(
    'Marshes',
    'Salt marshes slow the water. Roots hold the soil.',
  );
  await Future<void>.delayed(const Duration(milliseconds: 40));
  m.examDate = DateTime(2026, 11, 3);
  m.settings = StudySettings(
    target: ScheduleTarget.exam,
    learningMinutes: 3,
    maxIntervalDays: 90,
  );
  await s.addCard(m.id, 'What slows water?', 'Marsh grass');
  await s.addClozeCards(m.id, 'Roots {{c1::hold}} the {{c2::soil}} together');
  final name = await s.store.saveMediaBytes(png, '.png');
  s.cards.add(
    Flashcard(
      id: 'occ0',
      materialId: m.id,
      front: 'Q',
      back: 'A',
      type: CardType.imageOcclusion,
      groupId: 'g1',
      imageName: name,
      imageAspect: 1.5,
      masks: const [
        OcclusionMask(
          0.1,
          0.1,
          0.4,
          0.3,
          question: 'What is this?',
          answer: 'Roots',
        ),
        OcclusionMask(0.5, 0.5, 0.9, 0.9),
      ],
      maskIndex: 0,
    ),
  );
  s.cards.add(
    Flashcard(
      id: 'occ1',
      materialId: m.id,
      front: 'Q',
      back: 'A',
      type: CardType.imageOcclusion,
      groupId: 'g1',
      imageName: name,
      imageAspect: 1.5,
      masks: const [
        OcclusionMask(
          0.1,
          0.1,
          0.4,
          0.3,
          question: 'What is this?',
          answer: 'Roots',
        ),
        OcclusionMask(0.5, 0.5, 0.9, 0.9),
      ],
      maskIndex: 1,
    ),
  );
  m.quiz.add(
    QuizQuestion(
      id: 'q',
      question: 'Which holds soil?',
      options: ['Roots', 'Wind', 'Sun', 'Salt'],
      correctIndex: 0,
      explanation: 'Roots bind it.',
    ),
  );
  await s.generatePodcast(m.id);
  return s;
}

void main() {
  group('writing', () {
    test(
      'a deck becomes a zip with deck.json first and the agreed folders',
      () async {
        final s = await richState();
        final bytes = await s.exportWoo(s.materials.first.id);
        final names = ZipDecoder()
            .decodeBytes(bytes)
            .files
            .map((f) => f.name)
            .toList();
        expect(names.first, 'deck.json');
        expect(
          names,
          containsAll([
            'content/notes.md',
            'content/quizzes.json',
            'content/source_text.md',
            'content/podcasts/pod_01.json',
            'assets/media/img_001.png',
          ]),
        );
        final j = jsonDecode(
          utf8.decode(
            ZipDecoder().decodeBytes(bytes).files.first.content as List<int>,
          ),
        ) as Map<String, dynamic>;
        expect(j['schema_version'], 2);
        expect(j.containsKey('stats'), isFalse);
        expect(j['exam_date'], '2026-11-03');
        expect((j['study_settings'] as Map)['learning_minutes'], 3);
        expect((j['podcasts'] as List).single['audio'], isNull);
        expect((j['flashcards'] as List).map((c) => c['type']).toSet(), {
          'basic',
          'cloze',
          'image_occlusion',
        });
        expect((j['flashcards'] as List).first['id'], 'card_001');
      },
    );

    test(
      'cloze cards from one text share a group; no study history is written',
      () async {
        final s = await richState();
        await s.rate(s.cards.first, Rating.mastered);
        final bytes = await s.exportWoo(s.materials.first.id);
        final text = utf8.decode(
          ZipDecoder().decodeBytes(bytes).files.first.content as List<int>,
        );
        expect(text, isNot(contains('lastReviewed')));
        expect(text, isNot(contains('intervalDays')));
        final cards = (jsonDecode(text)['flashcards'] as List)
            .where((c) => c['type'] == 'cloze')
            .toList();
        final byGroup = <Object?, int>{};
        for (final c in cards) {
          byGroup.update(c['group'], (n) => n + 1, ifAbsent: () => 1);
        }
        expect(
          byGroup.values,
          contains(2),
          reason: 'two gaps of one sentence share a group',
        );
      },
    );

    test('an empty deck still writes a valid file', () async {
      final s = AppState(
        store: MemoryStore(),
        ai: MockAiService(delay: Duration.zero),
      );
      await s.init();
      final m = await s.addTextNote('Empty', '');
      await Future<void>.delayed(const Duration(milliseconds: 30));
      final bytes = await s.exportWoo(m.id);
      expect(ZipDecoder().decodeBytes(bytes).files.first.name, 'deck.json');
    });
  });

  group('round trip', () {
    test(
      'everything comes back in a fresh install, with new ids and no history',
      () async {
        final a = await richState();
        await a.rate(a.cards.first, Rating.mastered);
        final bytes = await a.exportWoo(a.materials.first.id);

        final b = AppState(
          store: MemoryStore(),
          ai: MockAiService(delay: Duration.zero),
          imageAspect: (_) async => 1.0,
        );
        await b.init();
        final d = decodeWoo(bytes);
        expect(d.warnings, isEmpty);
        final m = await b.importWoo(d);
        expect(m.title, 'Marshes');
        expect(m.examDate, DateTime(2026, 11, 3));
        expect(m.settings.target, ScheduleTarget.exam);
        expect(m.settings.maxIntervalDays, 90);
        expect(m.notes, a.materials.first.notes);
        expect(m.sourceText, contains('Salt marshes'));
        expect(m.quiz.single.question, 'Which holds soil?');
        expect(m.quiz.single.id, isNot('q'));
        final cards = b.cardsFor(m.id);
        int count(List<Flashcard> l, CardType t) =>
            l.where((c) => c.type == t).length;
        expect(count(cards, CardType.basic), count(a.cards, CardType.basic));
        expect(count(cards, CardType.cloze), count(a.cards, CardType.cloze));
        final occ = cards
            .where((c) => c.type == CardType.imageOcclusion)
            .toList();
        expect(occ.length, 2);
        expect(occ.first.masks.first.question, 'What is this?');
        expect(occ.first.imageAspect, 1.5, reason: 'the file says so');
        expect(occ.map((c) => c.maskIndex).toSet(), {0, 1});
        expect((b.store as MemoryStore).bytesOf[occ.first.imageName], png);
        expect(
          cards.every((c) => c.reps == 0 && c.lastReviewed == null),
          isTrue,
        );
        expect(
          b.podcastsFor(m.id).single.lines.length,
          a.podcasts.first.lines.length,
        );
        expect(m.originId, isNotEmpty);
      },
    );

    test('importing twice is noticed, and can replace or keep both', () async {
      final a = await richState();
      final bytes = await a.exportWoo(a.materials.first.id);
      final b = AppState(
        store: MemoryStore(),
        ai: MockAiService(delay: Duration.zero),
        imageAspect: (_) async => 1.0,
      );
      await b.init();
      final first = await b.importWoo(decodeWoo(bytes));
      expect(b.deckFromSameFile(decodeWoo(bytes))?.id, first.id);
      await b.importWoo(decodeWoo(bytes));
      expect(b.materials.length, 2, reason: 'keep both');
      final third = await b.importWoo(decodeWoo(bytes), replace: true);
      expect(b.materials.length, 2, reason: 'one replaced');
      expect(b.materials.any((m) => m.id == third.id), isTrue);
      expect(
        b.cards.every((c) => b.materialById(c.materialId) != null),
        isTrue,
        reason: 'no orphan cards',
      );
    });

    test(
      'the same deck exported from an imported copy keeps its origin',
      () async {
        final a = await richState();
        final b = AppState(
          store: MemoryStore(),
          ai: MockAiService(delay: Duration.zero),
          imageAspect: (_) async => 1.0,
        );
        await b.init();
        final d = decodeWoo(await a.exportWoo(a.materials.first.id));
        final m = await b.importWoo(d);
        final again = decodeWoo(await b.exportWoo(m.id));
        expect(again.originId, d.originId);
      },
    );
  });

  group('reading other tools\' files', () {
    test('only a title and cards are needed', () {
      final d = decodeWoo(
        zip({
          'deck.json': '{"title":"Capitals","flashcards":[{"front":"France?","back":"Paris"}]}',
        }),
      );
      expect(d.title, 'Capitals');
      expect(d.cards.single.type, CardType.basic);
      expect(d.warnings, isEmpty);
    });

    test('a missing title falls back to the file name', () {
      final d = decodeWoo(
        zip({'deck.json': '{"flashcards":[{"front":"a","back":"b"}]}'}),
        fallbackTitle: 'my-file',
      );
      expect(d.title, 'my-file');
    });

    test('your sketch\'s example is accepted, pictures on basic cards are reported', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'version': '1.0.0',
            'schema_version': 2,
            'stats': {'card_count': 45},
            'original_sources': [
              {
                'id': 's1',
                'type': 'pdf',
                'title': 'Chapter',
                'path': 'assets/sources/lecture_slides.pdf',
              },
              {
                'id': 's2',
                'type': 'youtube_url',
                'title': 'CrashCourse',
                'url': 'https://www.youtube.com/watch?v=x',
              },
            ],
            'podcasts': [
              {
                'id': 'p',
                'title': 'Deep dive',
                'path': 'content/podcasts/episode_1.mp3',
                'duration_seconds': 420,
              },
            ],
            'flashcards': [
              {
                'id': 'c1',
                'front': 'Resting potential?',
                'back': '-70 mV',
                'media': [
                  {'type': 'image', 'path': 'assets/media/img_001.png'},
                ],
              },
            ],
          }),
        }),
      );
      expect(d.cards.length, 1);
      expect(d.kind, MaterialKind.pdf);
      expect(d.warnings.join(' '), contains('Pictures on 1 flashcards'));
      expect(d.warnings.join(' '), contains('source files'));
      expect(d.hasSourceFiles, isTrue);
    });

    test('a file zipped inside one top folder still opens', () {
      final d = decodeWoo(
        zip({
          'My Deck/deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b'},
            ],
            'notes': 'My Deck/n.md',
          }),
          'My Deck/n.md': '## Hi',
        }),
      );
      expect(d.cards.length, 1);
    });

    test('incomplete and invalid cards are skipped and counted', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'ok', 'back': 'fine'},
              {'front': '', 'back': 'no front'},
              {'front': 'no back'},
              'junk',
              {
                'type': 'cloze',
                'cloze': {'text': 'no gap here'},
              },
              {
                'type': 'cloze',
                'cloze': {'text': 'A {{c1::gap}}', 'number': 1},
              },
              {
                'type': 'image_occlusion',
                'image': 'assets/media/missing.png',
                'masks': [
                  {'left': 0, 'top': 0, 'right': 1, 'bottom': 1},
                ],
              },
            ],
          }),
        }),
      );
      expect(d.cards.length, 2);
      expect(d.warnings.first, startsWith('5 cards were skipped'));
    });

    test(
      'image cards need their picture; masks are kept inside the picture',
      () {
        final d = decodeWoo(
          zip({
            'deck.json': deckJson({
              'flashcards': [
                {
                  'type': 'image-occlusion',
                  'image': 'assets/media/a.png',
                  'masks': [
                    {
                      'left': -0.5,
                      'top': 0.2,
                      'right': 2,
                      'bottom': 0.6,
                      'question': 'Q',
                      'answer': 'A',
                    },
                    {'left': 0.1, 'top': 0.1, 'right': 0.1, 'bottom': 0.1},
                  ],
                  'mask_index': 9,
                },
              ],
            }),
            'assets/media/a.png': png,
          }),
        );
        final c = d.cards.single;
        expect(c.type, CardType.imageOcclusion);
        expect(c.masks.length, 1, reason: 'the empty mask is dropped');
        expect(c.masks.single.left, 0);
        expect(c.masks.single.right, 1);
        expect(c.maskIndex, 0);
        expect(d.media['assets/media/a.png'], png);
      },
    );

    test('bad quiz questions are skipped; good ones kept', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b'},
            ],
            'quiz': 'content/quizzes.json',
          }),
          'content/quizzes.json': jsonEncode({
            'questions': [
              {
                'question': 'ok',
                'options': ['a', 'b'],
                'correct_index': 1,
              },
              {
                'question': 'bad index',
                'options': ['a', 'b'],
                'correct_index': 5,
              },
              {
                'question': 'one option',
                'options': ['a'],
                'correct_index': 0,
              },
              {
                'options': ['a', 'b'],
                'correct_index': 0,
              },
            ],
          }),
        }),
      );
      expect(d.quiz.length, 1);
      expect(d.warnings.single, contains('3 quiz questions were skipped'));
    });

    test('settings outside the allowed range are pulled in', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b'},
            ],
            'study_settings': {
              'desired_retention': 5,
              'learning_minutes': 0,
              'max_interval_days': 99999,
              'learning_multiplier': 9,
            },
          }),
        }),
      );
      expect(d.settings!.desiredRetention, 0.99);
      expect(d.settings!.learningMinutes, 1);
      expect(d.settings!.maxIntervalDays, 3650);
      expect(d.settings!.hardMultiplier, 1.5);
    });

    test('podcast scripts are kept; audio is reported as not playable yet', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'podcasts': [
              {
                'title': 'Ep',
                'script': 'content/podcasts/p.json',
                'audio': 'content/podcasts/p.mp3',
              },
            ],
          }),
          'content/podcasts/p.json': jsonEncode({
            'lines': [
              {'speaker': 'Jill', 'text': 'Hi'},
              {'speaker': '', 'text': 'x'},
              {'speaker': 'Jack', 'text': 'Hello'},
            ],
          }),
          'content/podcasts/p.mp3': [1, 2, 3],
        }),
      );
      expect(d.podcasts.single.lines.length, 2);
      expect(d.hasAudio, isTrue);
      expect(d.warnings.single, contains('audio'));
    });

    test('notes and source text can be written straight into deck.json', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'notes': '## Core Concept\nSome text here',
            'flashcards': [],
          }),
        }),
      );
      expect(d.notes, startsWith('## Core Concept'));
    });

    test('unknown fields are ignored', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b', 'colour': 'red'},
            ],
            'mystery': {'x': 1},
          }),
        }),
      );
      expect(d.cards.length, 1);
    });
  });

  group('refusing bad files', () {
    void refuses(Uint8List bytes, Pattern why) {
      expect(
        () => decodeWoo(bytes),
        throwsA(
          isA<WooException>().having((e) => e.message, 'message', matches(why)),
        ),
      );
    }

    test(
      'not a zip',
      () => refuses(
        Uint8List.fromList(utf8.encode('hello')),
        'not a Nauwoo deck',
      ),
    );
    test(
      'no deck.json',
      () => refuses(zip({'readme.txt': 'x'}), 'deck.json is missing'),
    );
    test(
      'deck.json is not JSON',
      () => refuses(zip({'deck.json': 'oops'}), 'not valid JSON'),
    );
    test(
      'deck.json is a list',
      () => refuses(zip({'deck.json': '[]'}), 'not valid JSON'),
    );
    test(
      'newer format',
      () => refuses(
        zip({
          'deck.json': deckJson({'schema_version': 3, 'flashcards': []}),
        }),
        'newer version',
      ),
    );
    test(
      'nothing to import',
      () => refuses(
        zip({
          'deck.json': deckJson({'flashcards': []}),
        }),
        'nothing to import',
      ),
    );
    test(
      'a path that climbs out',
      () => refuses(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b'},
            ],
          }),
          '../evil.json': '{}',
        }),
        'not safe',
      ),
    );
    test(
      'a backslash path',
      () => refuses(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {'front': 'a', 'back': 'b'},
            ],
          }),
          'a\\..\\b.txt': 'x',
        }),
        'not safe',
      ),
    );
    test(
      'too many cards',
      () => refuses(
        zip({
          'deck.json': deckJson({
            'flashcards': List.generate(
              wooMaxCards + 1,
              (i) => {'front': 'a$i', 'back': 'b'},
            ),
          }),
        }),
        'too many cards',
      ),
    );
    test('too many files', () {
      final files = <String, Object>{
        'deck.json': deckJson({
          'flashcards': [
            {'front': 'a', 'back': 'b'},
          ],
        }),
      };
      for (var i = 0; i < wooMaxEntries + 1; i++) {
        files['assets/media/i$i.png'] = '';
      }
      refuses(zip(files), 'too many parts');
    });

    test('a picture path that tries to leave is simply not used', () {
      final d = decodeWoo(
        zip({
          'deck.json': deckJson({
            'flashcards': [
              {
                'type': 'image_occlusion',
                'image': '../x.png',
                'masks': [
                  {'left': 0, 'top': 0, 'right': 1, 'bottom': 1},
                ],
              },
              {'front': 'a', 'back': 'b'},
            ],
          }),
        }),
      );
      expect(d.cards.length, 1);
    });

    test('paths are checked as the rules say', () {
      expect(isSafeWooPath('assets/media/a.png'), isTrue);
      for (final p in [
        '',
        '/etc/passwd',
        '../a',
        'a/../../b',
        'C:/x',
        'a\\b',
      ]) {
        expect(isSafeWooPath(p), isFalse, reason: p);
      }
    });
  });

  group('in the app', () {
    late Uint8List sample;
    String? saved;
    Uint8List? savedBytes;

    setUp(() async {
      final a = await richState();
      sample = await a.exportWoo(a.materials.first.id);
      saved = null;
      savedBytes = null;
      saveFileBytes = (name, bytes) async {
        saved = name;
        savedBytes = bytes;
        return '/tmp/$name';
      };
    });

    Future<AppState> open(WidgetTester tester, {bool withDeck = false}) async {
      tester.view.physicalSize = const Size(1440, 960);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        NauwooApp(
          store: MemoryStore(),
          ai: MockAiService(delay: Duration.zero),
        ),
      );
      await tester.pumpAndSettle();
      final s = tester.element(find.byType(HomeShell)).read<AppState>();
      if (withDeck) {
        await tester.runAsync(() async {
          await s.addTextNote('Existing', 'x ' * 30);
          await Future<void>.delayed(const Duration(milliseconds: 40));
        });
        await tester.pumpAndSettle();
      }
      return s;
    }

    Future<void> chord(WidgetTester tester, LogicalKeyboardKey k) async {
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(k);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
    }

    testWidgets('Ctrl+O picks a file, shows what is inside, and imports it', (
      tester,
    ) async {
      final s = await open(tester);
      pickFilePath = (ext) async {
        expect(ext, ['woo']);
        return '/tmp/marshes.woo';
      };
      readFileBytes = (_) async => sample;
      await chord(tester, LogicalKeyboardKey.keyO);
      expect(find.text('Import this deck?'), findsOneWidget);
      expect(find.text('Marshes'), findsOneWidget);
      expect(
        find.text('${decodeWoo(sample).cardCount} flashcards'),
        findsOneWidget,
      );
      expect(find.text('1 quiz question'), findsOneWidget);
      expect(find.text('Study notes'), findsOneWidget);
      expect(find.text('1 podcast'), findsOneWidget);
      expect(
        find.text('Cards start fresh, with no study history.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Import deck'));
      await tester.pumpAndSettle();
      expect(s.materials.single.title, 'Marshes');
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
      expect(find.text('Imported "Marshes".'), findsOneWidget);
    });

    testWidgets('Cancel imports nothing', (tester) async {
      final s = await open(tester);
      pickFilePath = (_) async => '/tmp/a.woo';
      readFileBytes = (_) async => sample;
      await chord(tester, LogicalKeyboardKey.keyO);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.materials, isEmpty);
    });

    testWidgets('cancelling the file chooser does nothing', (tester) async {
      final s = await open(tester);
      pickFilePath = (_) async => null;
      await chord(tester, LogicalKeyboardKey.keyO);
      expect(find.text('Import this deck?'), findsNothing);
      expect(s.materials, isEmpty);
    });

    testWidgets('a broken file is explained and nothing is imported', (
      tester,
    ) async {
      final s = await open(tester);
      pickFilePath = (_) async => '/tmp/bad.woo';
      readFileBytes = (_) async => Uint8List.fromList([1, 2, 3]);
      await chord(tester, LogicalKeyboardKey.keyO);
      expect(find.text('This deck can\'t be opened'), findsOneWidget);
      expect(find.textContaining('not a Nauwoo deck'), findsOneWidget);
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      expect(s.materials, isEmpty);
    });

    testWidgets('a file that cannot be read says so', (tester) async {
      await open(tester);
      pickFilePath = (_) async => '/tmp/gone.woo';
      readFileBytes = (_) async => throw Exception('gone');
      await chord(tester, LogicalKeyboardKey.keyO);
      expect(find.text('This file could not be read.'), findsOneWidget);
    });

    testWidgets('a repeat import asks: replace or keep both', (tester) async {
      final s = await open(tester);
      pickFilePath = (_) async => '/tmp/a.woo';
      readFileBytes = (_) async => sample;
      await chord(tester, LogicalKeyboardKey.keyO);
      await tester.tap(find.text('Import deck'));
      await tester.pumpAndSettle();
      await tester.tap(find.byIcon(Icons.arrow_back));
      await tester.pumpAndSettle();
      await chord(tester, LogicalKeyboardKey.keyO);
      expect(
        find.textContaining('You already imported this deck'),
        findsOneWidget,
      );
      await tester.tap(find.text('Keep both'));
      await tester.tap(find.text('Import deck'));
      await tester.pumpAndSettle();
      expect(s.materials.length, 2);
    });

    testWidgets('the command palette and the create sheet both offer it', (
      tester,
    ) async {
      await open(tester);
      pickFilePath = (_) async => null;
      await chord(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
        find.byKey(const ValueKey('palette-input')),
        'import',
      );
      await tester.pump();
      expect(find.text('Import deck file…'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Create deck from notes'));
      await tester.pumpAndSettle();
      expect(find.text('Deck file'), findsOneWidget);
      var asked = false;
      pickFilePath = (_) async {
        asked = true;
        return null;
      };
      await tester.tap(find.text('Deck file'));
      await tester.pumpAndSettle();
      expect(asked, isTrue);
    });

    testWidgets(
      'Export deck → Deck file saves a valid .woo named after the deck',
      (tester) async {
        final s = await open(tester, withDeck: true);
        final id = s.materials.first.id;
        await tester.runAsync(() => s.addCard(id, 'Q?', 'A'));
        await tester.pumpAndSettle();
        await tester.tap(find.byTooltip('Deck options').first);
        await tester.pumpAndSettle();
        await tester.tap(find.text('Export'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Deck file'));
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Your study progress is not included'),
          findsOneWidget,
        );
        await tester.tap(find.text('Save deck file'));
        await tester.pumpAndSettle();
        expect(saved, 'existing.woo');
        final back = decodeWoo(savedBytes!);
        expect(back.title, 'Existing');
        expect(back.cardCount, greaterThanOrEqualTo(1));
        expect(
          find.text('Export deck'),
          findsNothing,
          reason: 'the dialog closes',
        );
        expect(find.text('Saved existing.woo.'), findsOneWidget);
      },
    );

    testWidgets('cancelling the save dialog keeps the export dialog open', (
      tester,
    ) async {
      final s = await open(tester, withDeck: true);
      saveFileBytes = (_, _) async => null;
      await tester.tap(find.byTooltip('Deck options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deck file'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save deck file'));
      await tester.pumpAndSettle();
      expect(find.text('Export deck'), findsOneWidget);
      expect(s.materials.length, 1);
    });
  });
}
