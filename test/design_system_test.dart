import 'dart:math' as math;

import 'nav_helpers.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/core/appearance.dart';
import 'package:nauwoo/core/dark_mode.dart';
import 'package:nauwoo/core/theme.dart';
import 'package:nauwoo/theme/app_color_scheme.dart';
import 'package:nauwoo/theme/app_theme.dart';
import 'package:nauwoo/core/tokens.dart';
import 'package:nauwoo/data/prefs.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/ui/common.dart';
import 'package:nauwoo/ui/app_navigation.dart';
import 'package:nauwoo/ui/settings_page.dart';

double _luminance(Color c) {
  double ch(double v) =>
      v <= 0.03928 ? v / 12.92 : math.pow((v + 0.055) / 1.055, 2.4).toDouble();
  return 0.2126 * ch(c.r) + 0.7152 * ch(c.g) + 0.0722 * ch(c.b);
}

double contrast(Color a, Color b) {
  final l1 = _luminance(a), l2 = _luminance(b);
  return (math.max(l1, l2) + 0.05) / (math.min(l1, l2) + 0.05);
}

Future<MemoryPrefs> _pumpApp(
  WidgetTester tester, {
  Size size = const Size(1440, 900),
  MemoryPrefs? prefs,
}) async {
  final p = prefs ?? MemoryPrefs();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  addTearDown(() {
    darkMode.value = false;
    compactDensity.value = false;
    textScale.value = 1;
  });
  await tester.pumpWidget(
    NauwooApp(
      store: MemoryStore(),
      ai: MockAiService(delay: Duration.zero),
      prefs: p,
    ),
  );
  await tester.pumpAndSettle();
  return p;
}

Future<void> _ctrl(WidgetTester tester, LogicalKeyboardKey key) async {
  await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await tester.sendKeyEvent(key);
  await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await tester.pumpAndSettle();
}

void main() {
  group('tokens', () {
    test('spacing sits on the Material 3 4dp grid', () {
      for (final v in [
        Space.xs,
        Space.sm,
        Space.compact,
        Space.md,
        Space.lg,
        Space.xl,
        Space.xxl,
      ]) {
        expect(v % 4, 0, reason: '$v');
      }
    });

    test('corners use only the seven Material 3 levels', () {
      final levels = [0.0, 4.0, 8.0, 12.0, 16.0, 28.0, 999.0];
      for (final v in [
        Radii.xs,
        Radii.sm,
        Radii.md,
        Radii.lg,
        Radii.card,
        Radii.xl,
        Radii.pill,
        Radii.sheet,
      ]) {
        expect(levels, contains(v));
      }
    });

    testWidgets('the theme carries the 15 Material 3 type roles', (
      tester,
    ) async {
      final t = AppTheme.light().textTheme;
      final spec = <TextStyle?, (double, double)>{
        t.displayLarge: (57, 64),
        t.displayMedium: (45, 52),
        t.displaySmall: (36, 44),
        t.headlineLarge: (32, 40),
        t.headlineMedium: (28, 36),
        t.headlineSmall: (24, 32),
        t.titleLarge: (22, 28),
        t.titleMedium: (16, 24),
        t.titleSmall: (14, 20),
        t.bodyLarge: (16, 24),
        t.bodyMedium: (14, 20),
        t.bodySmall: (12, 16),
        t.labelLarge: (14, 20),
        t.labelMedium: (12, 16),
        t.labelSmall: (11, 16),
      };
      spec.forEach((style, v) {
        expect(style!.fontSize, v.$1);
        expect(style.height! * style.fontSize!, closeTo(v.$2, 0.01));
      });
    });

    for (final (name, c, s) in [
      ('light', AppColorScheme.light, StatusColors.light),
      ('dark', AppColorScheme.dark, StatusColors.dark),
    ]) {
      test('$name: every on-colour meets WCAG AA (4.5:1) on its container', () {
        final pairs = <String, (Color, Color)>{
          'onSurface/surface': (c.onSurface, c.surface),
          'onSurface/surfaceContainerLowest': (
            c.onSurface,
            c.surfaceContainerLowest,
          ),
          'onSurface/surfaceContainer': (c.onSurface, c.surfaceContainer),
          'onSurface/surfaceContainerHighest': (
            c.onSurface,
            c.surfaceContainerHighest,
          ),
          'onSurfaceVariant/surface': (c.onSurfaceVariant, c.surface),
          'onSurfaceVariant/surfaceContainer': (
            c.onSurfaceVariant,
            c.surfaceContainer,
          ),
          'onPrimary/primary': (c.onPrimary, c.primary),
          'onPrimaryContainer/primaryContainer': (
            c.onPrimaryContainer,
            c.primaryContainer,
          ),
          'onSecondaryContainer/secondaryContainer': (
            c.onSecondaryContainer,
            c.secondaryContainer,
          ),
          'onError/error': (c.onError, c.error),
          'error/surface': (c.error, c.surface),
          'primary/surface': (c.primary, c.surface),
          'inverseOnSurface/inverseSurface': (
            c.onInverseSurface,
            c.inverseSurface,
          ),
          'success/surface': (s.success, c.surface),
          'warning/surface': (s.warning, c.surface),
          'info/surface': (s.info, c.surface),
          'onSuccessContainer/successContainer': (
            s.onSuccessContainer,
            s.successContainer,
          ),
          'onWarningContainer/warningContainer': (
            s.onWarningContainer,
            s.warningContainer,
          ),
          'onInfoContainer/infoContainer': (s.onInfoContainer, s.infoContainer),
        };
        pairs.forEach((label, p) {
          expect(
            contrast(p.$1, p.$2),
            greaterThanOrEqualTo(4.5),
            reason: '$name $label',
          );
        });
      });

      test('$name: outlines and indicators meet 3:1 against the surface', () {
        expect(contrast(c.outline, c.surface), greaterThanOrEqualTo(3.0));
        expect(contrast(c.primary, c.surface), greaterThanOrEqualTo(3.0));
      });
    }
  });

  group('desktop layout', () {
    testWidgets('has a top bar and a rail of destinations', (tester) async {
      await _pumpApp(tester);
      expect(find.byType(TopBar), findsOneWidget);
      expect(find.byType(NavRail), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(TopBar),
          matching: find.text('Library'),
        ),
        findsOneWidget,
      );
      for (final t in ['Library', 'Cards', 'Quizzes']) {
        expect(
          find.descendant(of: find.byType(NavRail), matching: find.text(t)),
          findsOneWidget,
          reason: t,
        );
      }
      // Audio, Folders and Insights are reached from the Library.
      for (final t in ['Audio', 'Folders', 'Insights']) {
        expect(
          find.descendant(of: find.byType(NavRail), matching: find.text(t)),
          findsNothing,
          reason: t,
        );
      }
      expect(find.byTooltip('Profile and settings'), findsOneWidget);
    });

    testWidgets('the top bar names the page you are on', (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.textContaining('Streak '));
      await tester.pumpAndSettle();
      expect(
        find.descendant(
          of: find.byType(TopBar),
          matching: find.text('Analytics'),
        ),
        findsOneWidget,
      );
    });

    testWidgets('search in the top bar opens the command palette', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(
        find.byWidgetPredicate(
          (w) =>
              w is IconButton &&
              (w.tooltip?.startsWith('Search everywhere') ?? false),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('palette-input')), findsOneWidget);
    });

    testWidgets('medium windows get a navigation rail', (tester) async {
      await _pumpApp(tester, size: const Size(700, 800));
      expect(find.byType(NavigationRail), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('phones get a bottom navigation bar, no rail', (tester) async {
      await _pumpApp(tester, size: const Size(390, 844));
      expect(find.byType(TopBar), findsNothing);
      expect(find.byType(NavRail), findsNothing);
      expect(find.byType(NavigationBar), findsOneWidget);
    });

    testWidgets('1440x900 and 4K both lay out without overflow', (
      tester,
    ) async {
      await _pumpApp(tester, size: const Size(1440, 900));
      expect(tester.takeException(), isNull);
      tester.view.physicalSize = const Size(3840, 2160);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });

    testWidgets('no dot on Cards when nothing is due', (tester) async {
      await _pumpApp(tester);
      expect(
        find.descendant(
          of: find.byType(NavRail),
          matching: find.byType(CircleAvatar),
        ),
        findsNothing,
      );
    });
  });

  group('density and text size', () {
    testWidgets('saved appearance is applied at start', (tester) async {
      final prefs = MemoryPrefs()
        ..['compact'] = true
        ..['textScale'] = 1.2
        ..['dark'] = true;
      await _pumpApp(tester, prefs: prefs);
      expect(compactDensity.value, isTrue);
      expect(textScale.value, 1.2);
      expect(darkMode.value, isTrue);
    });

    testWidgets('a saved text size outside the limits is pulled back in', (
      tester,
    ) async {
      await _pumpApp(tester, prefs: MemoryPrefs()..['textScale'] = 9);
      expect(textScale.value, maxTextScale);
    });

    testWidgets(
      'big text and compact density do not overflow the desktop layout',
      (tester) async {
        await _pumpApp(
          tester,
          prefs: MemoryPrefs()
            ..['textScale'] = 1.4
            ..['compact'] = true,
        );
        Future<void> rail(String page) async {
          await tester.tap(
            find.descendant(
              of: find.byType(NavRail),
              matching: find.text(page),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: page);
        }

        await rail('Cards');
        await rail('Quizzes');
        await rail('Library');
        // Audio is a tab of the Library; progress opens from the streak.
        await tester.tap(find.text('Audio').first);
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: 'Audio');
        final streak = find.textContaining('Streak ');
        if (streak.evaluate().isNotEmpty) {
          await tester.tap(streak);
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull, reason: 'Insights');
        }
      },
    );
  });

  group('settings', () {
    testWidgets(
      'the profile avatar, the sidebar gear and Ctrl+, all open Settings',
      (tester) async {
        await _pumpApp(tester);
        await tester.tap(find.byTooltip('Profile and settings'));
        await tester.pumpAndSettle();
        expect(find.text('General'), findsOneWidget);
        await openLibraryView(tester, 'All decks');
        await tester.tap(
          find.descendant(
            of: find.byType(NavRail),
            matching: find.byIcon(Icons.settings_outlined),
          ),
        );
        await tester.pumpAndSettle();
        // The rail's Settings icon opens its sections; General is showing.
        await tester.tap(find.widgetWithText(MenuItemButton, 'General'));
        await tester.pumpAndSettle();
        expect(find.text('General'), findsOneWidget);
        await openLibraryView(tester, 'All decks');
        await _ctrl(tester, LogicalKeyboardKey.comma);
        expect(find.text('General'), findsOneWidget);
      },
    );

    testWidgets('the drawer lists the sections and the page drops its tabs', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      expect(find.byType(TabBar), findsNothing);
      await tester.tap(find.byTooltip('Main menu'));
      await tester.pumpAndSettle();
      for (final v in ['General', 'AI models', 'Prompts']) {
        expect(find.byKey(ValueKey('nav-settings-$v')), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('nav-settings-Prompts')));
      await tester.pumpAndSettle();
      expect(find.text('Study notes'), findsWidgets);
      expect(find.text('SETTINGS'), findsOneWidget);
    });

    testWidgets('theme, density and text size can be changed there', (
      tester,
    ) async {
      final prefs = await _pumpApp(tester);
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Dark'));
      await tester.pumpAndSettle();
      expect(darkMode.value, isTrue);
      expect(prefs['dark'], true);
      await tester.tap(find.text('Light'));
      await tester.pumpAndSettle();
      expect(darkMode.value, isFalse);

      await tester.tap(find.text('Compact').last);
      await tester.pumpAndSettle();
      expect(compactDensity.value, isTrue);

      await tester.drag(
        find.byKey(const ValueKey('text-size')),
        const Offset(400, 0),
      );
      await tester.pumpAndSettle();
      expect(textScale.value, greaterThan(1));
      await tester.tap(
        find.descendant(
          of: find.byType(SettingsPage),
          matching: find.byTooltip('Reset text size'),
        ),
      );
      await tester.pumpAndSettle();
      expect(textScale.value, 1);
    });

    testWidgets('Socratic guidance can be switched there', (tester) async {
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('list-detail-studying')));
      await tester.pumpAndSettle();
      final sw = find.byType(Switch);
      expect(tester.widget<Switch>(sw).value, isTrue);
      await tester.tap(sw);
      await tester.pumpAndSettle();
      expect(tester.widget<Switch>(sw).value, isFalse);
    });

    testWidgets('lists the keyboard shortcuts with this platform\'s modifier', (
      tester,
    ) async {
      await _pumpApp(tester);
      await tester.tap(find.byTooltip('Profile and settings'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('list-detail-shortcuts')));
      await tester.pumpAndSettle();
      expect(find.text('Keyboard shortcuts'), findsWidgets);
      expect(find.text('Search and commands'), findsOneWidget);
      expect(find.text('Ctrl'), findsWidgets);
    });

    testWidgets('Ctrl+/ opens the shortcut sheet from anywhere', (
      tester,
    ) async {
      await _pumpApp(tester);
      await _ctrl(tester, LogicalKeyboardKey.slash);
      expect(find.text('Keyboard shortcuts'), findsWidgets);
      expect(find.text('Taking a quiz'), findsOneWidget);
      expect(
        find.text('Rate Unfamiliar, Learning, Familiar, Mastered'),
        findsOneWidget,
      );
      await tester.tap(find.byTooltip('Close'));
      await tester.pumpAndSettle();
      expect(find.text('Keyboard shortcuts'), findsNothing);
    });

    testWidgets('the palette lists Settings', (tester) async {
      await _pumpApp(tester);
      await _ctrl(tester, LogicalKeyboardKey.keyK);
      await tester.enterText(
        find.byKey(const ValueKey('palette-input')),
        'sett',
      );
      await tester.pump();
      await tester.testTextInput.receiveAction(TextInputAction.go);
      await tester.pumpAndSettle();
      expect(find.text('General'), findsOneWidget);
    });
  });

  group('shared pieces', () {
    testWidgets('a skeleton animates and says nothing to screen readers', (
      tester,
    ) async {
      await tester.pumpWidget(
        const MaterialApp(home: Scaffold(body: SkeletonLines(lines: 3))),
      );
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(Skeleton), findsNWidgets(3));
      expect(find.bySemanticsLabel('Loading'), findsOneWidget);
    });

    testWidgets('a tappable card takes keyboard focus', (tester) async {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SoftCard(onTap: () {}, child: const Text('x')),
          ),
        ),
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.tab);
      await tester.pumpAndSettle();
      final focused = FocusManager.instance.primaryFocus!.context!;
      expect(focused.findAncestorWidgetOfExactType<SoftCard>(), isNotNull);
    });
  });
}
