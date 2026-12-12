import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/sample.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:provider/provider.dart';

/// Every custom tap target (an InkWell or InkResponse with a handler) is at
/// least 48dp in both directions, so touch and pointer users can hit it.
List<String> _small(WidgetTester tester) {
  final found = <String>{};
  for (final e in find.byWidgetPredicate((w) => w is InkResponse).evaluate()) {
    final w = e.widget as InkResponse;
    if (w.onTap == null && w.onDoubleTap == null) continue;
    // Material controls pad their own hit area to 48dp (tapTargetSize).
    var material = false;
    e.visitAncestorElements((a) {
      final aw = a.widget;
      if (aw is ButtonStyleButton ||
          aw is IconButton ||
          aw is RawChip ||
          aw is SegmentedButton ||
          aw is NavigationDrawerDestination ||
          aw is ListTile ||
          aw is PopupMenuButton ||
          aw is PopupMenuItem ||
          aw is Switch ||
          aw is Checkbox ||
          aw is Radio) {
        material = true;
        return false;
      }
      return true;
    });
    if (material) continue;
    final box = e.renderObject as RenderBox?;
    if (box == null || !box.hasSize || !box.attached) continue;
    // Skip what is not on screen (offstage tabs).
    if (find.byWidget(w).hitTestable().evaluate().isEmpty) continue;
    final s = box.size;
    if (s.height < 47.5 || s.width < 47.5) {
      final key = w.key == null ? '' : ' ${w.key}';
      found.add(
        '${s.width.toStringAsFixed(0)}x${s.height.toStringAsFixed(0)}$key',
      );
    }
  }
  return found.toList();
}

void main() {
  for (final size in const [Size(390, 844), Size(744, 1133), Size(1200, 900)]) {
    testWidgets('tap targets are 48dp at ${size.width.toInt()}dp', (
      tester,
    ) async {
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
      final s = tester
          .element(find.byType(HomeShell, skipOffstage: false))
          .read<AppState>();
      await tester.runAsync(() async {
        await s.addTextNote(sampleDeckTitle, sampleDeckText);
        await Future<void>.delayed(const Duration(milliseconds: 60));
      });
      await tester.pumpAndSettle();
      final problems = <String>[];
      for (final label in [
        'Library',
        'Cards',
        'Quizzes',
        'Focus',
        'Analytics',
      ]) {
        final target = find.descendant(
          of: find.byWidgetPredicate(
            (w) =>
                w is NavigationBar ||
                w is NavigationRail ||
                w is NavigationDrawer,
          ),
          matching: find.text(label),
        );
        if (target.evaluate().isEmpty) continue;
        await tester.tap(target.first);
        await tester.pumpAndSettle();
        problems.addAll(_small(tester).map((p) => '$label: $p'));
      }
      // The deck page and each of its tabs.
      await tester.tap(
        find
            .descendant(
              of: find.byWidgetPredicate(
                (w) =>
                    w is NavigationBar ||
                    w is NavigationRail ||
                    w is NavigationDrawer,
              ),
              matching: find.text('Library'),
            )
            .first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(sampleDeckTitle).first);
      await tester.pumpAndSettle();
      if (find.text('Open deck').evaluate().isNotEmpty) {
        await tester.tap(find.text('Open deck').first);
        await tester.pumpAndSettle();
      }
      expect(find.byWidgetPredicate((w) => w is InkResponse), findsWidgets);
      for (final tab in [
        'Notes',
        'Flashcards',
        'Quiz',
        'AI Tutor',
        'Podcast',
        'Analytics',
      ]) {
        final f = find.text(tab).hitTestable();
        if (f.evaluate().isEmpty) continue;
        await tester.tap(f.last);
        await tester.pumpAndSettle();
        problems.addAll(_small(tester).map((p) => 'deck $tab: $p'));
      }
      expect(problems, isEmpty);
    });
  }
}
