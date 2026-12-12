import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/ui/app_navigation.dart';
import 'package:nauwoo/ui/nav_menu.dart';

const phone = Size(390, 844);
const tablet = Size(1200, 1300);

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

void main() {
  group('phone: bottom navigation', () {
    testWidgets('opens the Library with a bottom navigation bar', (
      tester,
    ) async {
      await _pumpApp(tester, phone);
      expect(find.text('Create your first deck'), findsOneWidget);
      expect(find.byType(NauwooWordmark), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(Drawer), findsNothing);
      for (final label in [
        'Library',
        'Cards',
        'Quizzes',
        'Focus',
        'Analytics',
      ]) {
        expect(
          find.descendant(
            of: find.byType(NavigationBar),
            matching: find.text(label),
          ),
          findsOneWidget,
          reason: label,
        );
      }
    });

    testWidgets('choosing a destination changes the page', (tester) async {
      await _pumpApp(tester, phone);
      await tester.tap(
        find.descendant(
          of: find.byType(NavigationBar),
          matching: find.text('Quizzes'),
        ),
      );
      await tester.pumpAndSettle();
      expect(
        tester.widget<NavigationBar>(find.byType(NavigationBar)).selectedIndex,
        2,
      );
    });

    testWidgets('the settings action in the app bar opens Settings', (
      tester,
    ) async {
      await _pumpApp(tester, phone);
      await tester.tap(find.byTooltip('Settings'));
      await tester.pumpAndSettle();
      expect(find.text('Preferences for this device.'), findsOneWidget);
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

  group('medium and expanded windows', () {
    testWidgets('a tablet shows a rail or a drawer, never a hamburger', (
      tester,
    ) async {
      await _pumpApp(tester, tablet);
      expect(find.byType(NavRail), findsOneWidget);
      for (final label in ['Library', 'Cards', 'Quizzes']) {
        expect(find.text(label), findsWidgets, reason: label);
      }
      expect(find.byTooltip('Open navigation menu'), findsNothing);
      expect(find.byType(FloatingActionButton), findsNothing);
      expect(find.text('Create deck from notes'), findsOneWidget);
    });

    testWidgets('Create deck from notes opens the sheet', (tester) async {
      await _pumpApp(tester, tablet);
      await tester.tap(find.text('Create deck from notes'));
      await tester.pumpAndSettle();
      expect(find.text('Text note'), findsOneWidget);
    });

    testWidgets('600 to 839dp gets a navigation rail', (tester) async {
      await _pumpApp(tester, const Size(744, 1133));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationDrawer), findsNothing);
      expect(find.byType(NavigationBar), findsNothing);
    });

    testWidgets('starts collapsed; the menu button opens the drawer', (
      tester,
    ) async {
      await _pumpApp(tester, const Size(1000, 800));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(find.byType(NavigationDrawer), findsNothing);
      await tester.tap(find.byTooltip('Main menu'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationDrawer), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
      await tester.tap(find.byTooltip('Main menu'));
      await tester.pumpAndSettle();
      expect(find.byType(NavigationRail), findsOneWidget);
    });

    testWidgets('under 600dp gets a bottom navigation bar', (tester) async {
      await _pumpApp(tester, const Size(599, 900));
      expect(find.byType(NavigationBar), findsOneWidget);
      expect(find.byType(NavigationRail), findsNothing);
    });
  });
}
