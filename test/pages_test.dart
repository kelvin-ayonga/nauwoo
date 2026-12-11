import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/analytics_page.dart';
import 'package:nauwoo/ui/flashcards_page.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/my_decks_page.dart';
import 'package:nauwoo/ui/quizzes_page.dart';
import 'package:provider/provider.dart';

DateTime _clock = DateTime(2026, 5, 10, 12);

Future<AppState> _state(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => _clock,
  );
  await tester.runAsync(() => s.init());
  return s;
}

Future<StudyMaterial> _deck(
  WidgetTester tester,
  AppState s,
  String title, {
  int cards = 2,
  MaterialKind kind = MaterialKind.textNote,
}) async {
  final m = StudyMaterial(
    id: 'id-$title',
    title: title,
    kind: kind,
    createdAt: _clock,
  );
  s.materials.insert(0, m);
  await tester.runAsync(() async {
    for (var i = 1; i <= cards; i++) {
      await s.addCard(m.id, '$title Q$i?', '$title A$i');
    }
  });
  return m;
}

Future<void> _pump(
  WidgetTester tester,
  AppState s,
  Widget page, {
  Size size = const Size(1200, 2600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(home: Scaffold(body: page)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _clock = DateTime(2026, 5, 10, 12));

  group('Flashcards page', () {
    testWidgets('splits decks into ready to study and generate cards', (
      tester,
    ) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await _deck(tester, s, 'Chemistry');
      await _deck(tester, s, 'Blank', cards: 0);
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('Make room for recall.'), findsOneWidget);
      expect(find.text('FLASHCARDS / ALL DECKS'), findsOneWidget);
      expect(find.text('Ready to study · 2'), findsOneWidget);
      expect(find.text('Needs cards · 1'), findsOneWidget);
      expect(find.text('Study'), findsNWidgets(2));
      expect(find.text('DECK / ORIGINAL ORDER'), findsOneWidget);
      expect(find.text('Unsorted · 0 questions'), findsNothing);
      expect(find.text('Generate flashcards'), findsOneWidget);
      expect(find.text('YOUR NEXT SESSION'), findsOneWidget);
      expect(find.text('LEARNING SNAPSHOT'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('3 DECKS / 4 CARDS IN YOUR LIBRARY'),
        200,
        scrollable: find.byType(Scrollable).first,
      );
      expect(find.text('3 DECKS / 4 CARDS IN YOUR LIBRARY'), findsOneWidget);
    });

    testWidgets('summarises what is due and studies all of it', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await _deck(tester, s, 'Chemistry', cards: 1);
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('CARDS DUE'), findsOneWidget);
      expect(find.text('3'), findsWidgets);
      expect(
        find.text(
          'Review the 3 cards due today, or choose one deck to focus on.',
        ),
        findsOneWidget,
      );
      await tester.tap(find.text('Study all due'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
    });

    testWidgets('nothing due hides the summary', (tester) async {
      final s = await _state(tester);
      final m = await _deck(tester, s, 'Biology', cards: 1);
      await tester.runAsync(
        () => s.rate(s.cardsFor(m.id).first, Rating.mastered),
      );
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('Study all due'), findsNothing);
      expect(
        find.text('Nothing is due right now. Choose a deck to review ahead.'),
        findsOneWidget,
      );
      expect(
        find.text('Study'),
        findsOneWidget,
        reason: 'the deck can still be studied',
      );
    });

    testWidgets('Study opens that deck only', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await _deck(tester, s, 'Chemistry', cards: 1);
      await _pump(tester, s, const FlashcardsPage());
      await tester.tap(find.widgetWithText(OutlinedButton, 'Study').first);
      await tester.pumpAndSettle();
      expect(
        find.textContaining('CARD 01 / 01'),
        findsOneWidget,
        reason: 'Chemistry has one card and is listed first',
      );
    });

    testWidgets('search and folder filters narrow the decks', (tester) async {
      final s = await _state(tester);
      final bio = await _deck(tester, s, 'Biology');
      await _deck(tester, s, 'Chemistry');
      final f = (await tester.runAsync(() => s.addFolder('Exams')))!;
      await tester.runAsync(() => s.setDeckFolders(bio.id, {f.id}));
      await _pump(tester, s, const FlashcardsPage());

      await tester.enterText(find.byType(TextField), 'chem');
      await tester.pumpAndSettle();
      expect(find.text('Biology'), findsNothing);
      expect(find.text('Chemistry'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No decks match "zzz"'), findsOneWidget);

      await tester.tap(find.byTooltip('Clear search'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All folders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exams').last);
      await tester.pumpAndSettle();
      expect(find.text('Biology'), findsOneWidget);
      expect(find.text('Chemistry'), findsNothing);
    });

    testWidgets('Generate Flashcards fills an empty deck and moves it up', (
      tester,
    ) async {
      final s = await _state(tester);
      final m = await _deck(tester, s, 'Photosynthesis', cards: 0);
      m.sourceText = 'Photosynthesis converts light energy into chemical energy. Chlorophyll absorbs mostly red and blue light.';
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('Generate flashcards'), findsOneWidget);
      await tester.tap(find.text('Generate flashcards'));
      await tester.pumpAndSettle();
      expect(s.cardsFor(m.id), isNotEmpty);
      expect(find.text('Generate flashcards'), findsNothing);
      expect(find.text('Study'), findsOneWidget);
    });

    testWidgets('Generate Flashcards with nothing to read from explains why', (
      tester,
    ) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Blank', cards: 0);
      await _pump(tester, s, const FlashcardsPage());
      await tester.tap(find.text('Generate flashcards'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Nothing to generate cards from yet. Add notes to this deck first.',
        ),
        findsOneWidget,
      );
    });

    testWidgets('no decks at all points you to create one', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('Create a deck to start studying.'), findsOneWidget);
    });

    testWidgets('decks still being generated are not listed', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Ready');
      s.materials.insert(
        0,
        StudyMaterial(
          id: 'busy',
          title: 'Busy',
          kind: MaterialKind.textNote,
          createdAt: _clock,
          status: MaterialStatus.processing,
        ),
      );
      await _pump(tester, s, const FlashcardsPage());
      expect(find.text('Busy'), findsNothing);
      expect(find.text('Ready'), findsOneWidget);
    });
  });

  group('Quizzes page', () {
    testWidgets('shows zero stats before any quiz', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await _pump(tester, s, const QuizzesPage());
      expect(find.text('Put your understanding to work.'), findsOneWidget);
      expect(find.text('COMPLETED QUIZZES'), findsOneWidget);
      expect(find.text('0'), findsOneWidget);
      expect(find.text('—'), findsNWidgets(2), reason: 'no scores yet');
    });

    testWidgets('stats follow recorded quizzes', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await tester.runAsync(() async {
        await s.recordQuizResult(
          materialId: 'id-Biology',
          correct: 5,
          total: 10,
          seconds: 60,
        );
        await s.recordQuizResult(
          materialId: 'id-Biology',
          correct: 9,
          total: 10,
          seconds: 60,
        );
      });
      await _pump(tester, s, const QuizzesPage());
      expect(find.text('2'), findsOneWidget);
      expect(find.text('70%'), findsOneWidget);
      expect(find.text('90%'), findsOneWidget);
    });

    testWidgets(
      'decks with a quiz can be taken; others can have one generated',
      (tester) async {
        final s = await _state(tester);
        final a = await _deck(tester, s, 'Biology');
        await _deck(tester, s, 'Chemistry');
        await tester.runAsync(() => s.generateQuiz(a.id));
        await _pump(tester, s, const QuizzesPage());
        expect(find.text('TAKE A QUIZ / 1 DECK'), findsOneWidget);
        expect(find.text('Ready · 1'), findsOneWidget);
        expect(find.text('Needs a quiz · 1'), findsOneWidget);
        expect(find.text('Take quiz'), findsOneWidget);
        expect(find.textContaining('Generate quiz'), findsWidgets);
        expect(
          find.textContaining('Generate a quiz to begin.'),
          findsOneWidget,
        );
        await tester.tap(find.widgetWithText(OutlinedButton, 'Generate quiz'));
        await tester.pumpAndSettle();
        expect(s.materials.every((m) => m.quiz.isNotEmpty), isTrue);
        expect(find.text('Take quiz'), findsNWidgets(2));
        expect(
          find.widgetWithText(OutlinedButton, 'Generate quiz'),
          findsNothing,
        );
      },
    );

    testWidgets('Take Quiz opens the quiz panel', (tester) async {
      final s = await _state(tester);
      final a = await _deck(tester, s, 'Biology');
      await tester.runAsync(() => s.generateQuiz(a.id));
      await _pump(tester, s, const QuizzesPage());
      await tester.tap(find.text('Take quiz'));
      await tester.pumpAndSettle();
      expect(find.text('QUESTION 01 / 02'), findsOneWidget);
    });

    testWidgets('a deck without cards cannot have a quiz generated', (
      tester,
    ) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Blank', cards: 0);
      await _pump(tester, s, const QuizzesPage());
      await tester.tap(find.widgetWithText(OutlinedButton, 'Generate quiz'));
      await tester.pumpAndSettle();
      expect(find.text('Add flashcards to this deck first.'), findsOneWidget);
    });

    testWidgets('no decks says to create one', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const QuizzesPage());
      expect(find.text('Create a deck to take a quiz.'), findsOneWidget);
    });

    testWidgets('the chips and search narrow the decks', (tester) async {
      final s = await _state(tester);
      final a = await _deck(tester, s, 'Biology');
      await _deck(tester, s, 'Chemistry');
      await tester.runAsync(() => s.generateQuiz(a.id));
      await _pump(tester, s, const QuizzesPage());
      expect(find.text('Take quiz'), findsOneWidget);

      await tester.tap(find.text('Needs a quiz · 1'));
      await tester.pumpAndSettle();
      expect(find.text('Take quiz'), findsNothing);
      expect(find.text('Generate quiz'), findsOneWidget);

      await tester.tap(find.text('Ready · 1'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No decks match "zzz"'), findsOneWidget);
    });
  });

  group('My Decks page', () {
    Future<AppState> seeded(WidgetTester tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Notes deck');
      await _deck(tester, s, 'Paper deck', kind: MaterialKind.pdf);
      await _deck(tester, s, 'Lecture deck', kind: MaterialKind.audioFile);
      await _deck(tester, s, 'Photo deck', kind: MaterialKind.image);
      await _deck(tester, s, 'Video deck', kind: MaterialKind.youtube);
      return s;
    }

    testWidgets('lists every deck under a title and subtitle', (tester) async {
      final s = await seeded(tester);
      await _pump(tester, s, const MyDecksPage());
      expect(find.text('My Decks'), findsOneWidget);
      expect(find.text('All your study decks in one place.'), findsOneWidget);
      for (final t in [
        'Notes deck',
        'Paper deck',
        'Lecture deck',
        'Photo deck',
        'Video deck',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets(
      'the source filter groups kinds: PDF, Image, Text (incl. video), Audio',
      (tester) async {
        final s = await seeded(tester);
        await _pump(tester, s, const MyDecksPage());
        Future<void> choose(String label) async {
          await tester.tap(
            find
                .textContaining(RegExp(r'^(All sources|PDF|Image|Text|Audio)$'))
                .first,
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(label).last);
          await tester.pumpAndSettle();
        }

        await choose('PDF');
        expect(find.text('Paper deck'), findsOneWidget);
        expect(find.text('Notes deck'), findsNothing);
        await choose('Audio');
        expect(find.text('Lecture deck'), findsOneWidget);
        expect(find.text('Paper deck'), findsNothing);
        await choose('Image');
        expect(find.text('Photo deck'), findsOneWidget);
        await choose('Text');
        expect(find.text('Notes deck'), findsOneWidget);
        expect(find.text('Video deck'), findsOneWidget);
        expect(find.text('Photo deck'), findsNothing);
        await choose('All sources');
        expect(find.text('Photo deck'), findsOneWidget);
      },
    );

    testWidgets('filters combine, and an empty result says no decks match', (
      tester,
    ) async {
      final s = await seeded(tester);
      final f = (await tester.runAsync(() => s.addFolder('Exams')))!;
      await tester.runAsync(() => s.setDeckFolders('id-Paper deck', {f.id}));
      await _pump(tester, s, const MyDecksPage());
      await tester.tap(find.text('All folders'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Exams').last);
      await tester.pumpAndSettle();
      expect(find.text('Paper deck'), findsOneWidget);
      expect(find.text('Notes deck'), findsNothing);

      await tester.enterText(find.byType(TextField), 'lecture');
      await tester.pumpAndSettle();
      expect(find.textContaining('No decks match'), findsOneWidget);
    });

    testWidgets('grid and list views both show the decks', (tester) async {
      final s = await seeded(tester);
      await _pump(tester, s, const MyDecksPage());
      final gridTop = tester.getTopLeft(find.text('Paper deck'));
      await tester.tap(find.byTooltip('List view'));
      await tester.pumpAndSettle();
      expect(find.text('Paper deck'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Paper deck')).dx,
        lessThanOrEqualTo(gridTop.dx),
        reason: 'one column, so each deck starts at the left edge',
      );
      await tester.tap(find.byTooltip('Grid view'));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.text('Paper deck')), gridTop);
    });

    testWidgets('Create deck opens the new deck sheet', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const MyDecksPage());
      await tester.tap(find.text('Create deck'));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
    });

    testWidgets('with no decks it invites you to create one', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const MyDecksPage());
      expect(
        find.text('You have no decks yet. Create one to get started.'),
        findsOneWidget,
      );
    });

    testWidgets(
      'tapping a deck opens its page; its trash icon deletes with Undo',
      (tester) async {
        final s = await _state(tester);
        await _deck(tester, s, 'Notes deck');
        await _pump(tester, s, const MyDecksPage());
        await tester.tap(find.byTooltip('Delete deck'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pump(const Duration(milliseconds: 500));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 500));
        expect(s.materials, isEmpty);
        await tester.tap(find.text('Undo'));
        await tester.pumpAndSettle();
        expect(s.materials, isNotEmpty);
        await tester.tap(find.text('Notes deck'));
        await tester.pumpAndSettle();
        expect(find.byType(MaterialDetailScreen), findsOneWidget);
      },
    );
  });

  group('Analytics page', () {
    testWidgets('starts empty without errors', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const AnalyticsPage());
      expect(find.text('ANALYTICS / GLOBAL OVERVIEW'), findsOneWidget);
      expect(find.text('A clearer view of your learning.'), findsOneWidget);
      expect(find.text('Dashboard'), findsOneWidget);
      expect(find.text('Garden'), findsOneWidget);
      expect(find.text('CURRENT STREAK'), findsOneWidget);
      expect(find.text('Cards reviewed'), findsOneWidget);
      expect(find.text('Average quiz score'), findsOneWidget);
      expect(find.text('—'), findsOneWidget, reason: 'no quizzes yet');
      expect(find.text('Decks will appear here.'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reflects reviews, streaks, quizzes and focus time', (
      tester,
    ) async {
      final s = await _state(tester);
      final a = await _deck(tester, s, 'Biology', cards: 4);
      await _deck(tester, s, 'Chemistry', cards: 2);
      await tester.runAsync(() async {
        final cards = s.cardsFor(a.id);
        await s.rate(cards[0], Rating.mastered);
        await s.rate(cards[1], Rating.unfamiliar);
        _clock = DateTime(2026, 5, 11, 9);
        await s.rate(cards[2], Rating.familiar);
        await s.addFocusMinutes(85);
        await s.recordQuizResult(
          materialId: a.id,
          correct: 3,
          total: 4,
          seconds: 75,
        );
      });
      await _pump(tester, s, const AnalyticsPage());
      expect(find.text('3'), findsWidgets, reason: 'three reviews all time');
      expect(
        find.text('2 days'),
        findsNWidgets(2),
        reason: 'current and longest streak',
      );
      expect(
        find.text('1h 25m'),
        findsNWidgets(3),
        reason: 'time today, total study time and the weekly total',
      );
      expect(find.text('75%'), findsOneWidget, reason: 'average quiz score');
      expect(find.text('FOCUS / PAST FOUR WEEKS'), findsOneWidget);
      expect(find.text('REVIEW ACTIVITY / 12 WEEKS'), findsOneWidget);
      expect(find.text('CARD MASTERY / 6 CARDS'), findsOneWidget);
      expect(find.text('3 reviews on 2 days'), findsOneWidget);
    });

    testWidgets('the activity map shows 12 weeks of days', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s, const AnalyticsPage());
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('heatmap')),
          matching: find.byType(Tooltip),
        ),
        findsNWidgets(84),
      );
    });

    testWidgets('decks with the most due cards come first', (tester) async {
      final s = await _state(tester);
      final a = await _deck(tester, s, 'Strong', cards: 1);
      await _deck(tester, s, 'Weak', cards: 1);
      await tester.runAsync(() async {
        await s.rate(s.cardsFor(a.id).first, Rating.mastered);
      });
      await _pump(tester, s, const AnalyticsPage());
      expect(
        tester.getTopLeft(find.text('Weak')).dy,
        lessThan(tester.getTopLeft(find.text('Strong')).dy),
      );
    });

    testWidgets('a deck in the list opens its page', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology');
      await _pump(tester, s, const AnalyticsPage());
      await tester.tap(find.text('Biology'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
    });

    testWidgets('Garden shows level, streak calendar and achievements', (
      tester,
    ) async {
      final s = await _state(tester);
      final a = await _deck(tester, s, 'Biology', cards: 2);
      await tester.runAsync(
        () => s.rate(s.cardsFor(a.id).first, Rating.familiar),
      );
      await _pump(tester, s, const AnalyticsPage());
      await tester.tap(find.text('Garden'));
      await tester.pumpAndSettle();
      expect(find.text('ANALYTICS / GARDEN'), findsOneWidget);
      expect(find.text('Good things grow with practice.'), findsOneWidget);
      expect(find.text('LEVEL 1 / SEED'), findsOneWidget);
      expect(find.text('STAGE 01 / SEED'), findsOneWidget);
      expect(find.text('May 2026'), findsOneWidget);
      expect(find.text('THIS WEEK / MAY 4–10'), findsOneWidget);
      expect(find.text('1 card reviewed'), findsOneWidget);
      expect(find.text('TODAY / MAY 10'), findsOneWidget);
      expect(find.text('Milestones along the way'), findsOneWidget);
      expect(find.text('First Steps'), findsOneWidget);
      expect(find.text('EARNED'), findsOneWidget, reason: 'one review done');
      expect(find.text('1/14 earned'), findsOneWidget);
      expect(find.text('GROW AT YOUR OWN PACE'), findsOneWidget);
      expect(
        find.text('Study now · ${s.dueCards().length} due'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('Garden shows all 14 milestones and switches back', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s, const AnalyticsPage(initialView: 1));
      expect(find.text('0/14 earned'), findsOneWidget);
      expect(find.text('Legend'), findsOneWidget);
      expect(find.text('Every beginning matters.'), findsOneWidget);
      await tester.tap(find.text('Dashboard'));
      await tester.pumpAndSettle();
      expect(find.text('ANALYTICS / GLOBAL OVERVIEW'), findsOneWidget);
      expect(find.text('Legend'), findsNothing);
    });

    testWidgets('both views fit a phone without overflow', (tester) async {
      final s = await _state(tester);
      await _deck(tester, s, 'Biology', cards: 3);
      for (final view in [0, 1]) {
        await _pump(
          tester,
          s,
          AnalyticsPage(initialView: view),
          size: const Size(375, 2400),
        );
        expect(tester.takeException(), isNull);
      }
    });

    test('longestStreak counts the best run of consecutive days', () {
      expect(longestStreak([]), 0);
      expect(longestStreak(['2026-05-01']), 1);
      expect(
        longestStreak([
          '2026-05-01',
          '2026-05-02',
          '2026-05-04',
          '2026-05-05',
          '2026-05-06',
        ]),
        3,
      );
    });
  });
}
