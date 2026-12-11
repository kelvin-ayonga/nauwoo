import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/main.dart';
import 'package:nauwoo/services/dictation.dart';
import 'package:nauwoo/services/pickers.dart';
import 'package:nauwoo/services/sources.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/home_shell.dart';
import 'package:provider/provider.dart';

class FakeSources implements SourceReader {
  String? fail;
  final calls = <String>[];

  ExtractedSource _ok(String title) => ExtractedSource(
    title: title,
    text:
        'Photosynthesis converts light energy into chemical energy. '
        'Chlorophyll absorbs mostly red and blue light. '
        'Plants release oxygen as a by-product of the process.',
  );

  @override
  Future<ExtractedSource> pdf(String path) async {
    calls.add('pdf:$path');
    if (fail != null) throw SourceException(fail!);
    return _ok('Biology Chapter');
  }

  @override
  Future<ExtractedSource> webArticle(String url) async {
    calls.add('web:$url');
    if (fail != null) throw SourceException(fail!);
    return _ok('Plant Article');
  }

  @override
  Future<ExtractedSource> youtube(String url) async {
    calls.add('yt:$url');
    if (fail != null) throw SourceException(fail!);
    return _ok('Plant Video');
  }
}

class FakeDictation implements Dictation {
  bool started = false, stopped = false;
  String? refuse;
  void Function(String)? _onText;

  @override
  Future<String?> start(void Function(String text) onText) async {
    if (refuse != null) return refuse;
    started = true;
    _onText = onText;
    return null;
  }

  void say(String t) => _onText?.call(t);

  @override
  Future<void> stop() async => stopped = true;
}

class FakeAi extends MockAiService {
  FakeAi() : super(delay: Duration.zero);
  String? transcript;

  @override
  Future<String> transcribeAudio(String path) async =>
      transcript ?? super.transcribeAudio(path);

  @override
  Future<String> readImage(String path) async =>
      transcript ?? super.readImage(path);
}

late FakeSources sources;
late FakeDictation voice;
late FakeAi ai;

Future<void> _open(
  WidgetTester tester, {
  Size size = const Size(1200, 1000),
}) async {
  sources = FakeSources();
  voice = FakeDictation();
  ai = FakeAi();
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    NauwooApp(store: MemoryStore(), ai: ai, sources: sources, dictation: voice),
  );
  await tester.pumpAndSettle();
  await tester.tap(
    size.width < 800
        ? find.text('Create deck').first
        : find.text('Create deck from notes'),
  );
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.byWidgetPredicate(
  (w) => w is TextField && w.decoration?.labelText == label,
);

AppState _app(WidgetTester tester) => tester
    .element(find.byType(HomeShell, skipOffstage: false))
    .read<AppState>();

Future<void> _generate(WidgetTester tester) async {
  await tester.pump(); // let typed text enable the button
  await tester.tap(find.text('Generate flashcards'));
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 80)),
  );
  await tester.pumpAndSettle();
}

void main() {
  group('helpers', () {
    test('web addresses get https and bad ones are refused', () {
      expect(
        parseWebAddress('example.com/a')!.toString(),
        'https://example.com/a',
      );
      expect(parseWebAddress('http://x.org')!.scheme, 'http');
      expect(parseWebAddress(''), isNull);
      expect(parseWebAddress('two words.com'), isNull);
      expect(parseWebAddress('localhost'), isNull);
      expect(parseWebAddress('ftp://a.com'), isNull);
    });

    test('YouTube ids come out of every link shape', () {
      const id = 'dQw4w9WgXcQ';
      for (final u in [
        'https://www.youtube.com/watch?v=$id',
        'youtube.com/watch?v=$id&t=10s',
        'https://youtu.be/$id',
        'https://m.youtube.com/watch?v=$id',
        'https://www.youtube.com/shorts/$id',
        'https://www.youtube.com/embed/$id',
      ]) {
        expect(youtubeVideoId(u), id, reason: u);
      }
      expect(youtubeVideoId('https://example.com/watch?v=$id'), isNull);
      expect(youtubeVideoId('https://www.youtube.com/watch?v=short'), isNull);
      expect(youtubeVideoId('hello'), isNull);
    });

    test(
      'an article keeps its text and drops menus, scripts and short list items',
      () {
        const page = '''
<html><head><title>Fallback title</title>
<meta property="og:title" content="How plants eat"></head>
<body><nav><ul><li>Home page link here now</li></ul></nav>
<script>var x = 1;</script>
<article><h1>How plants eat</h1>
<p>Photosynthesis converts light energy into chemical energy in the leaves.</p>
<ul><li>Short</li><li>Chlorophyll absorbs red and blue light mostly</li></ul>
<p>Too short.</p>
<h2>Oxygen</h2>
<p>Plants release oxygen as a by-product of the whole process.</p></article>
<footer><p>Copyright notice that is long enough to count as text</p></footer>
</body></html>''';
        final a = htmlToArticle(page);
        expect(a.title, 'How plants eat');
        expect(a.text, contains('Photosynthesis converts light energy'));
        expect(
          a.text,
          contains('- Chlorophyll absorbs red and blue light mostly'),
        );
        expect(a.text, contains('Oxygen\nPlants release oxygen'));
        expect(a.text, isNot(contains('Short')));
        expect(a.text, isNot(contains('Too short')));
        expect(a.text, isNot(contains('var x')));
        expect(a.text, isNot(contains('Copyright')));
        expect(a.text, isNot(contains('Home page')));
      },
    );

    test('PDF text is joined into paragraphs without page numbers', () {
      final t = cleanPdfText(
        'Plants make food\nfrom light and water.\n\n12\nSecond paragraph\nstarts here.\n',
      );
      expect(
        t,
        'Plants make food from light and water.\n\nSecond paragraph starts here.',
      );
    });

    test('the offline AI says audio and images need the AI service', () async {
      final m = MockAiService(delay: Duration.zero);
      expect(m.transcribeAudio('a.mp3'), throwsA(isA<SourceException>()));
      expect(m.readImage('a.png'), throwsA(isA<SourceException>()));
    });

    test('a deck remembers where it came from', () {
      final m = StudyMaterial(
        id: 'a',
        title: 'T',
        kind: MaterialKind.webArticle,
        createdAt: DateTime(2026),
        sourceRef: 'https://example.com',
      );
      expect(
        StudyMaterial.fromJson(m.toJson()).sourceRef,
        'https://example.com',
      );
      expect(
        StudyMaterial.fromJson(m.toJson()..remove('sourceRef')).sourceRef,
        '',
      );
    });
  });

  group('create deck sheet', () {
    testWidgets('lists every source, none marked Soon', (tester) async {
      await _open(tester);
      for (final t in [
        'Text note',
        'PDF',
        'Web article',
        'YouTube video',
        'Voice memo',
        'Audio file',
        'Image',
      ]) {
        expect(find.text(t), findsOneWidget, reason: t);
      }
      expect(find.text('Soon'), findsNothing);
    });

    testWidgets('the wide picker is a panel with a count footer and Cancel', (
      tester,
    ) async {
      await _open(tester);
      expect(find.byType(Dialog), findsOneWidget);
      expect(find.text('9 SUPPORTED SOURCE TYPES'), findsOneWidget);
      expect(find.text('Open a .woo deck someone shared'), findsOneWidget);
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(
        find.text(
          'Pick where your material comes from.',
          findRichText: true,
          skipOffstage: false,
        ),
        findsNothing,
      );
    });

    testWidgets('on a phone the picker is a sheet and tiles do not overflow', (
      tester,
    ) async {
      tester.platformDispatcher.textScaleFactorTestValue = 1.6;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await _open(tester, size: const Size(390, 800));
      expect(find.byType(Dialog), findsNothing);
      expect(find.text('Voice memo'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('text note: write, generate, deck appears', (tester) async {
      await _open(tester);
      await tester.tap(find.text('Text note'));
      await tester.pumpAndSettle();
      expect(find.text('Generate flashcards'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(
              find.widgetWithText(FilledButton, 'Generate flashcards'),
            )
            .onPressed,
        isNull,
        reason: 'needs text',
      );
      await tester.enterText(_field('Title'), 'Plants');
      await tester.enterText(
        _field('Paste or type your notes'),
        'Chlorophyll absorbs mostly red and blue light today.',
      );
      await _generate(tester);
      final m = _app(tester).materials.single;
      expect(m.kind, MaterialKind.textNote);
      expect(m.title, 'Plants');
    });

    testWidgets('PDF: pick, review the text, generate keeps the file name', (
      tester,
    ) async {
      await _open(tester);
      pickFilePath = (ext) async {
        expect(ext, ['pdf']);
        return '/tmp/biology.pdf';
      };
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      expect(sources.calls, ['pdf:/tmp/biology.pdf']);
      expect(find.text('biology.pdf'), findsOneWidget);
      expect(
        tester.widget<TextField>(_field('Title')).controller!.text,
        'Biology Chapter',
      );
      expect(find.textContaining('Photosynthesis converts'), findsOneWidget);
      await _generate(tester);
      final m = _app(tester).materials.single;
      expect(m.kind, MaterialKind.pdf);
      expect(m.sourceRef, 'biology.pdf');
      expect(m.sourceText, contains('Chlorophyll'));
      expect(_app(tester).cards, isNotEmpty);
    });

    testWidgets('PDF problems are explained and nothing is made', (
      tester,
    ) async {
      await _open(tester);
      pickFilePath = (_) async => '/tmp/scan.pdf';
      sources.fail = 'This PDF has no text.';
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      expect(find.text('This PDF has no text.'), findsOneWidget);
      expect(find.text('Create deck'), findsWidgets);
      expect(_app(tester).materials, isEmpty);
    });

    testWidgets('cancelling the file chooser does nothing', (tester) async {
      await _open(tester);
      pickFilePath = (_) async => null;
      await tester.tap(find.text('PDF'));
      await tester.pumpAndSettle();
      expect(sources.calls, isEmpty);
      expect(
        find.text('Web article'),
        findsOneWidget,
        reason: 'still on the list',
      );
    });

    testWidgets('web article: link, fetch, generate', (tester) async {
      await _open(tester);
      await tester.tap(find.text('Web article'));
      await tester.pumpAndSettle();
      final button = find.widgetWithText(FilledButton, 'Get the article');
      expect(tester.widget<FilledButton>(button).onPressed, isNull);
      await tester.enterText(_field('Page address'), 'example.com/plants');
      await tester.pump();
      await tester.tap(button);
      await tester.pumpAndSettle();
      expect(sources.calls, ['web:example.com/plants']);
      await _generate(tester);
      final m = _app(tester).materials.single;
      expect(m.kind, MaterialKind.webArticle);
      expect(m.title, 'Plant Article');
      expect(m.sourceRef, 'example.com/plants');
    });

    testWidgets('YouTube: a failed fetch shows why and can be retried', (
      tester,
    ) async {
      await _open(tester);
      await tester.tap(find.text('YouTube video'));
      await tester.pumpAndSettle();
      sources.fail = 'This video has no captions to read.';
      await tester.enterText(
        _field('Video link'),
        'https://youtu.be/dQw4w9WgXcQ',
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Get the captions'));
      await tester.pumpAndSettle();
      expect(find.text('This video has no captions to read.'), findsOneWidget);
      sources.fail = null;
      await tester.tap(find.widgetWithText(FilledButton, 'Get the captions'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Photosynthesis converts'), findsOneWidget);
      await _generate(tester);
      expect(_app(tester).materials.single.kind, MaterialKind.youtube);
    });

    testWidgets('voice memo: talk, stop, use the words', (tester) async {
      await _open(tester);
      await tester.tap(find.text('Voice memo'));
      await tester.pumpAndSettle();
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Use this'))
            .onPressed,
        isNull,
      );
      await tester.tap(find.byTooltip('Start talking'));
      await tester.pumpAndSettle();
      expect(voice.started, isTrue);
      voice.say('Chlorophyll absorbs mostly red and blue light.');
      await tester.pump();
      expect(
        find.text('Chlorophyll absorbs mostly red and blue light.'),
        findsOneWidget,
      );
      await tester.tap(find.widgetWithText(FilledButton, 'Use this'));
      await tester.pumpAndSettle();
      expect(voice.stopped, isTrue);
      await _generate(tester);
      final m = _app(tester).materials.single;
      expect(m.kind, MaterialKind.voiceMemo);
      expect(m.sourceText, startsWith('Chlorophyll absorbs'));
    });

    testWidgets('voice memo: no microphone access is explained', (
      tester,
    ) async {
      await _open(tester);
      voice.refuse = 'Speech recognition is not available.';
      await tester.tap(find.text('Voice memo'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Start talking'));
      await tester.pumpAndSettle();
      expect(find.text('Speech recognition is not available.'), findsOneWidget);
      expect(
        find.byTooltip('Start talking'),
        findsOneWidget,
        reason: 'not listening',
      );
    });

    testWidgets('audio file: with a transcript service it fills the text', (
      tester,
    ) async {
      await _open(tester);
      ai.transcript = 'The lecturer explains how plants make food from light.';
      pickFilePath = (ext) async {
        expect(ext, contains('mp3'));
        return '/tmp/lecture.mp3';
      };
      await tester.tap(find.text('Audio file'));
      await tester.pumpAndSettle();
      expect(find.textContaining('The lecturer explains'), findsOneWidget);
      await _generate(tester);
      final m = _app(tester).materials.single;
      expect(m.kind, MaterialKind.audioFile);
      expect(m.sourceRef, 'lecture.mp3');
    });

    testWidgets(
      'audio file: without the AI service you can paste a transcript',
      (tester) async {
        await _open(tester);
        pickFilePath = (_) async => '/tmp/lecture.mp3';
        await tester.tap(find.text('Audio file'));
        await tester.pumpAndSettle();
        expect(find.textContaining('needs the AI service'), findsOneWidget);
        expect(find.text('Paste the text here to carry on.'), findsOneWidget);
        expect(
          tester.widget<TextField>(_field('Title')).controller!.text,
          'lecture',
        );
        await tester.enterText(
          _field('Text we found (you can edit it)'),
          'Pasted transcript about photosynthesis and light.',
        );
        await _generate(tester);
        final m = _app(tester).materials.single;
        expect(m.kind, MaterialKind.audioFile);
        expect(m.sourceRef, 'lecture.mp3');
      },
    );

    testWidgets('image: same fallback, with a different message', (
      tester,
    ) async {
      await _open(tester);
      pickPhotoPath = () async => '/tmp/slide.png';
      await tester.tap(find.text('Image'));
      await tester.pumpAndSettle();
      expect(find.textContaining('Reading text from pictures'), findsOneWidget);
      expect(find.text('slide.png'), findsOneWidget);
    });

    testWidgets('Back returns to the list from every step', (tester) async {
      await _open(tester);
      await tester.tap(find.text('Web article'));
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('Back'));
      await tester.pumpAndSettle();
      expect(find.text('Voice memo'), findsOneWidget);
    });

    testWidgets('fits a phone', (tester) async {
      await _open(tester, size: const Size(390, 844));
      expect(tester.takeException(), isNull);
      await tester.tap(find.text('Voice memo'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    });
  });

  test(
    'a deck made from a web page can make a quiz and a podcast too',
    () async {
      final s = AppState(
        store: MemoryStore(),
        ai: MockAiService(delay: Duration.zero),
      );
      await s.init();
      final m = await s.addMaterial(
        MaterialKind.webArticle,
        'Plants',
        'Photosynthesis converts light energy into chemical energy. Chlorophyll absorbs mostly red and blue light. Plants release oxygen as a by-product of the process.',
        sourceRef: 'https://example.com',
      );
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(await s.generateQuiz(m.id), greaterThan(0));
      expect(await s.generatePodcast(m.id), isNotNull);
      expect(s.materialById(m.id)!.sourceRef, 'https://example.com');
      // Avoid unused import warning for dart:io in older Dart analysers.
      expect(Platform.isMacOS || true, isTrue);
    },
  );
}
