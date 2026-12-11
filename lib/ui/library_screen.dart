import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../domain/models.dart';
import '../domain/sample.dart';
import '../state/app_state.dart';
import 'create_material_sheet.dart';
import 'common.dart';
import 'context_menu.dart';
import 'deck_actions.dart';
import 'folders_tab.dart';
import 'material_detail_screen.dart';
import 'study_screen.dart';

IconData kindIcon(MaterialKind k) => sourceIcon(k);

/// Plain-words name for where a deck's material came from.
String kindLabel(MaterialKind k) => switch (k) {
  MaterialKind.textNote => 'Text note',
  MaterialKind.pdf => 'PDF',
  MaterialKind.webArticle => 'Web article',
  MaterialKind.youtube => 'YouTube video',
  MaterialKind.voiceMemo => 'Voice memo',
  MaterialKind.audioFile => 'Audio file',
  MaterialKind.videoFile => 'Video file',
  MaterialKind.image => 'Image',
};

/// Opens a deck's page.
void openDeck(BuildContext context, String materialId) => Navigator.of(context)
    .push(
      MaterialPageRoute(
        builder: (_) => MaterialDetailScreen(materialId: materialId),
      ),
    );

/// Dashboard tab listing every deck, newest first, optionally filtered by
/// a search [query] on the deck title.
class AllDecksTab extends StatelessWidget {
  const AllDecksTab({super.key, this.query = ''});
  final String query;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = query.trim().toLowerCase();
    final decks = q.isEmpty
        ? s.materials
        : s.materials.where((m) => m.title.toLowerCase().contains(q)).toList();
    return ListView(
      padding: contentPadding(
        context,
        top: 8,
        bottom: 100,
        maxWidth: kWideContentMaxWidth,
      ),
      children: [
        if (!s.loaded)
          const Padding(
            padding: EdgeInsets.all(Space.xxl),
            child: Center(child: CircularProgressIndicator()),
          )
        else if (s.materials.isEmpty)
          const EmptyLibrary()
        else if (decks.isEmpty)
          NoMatches(what: 'decks', query: query.trim())
        else
          CardGrid(children: [for (final m in decks) DeckTile(m: m)]),
      ],
    );
  }
}

/// "No decks match “abc”" message for an empty search result.
class NoMatches extends StatelessWidget {
  const NoMatches({super.key, required this.what, required this.query});
  final String what;
  final String query;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xxl),
    child: Column(
      children: [
        const Icon(Icons.search_off, size: 44, color: NauwooColors.muted),
        const SizedBox(height: Space.compact),
        Text(
          'No $what match "$query"',
          textAlign: TextAlign.center,
          style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        ),
      ],
    ),
  );
}

class EmptyLibrary extends StatelessWidget {
  const EmptyLibrary({super.key});

  Widget _step(IconData icon, String title, String body) => Expanded(
    child: Column(
      children: [
        CircleAvatar(
          radius: 20,
          backgroundColor: NauwooColors.tint,
          child: Icon(icon, size: 20, color: NauwooColors.accent),
        ),
        const SizedBox(height: Space.sm),
        Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
        const SizedBox(height: 2),
        Text(
          body,
          textAlign: TextAlign.center,
          style: const TextStyle(color: NauwooColors.muted, fontSize: 12),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.xxl),
    child: Column(
      children: [
        const Icon(Icons.auto_awesome, size: 48, color: NauwooColors.mintDeep),
        const SizedBox(height: Space.compact),
        const Text(
          'Create your first deck',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: Space.xs),
        const Text(
          'Paste notes and Nauwoo turns them into flashcards.',
          textAlign: TextAlign.center,
          style: TextStyle(color: NauwooColors.muted),
        ),
        const SizedBox(height: 20),
        Wrap(
          spacing: 12,
          runSpacing: 10,
          alignment: WrapAlignment.center,
          children: [
            FilledButton.icon(
              onPressed: () => showCreateMaterialSheet(context),
              icon: const Icon(Icons.add, size: 18),
              label: const Text('Add notes'),
              style: FilledButton.styleFrom(
                backgroundColor: NauwooColors.accent,
              ),
            ),
            OutlinedButton.icon(
              onPressed: () async {
                final s = context.read<AppState>();
                final m = await s.addTextNote(sampleDeckTitle, sampleDeckText);
                if (context.mounted) openDeck(context, m.id);
              },
              icon: const Icon(Icons.science_outlined, size: 18),
              label: const Text('Try a sample deck'),
            ),
          ],
        ),
        const SizedBox(height: Space.xl),
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _step(Icons.edit_note, '1. Add', 'Paste or write your notes'),
              _step(
                Icons.style_outlined,
                '2. Study',
                'Flip cards, rate recall',
              ),
              _step(
                Icons.trending_up,
                '3. Remember',
                'Reviews space themselves',
              ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// One deck in a list or grid: title, exam date, delete, and counts. Pages
/// add their own action through [footer] (e.g. "Study now").
class DeckTile extends StatelessWidget {
  const DeckTile({super.key, required this.m, this.footer});
  final StudyMaterial m;
  final Widget? footer;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final processing = m.status == MaterialStatus.processing;
    final due = s.dueCards(materialId: m.id).length;
    final cards = s.cardsFor(m.id).length;
    return ContextMenuRegion(
      actions: [
        if (!processing)
          MenuAction('Open', Icons.open_in_new, () => openDeck(context, m.id)),
        if (!processing && due > 0)
          MenuAction(
            'Study $due due ${due == 1 ? 'card' : 'cards'}',
            Icons.style_outlined,
            () => openStudy(context, materialId: m.id),
          ),
        if (!processing)
          MenuAction(
            'Add to folder…',
            Icons.create_new_folder_outlined,
            () => showFolderPickerSheet(context, m.id),
          ),
        MenuAction(
          'Delete deck',
          Icons.delete_outline,
          () => confirmDeleteDeck(context, s, m),
          destructive: true,
        ),
      ],
      child: SoftCard(
        onTap: processing ? null : () => openDeck(context, m.id),
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.compact,
          Space.sm,
          Space.compact,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: Text(
                      m.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                        height: 1.25,
                      ),
                    ),
                  ),
                ),
                if (m.examDate != null) ...[
                  const SizedBox(width: Space.sm),
                  Padding(
                    padding: const EdgeInsets.only(top: Space.xs),
                    child: ExamBadge(m.examDate!),
                  ),
                ],
                IconButton(
                  tooltip: 'Delete deck',
                  visualDensity: VisualDensity.compact,
                  iconSize: 18,
                  color: NauwooColors.muted,
                  onPressed: () => confirmDeleteDeck(context, s, m),
                  icon: const Icon(Icons.delete_outline),
                ),
              ],
            ),
            const SizedBox(height: Space.sm),
            Padding(
              padding: const EdgeInsets.only(right: Space.sm),
              child: processing
                  ? const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Skeleton(width: 56, height: 12),
                            SizedBox(width: Space.sm),
                            Skeleton(width: 72, height: 12),
                          ],
                        ),
                        SizedBox(height: Space.sm),
                        Text(
                          'Reading your material…',
                          style: TextStyle(
                            color: NauwooColors.muted,
                            fontSize: 12,
                          ),
                        ),
                      ],
                    )
                  : DeckMeta(
                      hasNotes: m.notes.isNotEmpty,
                      cards: cards,
                      questions: m.quiz.length,
                    ),
            ),
            if (footer != null)
              Padding(
                padding: const EdgeInsets.only(
                  top: Space.compact,
                  right: Space.sm,
                ),
                child: footer,
              ),
          ],
        ),
      ),
    );
  }
}
