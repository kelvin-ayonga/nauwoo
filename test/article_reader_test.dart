import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/article.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/services/url_opener.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/theme/app_theme.dart';
import 'package:nauwoo/ui/article_reader.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:provider/provider.dart';

Article sample() => Article(
  url: 'https://news.example.com/story',
  fetchedAt: DateTime(2026, 3, 4),
  title: 'Why marshes matter',
  byline: 'Ada Lovelace',
  siteName: 'Example News',
  published: '2026-03-01T09:00:00Z',
  blocks: [
    const ArticleBlock.heading(2, [Span('Roots')]),
    const ArticleBlock.paragraph([
      Span('Marshes '),
      Span('slow', bold: true),
      Span(' water, '),
      Span('see this', href: 'https://example.org/more'),
      Span('.'),
    ]),
    const ArticleBlock.list([
      [Span('first')],
      [Span('second')],
    ], numbered: true),
    const ArticleBlock.quote([Span('To be or not to be.')]),
    const ArticleBlock.code('int x = 1;'),
    const ArticleBlock.image(
      src: 'https://x/a.png',
      name: 'media-0.png',
      alt: 'A marsh',
      caption: [Span('Marsh at dawn')],
    ),
    const ArticleBlock.image(src: 'https://x/b.png', alt: 'Gone'),
    const ArticleBlock.table([
      [
        [Span('Name')],
        [Span('Depth')],
      ],
      [
        [Span('Bay')],
        [Span('3 m')],
      ],
    ], header: true),
  ],
);

Future<(AppState, String)> setup(
  WidgetTester tester, {
  Article? article,
}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addMaterial(
      MaterialKind.webArticle,
      'Marshes',
      'Marshes slow water.',
      sourceRef: 'https://news.example.com/story',
    );
    await Future<void>.delayed(const Duration(milliseconds: 30));
    m.article = article;
    m.notes = '## Roots\n- Roots hold soil.';
    return m.id;
  }))!;
  return (s, id);
}

Future<void> pumpReader(
  WidgetTester tester,
  AppState s,
  String id, {
  Size size = const Size(1200, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        theme: AppTheme.light(),
        home: ArticleReaderScreen(materialId: id),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows the saved article with its formatting, offline', (
    tester,
  ) async {
    final (s, id) = await setup(tester, article: sample());
    await pumpReader(tester, s, id);

    expect(find.text('Why marshes matter'), findsOneWidget);
    expect(find.text('Example News'), findsOneWidget); // app bar
    expect(find.textContaining('Ada Lovelace'), findsOneWidget);
    expect(find.textContaining('Mar 1, 2026'), findsOneWidget);
    expect(find.text('Roots'), findsOneWidget);
    expect(
      find.textContaining('Marshes slow water, see this.', findRichText: true),
      findsOneWidget,
    );
    expect(find.text('1.'), findsOneWidget);
    expect(find.text('second'), findsOneWidget);
    expect(find.text('To be or not to be.'), findsOneWidget);
    expect(find.text('int x = 1;'), findsOneWidget);
    expect(find.text('Marsh at dawn'), findsOneWidget);
    expect(find.text('3 m'), findsOneWidget);
    // A picture that was not saved shows a placeholder, not an error.
    expect(find.textContaining('Picture not saved: Gone'), findsOneWidget);
    expect(find.textContaining('Saved on Mar 4, 2026'), findsOneWidget);
  });

  testWidgets('reads at a comfortable width and fits a phone', (tester) async {
    final (s, id) = await setup(tester, article: sample());
    await pumpReader(tester, s, id);
    final w = tester.getSize(find.text('Roots').first).width;
    expect(w, lessThanOrEqualTo(kReadingWidth));
    final col = tester.getRect(find.text('Why marshes matter'));
    expect(col.width, lessThanOrEqualTo(kReadingWidth));

    await pumpReader(tester, s, id, size: const Size(390, 800));
    expect(tester.takeException(), isNull);
    expect(find.text('Why marshes matter'), findsOneWidget);
  });

  testWidgets('Open original launches the live address', (tester) async {
    final (s, id) = await setup(tester, article: sample());
    final opened = <String>[];
    final old = UrlOpener.open;
    UrlOpener.open = (u) async {
      opened.add(u);
      return true;
    };
    addTearDown(() => UrlOpener.open = old);
    await pumpReader(tester, s, id);
    await tester.tap(find.widgetWithText(FilledButton, 'Open original'));
    await tester.tap(find.byTooltip('Open original'));
    expect(opened, [
      'https://news.example.com/story',
      'https://news.example.com/story',
    ]);
  });

  testWidgets('tapping a picture opens it larger', (tester) async {
    final (s, id) = await setup(tester, article: sample());
    await pumpReader(tester, s, id);
    // Not decoded in a test, so the picture has no size to tap: call its tap.
    final ink = tester.widget<InkWell>(
      find.ancestor(
        of: find.byType(Image).first,
        matching: find.byType(InkWell),
      ),
    );
    ink.onTap!();
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsOneWidget);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();
    expect(find.byType(InteractiveViewer), findsNothing);
  });

  testWidgets('says so when the deck has no article', (tester) async {
    final (s, id) = await setup(tester);
    await pumpReader(tester, s, id);
    expect(find.text('This deck has no saved article.'), findsOneWidget);
  });

  testWidgets(
    'the deck page offers the article only for web decks that have one',
    (tester) async {
      final (s, id) = await setup(tester, article: sample());
      tester.view.physicalSize = const Size(1200, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            theme: AppTheme.light(),
            home: MaterialDetailScreen(materialId: id),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Read saved article'), findsOneWidget);
      await tester.tap(find.text('Read saved article'));
      await tester.pumpAndSettle();
      expect(find.byType(ArticleReaderScreen), findsOneWidget);
    },
  );

  test('UrlOpener refuses anything but http(s)', () async {
    TestWidgetsFlutterBinding.ensureInitialized();
    expect(await UrlOpener.open('javascript:alert(1)'), isFalse);
    expect(await UrlOpener.open('file:///etc/passwd'), isFalse);
    // Channel is unmocked in tests: a real http address fails softly.
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(const MethodChannel('nauwoo/open_url'), null);
  });
}
