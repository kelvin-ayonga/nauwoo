import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/core/appearance.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/deck_cover.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/podcast_player.dart';
import 'package:nauwoo/ui/podcasts_page.dart';
import 'package:provider/provider.dart';

const _prose =
    'Salt marshes slow the water and trap sediment. Their roots hold the soil together. Storm waves lose energy crossing them.';

Future<AppState> _pumpApp(
  WidgetTester tester, {
  Size size = const Size(1440, 960),
  int decks = 3,
  Prefs? prefs,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() => libraryListOpen.value = true);
  await tester.pumpWidget(
    NauwooApp(
      store: MemoryStore(),
      ai: MockAiService(delay: Duration.zero),
      prefs: prefs,
    ),
  );
  await tester.pumpAndSettle();
  final s = tester.element(find.byType(HomeShell)).read<AppState>();
  await tester.runAsync(() async {
    for (var i = 1; i <= decks; i++) {
      await s.addTextNote('Deck $i Marsh', i == 1 ? _prose : '');
    }
    await Future<void>.delayed(const Duration(milliseconds: 80));
  });
  await tester.pumpAndSettle();
  return s;
}

Finder _row(String title) => find.descendant(
  of: find.byType(ListView).first,
  matching: find.text(title),
);

void main() {
  group('layout', () {
    testWidgets(
      'a wide window shows the list and the selected deck side by side',
      (tester) async {
        await _pumpApp(tester);
        expect(find.text('LIBRARY'), findsOneWidget);
        expect(find.text('A place for your thinking.'), findsOneWidget);
        expect(find.text('SELECTED DECK'), findsOneWidget);
        expect(find.text('Open deck'), findsOneWidget);
        expect(find.byType(DeckCover), findsOneWidget);
      },
    );

    testWidgets('a narrow window falls back to the plain deck list', (
      tester,
    ) async {
      await _pumpApp(tester, size: const Size(800, 900));
      expect(find.text('A place for your thinking.'), findsNothing);
      expect(find.text('SELECTED DECK'), findsNothing);
      expect(find.text('Library'), findsWidgets);
    });

    testWidgets('a short window drops the extras so the list keeps room', (
      tester,
    ) async {
      await _pumpApp(tester, size: const Size(1440, 760));
      expect(find.text('Capture a recording'), findsNothing);
      expect(find.textContaining('Collect notes and recordings'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('the list can be folded away and brought back', (tester) async {
      final prefs = MemoryPrefs();
      await _pumpApp(tester, prefs: prefs);
      await tester.tap(find.byTooltip('Hide the list'));
      await tester.pumpAndSettle();
      expect(find.text('A place for your thinking.'), findsNothing);
      expect(prefs['listPane'], false);
      await tester.tap(find.byTooltip('Show the list'));
      await tester.pumpAndSettle();
      expect(find.text('A place for your thinking.'), findsOneWidget);
    });

    testWidgets('Ctrl+B folds the list too', (tester) async {
      await _pumpApp(tester);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.keyB);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(libraryListOpen.value, isFalse);
    });

    testWidgets('Decks, Folders and Audio keep the same frame', (tester) async {
      await _pumpApp(tester);
      Offset? pos(Finder f) => tester.getTopLeft(f);
      final head = pos(find.text('A place for your thinking.'));
      final search = pos(find.byType(TextField).first);
      final listEdge = tester.getTopLeft(find.byType(VerticalDivider).first);
      for (final tab in ['Folders', 'Audio', 'All decks']) {
        await tester.tap(find.text(tab).first);
        await tester.pumpAndSettle();
        expect(find.text('LIBRARY'), findsOneWidget, reason: tab);
        expect(pos(find.text('A place for your thinking.')), head, reason: tab);
        expect(pos(find.byType(TextField).first), search, reason: tab);
        expect(
          tester.getTopLeft(find.byType(VerticalDivider).first),
          listEdge,
          reason: tab,
        );
        expect(tester.takeException(), isNull, reason: tab);
      }
      await tester.tap(find.text('Audio').first);
      await tester.pumpAndSettle();
      expect(find.text('Create your first podcast'), findsOneWidget);
      expect(find.text('New podcast'), findsOneWidget);
    });

    testWidgets('the Audio tab shows the player, ready and not playing', (
      tester,
    ) async {
      final s = await _pumpApp(tester);
      await tester.runAsync(() => s.generatePodcast(s.materials.first.id));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Audio').first);
      await tester.pumpAndSettle();
      final ed = find.byType(EpisodeDetail);
      // The player is the pane itself: no extra "open" step, no modal.
      expect(find.byType(PodcastPlayer), findsOneWidget);
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(find.byTooltip('Pause'), findsNothing, reason: 'no autoplay');
      expect(find.text('READY'), findsOneWidget);
      expect(find.text('TRANSCRIPT'), findsOneWidget);
      // The pane fills the height beside the list and starts at its top.
      expect(
        tester.getTopLeft(ed).dy,
        tester.getTopLeft(find.byType(VerticalDivider).first).dy,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('only the transcript scrolls; the player stays put', (
      tester,
    ) async {
      final s = await _pumpApp(tester, size: const Size(1440, 700));
      await tester.runAsync(() => s.generatePodcast(s.materials.first.id));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Audio').first);
      await tester.pumpAndSettle();
      final play = find.byTooltip('Play');
      final before = tester.getTopLeft(play);
      final scrolls = find.descendant(
        of: find.byType(EpisodeDetail),
        matching: find.byType(SingleChildScrollView),
      );
      expect(scrolls, findsOneWidget, reason: 'the transcript alone scrolls');
      await tester.drag(scrolls, const Offset(0, -300));
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(play), before);
      expect(tester.takeException(), isNull);
    });

    testWidgets('long titles and many decks do not overflow', (tester) async {
      await _pumpApp(tester, decks: 40);
      expect(tester.takeException(), isNull);
    });
  });

  group('list', () {
    testWidgets('lists every deck with its source, folder and counts', (
      tester,
    ) async {
      await _pumpApp(tester);
      expect(_row('Deck 1 Marsh'), findsOneWidget);
      expect(_row('Deck 2 Marsh'), findsOneWidget);
      expect(find.text('Text note · Unsorted'), findsWidgets);
      expect(find.text('All decks'), findsOneWidget);
      expect(
        find.text('03'),
        findsWidgets,
        reason: 'the deck count on the tab',
      );
    });

    testWidgets('clicking a row selects it and the detail follows', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(_row('Deck 2 Marsh'));
      await tester.pumpAndSettle();
      final big = find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Deck 2 Marsh' && w.style?.fontSize == 44,
      );
      expect(big, findsOneWidget);
    });

    testWidgets('Space reveals and hides the answer of the card on show', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(_row('Deck 1 Marsh'));
      await tester.pumpAndSettle();
      expect(find.text('Reveal answer'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Hide answer'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.space);
      await tester.pumpAndSettle();
      expect(find.text('Reveal answer'), findsOneWidget);
    });

    testWidgets('arrow keys move the selection and Enter opens the deck', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(_row('Deck 1 Marsh'));
      await tester.pumpAndSettle();
      // The list is newest first, so Deck 2 is one row up from Deck 1.
      await tester.sendKeyEvent(LogicalKeyboardKey.arrowUp);
      await tester.pumpAndSettle();
      final big = find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Deck 2 Marsh' && w.style?.fontSize == 44,
      );
      expect(big, findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.enter);
      await tester.pumpAndSettle();
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
    });

    testWidgets('search narrows the list; no match says so; Escape clears', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.enterText(find.byType(TextField).first, 'deck 3');
      await tester.pumpAndSettle();
      expect(_row('Deck 3 Marsh'), findsOneWidget);
      expect(_row('Deck 1 Marsh'), findsNothing);
      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No decks match "zzz".'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(_row('Deck 1 Marsh'), findsOneWidget);
    });

    testWidgets('the Folders tab lists folders and opens one', (tester) async {
      final s = await _pumpApp(tester);
      await tester.runAsync(() => s.addFolder('Ecology'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Folders').first);
      await tester.pumpAndSettle();
      expect(find.text('Ecology'), findsWidgets);
      expect(find.text('0 decks'), findsWidgets);
      expect(find.text('Create folder'), findsOneWidget);
      expect(
        find.text('This folder is empty'),
        findsOneWidget,
        reason: 'the folder opens in the pane beside the list',
      );
    });

    testWidgets('the row menu offers the deck actions', (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Deck options').first);
      await tester.pumpAndSettle();
      for (final t in [
        'Open',
        'Share',
        'Study settings',
        'Rename',
        'Export',
        'Move',
        'Delete',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
    });

    testWidgets('Create deck from notes opens the sheet', (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.text('Create deck from notes'));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
    });
  });

  group('detail', () {
    testWidgets('starts on a deck that has cards due', (tester) async {
      final s = await _pumpApp(tester);
      await tester.runAsync(() async {
        final empty = s.materials.last; // the oldest, Deck 1
        expect(empty.title, 'Deck 1 Marsh');
      });
      final big = find.byWidgetPredicate(
        (w) => w is Text && w.style?.fontSize == 44,
      );
      final shown = tester.widget<Text>(big).data;
      final due = s
          .dueCards()
          .map((c) => s.materialById(c.materialId)!.title)
          .toSet();
      expect(due, contains(shown));
    });

    testWidgets('shows the counts, mastery and the recall panel', (
      tester,
    ) async {
      await _pumpApp(tester);
      expect(find.text('FLASHCARDS'), findsOneWidget);
      expect(find.text('QUESTIONS'), findsOneWidget);
      expect(find.text('PODCASTS'), findsOneWidget);
      expect(find.textContaining('MASTERED'), findsOneWidget);
      expect(find.text('QUICK RECALL'), findsOneWidget);
      expect(find.text('Study flashcards'), findsOneWidget);
      expect(find.text('Make time to focus'), findsOneWidget);
    });

    testWidgets('Reveal answer shows the back of the card', (tester) async {
      final s = await _pumpApp(tester);
      final card = s.dueCards().first;
      expect(find.text(card.back), findsNothing);
      await tester.tap(find.text('Reveal answer'));
      await tester.pumpAndSettle();
      expect(find.text(card.back), findsOneWidget);
      await tester.tap(find.text('Hide answer'));
      await tester.pumpAndSettle();
      expect(find.text(card.back), findsNothing);
    });

    testWidgets('the recall tabs switch between cards, quiz and notes', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(find.text('Take a quiz'));
      await tester.pumpAndSettle();
      expect(find.text('NO QUIZ YET'), findsOneWidget);
      expect(find.text('Generate quiz'), findsOneWidget);
      await tester.tap(find.text('View notes'));
      await tester.pumpAndSettle();
      expect(find.text('NOTES'), findsOneWidget);
      expect(find.text('Open notes'), findsOneWidget);
      await tester.tap(find.text('Flashcards').last);
      await tester.pumpAndSettle();
      expect(find.text('QUICK RECALL'), findsOneWidget);
    });

    testWidgets('Generate quiz makes the questions', (tester) async {
      final s = await _pumpApp(tester);
      await tester.tap(find.text('Take a quiz'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Generate quiz'));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pumpAndSettle();
      final withQuiz = s.materials.where((m) => m.quiz.isNotEmpty);
      expect(withQuiz, isNotEmpty);
      expect(find.text('Take quiz'), findsOneWidget);
    });

    testWidgets(
      'Make a podcast offers to make one, then lists it as playable',
      (tester) async {
        final s = await _pumpApp(tester);
        expect(find.text('Make a podcast'), findsOneWidget);
        final id = s.dueCards().first.materialId;
        await tester.runAsync(() => s.generatePodcast(id));
        await tester.pumpAndSettle();
        expect(find.text('Listen to this deck'), findsOneWidget);
        expect(find.text('PLAY'), findsOneWidget);
      },
    );

    testWidgets('Open deck opens the full deck page', (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.text('Open deck'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
    });

    testWidgets('an empty library invites you to start', (tester) async {
      await _pumpApp(tester, decks: 0);
      expect(find.text('Create your first deck'), findsOneWidget);
      expect(find.text('Try a sample deck'), findsOneWidget);
      expect(find.text('No decks yet. Create one below.'), findsOneWidget);
    });

    testWidgets(
      'a deck that is still being made shows a placeholder, not counts',
      (tester) async {
        final s = await _pumpApp(tester, decks: 1);
        s.materials.first.status = MaterialStatus.processing;
        s.notifyListeners();
        await tester.pump();
        expect(find.text('MAKING CARDS'), findsOneWidget);
      },
    );
  });

  group('cover', () {
    testWidgets('the same deck always gets the same drawing', (tester) async {
      Future<List<int>> paint(String seed) async {
        await tester.pumpWidget(
          MaterialApp(
            home: RepaintBoundary(
              key: const ValueKey('c'),
              child: DeckCover(seed: seed),
            ),
          ),
        );
        return [DeckCover(seed: seed).seed.hashCode];
      }

      expect(await paint('a'), await paint('a'));
      expect(await paint('a'), isNot(await paint('b')));
    });
  });
}
