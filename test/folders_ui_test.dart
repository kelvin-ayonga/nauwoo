import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/desktop_chrome.dart';
import 'package:provider/provider.dart';

const tablet = Size(1000, 1300);

Future<(AppState, String)> _seed(
  WidgetTester tester, {
  bool withDeck = true,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    if (!withDeck) return '';
    final m = await s.addTextNote('Bio', 'Capital of France :: Paris');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _pump(WidgetTester tester, AppState s, Widget home) async {
  tester.view.physicalSize = tablet;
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

Future<void> _openFoldersTab(WidgetTester tester) async {
  await tester.tap(
    find.descendant(of: find.byType(NavRail), matching: find.text('Folders')),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('Folders tab', () {});

  group('Folder screen', () {
    testWidgets('folder list shows the deck count', (tester) async {
      final (s, id) = await _seed(tester);
      final f = (await s.addFolder('Biology'))!;
      await s.setDeckFolders(id, {f.id});
      await _pump(tester, s, const HomeShell());
      await _openFoldersTab(tester);
      expect(find.text('1 deck'), findsOneWidget);
    });
  });

  group('Selected folder', () {
    Future<(AppState, String, String)> openFolder(WidgetTester tester) async {
      final (s, id) = await _seed(tester);
      final f = (await s.addFolder('Biology'))!;
      await s.setDeckFolders(id, {f.id});
      await _pump(tester, s, const HomeShell());
      await _openFoldersTab(tester);
      return (s, id, f.id);
    }

    testWidgets('shows its totals, decks and the two shortcuts', (
      tester,
    ) async {
      await openFolder(tester);
      expect(find.text('02 / SELECTED FOLDER'), findsOneWidget);
      expect(find.text('FLASHCARDS'), findsOneWidget);
      expect(find.text('QUESTIONS'), findsOneWidget);
      expect(find.text('CARDS DUE'), findsOneWidget);
      expect(find.text('Review all flashcards'), findsOneWidget);
      expect(find.text('Take all quizzes'), findsOneWidget);
      expect(find.text('In this folder'), findsOneWidget);
      expect(find.text('Open deck'), findsOneWidget);
      expect(find.text('Remove from folder'), findsOneWidget);
      expect(find.textContaining('Removing a deck from this folder'), findsOne);
      expect(find.text('Edit folder'), findsOneWidget);
      expect(find.text('Add decks'), findsOneWidget);
      expect(find.text('More'), findsOneWidget);
    });

    testWidgets('Remove from folder asks first and keeps the deck', (
      tester,
    ) async {
      final (s, id, fid) = await openFolder(tester);
      await tester.ensureVisible(find.text('Remove from folder'));
      await tester.tap(find.text('Remove from folder'));
      await tester.pumpAndSettle();
      expect(find.text('Remove from this folder?'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.decksIn(fid), hasLength(1));
      await tester.tap(find.text('Remove from folder'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Remove'),
        ),
      );
      await tester.pumpAndSettle();
      expect(s.decksIn(fid), isEmpty);
      expect(s.materialById(id), isNotNull);
    });

    testWidgets('More deletes the folder after confirming', (tester) async {
      final (s, _, fid) = await openFolder(tester);
      await tester.tap(find.text('More'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete folder'));
      await tester.pumpAndSettle();
      expect(s.folderById(fid), isNotNull, reason: 'asked first');
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(s.folderById(fid), isNull);
    });

    testWidgets('Edit folder dialog shows the colour and icon names', (
      tester,
    ) async {
      await openFolder(tester);
      await tester.tap(find.text('Edit folder'));
      await tester.pumpAndSettle();
      expect(find.text('Update the details of Biology.'), findsOneWidget);
      expect(find.text('Graphite · Selected'), findsOneWidget);
      expect(find.text('Folder · Selected'), findsOneWidget);
      expect(find.text('1 DECK / MEMBERSHIP UNCHANGED'), findsOneWidget);
      await tester.tap(find.byKey(const ValueKey('folder-color-1')));
      await tester.tap(find.byKey(const ValueKey('folder-icon-trending')));
      await tester.pumpAndSettle();
      expect(find.text('Terracotta · Selected'), findsOneWidget);
      expect(find.text('Trending up · Selected'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(find.text('Edit folder'), findsOneWidget, reason: 'the button');
      expect(find.text('Update the details of Biology.'), findsNothing);
    });

    testWidgets('New folder dialog validates and creates', (tester) async {
      final (s, _) = await _seed(tester, withDeck: false);
      await _pump(tester, s, const HomeShell());
      await _openFoldersTab(tester);
      await tester.tap(find.text('Create folder'));
      await tester.pumpAndSettle();
      expect(
        find.text('Give a collection of ideas a place of its own.'),
        findsOneWidget,
      );
      expect(find.text('ESC TO CANCEL'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(FilledButton, 'Create folder'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Enter a name'), findsOneWidget);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first,
        'History',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.widgetWithText(FilledButton, 'Create folder'),
        ),
      );
      await tester.pumpAndSettle();
      expect(s.folders.map((f) => f.name), contains('History'));
    });

    testWidgets('Add decks dialog searches, tags and saves', (tester) async {
      final (s, id, fid) = await openFolder(tester);
      final other = (await tester.runAsync(
        () => s.addTextNote('Chemistry', 'Water :: H2O'),
      ))!;
      await tester.pumpAndSettle();
      await tester.tap(find.text('Add decks'));
      await tester.pumpAndSettle();
      expect(find.text('Add decks to folder'), findsOneWidget);
      expect(
        find.text('Choose the decks that belong in Biology.'),
        findsOneWidget,
      );
      expect(find.text('IN FOLDER'), findsOneWidget);
      expect(find.text('1 OF 2 DECKS SELECTED'), findsOneWidget);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(Dialog),
              matching: find.byType(TextField),
            )
            .first,
        'chem',
      );
      await tester.pumpAndSettle();
      expect(
        find.descendant(of: find.byType(Dialog), matching: find.text('Bio')),
        findsNothing,
      );
      await tester.tap(find.text('Chemistry'));
      await tester.pumpAndSettle();
      expect(find.text('2 OF 2 DECKS SELECTED'), findsOneWidget);
      await tester.tap(find.text('Save changes'));
      await tester.pumpAndSettle();
      expect(s.decksIn(fid).map((m) => m.id), containsAll([id, other.id]));
    });
  });

  group('Folders on a deck', () {});
}
