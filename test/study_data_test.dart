import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/ai/feynman_prompt.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';

DateTime _clockTime = DateTime(2026, 5, 1, 9);

Future<AppState> newState({Store? store}) async {
  final s = AppState(
    store: store ?? MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => _clockTime,
  );
  await s.init();
  return s;
}

Future<String> deckWith(
  AppState s,
  String title, [
  List<(String, String)> qa = const [],
]) async {
  final m = await s.addTextNote(title, '');
  await Future<void>.delayed(const Duration(milliseconds: 10));
  for (final (q, a) in qa) {
    await s.addCard(m.id, q, a);
  }
  return m.id;
}

const prose =
    'Photosynthesis converts light energy into chemical energy. Chlorophyll absorbs mostly red and blue light. Plants release oxygen as a by-product of the process.';

void main() {
  setUp(() => _clockTime = DateTime(2026, 5, 1, 9));

  group('notes', () {
    test('a text note gets structured notes from the AI', () async {
      final s = await newState();
      final m = await s.addTextNote('Bio', prose);
      await Future<void>.delayed(const Duration(milliseconds: 30));
      expect(m.notes, startsWith('## Core Concept\nPhotosynthesis converts'));
      for (final h in feynmanSections) {
        expect(m.notes, contains('## $h'));
      }
      expect(m.notes, contains('### What is the most common trap?'));
      expect(m.notes, contains('**'), reason: 'key terms are bold');
      expect(m.notes, contains('- Chlorophyll absorbs'));
    });

    test('notes can be edited and are trimmed', () async {
      final s = await newState();
      final id = await deckWith(s, 'D');
      await s.updateNotes(id, '  ## My notes\n- a  \n');
      expect(s.materialById(id)!.notes, '## My notes\n- a');
      await s.updateNotes('missing', 'x'); // no crash
    });
  });

  group('exam date', () {
    test('keeps only the day, and can be cleared', () async {
      final s = await newState();
      final id = await deckWith(s, 'D');
      await s.setExamDate(id, DateTime(2026, 9, 3, 17, 45));
      expect(s.materialById(id)!.examDate, DateTime(2026, 9, 3));
      await s.setExamDate(id, null);
      expect(s.materialById(id)!.examDate, isNull);
    });
  });

  group('generating flashcards for an empty deck', () {
    test('uses the deck text; nothing to use means nothing added', () async {
      final s = await newState();
      final empty = await deckWith(s, 'Empty');
      expect(await s.generateFlashcards(empty), 0);

      final withText = StudyMaterial(
        id: 'w',
        title: 'Photo',
        kind: MaterialKind.pdf,
        createdAt: _clockTime,
        sourceText: prose,
      );
      s.materials.add(withText);
      final n = await s.generateFlashcards('w');
      expect(n, 3);
      expect(s.cardsFor('w').every((c) => c.type == CardType.cloze), isTrue);
      expect(withText.notes, isNotEmpty);
      expect(await s.generateFlashcards('missing'), 0);
    });
  });

  group('quiz generation', () {
    test(
      'one four-option question per card; the right answer is among them',
      () async {
        final s = await newState();
        final id = await deckWith(s, 'Capitals', [
          ('Capital of France?', 'Paris'),
          ('Capital of Spain?', 'Madrid'),
          ('Capital of Italy?', 'Rome'),
          ('Capital of Kenya?', 'Nairobi'),
          ('Capital of Peru?', 'Lima'),
        ]);
        expect(await s.generateQuiz(id), 5);
        final quiz = s.materialById(id)!.quiz;
        for (final q in quiz) {
          expect(q.options.length, 4);
          expect(q.options.toSet().length, 4, reason: 'no duplicate options');
          expect(q.correctIndex, inInclusiveRange(0, 3));
        }
        expect(quiz[0].options[quiz[0].correctIndex], 'Paris');
        expect(quiz[1].options[quiz[1].correctIndex], 'Madrid');
        expect(
          quiz.map((q) => q.correctIndex).toSet().length,
          greaterThan(1),
          reason: 'the right answer is not always in the same slot',
        );
        expect(quiz[0].explanation, contains('Paris'));
      },
    );

    test(
      'a deck with few cards is padded with filler options; none gives none',
      () async {
        final s = await newState();
        final one = await deckWith(s, 'One', [('Q?', 'A')]);
        expect(await s.generateQuiz(one), 1);
        final q = s.materialById(one)!.quiz.single;
        expect(q.options.length, 4);
        expect(q.options[q.correctIndex], 'A');
        expect(q.options, contains('None of the above'));

        final none = await deckWith(s, 'None');
        expect(await s.generateQuiz(none), 0);
        expect(await s.generateQuiz('missing'), 0);
      },
    );

    test(
      'is capped at 20, skips image cards, and regenerating replaces it',
      () async {
        final s = await newState();
        final id = await deckWith(s, 'Big', [
          for (var i = 0; i < 25; i++) ('Q$i?', 'A$i'),
        ]);
        await s.addImageOcclusion(id, '/x/p.png', 1.0, const [
          OcclusionMask(0, 0, .5, .5),
        ]);
        expect(await s.generateQuiz(id), 20);
        expect(
          s.materialById(id)!.quiz.any((q) => q.question.contains('hidden')),
          isFalse,
        );
        final firstIds = s.materialById(id)!.quiz.map((q) => q.id).toSet();
        await s.generateQuiz(id);
        expect(s.materialById(id)!.quiz.length, 20);
        expect(
          s
              .materialById(id)!
              .quiz
              .map((q) => q.id)
              .toSet()
              .intersection(firstIds),
          isEmpty,
        );
      },
    );

    test(
      'cloze cards become "which answer completes this" questions',
      () async {
        final s = await newState();
        final id = await deckWith(s, 'Cloze');
        await s.addClozeCards(id, 'The {{c1::heart}} pumps blood.');
        await s.generateQuiz(id);
        expect(
          s.materialById(id)!.quiz.single.question,
          'Which answer completes this? The […] pumps blood.',
        );
      },
    );

    test('questions can be edited and deleted', () async {
      final s = await newState();
      final id = await deckWith(s, 'D', [('Q1?', 'A1'), ('Q2?', 'A2')]);
      await s.generateQuiz(id);
      final q = s.materialById(id)!.quiz.first
        ..question = 'Edited?'
        ..correctIndex = 2;
      await s.saveQuizQuestion(q);
      expect(s.materialById(id)!.quiz.first.question, 'Edited?');
      await s.deleteQuizQuestion(id, q.id);
      expect(s.materialById(id)!.quiz.length, 1);
      await s.deleteQuizQuestion(id, 'nope');
      expect(s.materialById(id)!.quiz.length, 1);
    });
  });

  group('quiz history', () {
    test('no attempts means zero stats', () async {
      final s = await newState();
      expect(s.quizStats, (taken: 0, average: 0.0, best: 0.0));
    });

    test('average and best over attempts', () async {
      final s = await newState();
      await s.recordQuizResult(
        materialId: 'a',
        correct: 5,
        total: 10,
        seconds: 60,
      );
      await s.recordQuizResult(
        materialId: 'b',
        correct: 10,
        total: 10,
        seconds: 90,
      );
      await s.recordQuizResult(
        correct: 3,
        total: 10,
        seconds: 30,
      ); // several decks
      final st = s.quizStats;
      expect(st.taken, 3);
      expect(st.average, closeTo((0.5 + 1 + 0.3) / 3, 1e-9));
      expect(st.best, 1);
      expect(s.quizResults.last.materialId, isNull);
      expect(s.quizResults.first.score, 0.5);
    });

    test(
      'a quiz with no questions scores zero instead of dividing by zero',
      () {
        expect(
          QuizResult(
            id: 'x',
            at: _clockTime,
            correct: 0,
            total: 0,
            seconds: 0,
          ).score,
          0,
        );
      },
    );
  });

  group('podcasts', () {
    test('generate, list per deck, regenerate, delete', () async {
      final s = await newState();
      final a = await deckWith(s, 'Deck A', [('Q?', 'A!')]);
      final b = await deckWith(s, 'Deck B', [('Q?', 'A!')]);
      final p = (await s.generatePodcast(a))!;
      await s.generatePodcast(b);
      expect(p.title, 'Deck A Breakdown');
      expect(p.lines.first.speaker, 'Jill');
      expect(p.lines[1].speaker, 'Jack');
      expect(p.lines.map((l) => l.speaker).toSet(), {'Jill', 'Jack'});
      expect(p.seconds, greaterThan(0));
      expect(s.podcasts.first.materialId, b, reason: 'newest first');
      expect(s.podcastsFor(a).single.id, p.id);

      final before = p.lines.length;
      s.cards.removeWhere((c) => c.materialId == a);
      await s.addCard(a, 'New Q?', 'New A');
      await s.addCard(a, 'Another?', 'Yes');
      await s.regeneratePodcast(p.id);
      expect(p.lines.length, greaterThan(before));
      expect(
        s.podcastsFor(a).single.id,
        p.id,
        reason: 'same podcast, new script',
      );

      await s.deletePodcast(p.id);
      expect(s.podcastsFor(a), isEmpty);
      expect(await s.generatePodcast('missing'), isNull);
    });

    test('deleting a deck deletes its podcasts', () async {
      final s = await newState();
      final id = await deckWith(s, 'Gone', [('Q?', 'A')]);
      await s.generatePodcast(id);
      await s.deleteMaterial(id);
      expect(s.podcasts, isEmpty);
    });
  });

  group('history: reviews, focus, settings', () {
    test('reviews are counted per day and keep the streak', () async {
      final s = await newState();
      final id = await deckWith(s, 'D', [
        ('a?', 'a'),
        ('b?', 'b'),
        ('c?', 'c'),
      ]);
      final cards = s.cardsFor(id);
      await s.rate(cards[0], Rating.familiar);
      await s.rate(cards[1], Rating.mastered);
      _clockTime = DateTime(2026, 5, 2, 9);
      await s.rate(cards[2], Rating.learning);
      expect(s.reviewCounts, {'2026-05-01': 2, '2026-05-02': 1});
      expect(s.streak, 2);
      expect(AppState.dayKeyOf(DateTime(2026, 1, 5)), '2026-01-05');
    });

    test('focus minutes add up per day; zero is ignored', () async {
      final s = await newState();
      await s.addFocusMinutes(25);
      await s.addFocusMinutes(0);
      await s.addFocusMinutes(-5);
      await s.addFocusMinutes(25);
      expect(s.focusMinutes, {'2026-05-01': 50});
    });

    test('everything survives a restart; old saves still load', () async {
      final dir = await Directory.systemTemp.createTemp('nauwoo_hist');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.json');
      final s = await newState(store: FileStore(file));
      final id = await deckWith(s, 'D', [('Q1?', 'A1'), ('Q2?', 'A2')]);
      await s.updateNotes(id, '## Notes');
      await s.setExamDate(id, DateTime(2026, 9, 3));
      await s.generateQuiz(id);
      await s.generatePodcast(id);
      await s.recordQuizResult(
        materialId: id,
        correct: 1,
        total: 2,
        seconds: 12,
      );
      await s.addFocusMinutes(25);
      await s.rate(s.cardsFor(id).first, Rating.unfamiliar);
      await s.setSocratic(false);

      final r = await newState(store: FileStore(file));
      final m = r.materialById(id)!;
      expect(m.notes, '## Notes');
      expect(m.examDate, DateTime(2026, 9, 3));
      expect(m.quiz.length, 2);
      expect(m.quiz.first.options.length, 4);
      expect(r.podcasts.single.title, 'D Breakdown');
      expect(r.podcasts.single.lines, isNotEmpty);
      expect(r.quizResults.single.correct, 1);
      expect(r.focusMinutes, {'2026-05-01': 25});
      expect(r.reviewCounts, {'2026-05-01': 1});
      expect(r.socratic, isFalse);
      expect(r.cardsFor(id).firstWhere((c) => c.misses == 1).reps, 1);
    });

    test('data saved with only review days (before counts existed) loads as one each', () async {
      final dir = await Directory.systemTemp.createTemp('nauwoo_old');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.json')
        ..writeAsStringSync(
          jsonEncode({
            'version': 1,
            'materials': [],
            'cards': [],
            'reviewDays': ['2026-04-30', '2026-05-01'],
          }),
        );
      final s = await newState(store: FileStore(file));
      expect(s.reviewCounts, {'2026-04-30': 1, '2026-05-01': 1});
      expect(s.streak, 2);
      expect(s.socratic, isTrue, reason: 'defaults on');
    });
  });

  group('mock AI grading and helpers', () {
    final ai = MockAiService(delay: Duration.zero);

    test('grades by how many key ideas the answer contains', () async {
      const q = 'What does the mitochondria do?';
      const expected = 'Produces energy for the cell';
      var g = await ai.gradeAnswer(
        question: q,
        expected: expected,
        answer: 'It produces energy for the cell',
      );
      expect(g.correct, isTrue);
      expect(g.score, 1);
      g = await ai.gradeAnswer(
        question: q,
        expected: expected,
        answer: 'something with energy',
      );
      expect(g.correct, isFalse);
      expect(g.score, greaterThan(0));
      expect(g.feedback, startsWith('Partly there'));
      expect(
        g.feedback,
        isNot(contains('Produces energy')),
        reason: 'never gives the answer away',
      );
      g = await ai.gradeAnswer(
        question: q,
        expected: expected,
        answer: 'no idea',
      );
      expect(g.score, 0);
    });

    test('very short expected answers need an exact match', () async {
      var g = await ai.gradeAnswer(
        question: 'q',
        expected: 'DNA',
        answer: ' dna ',
      );
      expect(g.correct, isTrue);
      g = await ai.gradeAnswer(question: 'q', expected: 'DNA', answer: 'RNA');
      expect(g.correct, isFalse);
    });

    test('hints do not reveal the answer', () async {
      final h = await ai.hint('q', 'mitochondria');
      expect(h, contains('"M"'));
      expect(h, contains('1 word'));
      expect(h, isNot(contains('mitochondria')));
      expect(await ai.hint('q', 'two words'), contains('2 words'));
      expect(await ai.hint('q', ''), isNotEmpty);
    });

    test('explanations name the answer', () async {
      expect(
        await ai.explain('Capital of France?', 'Paris'),
        contains('"Paris"'),
      );
    });

    test('tutor shortcuts answer from the material only', () async {
      final test = await ai.tutorReply(prose, 'Test me on this deck');
      expect(test, contains('_____'));
      final practice = await ai.tutorReply(prose, 'Give me practice questions');
      expect(practice, contains('1.'));
      expect(practice, contains('3.'));
      expect(
        await ai.tutorReply(prose, 'Create a study plan'),
        contains('Review your due flashcards'),
      );
      expect(
        await ai.tutorReply(prose, 'Summarize the hardest topics'),
        contains('- Photosynthesis'),
      );
      expect(
        await ai.tutorReply(prose, 'Explain this concept simply'),
        startsWith('In simple terms: Photosynthesis'),
      );
      expect(
        await ai.tutorReply('', 'Test me on this deck'),
        contains("couldn't find"),
      );
    });

    test('a podcast script alternates hosts and asks every question', () async {
      final lines = await ai.generatePodcast('Capitals', '', [
        (question: 'Capital of France?', answer: 'Paris'),
        (question: 'Capital of Peru?', answer: 'Lima'),
      ]);
      expect(lines.first.speaker, 'Jill');
      expect(lines.last.speaker, 'Jill');
      expect(lines.any((l) => l.text.contains('Capital of Peru?')), isTrue);
      expect(lines.any((l) => l.text == 'Lima' && l.speaker == 'Jack'), isTrue);
    });
  });
}
