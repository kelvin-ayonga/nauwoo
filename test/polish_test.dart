import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/core/dark_mode.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/domain/sample.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/app_navigation.dart';
import 'package:nauwoo/ui/study_screen.dart';
import 'package:provider/provider.dart';

const _wide = Size(1200, 900);

Future<void> _pumpApp(
  WidgetTester tester, {
  Store? store,
  Prefs? prefs,
  Size size = _wide,
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    NauwooApp(
      store: store ?? MemoryStore(),
      ai: MockAiService(delay: Duration.zero),
      prefs: prefs,
    ),
  );
  await tester.pumpAndSettle();
}

AppState _state(WidgetTester tester) => tester
    .element(find.byType(HomeShell, skipOffstage: false))
    .read<AppState>();

Future<void> _ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  group('first run', () {
    testWidgets('the empty library offers a sample deck that opens its page', (
      tester,
    ) async {
      await _pumpApp(tester);
      expect(find.text('Create your first deck'), findsOneWidget);
      expect(find.text('Add notes'), findsOneWidget);
      expect(find.text('1. Add'), findsOneWidget);
      await tester.tap(find.text('Try a sample deck'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
      final s = _state(tester);
      expect(s.materials.single.title, sampleDeckTitle);
      expect(
        s.cards.where((c) => c.type == CardType.cloze),
        isNotEmpty,
        reason: 'the inline cloze in the sample became cards',
      );
    });

    testWidgets('a finished deck announces itself', (tester) async {
      await _pumpApp(tester);
      final s = _state(tester);
      await tester.runAsync(() async {
        await s.addTextNote(
          'Plants',
          'Plants make food from light. Roots take in water.',
        );
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.textContaining('"Plants" is ready'), findsOneWidget);
    });
  });

  group('remembered state', () {
    testWidgets('opens on the last page', (tester) async {
      await _pumpApp(tester, prefs: MemoryPrefs()..['page'] = 'analytics');
      expect(find.text('A clearer view of your learning.'), findsOneWidget);
    });

    testWidgets('opens with the library list folded away if it was left so', (
      tester,
    ) async {
      await _pumpApp(tester, prefs: MemoryPrefs()..['listPane'] = false);
      expect(find.text('All decks'), findsNothing);
      expect(find.byTooltip('Show the list'), findsOneWidget);
    });

    testWidgets('page and sidebar changes are written down', (tester) async {
      final prefs = MemoryPrefs();
      await _pumpApp(tester, prefs: prefs);
      await tester.tap(
        find.descendant(
          of: find.byType(NavRail),
          matching: find.text('Quizzes'),
        ),
      );
      await tester.pumpAndSettle();
      expect(prefs['page'], 'quizzes');
      await tester.tap(
        find.descendant(
          of: find.byType(NavRail),
          matching: find.text('Library'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Hide the list'));
      await tester.pumpAndSettle();
      expect(prefs['listPane'], false);
    });

    test('FilePrefs saves to disk and loads back', () async {
      final dir = await Directory.systemTemp.createTemp('prefs');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/p.json');
      final a = FilePrefs(file);
      a['page'] = 'quizzes';
      await Future<void>.delayed(const Duration(milliseconds: 100));
      final b = FilePrefs(file);
      await b.load();
      expect(b['page'], 'quizzes');
      final missing = FilePrefs(File('${dir.path}/none.json'));
      await missing.load();
      expect(missing['page'], isNull);
    });
  });

  group('quick switcher', () {
    testWidgets('Ctrl+K opens it; typing and Enter jump to a page', (
      tester,
    ) async {
      await _pumpApp(tester);
      await _ctrl(tester, LogicalKeyboardKey.keyK);
      expect(find.byKey(const ValueKey('palette-input')), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('palette-input')),
        'anal',
      );
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('palette-input')), findsNothing);
      expect(find.text('A clearer view of your learning.'), findsOneWidget);
    });

    testWidgets(
      'it finds decks by name and opens them; arrows move the choice',
      (tester) async {
        await _pumpApp(tester);
        final s = _state(tester);
        await tester.runAsync(() async {
          await s.addTextNote('Botany', '');
          await s.addTextNote('Biology', '');
          await Future<void>.delayed(const Duration(milliseconds: 60));
        });
        await tester.pump();
        await tester.tap(
          find.byWidgetPredicate(
            (w) =>
                w is IconButton &&
                (w.tooltip?.startsWith('Search everywhere') ?? false),
          ),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('palette-input')),
          'bo',
        );
        await tester.pump();
        // The library list behind the palette has rows too: look in the palette.
        final palette = find.ancestor(
          of: find.byKey(const ValueKey('palette-input')),
          matching: find.byType(Dialog),
        );
        Finder row(String t) => find.descendant(
          of: palette,
          matching: find.widgetWithText(ListTile, t),
        );
        expect(row('Botany'), findsOneWidget);
        expect(row('Biology'), findsNothing);
        await tester.tap(row('Botany'));
        await tester.pumpAndSettle();
        expect(find.byType(MaterialDetailScreen), findsOneWidget);
      },
    );

    testWidgets('no match says so; Escape closes', (tester) async {
      await _pumpApp(tester);
      await _ctrl(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
        find.byKey(const ValueKey('palette-input')),
        'zzzz',
      );
      await tester.pump();
      expect(find.text('Nothing matches that.'), findsOneWidget);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('palette-input')), findsNothing);
    });

    testWidgets('phones get a search button in the top bar', (tester) async {
      await _pumpApp(tester, size: const Size(390, 844));
      await tester.tap(find.byTooltip('Search'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('palette-input')), findsOneWidget);
    });
  });

  group('study session', () {
    testWidgets(
      'progress fills as cards are rated, and the summary says how it went',
      (tester) async {
        tester.view.physicalSize = _wide;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final s = AppState(
          store: MemoryStore(),
          ai: MockAiService(delay: Duration.zero),
        );
        await tester.runAsync(() async {
          await s.init();
          final m = await s.addTextNote('Geo', '');
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await s.addCard(m.id, 'Q1?', 'A1');
          await s.addCard(m.id, 'Q2?', 'A2');
          await s.setSocratic(false);
        });
        await tester.pumpWidget(
          ChangeNotifierProvider.value(
            value: s,
            child: const MaterialApp(home: StudyScreen()),
          ),
        );
        await tester.pumpAndSettle();
        double progress() => tester
            .widget<LinearProgressIndicator>(
              find.byKey(const ValueKey('study-progress')),
            )
            .value!;
        expect(progress(), 0);
        expect(find.textContaining('2 LEFT'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit4);
        await tester.pumpAndSettle();
        expect(progress(), 0.5);
        expect(find.textContaining('LAST CARD'), findsOneWidget);

        await tester.sendKeyEvent(LogicalKeyboardKey.space);
        await tester.pumpAndSettle();
        await tester.sendKeyEvent(LogicalKeyboardKey.digit3);
        await tester.pumpAndSettle();
        expect(find.text('Session complete'), findsOneWidget);
        expect(find.text('Mastered'), findsOneWidget);
        expect(find.text('Familiar'), findsOneWidget);
        expect(find.textContaining('1-day streak'), findsOneWidget);
        expect(find.textContaining('next review in'), findsOneWidget);
      },
    );
  });

  group('dark mode', () {
    tearDown(() => darkMode.value = false);

    testWidgets('the menu item switches mode and remembers it', (tester) async {
      final prefs = MemoryPrefs();
      await _pumpApp(tester, prefs: prefs);
      expect(darkMode.value, isFalse);
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(darkMode.value, isTrue);
      expect(prefs['dark'], true);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.dark,
      );
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(darkMode.value, isFalse);
      expect(prefs['dark'], false);
    });

    testWidgets('starts dark when it was left dark', (tester) async {
      await _pumpApp(tester, prefs: MemoryPrefs()..['dark'] = true);
      expect(darkMode.value, isTrue);
      expect(
        Theme.of(tester.element(find.byType(Scaffold).first)).brightness,
        Brightness.dark,
      );
    });
  });
}
