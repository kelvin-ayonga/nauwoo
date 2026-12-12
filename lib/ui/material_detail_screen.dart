import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/layout.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../domain/stats.dart';
import '../state/app_state.dart';
import 'card_editor_screen.dart';
import 'common.dart';
import 'exam_date_dialog.dart';
import 'context_menu.dart';
import 'deck_actions.dart';
import 'deck_analytics.dart';
import 'deck_dialogs.dart';
import 'ai_origin_banner.dart';
import 'desk.dart';
import 'folders_tab.dart';
import 'markdown_lite.dart';
import 'occlusion.dart';
import 'podcast_player.dart';
import 'podcasts_page.dart';
import 'quiz_screen.dart';
import 'study_screen.dart';
import 'tutor_chat.dart';
import '../theme/app_color_scheme.dart';

enum DeckTab { notes, flashcards, quiz, tutor, podcast, analytics }

/// Lets a pushed page (the study screen) ask the deck page to switch tab.
final deckTabRequests = ValueNotifier<DeckTab?>(null);

/// A deck: who it is and how far along, then tabs for notes, flashcards, quiz,
/// the AI tutor, podcasts and analytics.
class MaterialDetailScreen extends StatefulWidget {
  const MaterialDetailScreen({
    super.key,
    required this.materialId,
    this.initialTab = DeckTab.notes,
  });
  final String materialId;
  final DeckTab initialTab;

  @override
  State<MaterialDetailScreen> createState() => _MaterialDetailScreenState();
}

class _MaterialDetailScreenState extends State<MaterialDetailScreen> {
  late DeckTab _tab = widget.initialTab;

  @override
  void initState() {
    super.initState();
    deckTabRequests.addListener(_onTabRequest);
  }

  @override
  void dispose() {
    deckTabRequests.removeListener(_onTabRequest);
    super.dispose();
  }

  void _onTabRequest() {
    final t = deckTabRequests.value;
    if (t == null || !mounted) return;
    deckTabRequests.value = null;
    setState(() => _tab = t);
  }

  Future<void> _pickExamDate(AppState s, StudyMaterial m) async {
    final pick = await showExamDateDialog(
      context,
      now: s.now,
      current: m.examDate,
    );
    if (pick != null) await s.setExamDate(m.id, pick.date);
  }

  Widget _optionsMenu(AppState s, StudyMaterial m) => PopupMenuButton<String>(
    tooltip: 'Deck options',
    icon: const Icon(Icons.more_horiz),
    padding: EdgeInsets.zero,
    onSelected: (v) async {
      switch (v) {
        case 'share':
          await shareDeck(context, m);
        case 'settings':
          await showStudySettings(context, m);
        case 'rename':
          await showRenameDeck(context, m);
        case 'export':
          await showExportDeck(context, m);
        case 'move':
          await showMoveDeck(context, m);
        case 'delete':
          final deleted = await confirmDeleteDeck(context, s, m);
          if (deleted && mounted) Navigator.pop(context);
      }
    },
    itemBuilder: (_) {
      PopupMenuItem<String> item(
        String v,
        IconData icon,
        String label, {
        bool danger = false,
      }) {
        final c = danger
            ? Theme.of(context).colorScheme.error
            : context.colors.onSurface;
        return PopupMenuItem(
          value: v,
          child: Row(
            children: [
              Icon(icon, size: 18, color: c),
              const SizedBox(width: Space.compact),
              Text(label, style: TextStyle(color: c)),
            ],
          ),
        );
      }

      return [
        item('share', Icons.ios_share, 'Share'),
        item('settings', Icons.tune, 'Study settings'),
        item('rename', Icons.edit_outlined, 'Rename'),
        item('export', Icons.download_outlined, 'Export'),
        item('move', Icons.drive_file_move_outline, 'Move'),
        const PopupMenuDivider(),
        item('delete', Icons.delete_outline, 'Delete', danger: true),
      ];
    },
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final m = s.materialById(widget.materialId);
    if (m == null) return const Scaffold(body: SizedBox());
    final stats = s.statsFor(m.id);
    final side = sidePadding(
      context,
      min: deskWide(context) ? Space.xl + 8 : Space.md,
      maxWidth: kDeckMaxWidth,
    );
    final body = switch (_tab) {
      DeckTab.notes => _NotesTab(deck: m),
      DeckTab.flashcards => _FlashcardsTab(deck: m),
      DeckTab.quiz => _QuizTab(deck: m),
      DeckTab.tutor => TutorChat(
        materialId: m.id,
        onViewNotes: () => setState(() => _tab = DeckTab.notes),
      ),
      DeckTab.podcast => _PodcastTab(deck: m),
      DeckTab.analytics => DeckAnalytics(deck: m),
    };
    return DeskFrame(
      where: 'Learning workspace',
      compactBar: AppBar(actions: [_optionsMenu(s, m)]),
      panel: true,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _Head(
              deck: m,
              stats: stats,
              tab: _tab,
              side: side,
              onTab: (t) => setState(() => _tab = t),
              onExam: () => _pickExamDate(s, m),
              menu: deskWide(context) ? _optionsMenu(s, m) : null,
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(side, Space.lg, side, Space.xl),
              child: body,
            ),
          ],
        ),
      ),
    );
  }
}

/// Widest the deck page's content gets.
const double kDeckMaxWidth = 1280;

/// Two letters standing in for a cover: the first letters of the first two
/// words that are not articles.
String monogram(String title) {
  const skip = {'the', 'a', 'an', 'of', 'and'};
  final words = title
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty && !skip.contains(w.toLowerCase()))
      .toList();
  if (words.isEmpty) return '··';
  if (words.length == 1) {
    final w = words.first;
    return (w.length > 1 ? w.substring(0, 2) : w).toUpperCase();
  }
  return '${words[0][0]}${words[1][0]}'.toUpperCase();
}

class _Head extends StatelessWidget {
  const _Head({
    required this.deck,
    required this.stats,
    required this.tab,
    required this.side,
    required this.onTab,
    required this.onExam,
    required this.menu,
  });
  final StudyMaterial deck;
  final DeckStats stats;
  final DeckTab tab;
  final double side;
  final ValueChanged<DeckTab> onTab;
  final VoidCallback onExam;
  final Widget? menu;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final folders = s.foldersOf(deck.id);
    final lastStudied = s.lastStudied(deck.id);
    final wide = deskWide(context);
    final where = folders.isEmpty
        ? 'Unsorted'
        : folders.map((f) => f.name).join(', ');
    final exam = deck.examDate;

    final crumb = Row(
      children: [
        if (wide)
          TextButton.icon(
            onPressed: () => Navigator.of(context).maybePop(),
            icon: const Icon(Icons.arrow_back),
            label: const Text('Library'),
          ),
        if (wide) const SizedBox(width: Space.md),
        Expanded(
          child: Align(
            alignment: Alignment.centerLeft,
            child: InkWell(
              onTap: () => showFolderPickerSheet(context, deck.id),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: Space.md),
                child: Text(
                  wide
                      ? '${where.toUpperCase()} / SELECTED DECK'
                      : where.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
          ),
        ),
        TextButton(
          onPressed: onExam,
          child: Text(
            exam == null
                ? 'Set exam date'
                : 'Exam ${shortDate(exam, year: true)}',
          ),
        ),
        ?menu,
      ],
    );

    final cover = Container(
      width: 52,
      height: 52,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: context.colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(Radii.sm),
        border: Border.all(color: context.colors.primary),
      ),
      child: Text(
        monogram(deck.title),
        style: context.text.labelLarge!.copyWith(
          color: context.colors.onSurface,
        ),
      ),
    );

    final title = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(deck.title, style: context.text.headlineLarge!),
        const SizedBox(height: Space.sm),
        Text(
          '${deck.kind.source} · Created ${shortDate(deck.createdAt, year: true)}'
          ' · Last studied '
          '${lastStudied == null ? '—' : formatLastStudied(lastStudied, s.now)}',
          style: TextStyle(color: context.colors.onSurfaceVariant),
        ),
      ],
    );

    final progress = Column(
      crossAxisAlignment: wide
          ? CrossAxisAlignment.end
          : CrossAxisAlignment.start,
      children: [
        Text(
          stats.masteryLabel.toUpperCase(),
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          '${stats.mastered} / ${stats.total} mastered · ${stats.reviewed} reviewed',
          style: TextStyle(color: context.colors.onSurfaceVariant),
        ),
      ],
    );

    return Container(
      color: context.colors.surface,
      padding: EdgeInsets.fromLTRB(side, Space.md, side, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          crumb,
          const SizedBox(height: Space.md),
          LayoutBuilder(
            builder: (context, box) {
              final row = box.maxWidth >= 720;
              return row
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        cover,
                        const SizedBox(width: Space.md),
                        Expanded(child: title),
                        const SizedBox(width: Space.lg),
                        progress,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            cover,
                            const SizedBox(width: Space.md),
                            Expanded(child: title),
                          ],
                        ),
                        const SizedBox(height: Space.md),
                        Align(alignment: Alignment.centerLeft, child: progress),
                      ],
                    );
            },
          ),
          const SizedBox(height: Space.lg),
          _TabStrip(
            tab: tab,
            onTab: onTab,
            cards: stats.total,
            questions: deck.quiz.length,
          ),
        ],
      ),
    );
  }
}

class _TabStrip extends StatelessWidget {
  const _TabStrip({
    required this.tab,
    required this.onTab,
    required this.cards,
    required this.questions,
  });
  final DeckTab tab;
  final ValueChanged<DeckTab> onTab;
  final int cards;
  final int questions;

  static const _labels = {
    DeckTab.notes: ('Notes', Icons.description_outlined),
    DeckTab.flashcards: ('Flashcards', Icons.layers_outlined),
    DeckTab.quiz: ('Quiz', Icons.checklist),
    DeckTab.tutor: ('AI Tutor', Icons.auto_awesome),
    DeckTab.podcast: ('Podcast', Icons.headphones),
    DeckTab.analytics: ('Analytics', Icons.bar_chart),
  };

  @override
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      border: Border(bottom: BorderSide(color: context.colors.outlineVariant)),
    ),
    child: SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          for (final t in DeckTab.values)
            Semantics(
              button: true,
              selected: t == tab,
              child: InkWell(
                onTap: () => onTab(t),
                child: AnimatedContainer(
                  duration: Motion.fast,
                  margin: const EdgeInsets.only(right: Space.lg),
                  padding: const EdgeInsets.symmetric(vertical: Space.md),
                  decoration: BoxDecoration(
                    border: Border(
                      bottom: BorderSide(
                        color: t == tab
                            ? context.colors.primary
                            : Colors.transparent,
                        width: 2,
                      ),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        _labels[t]!.$2,
                        size: 18,
                        color: t == tab
                            ? context.colors.onSurface
                            : context.colors.onSurfaceVariant,
                      ),
                      const SizedBox(width: Space.sm),
                      Text(
                        _labels[t]!.$1,
                        style: TextStyle(
                          fontWeight: t == tab
                              ? FontWeight.w700
                              : FontWeight.w400,
                          color: t == tab
                              ? context.colors.onSurface
                              : context.colors.onSurfaceVariant,
                        ),
                      ),
                      if (t == DeckTab.flashcards && cards > 0) ...[
                        const SizedBox(width: Space.sm),
                        Text('$cards', style: _count(context, t == tab)),
                      ],
                      if (t == DeckTab.quiz && questions > 0) ...[
                        const SizedBox(width: Space.sm),
                        Text('$questions', style: _count(context, t == tab)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    ),
  );

  TextStyle _count(BuildContext context, bool on) => TextStyle(
    color: on ? context.colors.onSurface : context.colors.onSurfaceVariant,
    fontWeight: on ? FontWeight.w700 : FontWeight.w400,
  );
}

/// Main column and side column; stacks them when there is not room.
class _TwoColumn extends StatelessWidget {
  const _TwoColumn({required this.main, required this.side});
  final Widget main;
  final Widget side;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) => box.maxWidth >= 860
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: main),
              const SizedBox(width: Space.lg),
              SizedBox(width: 320, child: side),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              main,
              const SizedBox(height: Space.lg),
              side,
            ],
          ),
  );
}

class _Empty extends StatelessWidget {
  const _Empty({
    required this.icon,
    required this.title,
    required this.body,
    required this.actions,
  });
  final IconData icon;
  final String title;
  final String body;
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(Space.xl),
    child: Column(
      children: [
        Icon(icon, size: 40, color: context.colors.secondary),
        const SizedBox(height: Space.compact),
        Text(title, style: context.text.titleMedium!),
        const SizedBox(height: Space.xs),
        Text(body, style: TextStyle(color: context.colors.onSurfaceVariant)),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          alignment: WrapAlignment.center,
          children: actions,
        ),
      ],
    ),
  );
}

// ---- Notes ------------------------------------------------------------------

class _NotesTab extends StatefulWidget {
  const _NotesTab({required this.deck});
  final StudyMaterial deck;
  @override
  State<_NotesTab> createState() => _NotesTabState();
}

class _NotesTabState extends State<_NotesTab> {
  bool _writing = false;

  /// Rewrites the notes with the AI; the old notes come back with Undo.
  Future<void> _regenerate(AppState s) async {
    final old = widget.deck.notes;
    setState(() => _writing = true);
    final ok = await s.regenerateNotes(widget.deck.id);
    if (!mounted) return;
    setState(() => _writing = false);
    if (!ok) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Add some text to this deck first.')),
        );
      return;
    }
    showUndo(
      context,
      'Notes rewritten',
      onUndo: () => s.updateNotes(widget.deck.id, old),
    );
  }

  bool _editing = false;
  late final _text = TextEditingController(text: widget.deck.notes);

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _save(AppState s) async {
    await s.updateNotes(widget.deck.id, _text.text);
    if (mounted) setState(() => _editing = false);
  }

  /// Headings in the notes, for the contents list.
  List<String> _headings(String notes) => [
    for (final l in notes.split('\n'))
      if (l.startsWith('#')) l.replaceFirst(RegExp(r'^#+\s*'), '').trim(),
  ].where((h) => h.isNotEmpty).take(8).toList();

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = widget.deck;
    final notes = deck.notes;
    final cards = s.cardsFor(deck.id).length;

    if (_editing) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Headline(
            title: 'Edit your notes.',
            sub: 'Use ## for headings and - for bullet points.',
          ),
          const SizedBox(height: Space.lg),
          TextField(
            controller: _text,
            minLines: 12,
            maxLines: 30,
            decoration: InputDecoration(
              hintText: 'Use ## for headings and - for bullet points',
              filled: true,
              fillColor: context.colors.surfaceContainerLowest,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: Space.md),
          Row(
            mainAxisAlignment: MainAxisAlignment.end,
            children: [
              DeskButton(
                label: 'Cancel',
                onPressed: () => setState(() {
                  _text.text = notes;
                  _editing = false;
                }),
              ),
              const SizedBox(width: Space.sm),
              DeskButton(
                label: 'Save notes',
                primary: true,
                onPressed: () => _save(s),
              ),
            ],
          ),
        ],
      );
    }
    if (notes.isEmpty && deck.status == MaterialStatus.processing) {
      return const Panel(child: SkeletonLines(lines: 6));
    }
    if (notes.isEmpty) {
      return _Empty(
        icon: Icons.description_outlined,
        title: 'No notes yet',
        body: 'Write your own, or add text to this deck.',
        actions: [
          DeskButton(
            label: _writing ? 'Writing…' : 'Generate with AI',
            icon: Icons.auto_awesome,
            primary: true,
            onPressed: _writing ? null : () => _regenerate(s),
          ),
          DeskButton(
            label: 'Write notes',
            onPressed: () => setState(() => _editing = true),
          ),
        ],
      );
    }
    final headings = _headings(notes);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title: 'Read for understanding.',
          sub:
              'Simplified with the Feynman technique, not a verbatim '
              'transcript. Editable.',
          actions: [
            DeskButton(
              label: _writing ? 'Writing…' : 'Rewrite with AI',
              icon: Icons.auto_awesome,
              onPressed: _writing ? null : () => _regenerate(s),
            ),
            DeskButton(
              label: 'Edit',
              icon: Icons.edit_outlined,
              onPressed: () => setState(() {
                _text.text = notes;
                _editing = true;
              }),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (deck.offline['notes'] case final why?) ...[
          AiOriginBanner(
            what: 'These notes',
            reason: why,
            onRetry: () => s.retryWithAi(deck.id, 'notes'),
          ),
          const SizedBox(height: Space.lg),
        ],
        _TwoColumn(
          main: Panel(
            padding: const EdgeInsets.all(Space.xl),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Eyebrow('Study notes / Feynman synthesis'),
                const SizedBox(height: Space.md),
                MarkdownLite(notes),
              ],
            ),
          ),
          side: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('In these notes'),
                    const SizedBox(height: Space.sm),
                    if (headings.isEmpty)
                      Text(
                        'These notes have no headings yet.',
                        style: TextStyle(
                          color: context.colors.onSurfaceVariant,
                        ),
                      )
                    else
                      for (var i = 0; i < headings.length; i++)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: Space.sm,
                          ),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                (i + 1).toString().padLeft(2, '0'),
                                style: context.text.labelSmall!.copyWith(
                                  color: context.colors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: Space.compact),
                              Expanded(child: Text(headings[i])),
                            ],
                          ),
                        ),
                    const Divider(height: Space.xl),
                    Text(
                      'Use these ideas in $cards '
                      '${cards == 1 ? 'flashcard' : 'flashcards'} and '
                      '${deck.quiz.length} quiz '
                      '${deck.quiz.length == 1 ? 'question' : 'questions'}.',
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              Panel(
                tint: true,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Eyebrow('Source / ${deck.kind.source}'),
                    if (deck.sourceRef.isNotEmpty) ...[
                      const SizedBox(height: Space.sm),
                      Text(
                        deck.sourceRef,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w500),
                      ),
                    ],
                    const SizedBox(height: Space.sm),
                    Text(
                      'Created ${shortDate(deck.createdAt, year: true)}',
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              const Eyebrow('A question to carry forward'),
              const SizedBox(height: Space.sm),
              Text(
                'How would you explain this to a friend in one minute?',
                style: context.text.titleMedium!,
              ),
              const SizedBox(height: Space.sm),
              ArrowLink(
                'Explore with AI Tutor',
                onTap: () => deckTabRequests.value = DeckTab.tutor,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

// ---- Flashcards -------------------------------------------------------------

Future<void> _openEditor(
  BuildContext context,
  String materialId, {
  Flashcard? editing,
}) async {
  final created = await Navigator.of(context).push<int>(
    MaterialPageRoute(
      builder: (_) =>
          CardEditorScreen(materialId: materialId, editing: editing),
    ),
  );
  if (created != null && created > 0 && context.mounted) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Added $created ${created == 1 ? 'card' : 'cards'}.'),
        ),
      );
  }
}

Future<void> _confirmDeleteCard(
  BuildContext context,
  AppState s,
  Flashcard c,
) async {
  final ok = await confirmAction(
    context,
    title: 'Delete this card?',
    message: 'The card will be deleted from the deck.',
  );
  if (!ok || !context.mounted) return;
  final removed = await s.removeCardGroup(c);
  final n = removed.cards.length;
  if (!context.mounted) return;
  showUndo(
    context,
    n == 1 ? 'Card deleted' : '$n related cards deleted',
    onUndo: () => s.restore(removed),
    onExpire: () => s.purge(removed),
  );
}

const _pageSize = 10;

class _FlashcardsTab extends StatefulWidget {
  const _FlashcardsTab({required this.deck});
  final StudyMaterial deck;
  @override
  State<_FlashcardsTab> createState() => _FlashcardsTabState();
}

class _FlashcardsTabState extends State<_FlashcardsTab> {
  bool _generating = false;
  CardLevel? _level;
  String _query = '';
  int _page = 0;

  Future<void> _generate(AppState s) async {
    setState(() => _generating = true);
    final n = await s.generateFlashcards(widget.deck.id);
    if (!mounted) return;
    setState(() => _generating = false);
    if (n == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Nothing to generate cards from yet. Write notes first.',
            ),
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = widget.deck;
    final cards = s.cardsFor(deck.id);
    final due = s.dueCards(materialId: deck.id).length;
    final st = s.statsFor(deck.id);
    final q = _query.trim().toLowerCase();
    final shown = [
      for (final c in cards)
        if ((_level == null || c.level == _level) &&
            (q.isEmpty ||
                c.front.toLowerCase().contains(q) ||
                c.back.toLowerCase().contains(q)))
          c,
    ];
    final pages = (shown.length / _pageSize).ceil();
    final page = _page.clamp(0, pages == 0 ? 0 : pages - 1);
    final from = page * _pageSize;
    final slice = shown.skip(from).take(_pageSize).toList();
    String two(int n) => n.toString().padLeft(2, '0');

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title: 'Make the ideas stick.',
          sub:
              '${cards.length} ${cards.length == 1 ? 'card' : 'cards'} · '
              '${st.reviewed} reviewed'
              '${st.reviewed == 0 && cards.isNotEmpty ? ' · All cards are new to you.' : ''}',
          actions: [
            DeskButton(
              label: 'Export',
              icon: Icons.download_outlined,
              onPressed: () => showExportDeck(context, deck),
            ),
            DeskButton(
              label: 'Add card',
              icon: Icons.add,
              onPressed: () => _openEditor(context, deck.id),
            ),
            if (cards.isEmpty)
              DeskButton(
                label: 'Generate flashcards',
                icon: Icons.auto_awesome,
                busy: _generating,
                onPressed: () => _generate(s),
              ),
            DeskButton(
              label: due == 0
                  ? 'Study'
                  : 'Study $due due ${due == 1 ? 'card' : 'cards'}',
              icon: Icons.play_arrow,
              primary: true,
              onPressed: cards.isEmpty
                  ? null
                  : () => openStudy(context, materialId: deck.id),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (deck.offline['cards'] case final why?) ...[
          AiOriginBanner(
            what: 'These flashcards',
            reason: why,
            onRetry: () => s.retryWithAi(deck.id, 'cards'),
          ),
          const SizedBox(height: Space.lg),
        ],
        if (cards.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: Space.xl),
            child: Center(
              child: Text(
                'No flashcards yet.',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
            ),
          )
        else ...[
          LayoutBuilder(
            builder: (context, box) {
              final chips = Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  FilterChipButton(
                    label: 'All ${cards.length}',
                    selected: _level == null,
                    onTap: () => setState(() {
                      _level = null;
                      _page = 0;
                    }),
                  ),
                  for (final l in CardLevel.values)
                    FilterChipButton(
                      label: '${l.label} ${st.count(l)}',
                      selected: _level == l,
                      onTap: () => setState(() {
                        _level = l;
                        _page = 0;
                      }),
                    ),
                ],
              );
              final search = SizedBox(
                width: box.maxWidth >= 760 ? 300 : double.infinity,
                child: TextField(
                  onChanged: (v) => setState(() {
                    _query = v;
                    _page = 0;
                  }),
                  decoration: InputDecoration(
                    hintText: 'Search questions and answers',
                    prefixIcon: const Icon(Icons.search, size: 18),
                    isDense: true,
                    filled: true,
                    fillColor: context.colors.surfaceContainerLowest,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.md),
                      borderSide: BorderSide(
                        color: context.colors.outlineVariant,
                      ),
                    ),
                    enabledBorder: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.md),
                      borderSide: BorderSide(
                        color: context.colors.outlineVariant,
                      ),
                    ),
                  ),
                ),
              );
              return box.maxWidth >= 760
                  ? Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Expanded(child: chips),
                        search,
                      ],
                    )
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        chips,
                        const SizedBox(height: Space.sm),
                        search,
                      ],
                    );
            },
          ),
          const SizedBox(height: Space.md),
          Container(
            decoration: BoxDecoration(
              color: context.colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(color: context.colors.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Container(
                  color: context.colors.surfaceContainer,
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.md + 4,
                    vertical: Space.compact,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'QUESTION & ANSWER / ORIGINAL ORDER',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: context.text.labelSmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (shown.isNotEmpty)
                        Text(
                          'CARDS ${two(from + 1)}–${two(from + slice.length)} OF ${shown.length}',
                          style: context.text.labelSmall!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                if (slice.isEmpty)
                  Padding(
                    padding: EdgeInsets.all(Space.xl),
                    child: Center(
                      child: Text(
                        'No cards match.',
                        style: TextStyle(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                for (var i = 0; i < slice.length; i++) ...[
                  Divider(height: 1, color: context.colors.outlineVariant),
                  _CardTile(
                    index: from + i + 1,
                    card: slice[i],
                    onEdit: () =>
                        _openEditor(context, deck.id, editing: slice[i]),
                    onDelete: () => _confirmDeleteCard(context, s, slice[i]),
                  ),
                ],
                Divider(height: 1, color: context.colors.outlineVariant),
                Padding(
                  padding: const EdgeInsets.all(Space.md),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Showing ${slice.length} of ${shown.length} cards',
                          style: context.text.bodyMedium!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      if (pages > 1) ...[
                        TextButton.icon(
                          onPressed: page > 0
                              ? () => setState(() => _page = page - 1)
                              : null,
                          icon: const Icon(Icons.chevron_left),
                          label: const Text('Previous'),
                        ),
                        TextButton.icon(
                          onPressed: page < pages - 1
                              ? () => setState(() => _page = page + 1)
                              : null,
                          icon: const Icon(Icons.chevron_right),
                          iconAlignment: IconAlignment.end,
                          label: const Text('Next'),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'STUDY / ${s.socratic ? 'SOCRATIC GUIDANCE ON' : 'SOCRATIC GUIDANCE OFF'}',
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
              ArrowLink(
                'Ask tutor about a card',
                onTap: () => deckTabRequests.value = DeckTab.tutor,
              ),
            ],
          ),
        ],
      ],
    );
  }
}

class _CardTile extends StatelessWidget {
  const _CardTile({
    required this.index,
    required this.card,
    required this.onEdit,
    required this.onDelete,
  });
  final int index;
  final Flashcard card;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final isImage =
        card.type == CardType.imageOcclusion && card.imageName != null;
    return ContextMenuRegion(
      actions: [
        MenuAction('Edit', Icons.edit_outlined, onEdit),
        MenuAction('Delete', Icons.delete_outline, onDelete, destructive: true),
      ],
      child: InkWell(
        onTap: onEdit,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md + 4,
            Space.compact,
            4,
            Space.compact,
          ),
          child: Row(
            children: [
              SizedBox(
                width: 36,
                child: Text(
                  index.toString().padLeft(2, '0'),
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (isImage) ...[
                SizedBox(
                  width: 72,
                  child: OcclusionView(
                    imagePath: s.mediaPath(card.imageName!),
                    aspect: card.imageAspect ?? 1,
                    masks: card.masks,
                    target: card.maskIndex ?? 0,
                    revealed: false,
                  ),
                ),
                const SizedBox(width: Space.compact),
              ],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      card.front,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      card.back,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              SizedBox(
                width: 96,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      cardTypeLabel(card.type).toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Row(
                      children: [
                        CircleAvatar(
                          radius: 3,
                          backgroundColor: levelColor(context, card.level),
                        ),
                        const SizedBox(width: Space.sm),
                        Flexible(
                          child: Text(
                            card.level.label,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              PopupMenuButton<String>(
                tooltip: 'Card options',
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---- Quiz -------------------------------------------------------------------

class _QuizTab extends StatefulWidget {
  const _QuizTab({required this.deck});
  final StudyMaterial deck;
  @override
  State<_QuizTab> createState() => _QuizTabState();
}

class _QuizTabState extends State<_QuizTab> {
  bool _busy = false;
  bool _showKey = true;
  bool _shuffle = false;
  final _open = <String>{};

  Future<void> _generate(AppState s) async {
    if (s.cardsFor(widget.deck.id).isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Add flashcards to this deck first.')),
        );
      return;
    }
    setState(() => _busy = true);
    await s.generateQuiz(widget.deck.id);
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _add(AppState s) async {
    final q = s.blankQuestion();
    if (await showQuestionEditDialog(context, q)) {
      await s.addQuizQuestion(widget.deck.id, q);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final quiz = widget.deck.quiz;
    final results = s.quizResults
        .where((r) => r.materialId == widget.deck.id)
        .toList();
    if (quiz.isEmpty) {
      return _Empty(
        icon: Icons.checklist,
        title: 'No quiz yet',
        body: 'Make a multiple-choice quiz from this deck.',
        actions: [
          DeskButton(
            label: 'Generate quiz',
            icon: Icons.auto_awesome,
            primary: true,
            busy: _busy,
            onPressed: () => _generate(s),
          ),
          DeskButton(
            label: 'Add question',
            icon: Icons.add,
            onPressed: () => _add(s),
          ),
        ],
      );
    }
    final best = results.isEmpty
        ? null
        : (results.map((r) => r.score).reduce((a, b) => a > b ? a : b) * 100)
              .round();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title: 'Put your understanding to work.',
          sub:
              '${quiz.length} multiple-choice '
              '${quiz.length == 1 ? 'question' : 'questions'} · '
              '${results.isEmpty ? 'Not attempted yet.' : 'Best $best%'}',
          actions: [
            DeskButton(
              label: 'Regenerate',
              icon: Icons.refresh,
              busy: _busy,
              onPressed: () => _generate(s),
            ),
            DeskButton(
              label: 'Add question',
              icon: Icons.add,
              onPressed: () => _add(s),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (widget.deck.offline['quiz'] case final why?) ...[
          AiOriginBanner(
            what: 'This quiz',
            reason: why,
            onRetry: () => s.retryWithAi(widget.deck.id, 'quiz'),
          ),
          const SizedBox(height: Space.lg),
        ],
        _TwoColumn(
          main: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  FilterChipButton(
                    label: 'All questions ${quiz.length}',
                    selected: true,
                    onTap: () {},
                  ),
                  const Spacer(),
                  InkWell(
                    onTap: () => setState(() => _showKey = !_showKey),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            _showKey
                                ? Icons.check_box_outlined
                                : Icons.check_box_outline_blank,
                            size: 16,
                            color: context.colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: Space.sm),
                          Text(
                            'SHOW ANSWER KEY',
                            style: context.text.labelSmall!.copyWith(
                              color: context.colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              for (var i = 0; i < quiz.length; i++)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.compact),
                  child: _QuestionCard(
                    index: i,
                    question: quiz[i],
                    showKey: _showKey,
                    open: _open.contains(quiz[i].id),
                    onToggle: () => setState(() {
                      if (!_open.remove(quiz[i].id)) _open.add(quiz[i].id);
                    }),
                    onEdit: () async {
                      if (await showQuestionEditDialog(context, quiz[i])) {
                        await s.saveQuizQuestion(quiz[i]);
                      }
                    },
                    onDelete: () async {
                      final ok = await confirmAction(
                        context,
                        title: 'Delete this question?',
                        message: 'The quiz question will be deleted.',
                      );
                      if (ok) {
                        await s.deleteQuizQuestion(widget.deck.id, quiz[i].id);
                      }
                    },
                  ),
                ),
            ],
          ),
          side: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Panel(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Eyebrow('Start a session'),
                    const SizedBox(height: Space.sm),
                    Text('A fresh check-in', style: context.text.titleLarge!),
                    const SizedBox(height: Space.sm),
                    Text(
                      'Work through all ${quiz.length} questions at your own pace.',
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                    const Divider(height: Space.xl),
                    _SettingRow(
                      label: 'Questions',
                      child: Text(
                        '${quiz.length}',
                        style: context.text.labelSmall!.copyWith(
                          color: context.colors.onSurface,
                        ),
                      ),
                    ),
                    _SettingRow(
                      label: 'Shuffle',
                      child: _Toggle(
                        on: _shuffle,
                        onTap: () => setState(() => _shuffle = !_shuffle),
                      ),
                    ),
                    _SettingRow(
                      label: 'Socratic guidance',
                      child: _Toggle(
                        on: s.socratic,
                        onTap: () => s.setSocratic(!s.socratic),
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    Align(
                      alignment: Alignment.centerLeft,
                      child: DeskButton(
                        label: 'Start quiz',
                        icon: Icons.arrow_forward,
                        primary: true,
                        onPressed: () => openQuiz(
                          context,
                          materialId: widget.deck.id,
                          shuffle: _shuffle,
                        ),
                      ),
                    ),
                    const SizedBox(height: Space.md),
                    Text(
                      'Hints, reveal and explanations are available when you '
                      'need them.',
                      style: context.text.bodyMedium!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: Space.md),
              Text(
                results.isEmpty
                    ? 'No quiz results yet. Your first attempt will begin '
                          'building your learning history.'
                    : '${results.length} '
                          '${results.length == 1 ? 'attempt' : 'attempts'} · '
                          'last ${(results.last.score * 100).round()}% in '
                          '${clock(results.last.seconds)}',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _SettingRow extends StatelessWidget {
  const _SettingRow({required this.label, required this.child});
  final String label;
  final Widget child;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.sm),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        child,
      ],
    ),
  );
}

/// A small On/Off button for session options.
class _Toggle extends StatelessWidget {
  const _Toggle({required this.on, required this.onTap});
  final bool on;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    toggled: on,
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.sm),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.compact,
          vertical: 14,
        ),
        decoration: BoxDecoration(
          color: on
              ? context.colors.secondaryContainer
              : context.colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Radii.sm),
          border: Border.all(
            color: on ? context.colors.primary : context.colors.outlineVariant,
          ),
        ),
        child: Text(
          on ? 'On' : 'Off',
          style: context.text.titleSmall!.copyWith(
            color: on
                ? context.colors.primary
                : context.colors.onSurfaceVariant,
          ),
        ),
      ),
    ),
  );
}

class _QuestionCard extends StatelessWidget {
  const _QuestionCard({
    required this.index,
    required this.question,
    required this.showKey,
    required this.open,
    required this.onToggle,
    required this.onEdit,
    required this.onDelete,
  });
  final int index;
  final QuizQuestion question;
  final bool showKey;
  final bool open;
  final VoidCallback onToggle;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final q = question;
    String two(int n) => n.toString().padLeft(2, '0');
    return Panel(
      padding: const EdgeInsets.fromLTRB(
        Space.lg,
        Space.md,
        Space.sm,
        Space.md,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(child: Eyebrow('Question ${two(index + 1)}')),
              TextButton(onPressed: onEdit, child: const Text('Edit')),
              TextButton(
                onPressed: onToggle,
                child: Text(open ? 'Collapse' : 'Expand'),
              ),
              PopupMenuButton<String>(
                tooltip: 'Question options',
                icon: const Icon(Icons.more_horiz),
                onSelected: (v) => v == 'edit' ? onEdit() : onDelete(),
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'edit', child: Text('Edit')),
                  PopupMenuItem(value: 'delete', child: Text('Delete')),
                ],
              ),
            ],
          ),
          Padding(
            padding: const EdgeInsets.only(right: Space.md),
            child: Text(q.question, style: context.text.titleMedium!),
          ),
          const SizedBox(height: Space.compact),
          for (var o = 0; o < q.options.length; o++)
            if (open || (showKey && o == q.correctIndex))
              Padding(
                padding: const EdgeInsets.only(bottom: 8, right: Space.md),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      showKey && o == q.correctIndex
                          ? Icons.check_circle
                          : Icons.radio_button_unchecked,
                      size: 16,
                      color: showKey && o == q.correctIndex
                          ? context.status.success
                          : context.colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: Space.sm),
                    Expanded(
                      child: Text(
                        q.options[o],
                        style: TextStyle(
                          fontWeight: showKey && o == q.correctIndex
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: showKey && o == q.correctIndex
                              ? context.status.success
                              : context.colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

// ---- Podcast ----------------------------------------------------------------

class _PodcastTab extends StatefulWidget {
  const _PodcastTab({required this.deck});
  final StudyMaterial deck;
  @override
  State<_PodcastTab> createState() => _PodcastTabState();
}

class _PodcastTabState extends State<_PodcastTab> {
  bool _busy = false;

  Future<void> _generate() async {
    setState(() => _busy = true);
    await generatePodcastFlow(context, materialId: widget.deck.id);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final podcasts = s.podcastsFor(widget.deck.id)
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final latest = podcasts.isEmpty ? null : podcasts.first;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title: 'Another way into the ideas.',
          sub: latest == null
              ? 'Turn this deck into a conversation you can listen to.'
              : '${latest.offlineReason == null ? 'AI Study Podcast' : 'Study podcast (not AI)'} · A conversation with Jill and Jack.',
          actions: [
            if (latest != null)
              DeskButton(
                label: 'Copy transcript',
                icon: Icons.copy,
                onPressed: () => copyTranscript(context, latest),
              ),
            DeskButton(
              label: _busy ? 'Writing…' : 'Generate podcast',
              icon: Icons.mic_none,
              primary: latest == null,
              busy: _busy,
              onPressed: _generate,
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        if (latest?.offlineReason case final why?) ...[
          AiOriginBanner(
            what: 'This audio lesson',
            reason: why,
            onRetry: () => s.retryPodcast(latest!.id),
          ),
          const SizedBox(height: Space.lg),
        ],
        if (latest == null && !_busy)
          const _Empty(
            icon: Icons.headphones,
            title: 'No podcasts for this deck yet',
            body: 'Generate one and listen while you do something else.',
            actions: [],
          ),
        if (latest != null)
          PodcastPlayer(
            key: ValueKey(latest.id),
            podcastId: latest.id,
            embedded: true,
          ),
        if (podcasts.length > 1) ...[
          const SizedBox(height: Space.lg),
          const Eyebrow('Earlier episodes'),
          const SizedBox(height: Space.sm),
          ListGroup(
            children: [
              for (final p in podcasts.skip(1)) PodcastRow(podcast: p),
            ],
          ),
        ],
      ],
    );
  }
}
