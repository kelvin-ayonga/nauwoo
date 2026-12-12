import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/card_editor_screen.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/nav_menu.dart';
import 'package:provider/provider.dart';

const phone = Size(390, 844);
const tablet = Size(1000, 1300);

Future<(AppState, String)> _seed(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote(
      'Bio',
      'The mitochondria produces energy for the cell. Ribosomes assemble proteins from amino acids.',
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _pump(
  WidgetTester tester,
  AppState s,
  Widget home,
  Size size,
) async {
  tester.view.physicalSize = size;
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

/// The white Library card that contains the deck title.

void main() {
  group('Library', () {
    testWidgets(
      'Create deck: floating button on phones, sidebar button on tablets',
      (tester) async {
        final (s, _) = await _seed(tester);
        await _pump(tester, s, const HomeShell(), phone);
        expect(find.byType(FloatingActionButton), findsOneWidget);
        expect(tester.getRect(find.byType(FloatingActionButton)).right, 374);

        await _pump(tester, s, const HomeShell(), const Size(1200, 1300));
        expect(find.byType(FloatingActionButton), findsNothing);
        expect(find.text('Create deck from notes'), findsOneWidget);
      },
    );
  });

  group('Deck screen', () {
    testWidgets('tiles do not overflow with a large system font', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      tester.platformDispatcher.textScaleFactorTestValue = 1.8;
      addTearDown(tester.platformDispatcher.clearAllTestValues);
      await _pump(tester, s, MaterialDetailScreen(materialId: id), phone);
      expect(tester.takeException(), isNull);
    });
  });

  group('Study screen', () {});

  group('Editor', () {
    testWidgets('form width: 358 on phone (16dp margins), 640 on tablet', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await _pump(tester, s, CardEditorScreen(materialId: id), phone);
      expect(tester.getSize(find.byType(SegmentedButton<CardType>)).width, 358);

      await _pump(tester, s, CardEditorScreen(materialId: id), tablet);
      expect(tester.getSize(find.byType(SegmentedButton<CardType>)).width, 640);
    });
  });

  group('Focus', () {
    testWidgets('timer ring is larger on a tablet, unchanged on a phone', (
      tester,
    ) async {
      final (s, _) = await _seed(tester);
      await _pump(
        tester,
        s,
        const HomeShell(initialItem: NavItem.focus),
        phone,
      );
      expect(tester.getSize(find.byType(CircularProgressIndicator)).width, 240);

      await _pump(
        tester,
        s,
        const HomeShell(initialItem: NavItem.focus),
        tablet,
      );
      expect(tester.getSize(find.byType(CircularProgressIndicator)).width, 340);
    });
  });
}
