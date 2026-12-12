import 'package:flutter/material.dart';

import 'nav_helpers.dart';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/core/appearance.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/state/app_state.dart';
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
  // The expanded layout's navigation drawer is a ListView too.
  of: find
      .byType(ListView)
      .at(find.byType(NavigationDrawer).evaluate().isEmpty ? 0 : 1),
  matching: find.text(title),
);

void main() {
  group('layout', () {
    testWidgets(
      'a wide window shows the list and the selected deck side by side',
      (tester) async {
        await _pumpApp(tester);
        expect(find.text('LIBRARY'), findsOneWidget);
        expect(find.text('All decks'), findsOneWidget);
        expect(find.text('Selected deck'), findsOneWidget);
        expect(find.text('Open deck'), findsOneWidget);
      },
    );

    testWidgets('a narrow window falls back to the plain deck list', (
      tester,
    ) async {
      await _pumpApp(tester, size: const Size(760, 900));
      expect(find.text('All decks'), findsNothing);
      expect(find.text('Selected deck'), findsNothing);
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
      expect(find.text('All decks'), findsNothing);
      expect(prefs['listPane'], false);
      await tester.tap(find.byTooltip('Show the list'));
      await tester.pumpAndSettle();
      expect(find.text('All decks'), findsOneWidget);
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
      final head = pos(find.text('All decks'));
      final search = pos(find.byType(TextField).first);
      final listEdge = tester.getTopRight(
        find.byKey(const ValueKey('library-list-pane')),
      );
      for (final tab in ['Folders', 'Audio', 'All decks']) {
        await openLibraryView(tester, tab);
        expect(find.text('LIBRARY'), findsOneWidget, reason: tab);
        expect(
          find.text(switch (tab) {
            'Folders' => 'Search folders',
            'Audio' => 'Search audio',
            _ => 'Search decks',
          }),
          findsOneWidget,
          reason: 'the $tab tab is showing',
        );
        expect(
          pos(
            find.descendant(
              of: find.byKey(const ValueKey('library-list-pane')),
              matching: find.text(tab),
            ),
          ),
          head,
          reason: tab,
        );
        expect(pos(find.byType(TextField).first), search, reason: tab);
        expect(
          tester.getTopRight(find.byKey(const ValueKey('library-list-pane'))),
          listEdge,
          reason: tab,
        );
        expect(tester.takeException(), isNull, reason: tab);
      }
      await openLibraryView(tester, 'Audio');
      expect(find.text('Create your first podcast'), findsOneWidget);
      expect(find.text('New podcast'), findsOneWidget);
    });

    testWidgets('the Audio tab shows the player, ready and not playing', (
      tester,
    ) async {
      final s = await _pumpApp(tester);
      await tester.runAsync(() => s.generatePodcast(s.materials.first.id));
      await tester.pumpAndSettle();
      await openLibraryView(tester, 'Audio');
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
        tester.getTopRight(find.byKey(const ValueKey('library-list-pane'))).dy,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('only the transcript scrolls; the player stays put', (
      tester,
    ) async {
      final s = await _pumpApp(tester, size: const Size(1440, 700));
      await tester.runAsync(() => s.generatePodcast(s.materials.first.id));
      await tester.pumpAndSettle();
      await openLibraryView(tester, 'Audio');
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

  group('navigation', () {
    testWidgets('the open drawer lists the Library views and switches them', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Main menu'));
      await tester.pumpAndSettle();
      for (final v in ['All decks', 'Folders', 'Audio']) {
        expect(
          find.descendant(
            of: find.byType(NavigationDrawer),
            matching: find.text(v),
          ),
          findsOneWidget,
          reason: v,
        );
      }
      await tester.tap(find.byKey(const ValueKey('nav-dashboard-Folders')));
      await tester.pumpAndSettle();
      expect(find.text('Search folders'), findsOneWidget);
      // Tapping Library folds its views away; tapping again brings them back.
      final library = find.descendant(
        of: find.byType(NavigationDrawer),
        matching: find.text('Library'),
      );
      await tester.tap(library);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nav-dashboard-Audio')), findsNothing);
      await tester.tap(library);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('nav-dashboard-Audio')), findsOneWidget);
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
    });

    testWidgets('clicking a row selects it and the detail follows', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(_row('Deck 2 Marsh'));
      await tester.pumpAndSettle();
      final big = find.byWidgetPredicate(
        (w) => w is Text && w.data == 'Deck 2 Marsh' && w.style?.fontSize == 32,
      );
      expect(big, findsOneWidget);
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
        (w) => w is Text && w.data == 'Deck 2 Marsh' && w.style?.fontSize == 32,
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
      await openLibraryView(tester, 'Folders');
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
        (w) => w is Text && w.maxLines == 2 && w.style?.fontSize == 32,
      );
      final shown = tester.widget<Text>(big).data;
      final due = s
          .dueCards()
          .map((c) => s.materialById(c.materialId)!.title)
          .toSet();
      expect(due, contains(shown));
    });

    testWidgets('shows the deck counts and its analytics', (tester) async {
      await _pumpApp(tester);
      expect(find.textContaining(RegExp(r'\d+ flashcards')), findsOneWidget);
      expect(find.text('Exam readiness'), findsOneWidget);
      expect(find.text('Flashcard accuracy'), findsOneWidget);
      expect(find.text('Where your cards stand'), findsOneWidget);
    });

    testWidgets(
      'there is one action: open the deck; the rest is out of the way',
      (tester) async {
        await _pumpApp(tester);
        expect(find.text('Open deck'), findsOneWidget);
        for (final gone in [
          'Reveal answer',
          'Take a quiz',
          'View notes',
          'Make a podcast',
          'Make time to focus',
        ]) {
          expect(find.text(gone), findsNothing, reason: gone);
        }
        expect(
          find.textContaining(RegExp(r'^Study \d+ due')),
          findsNothing,
          reason: 'studying starts from the deck page',
        );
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
        expect(find.text('Making cards'), findsOneWidget);
      },
    );
  });
}
