import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/app_commands.dart';
import 'package:nauwoo/ui/app_navigation.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/nav_menu.dart';
import 'package:provider/provider.dart';

const desktopWindow = Size(1100, 760);

Future<AppState> _seedState(
  WidgetTester tester, {
  List<String> decks = const ['Biology notes', 'Chemistry'],
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  await tester.runAsync(() async {
    await s.init();
    for (final d in decks) {
      await s.addTextNote(
        d,
        'Capital of France :: Paris\nCapital of Spain :: Madrid',
      );
    }
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });
  return s;
}

/// Pumps the whole app against a MemoryStore, so shortcuts reach the shell.
Future<void> _pumpApp(WidgetTester tester, {Size size = desktopWindow}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    NauwooApp(
      store: MemoryStore(),
      ai: MockAiService(delay: Duration.zero),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _chord(
  WidgetTester tester,
  LogicalKeyboardKey key, {
  bool shift = false,
}) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  if (shift) await tester.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyEvent(key);
  if (shift) await tester.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

bool _searchHasFocus(WidgetTester tester) =>
    tester.widget<TextField>(find.byType(TextField).first).focusNode!.hasFocus;

void main() {
  group('keyboard shortcuts (Ctrl on Windows/Linux)', () {
    testWidgets('Ctrl+N opens New deck once, even if pressed twice', (
      tester,
    ) async {
      await _pumpApp(tester);
      await _chord(tester, LogicalKeyboardKey.keyN);
      expect(find.text('Text note'), findsOneWidget);
      await _chord(tester, LogicalKeyboardKey.keyN);
      expect(
        find.text('Text note'),
        findsOneWidget,
        reason: 'no second sheet stacked',
      );
    });

    testWidgets('Ctrl+F focuses search, also from another page', (
      tester,
    ) async {
      await _pumpApp(tester);
      await _chord(tester, LogicalKeyboardKey.keyF);
      expect(_searchHasFocus(tester), isTrue);

      await _chord(tester, LogicalKeyboardKey.digit3); // Focus timer
      expect(find.text('25:00'), findsOneWidget);
      await _chord(tester, LogicalKeyboardKey.keyF);
      expect(find.text('25:00'), findsNothing);
      expect(
        find.descendant(
          of: find.byType(TopBar),
          matching: find.text('Library'),
        ),
        findsOneWidget,
      );
      expect(_searchHasFocus(tester), isTrue);
    });

    testWidgets('plain number keys are not captured while typing in search', (
      tester,
    ) async {
      await _pumpApp(tester);
      await _chord(tester, LogicalKeyboardKey.keyF);
      await tester.enterText(find.byType(TextField).first, '123');
      await tester.pump();
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        '123',
      );
      expect(
        find.text('All caught up'),
        findsNothing,
        reason: 'still on the dashboard',
      );
      expect(find.text('25:00'), findsNothing);
    });
  });

  group('macOS menu bar definition', () {
    tearDown(() => debugDefaultTargetPlatformOverride = null);

    List<PlatformMenuItem> flatten(List<PlatformMenuItem> items) => [
      for (final i in items) ...[
        i,
        if (i is PlatformMenu) ...flatten(i.menus),
        if (i is PlatformMenuItemGroup) ...flatten(i.members),
      ],
    ];

    testWidgets('has Nauwoo, File, View and Window menus', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final menus = buildAppMenus(AppCommands());
      expect(menus.whereType<PlatformMenu>().map((m) => m.label), [
        'Nauwoo',
        'File',
        'View',
        'Window',
      ]);
      debugDefaultTargetPlatformOverride = null;
    });

    testWidgets('items carry Cmd shortcuts and call the commands', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      final log = <String>[];
      final c = AppCommands()
        ..attach(
          newDeck: () => log.add('deck'),
          newFolder: () => log.add('folder'),
          find: () => log.add('find'),
          go: (i) => log.add('go:${i.name}'),
        );
      final all = flatten(buildAppMenus(c))
          .whereType<PlatformMenuItem>()
          .toList();
      PlatformMenuItem item(String label) =>
          all.firstWhere((i) => i.label == label);

      void expectKey(
        String label,
        LogicalKeyboardKey key, {
        bool shift = false,
      }) {
        final a = item(label).shortcut! as SingleActivator;
        expect(a.trigger, key, reason: label);
        expect(a.meta, isTrue, reason: '$label uses Cmd');
        expect(a.control, isFalse);
        expect(a.shift, shift);
      }

      expectKey('New Deck', LogicalKeyboardKey.keyN);
      expectKey('New Folder', LogicalKeyboardKey.keyN, shift: true);
      expectKey('Find', LogicalKeyboardKey.keyF);
      expectKey('Library', LogicalKeyboardKey.digit1);
      expectKey('Flashcards', LogicalKeyboardKey.digit2);
      expectKey('Focus timer', LogicalKeyboardKey.digit3);
      expectKey('Folders', LogicalKeyboardKey.digit4);

      for (final l in [
        'New Deck',
        'New Folder',
        'Find',
        'Library',
        'Flashcards',
        'Focus timer',
        'Folders',
      ]) {
        item(l).onSelected!();
      }
      expect(log, [
        'deck',
        'folder',
        'find',
        'go:dashboard',
        'go:flashcards',
        'go:focus',
        'go:folders',
      ]);
      debugDefaultTargetPlatformOverride = null;
    });

    test('detached commands do nothing instead of crashing', () {
      final c = AppCommands()
        ..attach(newDeck: () {}, newFolder: () {}, find: () {}, go: (_) {})
        ..detach();
      c.newDeck();
      c.newFolder();
      c.find();
      c.go(NavItem.focus);
    });
  });

  group('search', () {
    Future<void> pumpDashboard(WidgetTester tester) async {
      final s = await _seedState(tester);
      await s.addFolder('Exams');
      await s.addFolder('Languages');
      tester.view.physicalSize = desktopWindow;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: const MaterialApp(home: _Shell()),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('filters decks by title, ignoring case and spaces', (
      tester,
    ) async {
      await pumpDashboard(tester);
      expect(find.text('Biology notes'), findsOneWidget);
      expect(find.text('Chemistry'), findsWidgets);

      await tester.enterText(find.byType(TextField).first, '  BIO ');
      await tester.pumpAndSettle();
      expect(find.text('Biology notes'), findsWidgets);
      expect(find.text('Chemistry'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'zzz');
      await tester.pumpAndSettle();
      expect(find.text('No decks match "zzz".'), findsOneWidget);
    });

    testWidgets('Escape clears the search and leaves the box', (tester) async {
      await pumpDashboard(tester);
      await tester.tap(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'chem');
      await tester.pumpAndSettle();
      expect(find.text('Biology notes'), findsNothing);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.text('Biology notes'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField).first).controller!.text,
        isEmpty,
      );
    });

    testWidgets(
      'an empty library still shows the create prompt, not "no match"',
      (tester) async {
        final s = await _seedState(tester, decks: const []);
        tester.view.physicalSize = desktopWindow;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: s,
            child: const MaterialApp(home: _Shell()),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(find.byType(TextField).first, 'abc');
        await tester.pumpAndSettle();
        expect(find.text('Create your first deck'), findsOneWidget);
      },
    );
  });

  group('review keys', () {});
}

/// The real shell, so the dashboard and its search box are on screen.
typedef _Shell = HomeShell;
