import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'context_menu.dart';
import 'desk.dart';
import 'library_screen.dart';
import 'quiz_screen.dart';
import 'study_screen.dart';

/// Colours a folder can have; [Folder.colorIndex] indexes this list.
const folderColors = [
  Color(0xFF3A3D45),
  Color(0xFFC4714A),
  Color(0xFF6F7C8A),
  Color(0xFFA8A29E),
  Color(0xFFD9A441),
  Color(0xFFCB5A48),
  Color(0xFF4F89A8),
  Color(0xFF8A78B8),
];

/// Icons a folder can have; [Folder.iconKey] is a key of this map.
const folderIcons = <String, IconData>{
  'folder': Icons.folder_outlined,
  'book': Icons.menu_book_outlined,
  'science': Icons.science_outlined,
  'trending': Icons.trending_up,
  'language': Icons.translate,
  'atom': Icons.hub_outlined,
  'brain': Icons.psychology_outlined,
  'notes': Icons.article_outlined,
  'music': Icons.music_note_outlined,
  'globe': Icons.public,
  'code': Icons.code,
  'art': Icons.palette_outlined,
  'school': Icons.school_outlined,
  'idea': Icons.lightbulb_outline,
  'heart': Icons.favorite_border,
  'work': Icons.work_outline,
};

Color folderColor(Folder f) =>
    folderColors[f.colorIndex.clamp(0, folderColors.length - 1)];

IconData folderIcon(Folder f) =>
    folderIcons[f.iconKey] ?? Icons.folder_outlined;

/// Rounded square holding a folder's icon in its colour.
class FolderBadge extends StatelessWidget {
  const FolderBadge(this.folder, {super.key, this.size = 44});
  final Folder folder;
  final double size;

  @override
  Widget build(BuildContext context) => Container(
    width: size,
    height: size,
    decoration: BoxDecoration(
      color: folderColor(folder).withValues(alpha: 0.12),
      borderRadius: BorderRadius.circular(size * 0.28),
    ),
    child: Icon(
      folderIcon(folder),
      color: folderColor(folder),
      size: size * 0.5,
    ),
  );
}

/// Dashboard tab listing folders; each opens a [FolderScreen].
class FoldersTab extends StatelessWidget {
  const FoldersTab({super.key, this.query = ''});

  /// Filters folders by name when not empty.
  final String query;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = query.trim().toLowerCase();
    final folders = s.sortedFolders
        .where((f) => q.isEmpty || f.name.toLowerCase().contains(q))
        .toList();
    return ListView(
      padding: contentPadding(
        context,
        top: 8,
        bottom: 100,
        maxWidth: kWideContentMaxWidth,
      ),
      children: [
        Align(
          alignment: Alignment.centerLeft,
          child: OutlinedButton.icon(
            onPressed: () => createFolderFlow(context),
            icon: const Icon(Icons.create_new_folder_outlined),
            label: const Text('New folder'),
          ),
        ),
        const SizedBox(height: Space.compact),
        if (s.folders.isEmpty)
          const _EmptyFolders()
        else if (folders.isEmpty)
          NoMatches(what: 'folders', query: query.trim())
        else
          CardGrid(children: [for (final f in folders) _FolderTile(folder: f)]),
      ],
    );
  }
}

class _EmptyFolders extends StatelessWidget {
  const _EmptyFolders();
  @override
  Widget build(BuildContext context) => const Padding(
    padding: EdgeInsets.symmetric(vertical: Space.xxl),
    child: Column(
      children: [
        Icon(Icons.folder_open, size: 48, color: NauwooColors.mintDeep),
        SizedBox(height: Space.compact),
        Text(
          'No folders yet',
          style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
        ),
        SizedBox(height: Space.xs),
        Text(
          'Folders group decks together, like a course or a subject.',
          textAlign: TextAlign.center,
          style: TextStyle(color: NauwooColors.muted),
        ),
      ],
    ),
  );
}

void openFolder(BuildContext context, String folderId) => Navigator.of(context)
    .push(MaterialPageRoute(builder: (_) => FolderScreen(folderId: folderId)));

class _FolderTile extends StatelessWidget {
  const _FolderTile({required this.folder});
  final Folder folder;

  @override
  Widget build(BuildContext context) {
    final count = context.select<AppState, int>(
      (s) => s.decksIn(folder.id).length,
    );
    final s = context.read<AppState>();
    Future<void> act(String v) async {
      switch (v) {
        case 'open':
          openFolder(context, folder.id);
        case 'edit':
          await editFolderFlow(context, s, folder);
        case 'add':
          await showDeckPickerSheet(context, folder.id);
        case 'delete':
          await confirmDeleteFolder(context, s, folder);
      }
    }

    return ContextMenuRegion(
      actions: [
        MenuAction('Open', Icons.open_in_new, () => act('open')),
        MenuAction('Edit folder', Icons.edit_outlined, () => act('edit')),
        MenuAction(
          'Add decks',
          Icons.create_new_folder_outlined,
          () => act('add'),
        ),
        MenuAction(
          'Delete folder',
          Icons.delete_outline,
          () => act('delete'),
          destructive: true,
        ),
      ],
      child: SoftCard(
        onTap: () => openFolder(context, folder.id),
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.compact,
          Space.xs,
          Space.compact,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                FolderBadge(folder),
                const Spacer(),
                PopupMenuButton<String>(
                  tooltip: 'Folder options',
                  onSelected: act,
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'edit',
                      child: Text('Edit folder'),
                    ),
                    const PopupMenuItem(value: 'add', child: Text('Add decks')),
                    PopupMenuItem(
                      value: 'delete',
                      child: Text(
                        'Delete',
                        style: TextStyle(
                          color: Theme.of(context).colorScheme.error,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: Space.compact),
            Padding(
              padding: const EdgeInsets.only(right: Space.compact),
              child: Text(
                folder.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w700,
                  fontSize: 16,
                ),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              '$count ${count == 1 ? 'deck' : 'decks'}',
              style: const TextStyle(color: NauwooColors.muted, fontSize: 12),
            ),
            const SizedBox(height: Space.sm),
            const Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: EdgeInsets.only(right: Space.compact),
                child: Text(
                  'Click to view  ›',
                  style: TextStyle(color: NauwooColors.muted, fontSize: 12),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// A folder's page: its decks, with study and quiz shortcuts for the whole
/// folder, edit, delete, and an "Add decks" picker.
class FolderScreen extends StatelessWidget {
  const FolderScreen({super.key, required this.folderId});
  final String folderId;

  @override
  Widget build(BuildContext context) {
    if (context.watch<AppState>().folderById(folderId) == null) {
      // Deleted from under us (e.g. just confirmed): nothing to show.
      return const Scaffold(body: SizedBox());
    }
    return PaperBackground(
      child: Scaffold(
        appBar: AppBar(
          leading: const BackButton(),
          title: const Text(
            'Back to Folders',
            style: TextStyle(fontSize: 14, fontWeight: FontWeight.w400),
          ),
          centerTitle: false,
          titleSpacing: 0,
        ),
        body: FolderView(
          folderId: folderId,
          padding: contentPadding(
            context,
            top: 8,
            bottom: 48,
            maxWidth: kWideContentMaxWidth,
          ),
          onDeleted: () => Navigator.of(context).pop(),
        ),
      ),
    );
  }
}

class FolderView extends StatelessWidget {
  const FolderView({
    super.key,
    required this.folderId,
    required this.padding,
    this.onDeleted,
  });
  final String folderId;
  final EdgeInsets padding;

  /// Called after the folder is deleted from here.
  final VoidCallback? onDeleted;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final folder = s.folderById(folderId);
    // Deleted from under us (e.g. just confirmed): nothing to show.
    if (folder == null) return const SizedBox();
    final decks = s.decksIn(folderId);
    var flashcards = 0;
    var questions = 0;
    var due = 0;
    for (final m in decks) {
      flashcards += s.cardsFor(m.id).length;
      questions += m.quiz.length;
      due += s.dueCards(materialId: m.id).length;
    }
    return ListView(
      padding: padding,
      children: [
        const Eyebrow('Selected folder'),
        const SizedBox(height: Space.compact),
        Headline(
          title: folder.name,
          size: 36,
          sub:
              '${decks.length} ${decks.length == 1 ? 'deck' : 'decks'} · '
              'Created ${shortDate(folder.createdAt, year: true)}',
          actions: [
            DeskButton(
              label: 'Edit folder',
              icon: Icons.edit_outlined,
              onPressed: () => editFolderFlow(context, s, folder),
            ),
            DeskButton(
              label: 'Add decks',
              icon: Icons.add,
              primary: true,
              onPressed: () => showDeckPickerSheet(context, folderId),
            ),
            PopupMenuButton<String>(
              tooltip: 'More',
              onSelected: (_) async {
                if (await confirmDeleteFolder(context, s, folder) &&
                    context.mounted) {
                  onDeleted?.call();
                }
              },
              itemBuilder: (_) => const [
                PopupMenuItem(
                  value: 'delete',
                  child: Text(
                    'Delete folder',
                    style: TextStyle(color: Status.danger),
                  ),
                ),
              ],
              child: const _MoreLabel(),
            ),
          ],
        ),
        if (folder.description.isNotEmpty) ...[
          const SizedBox(height: Space.compact),
          Text(
            folder.description,
            style: const TextStyle(color: NauwooColors.muted),
          ),
        ],
        const SizedBox(height: Space.lg),
        _FolderStats(flashcards: flashcards, questions: questions, due: due),
        const SizedBox(height: Space.lg),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            DeskButton(
              label: 'Review all flashcards',
              icon: Icons.style_outlined,
              primary: true,
              onPressed: () => openStudy(context, folderId: folderId),
            ),
            DeskButton(
              label: 'Take all quizzes',
              icon: Icons.checklist,
              onPressed: () => openQuiz(context, folderId: folderId),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Expanded(
              child: Text(
                'In this folder',
                style: TextStyle(fontSize: 24, fontWeight: FontWeight.w400),
              ),
            ),
            Eyebrow('${decks.length} ${decks.length == 1 ? 'deck' : 'decks'}'),
          ],
        ),
        const SizedBox(height: Space.md),
        Panel(
          padding: EdgeInsets.zero,
          child: decks.isEmpty
              ? const Padding(
                  padding: EdgeInsets.symmetric(
                    vertical: 40,
                    horizontal: Space.lg,
                  ),
                  child: Center(
                    child: Column(
                      children: [
                        Icon(
                          Icons.folder_open,
                          size: 40,
                          color: NauwooColors.mintDeep,
                        ),
                        SizedBox(height: Space.compact),
                        Text(
                          'This folder is empty',
                          style: TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        SizedBox(height: Space.xs),
                        Text(
                          'Tap "Add decks" to put decks in it.',
                          style: TextStyle(color: NauwooColors.muted),
                        ),
                      ],
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < decks.length; i++) ...[
                      if (i > 0)
                        const Divider(height: 1, color: NauwooColors.line),
                      _FolderDeckRow(deck: decks[i], folderId: folderId),
                    ],
                  ],
                ),
        ),
        const SizedBox(height: Space.md),
        const Text(
          'Removing a deck from this folder keeps it in your library. '
          "Delete deck is available in the deck's More menu.",
          style: TextStyle(color: NauwooColors.muted),
        ),
      ],
    );
  }
}

/// The "More" button: looks like [DeskButton], opens a menu.
class _MoreLabel extends StatelessWidget {
  const _MoreLabel();
  @override
  Widget build(BuildContext context) => Container(
    height: 40,
    padding: const EdgeInsets.symmetric(horizontal: Space.md),
    decoration: BoxDecoration(
      color: NauwooColors.card,
      borderRadius: BorderRadius.circular(Radii.md),
      border: Border.all(color: NauwooColors.line),
    ),
    child: const Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.more_horiz, size: 18),
        SizedBox(width: Space.sm),
        Text('More', style: TextStyle(fontWeight: FontWeight.w500)),
      ],
    ),
  );
}

/// Flashcards, questions and cards due across the folder, between hairlines.
class _FolderStats extends StatelessWidget {
  const _FolderStats({
    required this.flashcards,
    required this.questions,
    required this.due,
  });
  final int flashcards;
  final int questions;
  final int due;

  Widget _cell(String label, int value) => Expanded(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: mono(color: NauwooColors.muted),
        ),
        const SizedBox(height: Space.sm),
        Text(
          '$value',
          style: const TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w300,
            height: 1.1,
          ),
        ),
      ],
    ),
  );

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: Space.md),
    decoration: const BoxDecoration(
      border: Border.symmetric(
        horizontal: BorderSide(color: NauwooColors.line),
      ),
    ),
    child: Row(
      children: [
        _cell('Flashcards', flashcards),
        _cell('Questions', questions),
        _cell('Cards due', due),
      ],
    ),
  );
}

String _initials(String title) {
  final words = title
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '··';
  if (words.length == 1) {
    final w = words.first;
    return w.substring(0, w.length >= 2 ? 2 : 1).toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

String _count(int n, String one, String many) => '$n ${n == 1 ? one : many}';

/// One deck in a folder: its source and size, how ready it is, and the two
/// things you can do with it here.
class _FolderDeckRow extends StatelessWidget {
  const _FolderDeckRow({required this.deck, required this.folderId});
  final StudyMaterial deck;
  final String folderId;

  Future<void> _remove(BuildContext context, AppState s) async {
    final ok = await confirmAction(
      context,
      title: 'Remove from this folder?',
      message:
          '"${deck.title}" will be taken out of the folder. '
          'The deck itself is kept.',
      confirmLabel: 'Remove',
    );
    if (ok) {
      await s.setDeckFolders(deck.id, {...deck.folderIds}..remove(folderId));
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final cards = s.cardsFor(deck.id).length;
    final status = deck.status == MaterialStatus.processing
        ? 'Processing…'
        : cards == 0
        ? 'No cards yet'
        : deck.quiz.isEmpty
        ? 'Quiz not generated'
        : 'Ready to study';
    final open = DeskButton(
      label: 'Open deck',
      icon: Icons.north_east,
      onPressed: () => openDeck(context, deck.id),
    );
    final remove = InkWell(
      onTap: () => _remove(context, s),
      borderRadius: BorderRadius.circular(Radii.sm),
      child: const Padding(
        padding: EdgeInsets.symmetric(vertical: Space.sm, horizontal: Space.xs),
        child: Text(
          'Remove from folder',
          style: TextStyle(color: NauwooColors.muted),
        ),
      ),
    );
    final head = Row(
      children: [
        Container(
          width: 44,
          height: 44,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: NauwooColors.card,
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(color: NauwooColors.line),
          ),
          child: Text(_initials(deck.title), style: mono(size: 11)),
        ),
        const SizedBox(width: Space.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                deck.title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w400,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${kindLabel(deck.kind)} · ${_count(cards, 'card', 'cards')} · '
                '${_count(deck.quiz.length, 'question', 'questions')}',
                style: const TextStyle(
                  color: NauwooColors.muted,
                  fontSize: Type.caption + 1,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final statusText = Text(
      status,
      style: const TextStyle(color: NauwooColors.muted),
    );
    return Padding(
      padding: const EdgeInsets.all(Space.md + 4),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 520
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  head,
                  const SizedBox(height: Space.compact),
                  Wrap(
                    spacing: Space.md,
                    runSpacing: Space.sm,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [open, remove],
                  ),
                  const SizedBox(height: Space.xs),
                  statusText,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(child: head),
                      const SizedBox(width: Space.md),
                      open,
                    ],
                  ),
                  const SizedBox(height: Space.sm),
                  Row(
                    children: [
                      Expanded(child: statusText),
                      remove,
                    ],
                  ),
                ],
              ),
      ),
    );
  }
}

// ---- Shared folder actions ------------------------------------------------

/// Edits a folder's name, description, colour and icon.
Future<void> editFolderFlow(BuildContext context, AppState s, Folder f) async {
  final d = await showDialog<FolderDraft>(
    context: context,
    builder: (_) => FolderEditDialog(folder: f),
  );
  if (d == null) return;
  await s.updateFolder(
    f.id,
    name: d.name,
    description: d.description,
    colorIndex: d.colorIndex,
    iconKey: d.iconKey,
  );
}

/// Asks, then deletes [f] (its decks are kept) with an Undo message. Returns
/// true when the folder was deleted.
Future<bool> confirmDeleteFolder(
  BuildContext context,
  AppState s,
  Folder f,
) async {
  final ok = await confirmAction(
    context,
    title: 'Delete this folder?',
    message: 'The folder "${f.name}" will be deleted. Its decks are kept.',
  );
  if (!ok || !context.mounted) return false;
  final removed = await s.removeFolder(f.id);
  if (context.mounted) {
    showUndo(
      context,
      'Deleted folder "${f.name}"',
      onUndo: () => s.restore(removed),
    );
  }
  return true;
}

// ---- Create / edit dialog ---------------------------------------------------

class FolderDraft {
  const FolderDraft(this.name, this.description, this.colorIndex, this.iconKey);
  final String name;
  final String description;
  final int colorIndex;
  final String iconKey;
}

/// Prompts for a new folder and creates it. Returns it, or null if cancelled.
Future<Folder?> createFolderFlow(BuildContext context) async {
  final s = context.read<AppState>();
  final d = await showDialog<FolderDraft>(
    context: context,
    builder: (_) => const FolderEditDialog(),
  );
  if (d == null) return null;
  return s.addFolder(
    d.name,
    description: d.description,
    colorIndex: d.colorIndex,
    iconKey: d.iconKey,
  );
}

/// The frame of the folder dialogs: title and subtitle with a close button,
/// a scrolling body, and a foot with a mono note and the actions.
class _DeskDialog extends StatelessWidget {
  const _DeskDialog({
    required this.title,
    required this.subtitle,
    required this.note,
    required this.actions,
    required this.child,
    this.maxWidth = 600,
  });
  final String title;
  final String subtitle;
  final String note;
  final List<Widget> actions;
  final Widget child;
  final double maxWidth;

  @override
  Widget build(BuildContext context) => Dialog(
    backgroundColor: NauwooColors.paper,
    insetPadding: const EdgeInsets.all(Space.md),
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.xl),
    ),
    child: ConstrainedBox(
      constraints: BoxConstraints(maxWidth: maxWidth),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Space.xl, Space.lg, Space.md, 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 28,
                          fontWeight: FontWeight.w400,
                          height: 1.2,
                        ),
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        subtitle,
                        style: const TextStyle(color: NauwooColors.muted),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.maybePop(context),
                ),
              ],
            ),
          ),
          Flexible(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(
                Space.xl,
                Space.lg - 4,
                Space.xl,
                Space.md,
              ),
              child: child,
            ),
          ),
          const Divider(height: 1, color: NauwooColors.line),
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.xl,
              vertical: Space.md,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    note.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(color: NauwooColors.muted),
                  ),
                ),
                const SizedBox(width: Space.sm),
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(width: Space.sm),
                  actions[i],
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

const _folderColorNames = [
  'Graphite',
  'Terracotta',
  'Slate',
  'Stone',
  'Amber',
  'Coral',
  'Steel blue',
  'Violet',
];

const _folderIconNames = <String, String>{
  'folder': 'Folder',
  'book': 'Book',
  'science': 'Science',
  'trending': 'Trending up',
  'language': 'Language',
  'atom': 'Atom',
  'brain': 'Brain',
  'notes': 'Notes',
  'music': 'Music',
  'globe': 'Globe',
  'code': 'Code',
  'art': 'Art',
  'school': 'School',
  'idea': 'Idea',
  'heart': 'Heart',
  'work': 'Work',
};

/// New or edit folder: name, optional description, colour swatches and an
/// icon grid. Rejects empty, too-long and duplicate names inline.
class FolderEditDialog extends StatefulWidget {
  const FolderEditDialog({super.key, this.folder});
  final Folder? folder;

  @override
  State<FolderEditDialog> createState() => _FolderEditDialogState();
}

class _FolderEditDialogState extends State<FolderEditDialog> {
  late final _name = TextEditingController(text: widget.folder?.name);
  late final _description = TextEditingController(
    text: widget.folder?.description,
  );
  late int _color = widget.folder?.colorIndex ?? 0;
  late String _icon = widget.folder?.iconKey ?? 'folder';
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _description.dispose();
    super.dispose();
  }

  void _submit() {
    final s = context.read<AppState>();
    final n = _name.text.trim();
    String? error;
    if (n.isEmpty) {
      error = 'Enter a name';
    } else if (n.length > AppState.maxFolderNameLength) {
      error = 'Use ${AppState.maxFolderNameLength} characters or fewer';
    } else if (s.folderNameTaken(n, exceptId: widget.folder?.id)) {
      error = 'A folder with that name already exists';
    }
    if (error != null) {
      setState(() => _error = error);
      return;
    }
    Navigator.pop(
      context,
      FolderDraft(n, _description.text.trim(), _color, _icon),
    );
  }

  Widget _label(String text, [String? caption]) => Row(
    children: [
      Expanded(
        child: Text(text, style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      if (caption != null)
        Text(
          caption,
          style: const TextStyle(color: NauwooColors.muted, fontSize: 13),
        ),
    ],
  );

  InputDecoration _field(String hint, {String? error}) => InputDecoration(
    hintText: hint,
    errorText: error,
    filled: true,
    fillColor: NauwooColors.card,
    contentPadding: const EdgeInsets.symmetric(
      horizontal: Space.compact,
      vertical: Space.compact,
    ),
    hintStyle: const TextStyle(color: NauwooColors.muted),
  );

  @override
  Widget build(BuildContext context) {
    final folder = widget.folder;
    final editing = folder != null;
    final decks = editing
        ? context.read<AppState>().decksIn(folder.id).length
        : 0;
    return _DeskDialog(
      title: editing ? 'Edit folder' : 'New folder',
      subtitle: editing
          ? 'Update the details of ${folder.name}.'
          : 'Give a collection of ideas a place of its own.',
      note: editing
          ? '$decks ${decks == 1 ? 'deck' : 'decks'} / membership unchanged'
          : 'Esc to cancel',
      actions: [
        DeskButton(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        DeskButton(
          label: editing ? 'Save changes' : 'Create folder',
          primary: true,
          onPressed: _submit,
        ),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _label('Folder name'),
          const SizedBox(height: Space.sm),
          TextField(
            controller: _name,
            autofocus: true,
            textInputAction: TextInputAction.next,
            onChanged: (_) {
              if (_error != null) setState(() => _error = null);
            },
            onSubmitted: (_) => _submit(),
            decoration: _field('e.g. Research notes', error: _error),
          ),
          const SizedBox(height: Space.md),
          _label('Description (optional)'),
          const SizedBox(height: Space.sm),
          TextField(
            controller: _description,
            minLines: 2,
            maxLines: 3,
            decoration: _field('What will you collect here?'),
          ),
          const SizedBox(height: Space.lg - 4),
          _label('Color', '${_folderColorNames[_color]} · Selected'),
          const SizedBox(height: Space.compact),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            children: [
              for (var i = 0; i < folderColors.length; i++)
                Semantics(
                  label: 'Color ${i + 1}',
                  button: true,
                  selected: i == _color,
                  child: InkWell(
                    key: ValueKey('folder-color-$i'),
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _color = i),
                    child: Container(
                      width: 38,
                      height: 38,
                      padding: const EdgeInsets.all(Space.xs),
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: i == _color
                              ? NauwooColors.ink
                              : Colors.transparent,
                          width: 2,
                        ),
                      ),
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: folderColors[i],
                          shape: BoxShape.circle,
                        ),
                        child: i == _color
                            ? const Icon(
                                Icons.check,
                                size: 16,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: Space.lg - 4),
          _label('Icon', '${_folderIconNames[_icon] ?? _icon} · Selected'),
          const SizedBox(height: Space.compact),
          Wrap(
            spacing: Space.compact,
            runSpacing: Space.compact,
            children: [
              for (final e in folderIcons.entries)
                Tooltip(
                  message: _folderIconNames[e.key] ?? e.key,
                  child: InkWell(
                    key: ValueKey('folder-icon-${e.key}'),
                    borderRadius: BorderRadius.circular(Radii.md),
                    onTap: () => setState(() => _icon = e.key),
                    child: Container(
                      width: 44,
                      height: 40,
                      decoration: BoxDecoration(
                        color: e.key == _icon
                            ? NauwooColors.tint
                            : NauwooColors.card,
                        borderRadius: BorderRadius.circular(Radii.md),
                        border: Border.all(
                          color: e.key == _icon
                              ? NauwooColors.accent
                              : NauwooColors.line,
                          width: e.key == _icon ? 2 : 1,
                        ),
                      ),
                      child: Icon(
                        e.value,
                        size: 20,
                        color: e.key == _icon
                            ? NauwooColors.accent
                            : NauwooColors.ink,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---- Pickers --------------------------------------------------------------

Future<void> _showSheet(BuildContext context, Widget sheet) =>
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: NauwooColors.paper,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(Radii.sheet)),
      ),
      builder: (_) => sheet,
    );

/// Choose which folders a deck belongs to (any number).
Future<void> showFolderPickerSheet(BuildContext context, String materialId) =>
    _showSheet(context, _FolderPickerSheet(materialId: materialId));

/// Choose which decks are in a folder.
Future<void> showDeckPickerSheet(BuildContext context, String folderId) =>
    showDialog<void>(
      context: context,
      builder: (_) => _DeckPickerDialog(folderId: folderId),
    );

class _FolderPickerSheet extends StatefulWidget {
  const _FolderPickerSheet({required this.materialId});
  final String materialId;
  @override
  State<_FolderPickerSheet> createState() => _FolderPickerSheetState();
}

class _FolderPickerSheetState extends State<_FolderPickerSheet> {
  late final Set<String> _selected = {
    ...?context.read<AppState>().materialById(widget.materialId)?.folderIds,
  };

  Future<void> _newFolder() async {
    final f = await createFolderFlow(context);
    if (f != null && mounted) setState(() => _selected.add(f.id));
  }

  Future<void> _save() async {
    await context.read<AppState>().setDeckFolders(widget.materialId, _selected);
    if (mounted) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    final folders = context.watch<AppState>().sortedFolders;
    return _PickerFrame(
      title: 'Folders',
      subtitle: 'A deck can be in several folders.',
      onSave: _save,
      children: [
        if (folders.isEmpty)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.md),
            child: Text(
              'You have no folders yet.',
              style: TextStyle(color: NauwooColors.muted),
            ),
          ),
        for (final f in folders)
          CheckboxListTile(
            value: _selected.contains(f.id),
            onChanged: (v) => setState(
              () => v == true ? _selected.add(f.id) : _selected.remove(f.id),
            ),
            title: Text(f.name),
            controlAffinity: ListTileControlAffinity.leading,
            contentPadding: EdgeInsets.zero,
          ),
        TextButton.icon(
          onPressed: _newFolder,
          icon: const Icon(Icons.create_new_folder_outlined),
          label: const Text('New folder'),
        ),
      ],
    );
  }
}

class _DeckPickerDialog extends StatefulWidget {
  const _DeckPickerDialog({required this.folderId});
  final String folderId;
  @override
  State<_DeckPickerDialog> createState() => _DeckPickerDialogState();
}

class _DeckPickerDialogState extends State<_DeckPickerDialog> {
  late final Set<String> _initial = {
    for (final m in context.read<AppState>().decksIn(widget.folderId)) m.id,
  };
  late final Set<String> _selected = {..._initial};
  final _search = TextEditingController();

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    await context.read<AppState>().setFolderDecks(widget.folderId, _selected);
    if (mounted) Navigator.pop(context);
  }

  void _toggle(String id, bool on) =>
      setState(() => on ? _selected.add(id) : _selected.remove(id));

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final folder = s.folderById(widget.folderId);
    final all = s.materials;
    final q = _search.text.trim().toLowerCase();
    final decks = [
      for (final m in all)
        if (q.isEmpty || m.title.toLowerCase().contains(q)) m,
    ];
    return _DeskDialog(
      maxWidth: 640,
      title: 'Add decks to folder',
      subtitle:
          'Choose the decks that belong in ${folder?.name ?? 'this folder'}.',
      note: '${_selected.length} of ${all.length} decks selected',
      actions: [
        DeskButton(label: 'Cancel', onPressed: () => Navigator.pop(context)),
        DeskButton(label: 'Save changes', primary: true, onPressed: _save),
      ],
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            controller: _search,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              hintText: 'Search your decks',
              hintStyle: const TextStyle(color: NauwooColors.muted),
              prefixIcon: const Icon(Icons.search, size: 20),
              suffixIcon: _search.text.isEmpty
                  ? Padding(
                      padding: const EdgeInsets.only(right: Space.compact),
                      child: Center(
                        widthFactor: 1,
                        child: Text(
                          '/',
                          style: mono(color: NauwooColors.muted),
                        ),
                      ),
                    )
                  : IconButton(
                      tooltip: 'Clear search',
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () => setState(_search.clear),
                    ),
              filled: true,
              fillColor: NauwooColors.card,
              contentPadding: const EdgeInsets.symmetric(
                vertical: Space.compact,
              ),
            ),
          ),
          const SizedBox(height: Space.md),
          if (all.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: Space.md),
              child: Text(
                'Create a deck first, then add it here.',
                style: TextStyle(color: NauwooColors.muted),
              ),
            )
          else if (decks.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.md),
              child: Text(
                'No decks match "${_search.text.trim()}".',
                style: const TextStyle(color: NauwooColors.muted),
              ),
            )
          else
            for (final m in decks)
              _DeckPickRow(
                deck: m,
                cards: s.cardsFor(m.id).length,
                selected: _selected.contains(m.id),
                inFolder: _initial.contains(m.id),
                onChanged: (v) => _toggle(m.id, v),
              ),
          const SizedBox(height: Space.sm),
          const Text(
            'Unchecking a deck removes it from this folder, not from your library.',
            style: TextStyle(color: NauwooColors.muted, fontSize: 13),
          ),
        ],
      ),
    );
  }
}

class _DeckPickRow extends StatelessWidget {
  const _DeckPickRow({
    required this.deck,
    required this.cards,
    required this.selected,
    required this.inFolder,
    required this.onChanged,
  });
  final StudyMaterial deck;
  final int cards;
  final bool selected;
  final bool inFolder;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: Space.sm),
    child: Material(
      color: selected ? NauwooColors.tint : NauwooColors.card,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
        side: BorderSide(
          color: selected
              ? NauwooColors.accent.withValues(alpha: 0.35)
              : NauwooColors.line,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.card),
        onTap: () => onChanged(!selected),
        child: Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.compact,
          ),
          child: Row(
            children: [
              Checkbox(
                value: selected,
                onChanged: (v) => onChanged(v == true),
                activeColor: NauwooColors.accent,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(Radii.xs),
                ),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      deck.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${kindLabel(deck.kind)} · ${_count(cards, 'card', 'cards')}',
                      style: const TextStyle(
                        color: NauwooColors.muted,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),
              if (inFolder) ...[
                const SizedBox(width: Space.sm),
                Eyebrow('In folder', color: NauwooColors.muted),
              ],
            ],
          ),
        ),
      ),
    ),
  );
}

class _PickerFrame extends StatelessWidget {
  const _PickerFrame({
    required this.title,
    required this.subtitle,
    required this.onSave,
    required this.children,
  });
  final String title;
  final String subtitle;
  final VoidCallback onSave;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * 0.8,
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, Space.compact),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              title,
              style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
            ),
            const SizedBox(height: Space.xs),
            Text(subtitle, style: const TextStyle(color: NauwooColors.muted)),
            const SizedBox(height: Space.sm),
            Flexible(child: ListView(shrinkWrap: true, children: children)),
            const SizedBox(height: Space.sm),
            FilledButton(onPressed: onSave, child: const Text('Save')),
          ],
        ),
      ),
    ),
  );
}
