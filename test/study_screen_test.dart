import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/study_screen.dart';
import 'package:provider/provider.dart';

DateTime _now = DateTime(2026, 5, 1, 9);

Future<AppState> _state(
  WidgetTester tester, {
  List<(String, String)>? cards,
  bool socratic = false,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => _now,
  );
  await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('Geo', '');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    for (final (q, a)
        in cards ?? const [('Q1?', 'A1'), ('Q2?', 'A2'), ('Q3?', 'A3')]) {
      await s.addCard(m.id, q, a);
    }
    await s.setSocratic(socratic);
  });
  return s;
}

Future<void> _pump(
  WidgetTester tester,
  AppState s, {
  String? materialId,
  String? folderId,
}) async {
  tester.view.physicalSize = const Size(1200, 900);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Scaffold(
          body: StudyScreen(
            materialId:
                materialId ?? (folderId == null ? s.materials.first.id : null),
            folderId: folderId,
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

/// The figure beside a level in the "This session" panel.
String _levelCount(WidgetTester tester, String level) {
  final row = find.byWidgetPredicate(
    (w) =>
        w is Row &&
        w.children.length == 4 &&
        w.children[2] is Expanded &&
        ((w.children[2] as Expanded).child is Text) &&
        ((w.children[2] as Expanded).child as Text).data == level,
  );
  return (tester.widget<Row>(row).children[3] as Text).data!;
}

Future<void> _key(WidgetTester tester, LogicalKeyboardKey k) async {
  await tester.sendKeyEvent(k);
  await tester.pumpAndSettle();
}

void main() {
  setUp(() => _now = DateTime(2026, 5, 1, 9));

  group('header', () {
    testWidgets('shows the mode and how many cards are at each level', (
      tester,
    ) async {
      final s = await _state(tester);
      await tester.runAsync(() => s.rate(s.cards[0], Rating.mastered));
      await _pump(tester, s);
      expect(find.textContaining('Due cards only'), findsOneWidget);
      expect(_levelCount(tester, 'Unfamiliar'), '2');
      expect(_levelCount(tester, 'Learning'), '0');
      expect(
        _levelCount(tester, 'Familiar'),
        '1',
        reason: 'a first Mastered rating is 4 days',
      );
      expect(_levelCount(tester, 'Mastered'), '0');
    });

    testWidgets('the mode chip switches between due cards and all cards', (
      tester,
    ) async {
      final s = await _state(tester);
      await tester.runAsync(
        () => s.rate(s.cards[0], Rating.mastered),
      ); // not due now
      await _pump(tester, s);
      expect(find.textContaining('CARD 01 / 02'), findsOneWidget);
      await tester.tap(find.textContaining('Due cards only'));
      await tester.pumpAndSettle();
      expect(find.textContaining('All cards'), findsOneWidget);
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
      await tester.tap(find.textContaining('All cards'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CARD 01 / 02'), findsOneWidget);
    });

    testWidgets('with nothing due it starts on all cards', (tester) async {
      final s = await _state(tester);
      await tester.runAsync(() async {
        for (final c in [...s.cards]) {
          await s.rate(c, Rating.mastered);
        }
      });
      await _pump(tester, s);
      expect(find.textContaining('All cards'), findsOneWidget);
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
    });

    testWidgets(
      'Socratic guidance can be turned on and off, and is remembered',
      (tester) async {
        final s = await _state(tester);
        await _pump(tester, s);
        FilterChip chip() => tester.widget<FilterChip>(
          find.widgetWithText(FilterChip, 'Socratic guidance'),
        );
        expect(chip().selected, isFalse);
        await tester.tap(find.text('Socratic guidance'));
        await tester.pumpAndSettle();
        expect(s.socratic, isTrue);
        expect(chip().selected, isTrue);
        await tester.tap(find.text('Socratic guidance'));
        await tester.pumpAndSettle();
        expect(s.socratic, isFalse);
      },
    );
  });

  group('flipping and rating (Socratic off)', () {
    testWidgets('click flips the card to its answer and back', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      expect(find.text('BASIC / QUESTION'), findsOneWidget);
      expect(find.text('Q1?'), findsOneWidget);
      expect(
        find.widgetWithText(OutlinedButton, 'Unfamiliar'),
        findsNothing,
        reason: 'no rating buttons before the answer',
      );
      await tester.tap(find.byKey(const ValueKey('study-card')));
      await tester.pumpAndSettle();
      expect(find.text('BASIC / ANSWER'), findsOneWidget);
      expect(find.text('A1'), findsOneWidget);
      expect(find.text('Q1?'), findsNothing);
      for (final r in Rating.values) {
        expect(find.widgetWithText(OutlinedButton, r.label), findsOneWidget);
      }
      await tester.tap(find.byKey(const ValueKey('study-card')));
      await tester.pumpAndSettle();
      expect(find.text('BASIC / QUESTION'), findsOneWidget);
    });

    testWidgets('each rating schedules the card as its level says', (
      tester,
    ) async {
      final s = await _state(
        tester,
        cards: [for (var i = 1; i <= 4; i++) ('Q$i?', 'A$i')],
      );
      await _pump(tester, s);
      final order = [...s.cards]..sort((a, b) => a.due.compareTo(b.due));
      for (final r in Rating.values) {
        await tester.tap(find.byKey(const ValueKey('study-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(OutlinedButton, r.label));
        await tester.pumpAndSettle();
      }
      final days = {for (final c in order) c.front: c.due.difference(_now)};
      expect(days['Q1?'], const Duration(minutes: 10));
      expect(days['Q2?'], const Duration(days: 1));
      expect(days['Q3?'], const Duration(days: 2));
      expect(days['Q4?'], const Duration(days: 4));
    });

    testWidgets(
      'unfamiliar brings the card back at the end; others leave the queue',
      (tester) async {
        final s = await _state(tester);
        await _pump(tester, s);
        await tester.tap(find.byKey(const ValueKey('study-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(OutlinedButton, 'Unfamiliar'));
        await tester.pumpAndSettle();
        expect(find.text('Q2?'), findsOneWidget);
        expect(
          find.textContaining('CARD 01 / 03'),
          findsOneWidget,
          reason: 'still three cards to go',
        );

        await tester.tap(find.byKey(const ValueKey('study-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(OutlinedButton, 'Familiar'));
        await tester.pumpAndSettle();
        expect(find.textContaining('CARD 01 / 02'), findsOneWidget);
      },
    );

    testWidgets('finishing shows a summary with the number reviewed', (
      tester,
    ) async {
      final s = await _state(tester, cards: [('Q1?', 'A1'), ('Q2?', 'A2')]);
      await _pump(tester, s);
      for (var i = 0; i < 2; i++) {
        await tester.tap(find.byKey(const ValueKey('study-card')));
        await tester.pumpAndSettle();
        await tester.tap(find.widgetWithText(OutlinedButton, 'Mastered'));
        await tester.pumpAndSettle();
      }
      expect(find.text('Session complete'), findsOneWidget);
      expect(find.text('You reviewed 2 cards.'), findsOneWidget);
      expect(s.reviewCounts['2026-05-01'], 2);

      await tester.tap(find.text('Study all cards'));
      await tester.pumpAndSettle();
      expect(find.textContaining('All cards'), findsOneWidget);
      expect(find.textContaining('CARD 01 / 02'), findsOneWidget);
    });

    testWidgets('rating buttons say when the card comes back', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.byKey(const ValueKey('study-card')));
      await tester.pumpAndSettle();
      final tips = tester
          .widgetList<Tooltip>(find.byType(Tooltip))
          .map((t) => t.message)
          .toList();
      expect(
        tips,
        containsAll([
          'Next review in 10m',
          'Next review in 1d',
          'Next review in 2d',
          'Next review in 4d',
        ]),
      );
    });
  });

  group('Socratic guidance on', () {
    testWidgets(
      'the card cannot be flipped until you answer or ask for the solution',
      (tester) async {
        final s = await _state(tester, socratic: true);
        await _pump(tester, s);
        expect(
          find.text('Answer before the card back is revealed'),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('study-card')));
        await tester.pumpAndSettle();
        expect(
          find.text('BASIC / QUESTION'),
          findsOneWidget,
          reason: 'still gated',
        );

        await tester.tap(find.text('I need the solution'));
        await tester.pumpAndSettle();
        expect(find.text('BASIC / ANSWER'), findsOneWidget);
        expect(find.text('A1'), findsOneWidget);
        expect(find.widgetWithText(OutlinedButton, 'Familiar'), findsOneWidget);
      },
    );

    testWidgets('Check stays disabled until something is typed', (
      tester,
    ) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      final check = find.widgetWithText(FilledButton, 'Check');
      expect(tester.widget<FilledButton>(check).onPressed, isNull);
      await tester.enterText(find.byType(TextField), '   ');
      await tester.pump();
      expect(
        tester.widget<FilledButton>(check).onPressed,
        isNull,
        reason: 'blank does not count',
      );
      await tester.enterText(find.byType(TextField), 'something');
      await tester.pump();
      expect(tester.widget<FilledButton>(check).onPressed, isNotNull);
    });

    testWidgets('a good answer is confirmed and the answer is shown', (
      tester,
    ) async {
      final s = await _state(
        tester,
        socratic: true,
        cards: [
          ('Where is the capital of France?', 'Paris is the capital city'),
        ],
      );
      await _pump(tester, s);
      await tester.enterText(find.byType(TextField), 'paris capital city');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(find.text('Great, that covers the key idea.'), findsOneWidget);
      expect(find.text('BASIC / ANSWER'), findsOneWidget);
      expect(find.text('Paris is the capital city'), findsOneWidget);
    });

    testWidgets(
      'a partial answer gets a nudge without the solution being spelled out',
      (tester) async {
        final s = await _state(
          tester,
          socratic: true,
          cards: [
            ('Where is the capital of France?', 'Paris is the capital city'),
          ],
        );
        await _pump(tester, s);
        await tester.enterText(find.byType(TextField), 'paris');
        await tester.testTextInput.receiveAction(TextInputAction.done);
        await tester.pumpAndSettle();
        expect(find.textContaining('Partly there'), findsOneWidget);
        expect(find.byIcon(Icons.info_outline), findsOneWidget);
      },
    );

    testWidgets('typing does not trigger the study keys', (tester) async {
      final s = await _state(tester, socratic: true);
      await _pump(tester, s);
      await _key(tester, LogicalKeyboardKey.space); // focuses the answer box
      await tester.enterText(find.byType(TextField), '12');
      await _key(tester, LogicalKeyboardKey.digit1);
      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
      expect(
        find.text('Q1?'),
        findsOneWidget,
        reason: 'still the first card; nothing was rated',
      );
      expect(s.cards.every((c) => c.reps == 0), isTrue);
    });

    testWidgets('image cards are never gated', (tester) async {
      final s = await _state(tester, socratic: true, cards: const []);
      await tester.runAsync(
        () => s.addImageOcclusion(s.materials.first.id, '/x/p.png', 1.0, const [
          OcclusionMask(0, 0, .5, .5),
        ]),
      );
      await _pump(tester, s);
      expect(
        find.text('Answer before the card back is revealed'),
        findsNothing,
      );
      expect(find.textContaining('reveal answer'), findsOneWidget);
    });
  });

  group('keyboard', () {
    testWidgets('Space flips, 1-4 rate, arrows move, Esc closes', (
      tester,
    ) async {
      final s = await _state(
        tester,
        cards: [for (var i = 1; i <= 5; i++) ('Q$i?', 'A$i')],
      );
      await _pump(tester, s);
      await _key(tester, LogicalKeyboardKey.digit1);
      expect(
        s.cards.every((c) => c.reps == 0),
        isTrue,
        reason: 'cannot rate before the answer shows',
      );

      await _key(tester, LogicalKeyboardKey.space);
      expect(find.text('BASIC / ANSWER'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.space);
      expect(find.text('BASIC / QUESTION'), findsOneWidget);

      await _key(tester, LogicalKeyboardKey.arrowRight);
      expect(find.textContaining('CARD 02 / 05'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(find.textContaining('CARD 01 / 05'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.arrowLeft);
      expect(
        find.textContaining('CARD 01 / 05'),
        findsOneWidget,
        reason: 'cannot go before the first card',
      );

      final byKey = {
        LogicalKeyboardKey.digit1: Rating.unfamiliar,
        LogicalKeyboardKey.digit2: Rating.learning,
        LogicalKeyboardKey.digit3: Rating.familiar,
        LogicalKeyboardKey.numpad4: Rating.mastered,
      };
      final expected = <String, Duration>{};
      var n = 1;
      for (final e in byKey.entries) {
        await _key(tester, LogicalKeyboardKey.space);
        await _key(tester, e.key);
        expected['Q${n++}?'] = switch (e.value) {
          Rating.unfamiliar => const Duration(minutes: 10),
          Rating.learning => const Duration(days: 1),
          Rating.familiar => const Duration(days: 2),
          Rating.mastered => const Duration(days: 4),
        };
      }
      for (final e in expected.entries) {
        expect(
          s.cards.firstWhere((c) => c.front == e.key).due.difference(_now),
          e.value,
          reason: e.key,
        );
      }
    });

    testWidgets('Escape closes the panel', (tester) async {
      final s = await _state(tester);
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: Builder(
              builder: (c) => TextButton(
                onPressed: () => openStudy(c, materialId: s.materials.first.id),
                child: const Text('open'),
              ),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Q1?'), findsOneWidget);
      await _key(tester, LogicalKeyboardKey.escape);
      expect(find.text('Q1?'), findsNothing);
      expect(find.text('open'), findsOneWidget);
    });
  });

  group('browsing', () {
    testWidgets('next and previous buttons move without rating', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      OutlinedButton btn(String label) => tester.widget<OutlinedButton>(
        find.ancestor(
          of: find.text(label),
          matching: find.byType(OutlinedButton),
        ),
      );
      expect(btn('Previous').onPressed, isNull);
      await tester.tap(find.text('Next card'));
      await tester.pumpAndSettle();
      expect(find.text('Q2?'), findsOneWidget);
      expect(find.textContaining('CARD 02 / 03'), findsOneWidget);
      await tester.tap(find.text('Next card'));
      await tester.pumpAndSettle();
      expect(btn('Next card').onPressed, isNull);
      await tester.tap(find.text('Previous'));
      await tester.pumpAndSettle();
      expect(find.text('Q2?'), findsOneWidget);
      expect(s.cards.every((c) => c.reps == 0), isTrue);
    });

    testWidgets('moving to another card hides the answer', (tester) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.byKey(const ValueKey('study-card')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Next card'));
      await tester.pumpAndSettle();
      expect(find.text('BASIC / QUESTION'), findsOneWidget);
    });

    testWidgets(
      'shuffle keeps every card and goes back to the first position',
      (tester) async {
        final s = await _state(
          tester,
          cards: [for (var i = 1; i <= 8; i++) ('Q$i?', 'A$i')],
        );
        await _pump(tester, s);
        await tester.tap(find.text('Next card'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Shuffle'));
        await tester.pumpAndSettle();
        expect(find.textContaining('CARD 01 / 08'), findsOneWidget);
        final seen = <String>{};
        for (var i = 0; i < 8; i++) {
          seen.addAll(
            find
                .textContaining(RegExp(r'^Q\d\?$'))
                .evaluate()
                .map((e) => (e.widget as Text).data!),
          );
          if (i < 7) {
            await tester.tap(find.text('Next card'));
            await tester.pumpAndSettle();
          }
        }
        expect(seen, {for (var i = 1; i <= 8; i++) 'Q$i?'});
      },
    );
  });

  group('scope', () {
    testWidgets('a deck only studies its own cards', (tester) async {
      final s = await _state(tester);
      await tester.runAsync(() async {
        final other = await s.addTextNote('Other', '');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await s.addCard(other.id, 'Other Q?', 'Other A');
      });
      await _pump(tester, s, materialId: s.materials.last.id);
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
    });

    testWidgets('no deck or folder studies everything that is due', (
      tester,
    ) async {
      final s = await _state(tester);
      await tester.runAsync(() async {
        final other = await s.addTextNote('Other', '');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await s.addCard(other.id, 'Other Q?', 'Other A');
      });
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: const MaterialApp(home: Scaffold(body: StudyScreen())),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('CARD 01 / 04'), findsOneWidget);
    });

    testWidgets('a folder studies the cards of the decks inside it', (
      tester,
    ) async {
      final s = await _state(tester);
      late String folderId;
      await tester.runAsync(() async {
        final f = (await s.addFolder('Exams'))!;
        folderId = f.id;
        await s.setDeckFolders(s.materials.first.id, {f.id});
        final other = await s.addTextNote('Outside', '');
        await Future<void>.delayed(const Duration(milliseconds: 20));
        await s.addCard(other.id, 'Outside Q?', 'Outside A');
      });
      await _pump(tester, s, folderId: folderId);
      expect(find.textContaining('CARD 01 / 03'), findsOneWidget);
    });
  });

  group('empty states', () {
    testWidgets('a deck with no cards offers to add one', (tester) async {
      final s = await _state(tester, cards: const []);
      await _pump(tester, s);
      expect(find.text('No cards yet'), findsOneWidget);
      expect(find.text('Add card'), findsWidgets);
    });
  });

  group('header actions', () {
    testWidgets('Edit opens the editor on the card being studied', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit card'), findsOneWidget);
      expect(
        tester
            .widget<TextField>(find.widgetWithText(TextField, 'Front'))
            .controller!
            .text,
        'Q1?',
      );
    });

    testWidgets('Add card opens the editor and new cards join the queue', (
      tester,
    ) async {
      final s = await _state(tester);
      await _pump(tester, s);
      await tester.tap(find.widgetWithText(OutlinedButton, 'Add card'));
      await tester.pumpAndSettle();
      expect(find.text('New card'), findsOneWidget);
      await tester.enterText(find.widgetWithText(TextField, 'Front'), 'Fresh?');
      await tester.enterText(find.widgetWithText(TextField, 'Back'), 'Yes');
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.textContaining('CARD 01 / 04'), findsOneWidget);
    });

    testWidgets('Export copies the deck as Anki-ready text', (tester) async {
      final s = await _state(tester);
      String? copied;
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        SystemChannels.platform,
        (call) async {
          if (call.method == 'Clipboard.setData') {
            copied = (call.arguments as Map)['text'] as String;
          }
          return null;
        },
      );
      addTearDown(
        () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          null,
        ),
      );
      await _pump(tester, s);
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(copied, 'Q1?\tA1\nQ2?\tA2\nQ3?\tA3');
      expect(find.text('Copied 3 cards to the clipboard.'), findsOneWidget);
    });

    testWidgets('Export with no cards says so', (tester) async {
      final s = await _state(tester, cards: const []);
      await _pump(tester, s);
      await tester.tap(find.text('Export'));
      await tester.pumpAndSettle();
      expect(find.text('There are no cards to export.'), findsOneWidget);
    });
  });
}
