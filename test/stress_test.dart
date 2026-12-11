import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/analytics_page.dart';
import 'package:nauwoo/ui/dashboard_screen.dart';
import 'package:nauwoo/ui/flashcards_page.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/study_screen.dart';
import 'package:provider/provider.dart';

const _longTitle =
    'Introduction to Advanced Organic Chemistry: Reaction Mechanisms, Stereochemistry and Spectroscopy for Second-Year Students';

Future<(AppState, String)> _bigState(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  late String id;
  await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote(_longTitle, '');
    id = m.id;
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (var i = 0; i < 500; i++) {
      await s.addCard(
        id,
        'Question number $i about a rather long topic that goes on and on to see how wrapping behaves?',
        'Answer $i with a long explanation that also wraps over several lines in narrow layouts.',
      );
    }
    for (var d = 0; d < 25; d++) {
      await s.addTextNote('Deck $d $_longTitle', '');
    }
    await Future<void>.delayed(const Duration(milliseconds: 60));
  });
  return (s, id);
}

Future<void> _pump(
  WidgetTester tester,
  AppState s,
  Widget page,
  Size size,
) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(home: Scaffold(body: page)),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  for (final size in const [Size(390, 844), Size(1200, 900)]) {
    group('${size.width.toInt()}pt wide, 500 cards, long titles', () {
      testWidgets('library and flashcards pages lay out', (tester) async {
        final (s, _) = await _bigState(tester);
        await _pump(tester, s, const DashboardScreen(), size);
        expect(tester.takeException(), isNull);
        await _pump(tester, s, const FlashcardsPage(), size);
        expect(tester.takeException(), isNull);
      });

      testWidgets('deck page tabs lay out', (tester) async {
        final (s, id) = await _bigState(tester);
        for (final tab in DeckTab.values) {
          await _pump(
            tester,
            s,
            MaterialDetailScreen(materialId: id, initialTab: tab),
            size,
          );
          expect(tester.takeException(), isNull, reason: tab.name);
        }
      });

      testWidgets('study and analytics lay out', (tester) async {
        final (s, id) = await _bigState(tester);
        await _pump(tester, s, StudyScreen(materialId: id), size);
        expect(tester.takeException(), isNull);
        await _pump(tester, s, const AnalyticsPage(), size);
        expect(tester.takeException(), isNull);
      });
    });
  }
}
