import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/tokens.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'deck_list_parts.dart';
import 'desk.dart';
import 'library_screen.dart';
import 'quiz_screen.dart';
import '../theme/app_color_scheme.dart';

class QuizzesPage extends StatefulWidget {
  const QuizzesPage({super.key});
  @override
  State<QuizzesPage> createState() => _QuizzesPageState();
}

class _QuizzesPageState extends State<QuizzesPage> {
  final _search = TextEditingController();
  bool _needsOnly = false;
  final Set<String> _generating = {};

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _generate(AppState s, StudyMaterial m) async {
    if (s.cardsFor(m.id).isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(content: Text('Add flashcards to this deck first.')),
        );
      return;
    }
    setState(() => _generating.add(m.id));
    await s.generateQuiz(m.id);
    if (mounted) setState(() => _generating.remove(m.id));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _search.text.trim().toLowerCase();
    bool match(StudyMaterial m) =>
        m.status == MaterialStatus.ready &&
        (q.isEmpty || m.title.toLowerCase().contains(q));
    final readyAll = [
      for (final m in s.materials)
        if (m.status == MaterialStatus.ready && m.quiz.isNotEmpty) m,
    ];
    final needAll = [
      for (final m in s.materials)
        if (m.status == MaterialStatus.ready && m.quiz.isEmpty) m,
    ];
    final ready = [
      for (final m in readyAll)
        if (match(m)) m,
    ];
    final need = [
      for (final m in needAll)
        if (match(m)) m,
    ];
    final showReady = !_needsOnly && ready.isNotEmpty;
    final showNeed = need.isNotEmpty;

    Widget list;
    if (s.materials.isEmpty) {
      list = Padding(
        padding: EdgeInsets.symmetric(vertical: Space.xxl),
        child: Center(
          child: Text(
            'Create a deck to take a quiz.',
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
        ),
      );
    } else if (!showReady && !showNeed && q.isNotEmpty) {
      list = NoMatches(what: 'decks', query: _search.text.trim());
    } else {
      list = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (showReady)
            Container(
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(Radii.card),
                border: Border.all(color: context.colors.outlineVariant),
              ),
              clipBehavior: Clip.antiAlias,
              child: Column(
                children: [
                  for (var i = 0; i < ready.length; i++) ...[
                    if (i > 0)
                      Divider(height: 1, color: context.colors.outlineVariant),
                    _readyRow(context, ready[i]),
                  ],
                ],
              ),
            ),
          if (showReady && showNeed) const SizedBox(height: Space.md),
          if (showNeed)
            for (var i = 0; i < need.length; i++) ...[
              if (i > 0) const SizedBox(height: Space.sm),
              _needRow(context, s, need[i]),
            ],
        ],
      );
    }

    return DeckListScaffold(
      eyebrow: 'Quizzes / All decks',
      title: 'Put your understanding to work.',
      sub: 'Choose a deck and check what you know.',
      chips: [
        ToolbarChip(
          label: 'Ready · ${readyAll.length}',
          selected: !_needsOnly,
          onTap: () => setState(() => _needsOnly = false),
        ),
        ToolbarChip(
          label: 'Needs a quiz · ${needAll.length}',
          selected: _needsOnly,
          onTap: () => setState(() => _needsOnly = true),
        ),
      ],
      search: DeckSearch(
        controller: _search,
        hint: 'Search quiz decks',
        onChanged: (_) => setState(() {}),
      ),
      list: list,
      showToolbar: readyAll.length + needAll.length > 4,
    );
  }

  String _where(AppState s, StudyMaterial m) {
    final cards = s.cardsFor(m.id).length;
    return '$cards ${cards == 1 ? 'card' : 'cards'}';
  }

  Widget _readyRow(BuildContext context, StudyMaterial m) {
    final s = context.read<AppState>();
    final n = m.quiz.length;
    return DeckRow(
      title: m.title,
      detail: '${_where(s, m)} · $n ${n == 1 ? 'question' : 'questions'}',
      onOpen: () => openDeck(context, m.id),
      trailing: [
        DeskButton(
          label: 'Take quiz',
          icon: Icons.play_arrow_outlined,
          primary: true,
          onPressed: () => openQuiz(context, materialId: m.id),
        ),
      ],
    );
  }

  Widget _needRow(BuildContext context, AppState s, StudyMaterial m) =>
      Container(
        decoration: BoxDecoration(
          color: context.colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.colors.outlineVariant),
        ),
        child: DeckRow(
          title: m.title,
          detail: '${_where(s, m)} · 0 questions · Generate a quiz to begin.',
          trailing: [
            DeskButton(
              label: 'Generate quiz',
              icon: Icons.add,
              busy: _generating.contains(m.id),
              onPressed: () => _generate(s, m),
            ),
          ],
        ),
      );
}
