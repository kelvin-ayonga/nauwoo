// Temporary: opens a chosen screen with seeded data for visual checks.
// Usage: flutter run -t lib/main_demo.dart --dart-define=SCREEN=<name>
// Pages: library folders my-decks flashcards quizzes podcasts analytics focus
// Deck tabs: deck-notes deck-flashcards deck-quiz deck-tutor deck-podcast deck-analytics
// Other: folder folder-edit study study-plain quiz quiz-plain podcast editor-image
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'core/tokens.dart';

import 'package:flutter/rendering.dart';
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import 'ai/ai_service.dart';
import 'core/dark_mode.dart';
import 'core/theme.dart';
import 'theme/app_theme.dart';
import 'data/store.dart';
import 'domain/models.dart';
import 'services/speech.dart';
import 'state/app_state.dart';
import 'ui/card_editor_screen.dart';
import 'ui/folders_tab.dart';
import 'ui/analytics_page.dart';
import 'ui/deck_dialogs.dart';
import 'ui/home_shell.dart';
import 'ui/material_detail_screen.dart';
import 'ui/nav_menu.dart';
import 'ui/podcast_player.dart';
import 'ui/quiz_screen.dart';
import 'ui/study_screen.dart';

const _rawScreen = String.fromEnvironment('SCREEN', defaultValue: 'library');
final _screen = _rawScreen.replaceAll('-dark', '');

const _food =
    'Food costing defines the core goals of a food business. Ingredients are grouped into direct ingredients and minor ingredients. Hidden costs include packaging, delivery and napkins. Revenue is all money made from sales before expenses. Gross profit is revenue minus the cost of sales. Net profit is gross profit minus all other business expenses.';
const _mind =
    'Cognitive debt builds when speed replaces understanding. Teams ship quickly but cannot explain how the system works. Intent debt appears when the reasons behind decisions are lost. Paying it down needs written reasoning and regular review.';

/// Draws a labelled diagram so image occlusion has something to hide.
Future<String> _diagram() async {
  const w = 900.0, h = 540.0;
  final rec = ui.PictureRecorder();
  final c = Canvas(rec);
  c.drawRect(
    const Rect.fromLTWH(0, 0, w, h),
    Paint()..color = const Color(0xFFF4F8FF),
  );
  void box(Rect r, Color col, String label) {
    c.drawRRect(
      RRect.fromRectAndRadius(r, const Radius.circular(Radii.sheet)),
      Paint()..color = col,
    );
    final tp = TextPainter(
      text: TextSpan(
        text: label,
        style: const TextStyle(color: Colors.white, fontSize: 36),
      ),
      textDirection: TextDirection.ltr,
    )..layout(maxWidth: r.width - 20);
    tp.paint(c, r.center - Offset(tp.width / 2, tp.height / 2));
  }

  box(
    const Rect.fromLTWH(60, 60, 360, 150),
    const Color(0xFF2BB5A0),
    'Nucleus',
  );
  box(
    const Rect.fromLTWH(480, 60, 360, 150),
    const Color(0xFFFF6B35),
    'Ribosome',
  );
  box(
    const Rect.fromLTWH(60, 330, 360, 150),
    const Color(0xFF6C5CE7),
    'Mitochondria',
  );
  box(
    const Rect.fromLTWH(480, 330, 360, 150),
    const Color(0xFFF5A623),
    'Golgi body',
  );
  final img = await rec.endRecording().toImage(w.toInt(), h.toInt());
  final bytes = (await img.toByteData(format: ui.ImageByteFormat.png))!;
  final dir = await getTemporaryDirectory();
  final f = File('${dir.path}/demo_diagram.png');
  await f.writeAsBytes(bytes.buffer.asUint8List());
  return f.path;
}

Future<(AppState, Map<String, String>)> _seed() async {
  final real = DateTime.now();
  var t = real.subtract(const Duration(days: 16));
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => t,
  );
  await s.init();
  final ids = <String, String>{};
  Future<StudyMaterial> deck(
    String title,
    String text, {
    MaterialKind kind = MaterialKind.textNote,
  }) async {
    final m = await s.addTextNote(title, text);
    await Future<void>.delayed(const Duration(milliseconds: 60));
    return m;
  }

  final food = await deck('Food Costing Foundation', _food);
  final mind = await deck('Cognitive & Intent Debt', _mind);
  final claude = await deck(
    'Claude Code Course',
    'Capital of France :: Paris\nCapital of Kenya :: Nairobi\nThe {{c1::heart}} pumps {{c2::blood}}.',
  );
  final empty = StudyMaterial(
    id: 'empty',
    title: "Safaricom's 2026 Final Dividend Payment",
    kind: MaterialKind.pdf,
    createdAt: real,
    sourceText: '',
  );
  s.materials.insert(0, empty);
  ids
    ..['food'] = food.id
    ..['mind'] = mind.id
    ..['claude'] = claude.id
    ..['empty'] = empty.id;

  // Two weeks of study history so levels, retention and charts have data.
  final foodCards = s.cardsFor(food.id);
  for (var day = 0; day < 15; day++) {
    t = real.subtract(Duration(days: 15 - day));
    final n = (day * 5 + 3) % 7 + 1;
    for (var i = 0; i < n && i < foodCards.length; i++) {
      final r = [
        Rating.familiar,
        Rating.mastered,
        Rating.learning,
        Rating.unfamiliar,
      ][(day + i) % 4];
      await s.rate(foodCards[(day + i) % foodCards.length], r);
    }
    if (day.isEven) await s.addFocusMinutes(25 * (1 + day % 3));
  }
  t = real;
  food.examDate = DateTime(real.year, real.month + 1, 3);
  mind.examDate = DateTime(real.year, real.month, real.day + 6);
  await s.generateQuiz(food.id);
  await s.generateQuiz(claude.id);
  await s.generatePodcast(food.id);
  await s.generatePodcast(mind.id);
  await s.recordQuizResult(
    materialId: food.id,
    correct: 7,
    total: 9,
    seconds: 214,
  );
  await s.recordQuizResult(
    materialId: claude.id,
    correct: 2,
    total: 4,
    seconds: 95,
  );

  final path = await _diagram();
  await s.addImageOcclusion(food.id, path, 900 / 540, const [
    OcclusionMask(
      60 / 900,
      60 / 540,
      420 / 900,
      210 / 540,
      question: "Which structure holds the cell's DNA?",
      answer: 'Nucleus',
    ),
    OcclusionMask(480 / 900, 330 / 540, 840 / 900, 480 / 540),
  ]);

  final science = (await s.addFolder(
    'AI Learning',
    colorIndex: 1,
    iconKey: 'atom',
    description: 'Everything about AI tools and thinking.',
  ))!;
  final trip = (await s.addFolder(
    'Japan Trip 2026',
    colorIndex: 5,
    iconKey: 'globe',
  ))!;
  await s.setDeckFolders(mind.id, {science.id});
  await s.setDeckFolders(claude.id, {science.id, trip.id});
  ids['folder'] = science.id;
  return (s, ids);
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  darkMode.value = _rawScreen.endsWith('-dark');
  final (s, ids) = await _seed();
  DeckTab tab(String name) => DeckTab.values.byName(name);
  Widget host(void Function(BuildContext) after, Widget child) =>
      _Host(after: after, child: child);
  Widget shell(NavItem i) =>
      HomeShell(initialItem: i, speech: SilentSpeech(speedUp: 20));
  Widget screenFor(String name) => switch (name) {
    'folders' => shell(NavItem.folders),
    'my-decks' => shell(NavItem.myDecks),
    'flashcards' => shell(NavItem.flashcards),
    'quizzes' => shell(NavItem.quizzes),
    'podcasts' => shell(NavItem.podcasts),
    'analytics' => shell(NavItem.analytics),
    'focus' => shell(NavItem.focus),
    'prefs' => shell(NavItem.settings),
    'garden' => const Scaffold(
      body: SafeArea(child: AnalyticsPage(initialView: 1)),
    ),
    'settings' => host(
      (c) => showStudySettings(c, s.materialById(ids['food']!)!),
      MaterialDetailScreen(
        materialId: ids['food']!,
        initialTab: DeckTab.analytics,
      ),
    ),
    'export' => host(
      (c) => showExportDeck(c, s.materialById(ids['food']!)!),
      MaterialDetailScreen(materialId: ids['food']!),
    ),
    final n when n.startsWith('deck-') => MaterialDetailScreen(
      materialId: ids['food']!,
      initialTab: tab(n.substring(5)),
    ),
    'folder' => FolderScreen(folderId: ids['folder']!),
    'folder-edit' => host(
      (c) => editFolderFlow(c, s, s.folderById(ids['folder']!)!),
      FolderScreen(folderId: ids['folder']!),
    ),
    'study' => host(
      (c) => openStudy(c, materialId: ids['food']!),
      shell(NavItem.flashcards),
    ),
    'study-plain' => host((c) {
      s.socratic = false;
      openStudy(c, materialId: ids['food']!);
    }, shell(NavItem.flashcards)),
    'quiz' => host(
      (c) => openQuiz(c, materialId: ids['food']!),
      shell(NavItem.quizzes),
    ),
    'quiz-plain' => host((c) {
      s.socratic = false;
      openQuiz(c, materialId: ids['food']!);
    }, shell(NavItem.quizzes)),
    'podcast' => host(
      (c) => openPodcast(
        c,
        s.podcastsFor(ids['food']!).first.id,
        speech: SilentSpeech(speedUp: 12),
      ),
      shell(NavItem.podcasts),
    ),
    'editor-image' => CardEditorScreen(
      materialId: ids['food']!,
      editing: s.cards.firstWhere((c) => c.type == CardType.imageOcclusion),
    ),
    _ => shell(NavItem.dashboard),
  };
  runApp(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light(),
        darkTheme: AppTheme.dark(),
        themeMode: darkMode.value ? ThemeMode.dark : ThemeMode.light,
        builder: (c, child) => RepaintBoundary(
          key: _shotKey,
          child: PaperBackground(child: child!),
        ),
        home: _screen == 'tour'
            ? _Tour(names: _tourNames, build: screenFor)
            : screenFor(_screen),
      ),
    ),
  );
}

class _Host extends StatefulWidget {
  const _Host({required this.after, required this.child});
  final void Function(BuildContext) after;
  final Widget child;
  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => widget.after(context));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

final _shotKey = GlobalKey();

const _tourNames = [
  'library',
  'prefs',
  'folders',
  'my-decks',
  'flashcards',
  'quizzes',
  'podcasts',
  'analytics',
  'garden',
  'focus',
  'folder',
  'folder-edit',
  'deck-notes',
  'deck-flashcards',
  'deck-quiz',
  'deck-tutor',
  'deck-podcast',
  'deck-analytics',
  'settings',
  'export',
  'study',
  'study-plain',
  'quiz',
  'podcast',
  'editor-image',
];

/// Shows each screen in turn and saves a PNG of it into the app's documents
/// folder (`tour/<name>.png`), so every page can be reviewed from one launch.
class _Tour extends StatefulWidget {
  const _Tour({required this.names, required this.build});
  final List<String> names;
  final Widget Function(String) build;
  @override
  State<_Tour> createState() => _TourState();
}

class _TourState extends State<_Tour> {
  String _current = '';

  @override
  void initState() {
    super.initState();
    _run();
  }

  Future<void> _run() async {
    final dir = Directory(
      '${(await getApplicationDocumentsDirectory()).path}/tour',
    );
    await dir.create(recursive: true);
    for (final n in widget.names) {
      if (!mounted) return;
      Navigator.of(context).popUntil((r) => r.isFirst);
      setState(() => _current = n);
      await Future<void>.delayed(const Duration(milliseconds: 3200));
      final boundary =
          _shotKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final img = await boundary.toImage(pixelRatio: 1);
      final bytes = await img.toByteData(format: ui.ImageByteFormat.png);
      await File('${dir.path}/$n.png')
          .writeAsBytes(bytes!.buffer.asUint8List());
    }
    await File('${dir.path}/DONE').writeAsString('done');
  }

  @override
  Widget build(BuildContext context) => _current.isEmpty
      ? const SizedBox()
      : KeyedSubtree(key: ValueKey(_current), child: widget.build(_current));
}
