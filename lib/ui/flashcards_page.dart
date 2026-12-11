import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../domain/stats.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'deck_list_parts.dart';
import 'desk.dart';
import 'library_screen.dart';
import 'nav_menu.dart';
import 'study_screen.dart';

/// Decks ready to study, and decks that still need cards generated.
class FlashcardsPage extends StatefulWidget {
  const FlashcardsPage({super.key});
  @override
  State<FlashcardsPage> createState() => _FlashcardsPageState();
}

class _FlashcardsPageState extends State<FlashcardsPage> {
  final _search = TextEditingController();
  Folder? _folder;
  bool _needsOnly = false;
  final Set<String> _generating = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _generate(AppState s, StudyMaterial m) async {
    setState(() => _generating.add(m.id));
    final n = await s.generateFlashcards(m.id);
    if (!mounted) return;
    setState(() => _generating.remove(m.id));
    if (n == 0) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'Nothing to generate cards from yet. Add notes to this deck first.',
            ),
          ),
        );
    }
  }

  String _where(AppState s, StudyMaterial m) {
    final folders = s.foldersOf(m.id);
    return folders.isEmpty ? 'Unsorted' : folders.first.name;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _search.text.trim().toLowerCase();
    final all = [
      for (final m in s.materials)
        if (m.status == MaterialStatus.ready) m,
    ];
    final decks = [
      for (final m in all)
        if ((q.isEmpty || m.title.toLowerCase().contains(q)) &&
            (_folder == null || m.folderIds.contains(_folder!.id)))
          m,
    ];
    final ready = decks.where((m) => s.cardsFor(m.id).isNotEmpty).toList();
    final needCards = decks.where((m) => s.cardsFor(m.id).isEmpty).toList();
    final readyAll = all.where((m) => s.cardsFor(m.id).isNotEmpty).length;
    final needAll = all.length - readyAll;
    final dueCards = s.dueCards();
    final stats = DeckStats.of(s.cards);
    final showReady = !_needsOnly && ready.isNotEmpty;
    final showNeeds = needCards.isNotEmpty;

    Widget list;
    if (s.materials.isEmpty) {
      list = const Padding(
        padding: EdgeInsets.symmetric(vertical: Space.xxl),
        child: Center(
          child: Text(
            'Create a deck to start studying.',
            style: TextStyle(color: NauwooColors.muted),
          ),
        ),
      );
    } else if (decks.isEmpty) {
      list = NoMatches(what: 'decks', query: _search.text.trim());
    } else {
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showReady)
            DeckListPanel(
              left: 'Deck / original order',
              right: 'Due / total',
              rows: [for (final m in ready) _readyRow(context, s, m)],
            ),
          if (showReady && showNeeds) const SizedBox(height: Space.md),
          if (showNeeds)
            DeckListPanel(
              left: 'Generate cards',
              right:
                  '${needCards.length} ${needCards.length == 1 ? 'deck' : 'decks'}',
              rows: [
                for (final m in needCards)
                  DeckRow(
                    title: m.title,
                    detail: '${_where(s, m)} · No cards yet',
                    onOpen: () => openDeck(context, m.id),
                    trailing: [
                      DeskButton(
                        label: 'Generate flashcards',
                        icon: Icons.add,
                        busy: _generating.contains(m.id),
                        onPressed: () => _generate(s, m),
                      ),
                    ],
                  ),
              ],
            ),
        ],
      );
    }

    final due = dueCards.length;
    return DeckListScaffold(
      eyebrow: 'Flashcards / All decks',
      title: 'Make room for recall.',
      sub: 'All your flashcards, across your learning workspace.',
      actions: [
        if (due > 0)
          DeskButton(
            label: 'Study all due',
            icon: Icons.play_arrow_outlined,
            primary: true,
            onPressed: () => openStudy(context),
          ),
      ],
      stats: [
        ('Cards due', '$due'),
        ('Total cards', '${s.cards.length}'),
        ('Study decks', '$readyAll'),
      ],
      chips: [
        ToolbarChip(
          label: 'Ready to study · $readyAll',
          selected: !_needsOnly,
          onTap: () => setState(() => _needsOnly = false),
        ),
        if (needAll > 0)
          ToolbarChip(
            label: 'Needs cards · $needAll',
            selected: _needsOnly,
            onTap: () => setState(() => _needsOnly = true),
          ),
        FilterDropdown<Folder>(
          allLabel: 'All folders',
          options: s.sortedFolders,
          value: _folder,
          onChanged: (f) => setState(() => _folder = f),
          labelOf: (f) => f.name,
        ),
      ],
      search: DeckSearch(
        controller: _search,
        hint: 'Search decks',
        onChanged: (_) => setState(() {}),
      ),
      list: list,
      rail: [
        RailCard(
          caption: 'Your next session',
          children: [
            const Text(
              'A little practice, a lasting idea.',
              style: TextStyle(
                fontSize: 24,
                fontWeight: FontWeight.w400,
                height: 1.25,
                color: NauwooColors.ink,
              ),
            ),
            const SizedBox(height: Space.md),
            Text(
              due == 0
                  ? 'Nothing is due right now. Choose a deck to review ahead.'
                  : 'Review the $due ${due == 1 ? 'card' : 'cards'} due today, '
                        'or choose one deck to focus on.',
              style: const TextStyle(color: NauwooColors.muted, height: 1.4),
            ),
            const Divider(height: Space.lg * 1.5, color: NauwooColors.line),
            const Text(
              'Due cards are a study queue, not your total inventory.',
              style: TextStyle(height: 1.4),
            ),
          ],
        ),
        RailCard(
          caption: 'Learning snapshot',
          children: [
            Text(
              '${stats.count(CardLevel.unfamiliar)} unfamiliar · '
              '${stats.count(CardLevel.familiar)} familiar',
            ),
            const SizedBox(height: Space.sm),
            Text(
              '${stats.count(CardLevel.learning)} learning · '
              '${stats.count(CardLevel.mastered)} mastered',
              style: const TextStyle(color: NauwooColors.muted),
            ),
            const SizedBox(height: Space.md),
            ArrowLink(
              'View global analytics',
              onTap: () => askShell(
                context,
                const ShellRequest(page: NavItem.analytics),
              ),
            ),
          ],
        ),
      ],
      footerLeft:
          '${s.materials.length} ${s.materials.length == 1 ? 'deck' : 'decks'} / '
          '${s.cards.length} ${s.cards.length == 1 ? 'card' : 'cards'} in your library',
    );
  }

  Widget _readyRow(BuildContext context, AppState s, StudyMaterial m) {
    final due = s.dueCards(materialId: m.id).length;
    final total = s.cardsFor(m.id).length;
    final questions = m.quiz.length;
    return DeckRow(
      title: m.title,
      detail:
          '${_where(s, m)} · $questions ${questions == 1 ? 'question' : 'questions'}',
      onOpen: () => openDeck(context, m.id),
      trailing: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.end,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '$due due',
              style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w600),
            ),
            Text(
              '$total total',
              style: const TextStyle(
                fontSize: Type.body,
                color: NauwooColors.muted,
              ),
            ),
          ],
        ),
        const SizedBox(width: Space.md),
        DeskButton(
          label: 'Study',
          icon: Icons.play_arrow_outlined,
          onPressed: () => openStudy(context, materialId: m.id),
        ),
      ],
    );
  }
}
