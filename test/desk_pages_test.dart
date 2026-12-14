import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/desk.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/nav_menu.dart';
import 'package:nauwoo/ui/quiz_screen.dart';
import 'package:provider/provider.dart';

Future<(AppState, String)> _state(
  WidgetTester tester, {
  int cards = 3,
  bool quiz = true,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('The Code Nobody Reads', '');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (var i = 1; i <= cards; i++) {
      await s.addCard(m.id, 'Question $i?', 'Answer $i');
    }
    if (quiz) await s.generateQuiz(m.id);
    await s.setSocratic(false);
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _show(WidgetTester tester, AppState s, Widget home) async {
  tester.view.physicalSize = const Size(1280, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(home: home),
    ),
  );
  await tester.pumpAndSettle();
}

/// Scrolls [f] to the middle of the view: the deck page's pinned app bar and
/// tab bar would otherwise cover anything left at the very top.
Future<void> _vis(WidgetTester tester, Finder f) async {
  await tester.ensureVisible(f);
  final ctx = tester.element(f.first);
  await Scrollable.ensureVisible(ctx, alignment: 0.5);
  await tester.pumpAndSettle();
}

void main() {
  test('a monogram is the first letters of the first two real words', () {
    expect(monogram('The Code Nobody Reads'), 'CN');
    expect(monogram('Plants'), 'PL');
    expect(monogram('a'), '··');
    expect(monogram('AI & You'), 'AY');
    expect(monogram(''), '··');
  });

  group('quiz: pick, then check', () {
    testWidgets('choosing an option does not score until Check answer', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _show(tester, s, QuizScreen(materialId: id));
      final q = s.materialById(id)!.quiz.first;
      await tester.tap(find.widgetWithText(InkWell, q.options[q.correctIndex]));
      await tester.pumpAndSettle();
      expect(find.text('0 CORRECT'), findsOneWidget);
      expect(find.text('Correct!'), findsNothing);

      await tester.tap(find.text('Check answer'));
      await tester.pumpAndSettle();
      expect(find.text('1 CORRECT'), findsOneWidget);
      expect(find.text('Correct!'), findsOneWidget);
    });

    testWidgets('Check answer waits for a choice; a choice can be changed', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _show(tester, s, QuizScreen(materialId: id));
      final check = find.widgetWithText(OutlinedButton, 'Check answer');
      expect(tester.widget<OutlinedButton>(check).onPressed, isNull);
      final q = s.materialById(id)!.quiz.first;
      final wrong = q.correctIndex == 0 ? 1 : 0;
      await tester.tap(find.widgetWithText(InkWell, q.options[wrong]));
      await tester.tap(find.widgetWithText(InkWell, q.options[q.correctIndex]));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Check answer'));
      await tester.pumpAndSettle();
      expect(find.text('1 CORRECT'), findsOneWidget);
    });

    testWidgets('Your place lists every question and jumps to one', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _show(tester, s, QuizScreen(materialId: id));
      expect(find.text('YOUR PLACE'), findsOneWidget);
      expect(find.text('0 answered · 3 remaining'), findsOneWidget);
      await tester.tap(find.text('03'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 03 / 03'), findsOneWidget);
      expect(find.text(s.materialById(id)!.quiz[2].question), findsOneWidget);
    });

    testWidgets('a session can start shuffled', (tester) async {
      final (s, id) = await _state(tester, cards: 8);
      await _show(tester, s, QuizScreen(materialId: id, shuffle: true));
      expect(find.text('QUESTION 01 / 08'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('flashcards tab', () {
    testWidgets('filters by level, searches, and pages through the list', (
      tester,
    ) async {
      final (s, id) = await _state(tester, cards: 25, quiz: false);
      await tester.runAsync(
        () => s.rate(s.cardsFor(id).first, Rating.mastered),
      );
      await _show(
        tester,
        s,
        MaterialDetailScreen(materialId: id, initialTab: DeckTab.flashcards),
      );
      expect(find.text('Showing 1–10 of 25 cards'), findsOneWidget);
      await _vis(tester, find.text('Next'));
      await tester.tap(find.text('Next'));
      await tester.pumpAndSettle();
      expect(find.text('Showing 11–20 of 25 cards'), findsOneWidget);

      await tester.tap(find.text('Familiar 1'));
      await tester.pumpAndSettle();
      expect(find.text('Showing 1–1 of 1 card'), findsOneWidget);

      await tester.tap(find.text('All 25'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'question 7?');
      await tester.pumpAndSettle();
      expect(find.text('Showing 1–1 of 1 card'), findsOneWidget);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No cards match.'), findsOneWidget);
    });
  });

  group('quiz tab', () {
    testWidgets('Add question saves a new question to the deck', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _show(
        tester,
        s,
        MaterialDetailScreen(materialId: id, initialTab: DeckTab.quiz),
      );
      final before = s.materialById(id)!.quiz.length;
      await tester.tap(find.text('Add question'));
      await tester.pumpAndSettle();
      final fields = find.byType(TextField);
      await tester.enterText(fields.at(0), 'Is this new?');
      for (var i = 1; i <= 4; i++) {
        await tester.enterText(fields.at(i), 'Option $i');
      }
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.quiz.length, before + 1);
      expect(find.text('Is this new?'), findsOneWidget);
    });

    testWidgets('cancelling Add question adds nothing', (tester) async {
      final (s, id) = await _state(tester);
      await _show(
        tester,
        s,
        MaterialDetailScreen(materialId: id, initialTab: DeckTab.quiz),
      );
      final before = s.materialById(id)!.quiz.length;
      await tester.tap(find.text('Add question'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.quiz.length, before);
    });

    testWidgets('the answer key can be hidden, and a card expanded', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _show(
        tester,
        s,
        MaterialDetailScreen(materialId: id, initialTab: DeckTab.quiz),
      );
      final q = s.materialById(id)!.quiz.first;
      final right = q.options[q.correctIndex];
      expect(find.text(right), findsWidgets);
      await tester.tap(find.text('SHOW ANSWER KEY'));
      await tester.pumpAndSettle();
      expect(find.text(right), findsNothing);
      await tester.tap(find.text('Expand').first);
      await tester.pumpAndSettle();
      expect(find.text(right), findsOneWidget);
    });
  });

  group('podcast tab', () {
    testWidgets('shows the player and transcript in the page, silent', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() => s.generatePodcast(id));
      await _show(
        tester,
        s,
        MaterialDetailScreen(materialId: id, initialTab: DeckTab.podcast),
      );
      expect(find.text('TRANSCRIPT'), findsOneWidget);
      expect(find.text('NAUWOO / AUDIO STUDY'), findsOneWidget);
      expect(find.text('READY'), findsOneWidget, reason: 'not playing yet');
      expect(find.byTooltip('Play'), findsOneWidget);
    });
  });

  group('the desk frame', () {
    testWidgets('the rail leads back to the shell, which is asked to switch', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      ShellRequest? asked;
      void listen() => asked = shellRequests.value ?? asked;
      shellRequests.addListener(listen);
      addTearDown(() {
        shellRequests.removeListener(listen);
        shellRequests.value = null;
      });
      tester.view.physicalSize = const Size(1280, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => Navigator.of(c).push(
                  MaterialPageRoute(
                    builder: (_) => MaterialDetailScreen(materialId: id),
                  ),
                ),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Quizzes'), findsOneWidget, reason: 'the rail shows');
      await tester.tap(find.text('Quizzes'));
      await tester.pumpAndSettle();
      expect(asked?.page, NavItem.quizzes);
      expect(
        find.text('open'),
        findsOneWidget,
        reason: 'back at the first page',
      );
    });

    testWidgets('focused study hides the rail', (tester) async {
      final (s, id) = await _state(tester);
      await _show(tester, s, QuizScreen(materialId: id));
      expect(find.text('Insights'), findsNothing);
      expect(find.text('Back to Quiz'), findsOneWidget);
      expect(find.text('Return to Library ↗'), findsOneWidget);
    });
  });
}
