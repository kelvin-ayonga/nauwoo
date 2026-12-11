import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/quiz_screen.dart';
import 'package:provider/provider.dart';

Future<AppState> _state(
  WidgetTester tester, {
  int cards = 4,
  bool socratic = false,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('Geo', '');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (var i = 1; i <= cards; i++) {
      await s.addCard(m.id, 'Q$i?', 'Answer $i');
    }
    await s.generateQuiz(m.id);
    await s.setSocratic(socratic);
  });
  return s;
}

QuizQuestion _q(AppState s, int i) => s.materials.first.quiz[i];

Future<void> _pump(
  WidgetTester tester,
  AppState s, {
  String? folderId,
  Size size = const Size(1200, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Scaffold(
          body: QuizScreen(
            materialId: folderId == null ? s.materials.first.id : null,
            folderId: folderId,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _option(String text) => find.widgetWithText(InkWell, text);

/// Index of a wrong option for question [i].
int _wrongIndex(AppState s, int i) => _q(s, i).correctIndex == 0 ? 1 : 0;

/// Picks an option and checks it (the check button is gone once answered).
Future<void> _choose(WidgetTester tester, String option) async {
  await tester.tap(_option(option));
  await tester.pumpAndSettle();
  final check = find.text('Check answer');
  if (check.evaluate().isNotEmpty) await tester.tap(check);
  await tester.pumpAndSettle();
}

Future<void> _pickRight(WidgetTester tester, AppState s, int i) =>
    _choose(tester, _q(s, i).options[_q(s, i).correctIndex]);

Future<void> _pickWrong(WidgetTester tester, AppState s, int i) =>
    _choose(tester, _q(s, i).options[_wrongIndex(s, i)]);

void main() {
  group('layout', () {
    testWidgets('shows the question, four lettered options and the counters', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      expect(find.text('QUESTION 01 / 04'), findsOneWidget);
      expect(find.text(_q(s, 0).question), findsOneWidget);
      for (final l in ['A', 'B', 'C', 'D']) {
        expect(find.text(l), findsOneWidget);
      }
      expect(find.text('0 CORRECT'), findsOneWidget);
      expect(find.text('0 WRONG'), findsOneWidget);
      expect(find.text('TIME / 0:00'), findsOneWidget);
      expect(find.text(_q(s, 0).question), findsOneWidget);
    });

    testWidgets('with Socratic guidance off you get Hint, Reveal and Explain', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      expect(find.text('Socratic guidance · Off'), findsOneWidget);
      for (final t in ['Hint', 'Reveal', 'Explain']) {
        expect(find.widgetWithText(OutlinedButton, t), findsOneWidget);
      }
      expect(find.text('I need the solution'), findsNothing);
    });

    testWidgets('with it on there is only "I need the solution"', (
      tester,
    ) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      expect(find.text('Socratic guidance · On'), findsOneWidget);
      expect(find.text('I need the solution'), findsOneWidget);
      expect(find.text('Hint'), findsNothing);
    });

    testWidgets('the clock counts seconds', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.pump(const Duration(seconds: 3));
      expect(find.text('TIME / 0:03'), findsOneWidget);
      await tester.pump(const Duration(seconds: 65));
      expect(find.text('TIME / 1:08'), findsOneWidget);
    });
  });

  group('answering without Socratic guidance', () {
    testWidgets('the right option is marked and counted', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await _pickRight(tester, s, 0);
      expect(find.text('1 CORRECT'), findsOneWidget);
      expect(find.text('Correct!'), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsWidgets);
    });

    testWidgets('a wrong option is marked and the right one is shown', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await _pickWrong(tester, s, 0);
      expect(find.text('1 WRONG'), findsOneWidget);
      expect(find.byIcon(Icons.cancel), findsOneWidget);
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text('Correct!'), findsNothing);
    });

    testWidgets('an answered question cannot be answered again', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await _pickWrong(tester, s, 0);
      await _pickRight(tester, s, 0);
      expect(find.text('1 WRONG'), findsOneWidget);
      expect(find.text('0 CORRECT'), findsOneWidget);
    });

    testWidgets('Hint nudges without giving the answer', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Hint'));
      await tester.pumpAndSettle();
      final right = _q(s, 0).options[_q(s, 0).correctIndex];
      expect(find.textContaining('starts with'), findsOneWidget);
      expect(
        find.textContaining(right),
        findsOneWidget,
        reason: 'only inside its own option, not the hint',
      );
      expect(find.text('0 WRONG'), findsOneWidget, reason: 'a hint is free');
    });

    testWidgets('Reveal shows the answer and counts the question as wrong', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Reveal'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text('1 WRONG'), findsOneWidget);
    });

    testWidgets('Explain gives the reason', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Explain'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Your notes say: Q1?'), findsOneWidget);
    });
  });

  group('answering with Socratic guidance', () {
    testWidgets(
      'a wrong option guides instead of telling, and you can try again',
      (tester) async {
        final s = await _state(tester, socratic: true);
        await _pump(tester, s);
        await _pickWrong(tester, s, 0);
        expect(find.textContaining('Not quite'), findsOneWidget);
        expect(find.byIcon(Icons.cancel), findsOneWidget);
        expect(
          find.byIcon(Icons.check_circle),
          findsNothing,
          reason: 'the answer stays hidden',
        );
        expect(find.text('1 WRONG'), findsOneWidget);
      },
    );

    testWidgets('finding the right option after a miss still counts as wrong', (
      tester,
    ) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      await _pickWrong(tester, s, 0);
      await _pickRight(tester, s, 0);
      expect(
        find.text('Correct!'),
        findsNothing,
        reason: 'it was found only after a miss',
      );
      expect(find.text('1 WRONG'), findsOneWidget);
      expect(find.text('0 CORRECT'), findsOneWidget);
    });

    testWidgets('right first time counts as correct', (tester) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      await _pickRight(tester, s, 0);
      expect(find.text('1 CORRECT'), findsOneWidget);
      expect(find.text('0 WRONG'), findsOneWidget);
    });

    testWidgets('"I need the solution" reveals it and counts a miss', (
      tester,
    ) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      await tester.tap(find.text('I need the solution'));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.check_circle), findsOneWidget);
      expect(find.text('1 WRONG'), findsOneWidget);
    });

    testWidgets('toggling Socratic guidance mid-quiz switches the controls', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.text('Socratic guidance · Off'));
      await tester.pumpAndSettle();
      expect(find.text('I need the solution'), findsOneWidget);
      expect(s.socratic, isTrue);
    });
  });

  group('moving through the quiz', () {
    testWidgets(
      'next and previous work; answered questions show their result',
      (tester) async {
        final s = await _state(tester);
        await _pump(tester, s);
        await _pickRight(tester, s, 0);
        await tester.tap(find.text('Next question'));
        await tester.pumpAndSettle();
        expect(find.text(_q(s, 1).question), findsOneWidget);
        expect(find.byIcon(Icons.check_circle), findsNothing);
        await tester.tap(find.text('Previous'));
        await tester.pumpAndSettle();
        expect(find.text(_q(s, 0).question), findsOneWidget);
        expect(
          find.byIcon(Icons.check_circle),
          findsWidgets,
          reason: 'the first answer is still shown',
        );
        expect(
          tester
              .widget<OutlinedButton>(
                find.ancestor(
                  of: find.text('Previous'),
                  matching: find.byType(OutlinedButton),
                ),
              )
              .onPressed,
          isNull,
        );
      },
    );

    testWidgets('Finish appears on the last question and scores the attempt', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      expect(find.text('Finish'), findsNothing);
      await _pickRight(tester, s, 0);
      for (var i = 1; i < 4; i++) {
        await tester.tap(find.text('Next question'));
        await tester.pumpAndSettle();
        i.isEven
            ? await _pickWrong(tester, s, i)
            : await _pickRight(tester, s, i);
      }
      expect(find.text('Finish'), findsOneWidget);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('3 of 4 correct'), findsOneWidget);
      expect(find.text('75%'), findsOneWidget);
      expect(s.quizResults.single.correct, 3);
      expect(s.quizResults.single.total, 4);
      expect(s.quizResults.single.materialId, s.materials.first.id);
    });

    testWidgets('finishing twice does not record twice; Retake starts again', (
      tester,
    ) async {
      final s = await _state(tester, cards: 2);
      await _pump(tester, s);
      await _pickRight(tester, s, 0);
      await tester.tap(find.text('Next question'));
      await tester.pumpAndSettle();
      await _pickRight(tester, s, 1);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(s.quizResults.length, 1);
      await tester.tap(find.text('Retake'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 01 / 02'), findsOneWidget);
      expect(find.text('0 CORRECT'), findsOneWidget);
      expect(
        s.quizResults.length,
        1,
        reason: 'a retake only counts once it is finished',
      );
    });

    testWidgets('unanswered questions count against the score', (tester) async {
      final s = await _state(tester, cards: 3);
      await _pump(tester, s);
      await _pickRight(tester, s, 0);
      await tester.tap(find.text('Next question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(find.text('1 of 3 correct'), findsOneWidget);
      expect(find.text('33%'), findsOneWidget);
    });

    testWidgets('shuffle keeps all questions', (tester) async {
      final s = await _state(tester, cards: 6);
      await _pump(tester, s);
      await tester.tap(find.text('Shuffle'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 01 / 06'), findsOneWidget);
    });
  });

  group('keyboard', () {
    testWidgets('letters and digits choose options; arrows and Esc navigate', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      final q = _q(s, 0);
      final keys = [
        LogicalKeyboardKey.keyA,
        LogicalKeyboardKey.keyB,
        LogicalKeyboardKey.keyC,
        LogicalKeyboardKey.keyD,
      ];
      await tester.sendKeyEvent(keys[q.correctIndex]);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('1 CORRECT'), findsOneWidget);

      await tester.sendKeyEvent(LogicalKeyboardKey.arrowRight);
      await tester.pumpAndSettle();
      expect(find.text(_q(s, 1).question), findsOneWidget);
      final q2 = _q(s, 1);
      await tester.sendKeyEvent(
        [
          LogicalKeyboardKey.digit1,
          LogicalKeyboardKey.digit2,
          LogicalKeyboardKey.digit3,
          LogicalKeyboardKey.digit4,
        ][_wrongIndex(s, 1)],
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.text('1 WRONG'), findsOneWidget);
      expect(q2.options.length, 4);
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
      await tester.pumpAndSettle();
      expect(find.text(_q(s, 0).question), findsOneWidget);
    });

    testWidgets('Escape closes the panel', (tester) async {
      final s = await _state(tester);
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => openQuiz(c, materialId: s.materials.first.id),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.textContaining('QUESTION 01 / 04'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.textContaining('QUESTION 01 / 04'), findsNothing);
    });
  });

  group('editing a question', () {
    testWidgets('changes the text and the right answer', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit question'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextField, 'Question'),
        'A better question?',
      );
      await tester.tap(find.byType(Radio<int>).at(3));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('A better question?'), findsOneWidget);
      expect(_q(s, 0).question, 'A better question?');
      expect(_q(s, 0).correctIndex, 3);
    });

    testWidgets('empty text is refused and cancel changes nothing', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      final before = _q(s, 0).question;
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Question'), '  ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(
        find.text('The question and every option need text.'),
        findsOneWidget,
      );
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(_q(s, 0).question, before);
    });
  });

  group('scope and opening', () {
    testWidgets('a folder quiz uses the questions of its decks only', (
      tester,
    ) async {
      final s = await _state(tester, cards: 3);
      late String folderId;
      await tester.runAsync(() async {
        folderId = (await s.addFolder('Exams'))!.id;
        await s.setDeckFolders(s.materials.first.id, {folderId});
        final other = await s.addTextNote('Other', '');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await s.addCard(other.id, 'Other Q?', 'Other A');
        await s.generateQuiz(other.id);
      });
      await _pump(tester, s, folderId: folderId);
      expect(find.textContaining('/ 03'), findsOneWidget);
    });

    testWidgets('a folder quiz is recorded without a single deck', (
      tester,
    ) async {
      final s = await _state(tester, cards: 1);
      late String folderId;
      await tester.runAsync(() async {
        folderId = (await s.addFolder('Exams'))!.id;
        await s.setDeckFolders(s.materials.first.id, {folderId});
      });
      await _pump(tester, s, folderId: folderId);
      await _pickRight(tester, s, 0);
      await tester.tap(find.text('Finish'));
      await tester.pumpAndSettle();
      expect(s.quizResults.single.materialId, isNull);
    });

    testWidgets('openQuiz refuses an empty quiz with a message', (
      tester,
    ) async {
      final s = await _state(tester, cards: 0);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (c) => TextButton(
                  onPressed: () =>
                      openQuiz(c, materialId: s.materials.first.id),
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(
        find.text('There are no quiz questions yet. Generate a quiz first.'),
        findsOneWidget,
      );
      expect(find.textContaining('QUESTION 01'), findsNothing);
    });

    test('quizQuestionsFor covers a deck, a folder and everything', () async {
      final s = AppState(
        store: MemoryStore(),
        ai: MockAiService(delay: Duration.zero),
      );
      await s.init();
      final a = await s.addTextNote('A', '');
      final b = await s.addTextNote('B', '');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.addCard(a.id, 'qa?', 'aa');
      await s.addCard(b.id, 'qb1?', 'ab');
      await s.addCard(b.id, 'qb2?', 'ac');
      await s.generateQuiz(a.id);
      await s.generateQuiz(b.id);
      final f = (await s.addFolder('F'))!;
      await s.setDeckFolders(b.id, {f.id});
      expect(quizQuestionsFor(s, materialId: a.id).length, 1);
      expect(quizQuestionsFor(s, folderId: f.id).length, 2);
      expect(quizQuestionsFor(s).length, 3);
      expect(quizQuestionsFor(s, materialId: 'missing'), isEmpty);
      expect(clock(0), '0:00');
      expect(clock(75), '1:15');
    });
  });
}
