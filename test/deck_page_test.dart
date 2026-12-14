import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/app_navigation.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:provider/provider.dart';

DateTime _clock = DateTime(2026, 5, 10, 12);
const prose =
    'Photosynthesis converts light energy into chemical energy. Chlorophyll absorbs mostly red and blue light. Plants release oxygen as a by-product of the process.';

Future<(AppState, String)> _state(
  WidgetTester tester, {
  bool withText = true,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => _clock,
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('Plants', withText ? prose : '');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _pump(
  WidgetTester tester,
  AppState s,
  String id, {
  DeckTab tab = DeckTab.notes,
  Size size = const Size(1200, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: MaterialDetailScreen(materialId: id, initialTab: tab),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _tab(WidgetTester tester, String label) async {
  // The side navigation has an Analytics destination too: skip it.
  final outside = find
      .text(label)
      .evaluate()
      .where(
        (e) => find
            .ancestor(
              of: find.byWidget(e.widget),
              matching: find.byType(NavRail),
            )
            .evaluate()
            .isEmpty,
      )
      .first;
  final tab = find.byWidget(outside.widget);
  await _vis(tester, tab);
  await tester.tap(tab);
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
  setUp(() => _clock = DateTime(2026, 5, 10, 12));

  group('header', () {
    testWidgets('shows title, source, folder, dates and the key figures', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      expect(find.text('Plants'), findsWidgets);
      expect(
        find.textContaining('Text · Created May 10, 2026'),
        findsOneWidget,
      );
      expect(find.text('Unsorted'), findsOneWidget);
      expect(find.text('Set exam date'), findsOneWidget);
      expect(find.textContaining('Last studied —'), findsOneWidget);
      expect(find.text('Not started'), findsOneWidget);
      expect(find.text('0 / 3 mastered · 0 reviewed'), findsOneWidget);
    });

    testWidgets('the progress line follows the work done', (tester) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() async {
        final cards = s.cardsFor(id);
        await s.rate(cards[0], Rating.mastered);
        await s.rate(cards[1], Rating.unfamiliar);
      });
      await _pump(tester, s, id);
      expect(find.text('Learning'), findsOneWidget, reason: '22% mastery');
      expect(find.text('0 / 3 mastered · 2 reviewed'), findsOneWidget);
      expect(find.textContaining('Last studied Today'), findsOneWidget);
    });

    testWidgets(
      'an exam date can be set from the chip and from study settings',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id);
        await tester.tap(find.text('Set exam date'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('2 weeks'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Set date'));
        await tester.pumpAndSettle();
        expect(
          s.materialById(id)!.examDate,
          DateTime(2026, 5, 24),
          reason: 'the 2 weeks option',
        );
        expect(find.text('Exam May 24, 2026'), findsOneWidget);

        await tester.tap(find.byTooltip('Deck options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Study settings'));
        await tester.pumpAndSettle();
        expect(find.text('Study settings'), findsOneWidget);
        await tester.tap(find.text('Reset to defaults'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Save settings'));
        await tester.pumpAndSettle();
        expect(
          s.materialById(id)!.examDate,
          isNull,
          reason: 'reset clears the exam',
        );
      },
    );

    testWidgets(
      'nothing is chosen until a day is picked, and Clear asks first',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id);
        await tester.tap(find.text('Set exam date'));
        await tester.pumpAndSettle();
        expect(find.text('Choose a day'), findsOneWidget);
        expect(
          tester
              .widget<FilledButton>(
                find.widgetWithText(FilledButton, 'Set date'),
              )
              .onPressed,
          isNull,
        );
        expect(
          find.text('Clear date'),
          findsNothing,
          reason: 'no date to clear',
        );
        await tester.tap(find.text('1 week'));
        await tester.pumpAndSettle();
        expect(find.textContaining('in 7 days'), findsOneWidget);
        await tester.tap(find.text('Set date'));
        await tester.pumpAndSettle();
        expect(s.materialById(id)!.examDate, DateTime(2026, 5, 17));

        await tester.tap(find.text('Exam May 17, 2026'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Clear date'));
        await tester.pumpAndSettle();
        expect(find.text('Clear the exam date?'), findsOneWidget);
        await tester.tap(find.text('Cancel').last);
        await tester.pumpAndSettle();
        expect(
          s.materialById(id)!.examDate,
          DateTime(2026, 5, 17),
          reason: 'kept',
        );
        await tester.tap(find.text('Clear date'));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(FilledButton, 'Clear'));
        await tester.pumpAndSettle();
        expect(s.materialById(id)!.examDate, isNull);
      },
    );

    testWidgets('cancelling the date picker changes nothing', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await tester.tap(find.text('Set exam date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.examDate, isNull);
    });

    testWidgets('the folder chip opens the picker and shows chosen folders', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() => s.addFolder('Biology'));
      await _pump(tester, s, id);
      await tester.tap(find.text('Unsorted'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(CheckboxListTile, 'Biology'));
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Unsorted'), findsNothing);
      expect(find.text('Biology'), findsOneWidget);
    });

    testWidgets('Delete asks first; Cancel keeps the deck', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await tester.tap(find.byTooltip('Deck options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this deck?'), findsOneWidget);
      expect(s.materialById(id), isNotNull, reason: 'nothing deleted yet');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('Delete this deck?'), findsNothing);
      expect(s.materialById(id), isNotNull);
    });

    testWidgets('the menu deletes the deck at once', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await tester.tap(find.byTooltip('Deck options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(
        const Duration(milliseconds: 500),
      ); // not settle: that would let the message expire
      expect(s.materialById(id), isNull);
    });

    testWidgets('a deck that no longer exists renders as an empty page', (
      tester,
    ) async {
      final (s, _) = await _state(tester);
      await _pump(tester, s, 'gone');
      expect(find.byType(Scaffold), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('tabs', () {
    testWidgets(
      'open on Notes and switch freely; the card count is on the tab',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id);
        expect(find.text('Core Concept'), findsWidgets);
        expect(find.text('3'), findsOneWidget, reason: 'three flashcards');
        await _tab(tester, 'Flashcards');
        expect(find.text('Study 3 due cards'), findsOneWidget);
        await _tab(tester, 'Quiz');
        expect(find.text('No quiz yet'), findsOneWidget);
        await _tab(tester, 'AI Tutor');
        expect(
          find.text('Ask about this deck. Answers use only your notes.'),
          findsOneWidget,
        );
        await _tab(tester, 'Podcast');
        expect(find.text('Generate podcast'), findsOneWidget);
        await _tab(tester, 'Analytics');
        expect(
          find.text('Where your cards stand', skipOffstage: false),
          findsOneWidget,
        );
        await _tab(tester, 'Notes');
        expect(find.text('Core Concept'), findsWidgets);
      },
    );

    testWidgets('a link in the notes jumps to the tutor', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await _vis(tester, find.text('Explore with AI Tutor ↗'));
      await tester.tap(find.text('Explore with AI Tutor ↗'));
      await tester.pumpAndSettle();
      expect(
        find.text('Ask about this deck. Answers use only your notes.'),
        findsOneWidget,
      );
    });

    testWidgets('can open straight on any tab', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.analytics);
      expect(
        find.text('Where your cards stand', skipOffstage: false),
        findsOneWidget,
      );
    });
  });

  group('notes tab', () {
    testWidgets('renders headings and bullets from the notes', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      expect(find.text('Core Concept'), findsWidgets);
      expect(find.text('The Feynman Explanation'), findsWidgets);
      expect(find.text('Key Takeaways & Rules'), findsWidgets);
      expect(find.text('Read for understanding'), findsOneWidget);
      expect(find.text('IN THESE NOTES'), findsOneWidget);
      expect(find.textContaining('Chlorophyll absorbs'), findsWidgets);
    });

    testWidgets('edit, save and the new notes show; cancel throws edits away', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.byType(TextField),
        '## My summary\n- point **one**',
      );
      await tester.tap(find.text('Save notes'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.notes, '## My summary\n- point **one**');
      expect(find.text('My summary'), findsWidgets);

      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'discard me');
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(find.text('discard me'), findsNothing);
      expect(s.materialById(id)!.notes, '## My summary\n- point **one**');
    });

    testWidgets('Rewrite with AI replaces the notes and Undo restores them', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() => s.updateNotes(id, '## Mine\n- hand-written'));
      await _pump(tester, s, id);
      await tester.tap(find.text('Rewrite with AI'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump(const Duration(milliseconds: 500));
      expect(s.materialById(id)!.notes, contains('## The Feynman Explanation'));
      expect(find.text('Notes rewritten'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.notes, '## Mine\n- hand-written');
    });

    testWidgets(
      'Generate with AI says what is missing when the deck has no text',
      (tester) async {
        final (s, id) = await _state(tester, withText: false);
        await _pump(tester, s, id);
        await tester.tap(find.text('Generate with AI'));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.text('Add some text to this deck first.'), findsOneWidget);
        expect(s.materialById(id)!.notes, isEmpty);
      },
    );

    testWidgets('an empty deck offers to write notes', (tester) async {
      final (s, id) = await _state(tester, withText: false);
      await _pump(tester, s, id);
      expect(find.text('No notes yet'), findsOneWidget);
      await tester.tap(find.text('Write notes'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '## Mine');
      await tester.tap(find.text('Save notes'));
      await tester.pumpAndSettle();
      expect(find.text('Mine'), findsWidgets);
    });
  });

  group('flashcards tab', () {
    testWidgets('lists cards with type and level, and Study opens the panel', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.flashcards);
      expect(find.text('CLOZE'), findsNWidgets(3));
      expect(find.text('Unfamiliar'), findsNWidgets(3));
      await tester.tap(find.text('Study 3 due cards'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
    });

    testWidgets('Add card opens the editor and reports how many were added', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.flashcards);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add card'));
      await tester.pumpAndSettle();
      await tester.enterText(find.widgetWithText(TextField, 'Front'), 'Extra?');
      await tester.enterText(find.widgetWithText(TextField, 'Back'), 'Yes');
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Added 1 card.'), findsOneWidget);
      expect(s.cardsFor(id).length, 4);
    });

    testWidgets('an empty deck can generate cards from its text', (
      tester,
    ) async {
      final (s, id) = await _state(tester, withText: false);
      s.materialById(id)!.sourceText = prose;
      await _pump(tester, s, id, tab: DeckTab.flashcards);
      expect(find.text('No flashcards yet.'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Study'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.text('Generate flashcards'));
      await tester.pumpAndSettle();
      expect(s.cardsFor(id), isNotEmpty);
      expect(find.text('No flashcards yet.'), findsNothing);
    });

    testWidgets('card menu: delete removes the card, Undo restores it', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.flashcards);
      final first = s.cardsFor(id).first.front;
      await tester.tap(find.byTooltip('Card options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pump(const Duration(milliseconds: 500));
      await tester.pump();
      await tester.pump(
        const Duration(milliseconds: 500),
      ); // not settle: that would let the message expire
      expect(s.cardsFor(id).length, 2);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.cardsFor(id).length, 3);
      expect(s.cardsFor(id).first.front, first, reason: 'back in place');
    });
  });

  group('quiz tab', () {
    testWidgets('generate, then take, regenerate, edit and delete questions', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.quiz);
      await tester.tap(find.text('Generate quiz'));
      await tester.pumpAndSettle();
      final deck = s.materialById(id)!;
      expect(deck.quiz.length, 3);
      expect(find.text('3 questions'), findsOneWidget);
      expect(find.text('Start quiz'), findsOneWidget);
      expect(
        find.byIcon(Icons.check),
        findsNWidgets(3),
        reason: 'the right option of each question',
      );

      final ids = deck.quiz.map((q) => q.id).toSet();
      await tester.tap(find.text('Regenerate'));
      await tester.pumpAndSettle();
      expect(deck.quiz.map((q) => q.id).toSet().intersection(ids), isEmpty);

      await tester.tap(find.byTooltip('Question options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(deck.quiz.length, 2);

      await tester.tap(find.byTooltip('Question options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(PopupMenuItem<String>, 'Edit'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Question'),
        'Edited here?',
      );
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Edited here?'), findsOneWidget);
    });

    testWidgets('best score shows once a quiz was taken; Take Quiz opens it', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() async {
        await s.generateQuiz(id);
        await s.recordQuizResult(
          materialId: id,
          correct: 2,
          total: 3,
          seconds: 30,
        );
      });
      await _pump(tester, s, id, tab: DeckTab.quiz);
      expect(find.textContaining('Best 67%'), findsOneWidget);
      await _vis(tester, find.text('Start quiz'));
      await tester.tap(find.text('Start quiz'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 01 / 03'), findsOneWidget);
    });

    testWidgets('a deck without cards cannot generate a quiz', (tester) async {
      final (s, id) = await _state(tester, withText: false);
      await _pump(tester, s, id, tab: DeckTab.quiz);
      await tester.tap(find.text('Generate quiz'));
      await tester.pumpAndSettle();
      expect(find.text('Add flashcards to this deck first.'), findsOneWidget);
    });
  });

  group('tutor tab', () {
    testWidgets(
      'suggestions send a message and the tutor answers from the deck',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id, tab: DeckTab.tutor);
        expect(
          find.text('Start with a question, not an answer.'),
          findsOneWidget,
        );
        for (final t in [
          'Explain this concept simply',
          'Test me on this deck',
          'Give me practice questions',
        ]) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
        await tester.tap(find.text('Test me on this deck'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(
          find.text('Test me on this deck'),
          findsOneWidget,
          reason: 'the starters give way to the conversation',
        );
        expect(find.textContaining('Fill in the blank'), findsOneWidget);
      },
    );

    testWidgets(
      'typing a question and pressing send works; blanks are ignored',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id, tab: DeckTab.tutor);
        await tester.tap(find.text('Send'));
        await tester.pumpAndSettle();
        expect(s.chatFor(id), isEmpty);
        await tester.enterText(
          find.byType(TextField),
          'What does chlorophyll absorb?',
        );
        await tester.tap(find.text('Send'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pumpAndSettle();
        expect(s.chatFor(id).length, 2);
        expect(
          find.textContaining('From your notes: Chlorophyll absorbs'),
          findsOneWidget,
        );
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          isEmpty,
        );
      },
    );
  });

  group('analytics tab', () {
    testWidgets('shows deck figures and its quiz attempts', (tester) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() async {
        await s.rate(s.cardsFor(id).first, Rating.mastered);
        await s.recordQuizResult(
          materialId: id,
          correct: 1,
          total: 2,
          seconds: 20,
        );
        await s.recordQuizResult(
          materialId: 'other',
          correct: 2,
          total: 2,
          seconds: 20,
        );
      });
      await _pump(tester, s, id, tab: DeckTab.analytics);
      expect(find.text('Your progress'), findsOneWidget);
      expect(find.text('Exam readiness'), findsOneWidget);
      expect(find.text('Quiz accuracy'), findsOneWidget);
      expect(
        find.text('2 answered'),
        findsOneWidget,
        reason: 'only this deck\'s attempt counts',
      );
      expect(find.text('WEAK AREAS'), findsOneWidget);
      expect(find.text('All statistics'), findsOneWidget);
      expect(find.text('Study days'), findsOneWidget);
    });

    testWidgets('no attempts says so', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, tab: DeckTab.analytics);
      expect(
        find.text('Take a quiz to start building this trend.'),
        findsOneWidget,
      );
      expect(find.text('0 answered'), findsOneWidget);
    });
  });

  testWidgets('works on a phone-sized screen', (tester) async {
    final (s, id) = await _state(tester);
    await _pump(tester, s, id, size: const Size(390, 844));
    expect(tester.takeException(), isNull);
    for (final t in [
      'Flashcards',
      'Quiz',
      'AI Tutor',
      'Podcast',
      'Analytics',
      'Notes',
    ]) {
      await _tab(tester, t);
      expect(tester.takeException(), isNull, reason: t);
    }
  });
}
