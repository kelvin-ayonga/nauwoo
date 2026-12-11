import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/desktop_chrome.dart';
import 'package:provider/provider.dart';

Future<(AppState, String)> _seed(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote(
      'Bio',
      'Capital of France :: Paris\nCapital of Spain :: Madrid',
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _pump(WidgetTester tester, AppState s, Widget home) async {
  tester.view.physicalSize = const Size(1100, 1300);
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

Future<void> _rightClick(WidgetTester tester, Finder f) async {
  await tester.tap(f, buttons: kSecondaryButton);
  await tester.pumpAndSettle();
}

void main() {
  group('deck tile', () {
    testWidgets('right-click lists the deck actions', (tester) async {
      final (s, _) = await _seed(tester);
      await _pump(tester, s, const HomeShell());
      await _rightClick(tester, find.text('Bio').first);
      for (final l in [
        'Open',
        'Study 2 due cards',
        'Add to folder…',
        'Delete deck',
      ]) {
        expect(find.text(l), findsOneWidget, reason: l);
      }
    });

    testWidgets('long-press opens the same menu (touch parity)', (
      tester,
    ) async {
      final (s, _) = await _seed(tester);
      await _pump(tester, s, const HomeShell());
      await tester.longPress(find.text('Bio').first);
      await tester.pumpAndSettle();
      expect(find.text('Delete deck'), findsOneWidget);
    });

    testWidgets('Add to folder opens the folder sheet', (tester) async {
      final (s, _) = await _seed(tester);
      await s.addFolder('Exams');
      await _pump(tester, s, const HomeShell());
      await _rightClick(tester, find.text('Bio').first);
      await tester.tap(find.text('Add to folder…'));
      await tester.pumpAndSettle();
      expect(find.widgetWithText(CheckboxListTile, 'Exams'), findsOneWidget);
    });

    testWidgets('Delete deck removes it at once; Undo puts it back', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await _pump(tester, s, const HomeShell());

      await _rightClick(tester, find.text('Bio').first);
      await tester.tap(find.text('Delete deck'));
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
      expect(s.cards, isEmpty);
      expect(find.text('Create your first deck'), findsOneWidget);
      expect(find.text('Deleted "Bio"'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.materialById(id), isNotNull);
      expect(s.cards, isNotEmpty);
      expect(find.text('Bio').first, findsOneWidget);
    });

    testWidgets('dismissing the menu does nothing', (tester) async {
      final (s, id) = await _seed(tester);
      await _pump(tester, s, const HomeShell());
      await _rightClick(tester, find.text('Bio').first);
      await tester.tapAt(const Offset(5, 5));
      await tester.pumpAndSettle();
      expect(find.text('Delete deck'), findsNothing);
      expect(s.materialById(id), isNotNull);
    });

    testWidgets('a deck still being generated can only be deleted', (
      tester,
    ) async {
      final (s, _) = await _seed(tester);
      s.materials.insert(
        0,
        StudyMaterial(
          id: 'busy',
          title: 'Busy deck',
          kind: MaterialKind.textNote,
          createdAt: DateTime(2026),
          status: MaterialStatus.processing,
        ),
      );
      tester.view.physicalSize = const Size(1100, 1300);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: const MaterialApp(home: HomeShell()),
        ),
      );
      // The spinner never settles, so advance time by hand.
      await tester.pump(const Duration(milliseconds: 300));
      await tester.tap(find.text('Busy deck').first, buttons: kSecondaryButton);
      await tester.pump(const Duration(milliseconds: 300));
      expect(find.text('Delete deck'), findsOneWidget);
      expect(find.text('Open'), findsNothing);
      expect(find.text('Add to folder…'), findsNothing);
    });
  });

  group('card tile', () {});

  group('folder tile', () {
    Future<void> openFolders(WidgetTester tester) async {
      await tester.tap(
        find.descendant(
          of: find.byType(NavRail),
          matching: find.text('Folders'),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('right-click Open shows the folder', (tester) async {
      final (s, _) = await _seed(tester);
      await s.addFolder('Exams');
      await _pump(tester, s, const HomeShell());
      await openFolders(tester);
      await _rightClick(tester, find.text('Exams').first);
      await tester.tap(find.text('Open'));
      await tester.pumpAndSettle();
      expect(find.text('This folder is empty'), findsWidgets);
    });
  });
}
