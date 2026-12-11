import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/ui/nav_menu.dart';

const phone = Size(390, 844);
const tablet = Size(1000, 1300);

Future<void> _pumpApp(WidgetTester tester, Size size) async {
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

Finder _menu(String label) =>
    find.descendant(of: find.byType(NavMenu), matching: find.text(label));

/// Scrolls the (scrollable) menu to [label] and taps it.
Future<void> _tapMenu(WidgetTester tester, String label) async {
  await tester.ensureVisible(_menu(label));
  await tester.pumpAndSettle();
  await tester.tap(_menu(label));
  await tester.pumpAndSettle();
}

Future<void> _openDrawer(WidgetTester tester) async {
  await tester.tap(find.byTooltip('Open navigation menu'));
  await tester.pumpAndSettle();
}

void main() {
  group('phone: drawer', () {
    testWidgets('opens the dashboard by default with a menu button', (
      tester,
    ) async {
      await _pumpApp(tester, phone);
      expect(find.text('Create your first deck'), findsOneWidget);
      expect(find.byType(NauwooWordmark), findsOneWidget);
      expect(find.text('Learning'), findsNothing, reason: 'menu is closed');
    });

    testWidgets('Create deck in the drawer closes it and opens the sheet', (
      tester,
    ) async {
      await _pumpApp(tester, phone);
      await _openDrawer(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Drawer),
          matching: find.text('Create deck'),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
      expect(find.text('Learning'), findsNothing);
    });

    testWidgets('unbuilt items say so and close the drawer', (tester) async {
      await _pumpApp(tester, phone);
      for (final name in ['Help & feedback', 'Record audio']) {
        await _openDrawer(tester);
        await _tapMenu(tester, name);
        expect(find.text('$name is coming soon.'), findsOneWidget);
        expect(find.text('Learning'), findsNothing);
      }
      await _openDrawer(tester);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Preferences for this device.'), findsOneWidget);
      expect(find.text('Learning'), findsNothing, reason: 'drawer closed');
    });

    testWidgets('floating Create deck button is shown on phones', (
      tester,
    ) async {
      await _pumpApp(tester, phone);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
    });
  });

  group('tablet: rail', () {
    testWidgets(
      'the rail is always visible and there is no hamburger or floating button',
      (tester) async {
        await _pumpApp(tester, tablet);
        for (final label in [
          'Library',
          'Cards',
          'Quizzes',
          'Audio',
          'Folders',
          'Insights',
        ]) {
          expect(find.text(label), findsWidgets, reason: label);
        }
        expect(find.byTooltip('Open navigation menu'), findsNothing);
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.text('Create deck from notes'), findsOneWidget);
      },
    );

    testWidgets('Create deck from notes opens the sheet', (tester) async {
      await _pumpApp(tester, tablet);
      await tester.tap(find.text('Create deck from notes'));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
    });

    testWidgets('a narrow tablet window falls back to the drawer', (
      tester,
    ) async {
      await _pumpApp(tester, const Size(744, 1133));
      expect(find.byTooltip('Open navigation menu'), findsOneWidget);
      expect(find.text('Learning'), findsNothing);
    });
  });
}
