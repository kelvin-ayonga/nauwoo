import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/card_editor_screen.dart';
import 'package:nauwoo/ui/image_pick.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/occlusion.dart';
import 'package:provider/provider.dart';

Future<(AppState, String)> _seed(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('Bio', 'placeholder');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    return m.id;
  }))!;
  return (s, id);
}

/// A home page whose button opens the editor, so popping behaves like the app.
Widget _host(AppState s, String id, {ImagePickFn? pick, Flashcard? editing}) =>
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: Center(
              child: TextButton(
                onPressed: () => Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => CardEditorScreen(
                      materialId: id,
                      editing: editing,
                      pickImage: pick ?? pickImageFromGallery,
                    ),
                  ),
                ),
                child: const Text('open editor'),
              ),
            ),
          ),
        ),
      ),
    );

Future<void> _open(WidgetTester tester) async {
  await tester.tap(find.text('open editor'));
  await tester.pumpAndSettle();
}

TextEditingController _ctl(WidgetTester tester, String label) =>
    tester.widget<TextField>(find.widgetWithText(TextField, label)).controller!;

void main() {
  group('basic', () {
    testWidgets('adds a card and returns', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Front'),
        'What is ATP?',
      );
      await tester.enterText(
        find.widgetWithText(TextField, 'Back'),
        'Cell energy',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('open editor'), findsOneWidget);
      final c = s.cards.singleWhere((c) => c.front == 'What is ATP?');
      expect(c.type, CardType.basic);
      expect(tester.takeException(), isNull);
    });

    testWidgets('empty sides show Required and keep the editor open', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Front'),
        'Only front',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Required'), findsOneWidget);
      expect(find.text('New card'), findsOneWidget);
      expect(s.cards, isEmpty);
    });

    testWidgets('back button cancels without saving', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Front'), 'Draft');
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(find.text('open editor'), findsOneWidget);
      expect(s.cards, isEmpty);
      expect(tester.takeException(), isNull);
    });
  });

  group('cloze', () {
    Future<void> toCloze(WidgetTester tester) async {
      await tester.tap(find.text('Cloze'));
      await tester.pumpAndSettle();
    }

    testWidgets('select text, hide it, preview and save', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await toCloze(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Text'),
        'Paris is the capital of France',
      );
      _ctl(tester, 'Text').selection = const TextSelection(
        baseOffset: 0,
        extentOffset: 5,
      );
      await tester.tap(find.text('Hide (c1)'));
      await tester.pumpAndSettle();
      expect(
        _ctl(tester, 'Text').text,
        '{{c1::Paris}} is the capital of France',
      );
      expect(find.textContaining('1 card will be created'), findsOneWidget);

      // Second word on its own card.
      final t = _ctl(tester, 'Text');
      final i = t.text.indexOf('France');
      t.selection = TextSelection(baseOffset: i, extentOffset: i + 6);
      await tester.tap(find.text('Hide (c2)'));
      await tester.pumpAndSettle();
      expect(find.textContaining('2 cards will be created'), findsOneWidget);

      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      final made = s.cards.where((c) => c.type == CardType.cloze).toList();
      expect(made.length, 2);
      expect(made.map((c) => c.back).toSet(), {'Paris', 'France'});
    });

    testWidgets('no gaps shows an error; no selection shows a hint', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await toCloze(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Text'),
        'Nothing hidden',
      );
      await tester.tap(find.text('Hide (c1)'));
      await tester.pump();
      expect(
        find.text('Select the text you want to hide first.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Hide at least one word'), findsOneWidget);
      expect(s.cards, isEmpty);
    });

    testWidgets('typed syntax with hints works without the button', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id));
      await _open(tester);
      await toCloze(tester);
      await tester.enterText(
        find.widgetWithText(TextField, 'Text'),
        'The {{c1::heart::organ}} pumps {{c1::blood}}.',
      );
      await tester.pumpAndSettle();
      expect(find.textContaining('1 card will be created'), findsOneWidget);
      expect(find.textContaining('The [organ] pumps [organ]'), findsNothing);
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      final c = s.cards.singleWhere((c) => c.type == CardType.cloze);
      expect(c.front, 'The [organ] pumps […].');
      expect(c.back, 'heart, blood');
    });
  });

  group('image occlusion', () {
    Future<PickedImage?> pick() async =>
        const PickedImage('/nope/diagram.png', 2.0);

    Future<void> toImage(WidgetTester tester) async {
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose image'));
      await tester.pumpAndSettle();
    }

    Future<void> drag(WidgetTester tester, Offset from, Offset delta) async {
      final canvas = find.byKey(const ValueKey('occlusion-canvas'));
      final tl = tester.getTopLeft(canvas);
      await tester.dragFrom(tl + from, delta);
      await tester.pumpAndSettle();
    }

    testWidgets('draw, undo, remove by tap, save one card per mask', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id, pick: pick));
      await _open(tester);
      await toImage(tester);
      expect(find.text('0 hidden areas'), findsOneWidget);

      await drag(tester, const Offset(20, 20), const Offset(80, 50));
      expect(find.text('1 hidden area'), findsOneWidget);
      await drag(tester, const Offset(200, 100), const Offset(60, 40));
      expect(find.text('2 hidden areas'), findsOneWidget);

      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(find.text('1 hidden area'), findsOneWidget);

      // Tapping the remaining mask opens its sheet; Delete removes it.
      final canvas = find.byKey(const ValueKey('occlusion-canvas'));
      await tester.tapAt(tester.getTopLeft(canvas) + const Offset(50, 40));
      await tester.pumpAndSettle();
      expect(find.text('Hidden area 1'), findsOneWidget);
      await tester.tap(find.text('Delete this area'));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Delete'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.pumpAndSettle();
      expect(find.text('0 hidden areas'), findsOneWidget);

      await drag(tester, const Offset(20, 20), const Offset(80, 50));
      await drag(tester, const Offset(200, 100), const Offset(60, 40));
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();

      final made = s.cards
          .where((c) => c.type == CardType.imageOcclusion)
          .toList();
      expect(made.length, 2);
      expect(made.first.imageAspect, 2.0);
      expect(made.first.masks.length, 2);
      expect(made.map((c) => c.maskIndex).toSet(), {0, 1});
      expect(tester.takeException(), isNull);
    });

    testWidgets('saving without image or without masks shows an error', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id, pick: pick));
      await _open(tester);
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.text('Choose an image first.'), findsOneWidget);

      await tester.tap(find.text('Choose image'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Add'));
      await tester.pumpAndSettle();
      expect(find.textContaining('hide at least one area'), findsOneWidget);
      expect(s.cards, isEmpty);
    });

    testWidgets('cancelled picker leaves the form unchanged', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id, pick: () async => null));
      await _open(tester);
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose image'));
      await tester.pumpAndSettle();
      expect(find.text('Choose image'), findsOneWidget);
    });

    testWidgets('a failing picker shows a message instead of crashing', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(
        _host(s, id, pick: () async => throw Exception('denied')),
      );
      await _open(tester);
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose image'));
      await tester.pump();
      expect(find.text('Could not open that image.'), findsOneWidget);
    });
  });

  group('image occlusion questions', () {
    Future<PickedImage?> pick() async =>
        const PickedImage('/nope/diagram.png', 2.0);

    Future<void> drawOne(WidgetTester tester) async {
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Choose image'));
      await tester.pumpAndSettle();
      final canvas = find.byKey(const ValueKey('occlusion-canvas'));
      await tester.dragFrom(
        tester.getTopLeft(canvas) + const Offset(20, 20),
        const Offset(80, 50),
      );
      await tester.pumpAndSettle();
    }

    testWidgets(
      'a custom question replaces the number and is saved on the card',
      (tester) async {
        tester.view.physicalSize = const Size(900, 2400);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        final (s, id) = await _seed(tester);
        await tester.pumpWidget(_host(s, id, pick: pick));
        await _open(tester);
        await drawOne(tester);
        expect(find.text('Add a question'), findsOneWidget);

        // Open the sheet from the list row (same as tapping the mask).
        await tester.tap(find.text('Add a question'));
        await tester.pumpAndSettle();
        await tester.enterText(
          find.widgetWithText(TextField, 'Question'),
          'Which organelle makes ATP?',
        );
        await tester.enterText(
          find.widgetWithText(TextField, 'Answer (optional)'),
          'Mitochondria',
        );
        await tester.tap(find.widgetWithText(FilledButton, 'Save'));
        await tester.pumpAndSettle();
        expect(find.text('Which organelle makes ATP?'), findsOneWidget);
        expect(find.text('Add a question'), findsNothing);

        await tester.tap(find.widgetWithText(TextButton, 'Add'));
        await tester.pumpAndSettle();
        final c = s.cards.singleWhere((c) => c.type == CardType.imageOcclusion);
        expect(c.front, 'Which organelle makes ATP?');
        expect(c.back, 'Mitochondria');
        expect(c.masks.single.question, 'Which organelle makes ATP?');
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('dismissing the sheet changes nothing', (tester) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (s, id) = await _seed(tester);
      await tester.pumpWidget(_host(s, id, pick: pick));
      await _open(tester);
      await drawOne(tester);
      await tester.tap(find.text('Add a question'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Question'),
        'Discard me',
      );
      await tester.tapAt(const Offset(10, 10)); // barrier
      await tester.pumpAndSettle();
      expect(find.text('Discard me'), findsNothing);
      expect(find.text('Add a question'), findsOneWidget);
      expect(find.text('1 hidden area'), findsOneWidget);
    });

    testWidgets('editing an existing image card updates every sibling card', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      final (s, id) = await _seed(tester);
      await tester.runAsync(
        () => s.addImageOcclusion(id, '/nope/p.png', 1.0, const [
          OcclusionMask(0.1, 0.1, 0.4, 0.4, question: 'first?'),
          OcclusionMask(0.5, 0.5, 0.9, 0.9),
        ]),
      );
      final card = s.cards.firstWhere((c) => c.maskIndex == 1);
      expect(s.cards.firstWhere((c) => c.maskIndex == 0).front, 'first?');
      expect(card.front, 'What is hidden here? (2 of 2)');

      await tester.pumpWidget(_host(s, id, editing: card));
      await _open(tester);
      expect(find.text('first?'), findsOneWidget);
      await tester.tap(find.text('Add a question'));
      await tester.pumpAndSettle();
      await tester.enterText(
        find.widgetWithText(TextField, 'Question'),
        'second?',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();

      expect(card.front, 'second?');
      expect(card.masks[1].question, 'second?');
      expect(
        s.cards.firstWhere((c) => c.maskIndex == 0).masks[1].question,
        'second?',
      );
    });
  });

  group('editing', () {
    testWidgets('edit cloze text updates the cards', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.runAsync(() => s.addClozeCards(id, 'A {{c1::cat}} sat'));
      final card = s.cards.singleWhere((c) => c.type == CardType.cloze);
      await tester.pumpWidget(_host(s, id, editing: card));
      await _open(tester);
      expect(find.text('Edit card'), findsOneWidget);
      expect(find.byType(SegmentedButton<CardType>), findsNothing);
      expect(_ctl(tester, 'Text').text, 'A {{c1::cat}} sat');
      await tester.enterText(
        find.widgetWithText(TextField, 'Text'),
        'A {{c1::dog}} sat',
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(card.back, 'dog');
    });

    testWidgets('edit basic card', (tester) async {
      final (s, id) = await _seed(tester);
      await tester.runAsync(() => s.addCard(id, 'old q', 'old a'));
      final card = s.cards.singleWhere((c) => c.front == 'old q');
      await tester.pumpWidget(_host(s, id, editing: card));
      await _open(tester);
      await tester.enterText(find.widgetWithText(TextField, 'Front'), 'new q');
      await tester.tap(find.widgetWithText(FilledButton, 'Save changes'));
      await tester.pumpAndSettle();
      expect(card.front, 'new q');
      expect(card.back, 'old a');
    });

    testWidgets('legacy cloze card (no markers) opens with a marker added', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      final legacy = Flashcard(
        id: 'legacy',
        materialId: id,
        front: 'The […] pumps blood.',
        back: 'heart',
        type: CardType.cloze,
      );
      s.cards.add(legacy);
      await tester.pumpWidget(_host(s, id, editing: legacy));
      await _open(tester);
      expect(_ctl(tester, 'Text').text, 'The {{c1::heart}} pumps blood.');
    });
  });

  group('deck screen list', () {
    Future<void> pumpDeck(WidgetTester tester, AppState s, String id) async {
      tester.view.physicalSize = const Size(900, 2400);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: MaterialDetailScreen(
              materialId: id,
              initialTab: DeckTab.flashcards,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('deleting removes the whole group, and Undo brings it back', (
      tester,
    ) async {
      final (s, id) = await _seed(tester);
      await tester.runAsync(
        () => s.addClozeCards(id, 'A {{c1::x}} and {{c2::y}}'),
      );
      await pumpDeck(tester, s, id);
      await tester.tap(find.byTooltip('Card options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete').last);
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
      expect(s.cards.where((c) => c.type == CardType.cloze), isEmpty);
      expect(find.text('2 related cards deleted'), findsOneWidget);
      await tester.tap(find.text('Undo'));
      await tester.pumpAndSettle();
      expect(s.cards.where((c) => c.type == CardType.cloze), hasLength(2));
    });
  });

  group('review rendering', () {});

  group('maskFromDrag', () {
    const size = Size(200, 100);
    test('normalizes and orders corners', () {
      final m = maskFromDrag(
        const Offset(100, 80),
        const Offset(20, 10),
        size,
      )!;
      expect(m.left, closeTo(0.1, 1e-9));
      expect(m.top, closeTo(0.1, 1e-9));
      expect(m.right, closeTo(0.5, 1e-9));
      expect(m.bottom, closeTo(0.8, 1e-9));
    });
    test('clamps to the image and rejects tiny drags', () {
      final m = maskFromDrag(
        const Offset(-50, -50),
        const Offset(500, 500),
        size,
      )!;
      expect([m.left, m.top, m.right, m.bottom], [0, 0, 1, 1]);
      expect(
        maskFromDrag(const Offset(10, 10), const Offset(11, 11), size),
        isNull,
      );
      expect(
        maskFromDrag(const Offset(0, 0), const Offset(1, 1), Size.zero),
        isNull,
      );
    });
  });
}
