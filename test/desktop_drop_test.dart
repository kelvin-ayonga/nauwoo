import 'package:desktop_drop/desktop_drop.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/card_editor_screen.dart';
import 'package:nauwoo/ui/image_pick.dart';
import 'package:provider/provider.dart';

Future<AppState> _seed(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  await tester.runAsync(() async {
    await s.init();
    await s.addTextNote('Bio', 'Capital of France :: Paris');
    await Future<void>.delayed(const Duration(milliseconds: 30));
  });
  return s;
}

Future<void> _openImageTab(
  WidgetTester tester,
  AppState s, {
  ImageLoadFn? load,
  Flashcard? editing,
}) async {
  tester.view.physicalSize = const Size(1100, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: CardEditorScreen(
          materialId: s.materials.first.id,
          editing: editing,
          pickImage: () async => const PickedImage('/x/p.png', 2.0),
          loadImage: load ?? (p) async => PickedImage(p, 2.0),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
  if (editing == null) {
    await tester.tap(find.text('Image'));
    await tester.pumpAndSettle();
  }
}

DropTarget _target(WidgetTester tester) =>
    tester.widget<DropTarget>(find.byType(DropTarget));

DropDoneDetails _dropOf(List<String> paths) => DropDoneDetails(
  files: [for (final p in paths) DropItemFile(p)],
  localPosition: Offset.zero,
  globalPosition: Offset.zero,
);

void main() {
  group('file helpers', () {
    test('firstImagePath picks the first supported image, ignoring case', () {
      expect(
        firstImagePath(['/a/notes.txt', '/a/Diagram.PNG', '/b/x.jpg']),
        '/a/Diagram.PNG',
      );
      for (final n in ['p.jpeg', 'p.webp', 'p.gif', 'p.bmp', 'P.JPG']) {
        expect(firstImagePath(['/x/$n']), '/x/$n', reason: n);
      }
    });

    test(
      'firstImagePath rejects other files, no extension, dotted folders',
      () {
        expect(firstImagePath(const []), isNull);
        expect(firstImagePath(['/a/readme.txt', '/a/data.pdf']), isNull);
        expect(firstImagePath(['/a/photo']), isNull);
        expect(firstImagePath(['/a/b.png/readme']), isNull);
      },
    );
  });

  group('image drop (desktop)', () {
    testWidgets('dropping an image loads it; non-images are explained', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final s = await _seed(tester);
        await _openImageTab(tester, s);
        expect(find.text('Choose an image, or drop one here'), findsOneWidget);

        _target(tester).onDragDone!(_dropOf(['/x/readme.txt']));
        await tester.pump();
        expect(
          find.text('Drop an image file (PNG, JPG, GIF, WebP or BMP).'),
          findsOneWidget,
        );
        expect(find.text('0 hidden areas'), findsNothing);

        // A text file next to an image: the image wins.
        _target(tester)
            .onDragDone!(_dropOf(['/x/notes.txt', '/x/diagram.png']));
        await tester.pumpAndSettle();
        expect(find.text('0 hidden areas'), findsOneWidget);
        expect(find.text('Choose an image, or drop one here'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a new drop clears the old hidden areas', (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.windows;
      try {
        final s = await _seed(tester);
        await _openImageTab(tester, s);
        _target(tester).onDragDone!(_dropOf(['/x/a.png']));
        await tester.pumpAndSettle();
        final canvas = find.byKey(const ValueKey('occlusion-canvas'));
        await tester.dragFrom(
          tester.getTopLeft(canvas) + const Offset(20, 20),
          const Offset(80, 50),
        );
        await tester.pumpAndSettle();
        expect(find.text('1 hidden area'), findsOneWidget);

        _target(tester).onDragDone!(_dropOf(['/x/b.jpg']));
        await tester.pumpAndSettle();
        expect(find.text('0 hidden areas'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('an unreadable drop shows a message and keeps the form', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.linux;
      try {
        final s = await _seed(tester);
        await _openImageTab(
          tester,
          s,
          load: (p) async => throw Exception('corrupt'),
        );
        _target(tester).onDragDone!(_dropOf(['/x/bad.png']));
        await tester.pumpAndSettle();
        expect(find.text('Could not open that image.'), findsOneWidget);
        expect(find.text('0 hidden areas'), findsNothing);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('a file that decodes to nothing leaves the form unchanged', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final s = await _seed(tester);
        await _openImageTab(tester, s, load: (p) async => null);
        _target(tester).onDragDone!(_dropOf(['/x/empty.png']));
        await tester.pumpAndSettle();
        expect(find.text('0 hidden areas'), findsNothing);
        expect(find.text('Choose an image, or drop one here'), findsOneWidget);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets('the area highlights while a file is dragged over it', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
      try {
        final s = await _seed(tester);
        await _openImageTab(tester, s);
        Color border() {
          final box = tester.widget<AnimatedContainer>(
            find
                .descendant(
                  of: find.byType(DropTarget),
                  matching: find.byType(AnimatedContainer),
                )
                .first,
          );
          return ((box.decoration! as BoxDecoration).border! as Border)
              .top
              .color;
        }

        final details = DropEventDetails(
          localPosition: Offset.zero,
          globalPosition: Offset.zero,
        );
        expect(border(), Colors.transparent);
        _target(tester).onDragEntered!(details);
        await tester.pumpAndSettle();
        expect(border(), isNot(Colors.transparent));
        _target(tester).onDragExited!(details);
        await tester.pumpAndSettle();
        expect(border(), Colors.transparent);
      } finally {
        debugDefaultTargetPlatformOverride = null;
      }
    });

    testWidgets(
      'no drop area on phones or when editing an existing image card',
      (tester) async {
        final s = await _seed(tester);
        await _openImageTab(tester, s);
        expect(find.byType(DropTarget), findsNothing);
        expect(find.text('Choose image'), findsOneWidget);

        debugDefaultTargetPlatformOverride = TargetPlatform.macOS;
        try {
          await tester.runAsync(
            () => s.addImageOcclusion(
              s.materials.first.id,
              '/x/p.png',
              1.0,
              const [OcclusionMask(0, 0, 0.5, 0.5)],
            ),
          );
          final card = s.cards.firstWhere(
            (c) => c.type == CardType.imageOcclusion,
          );
          await _openImageTab(tester, s, editing: card);
          expect(find.byType(DropTarget), findsNothing);
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  });

  group('mouse polish', () {
    testWidgets('the occlusion canvas shows a precise (crosshair) cursor', (
      tester,
    ) async {
      final s = await _seed(tester);
      await _openImageTab(tester, s);
      await tester.tap(find.text('Choose image'));
      await tester.pumpAndSettle();
      final region = tester.widget<MouseRegion>(
        find
            .ancestor(
              of: find.byKey(const ValueKey('occlusion-canvas')),
              matching: find.byType(MouseRegion),
            )
            .first,
      );
      expect(region.cursor, SystemMouseCursors.precise);
    });
  });
}
