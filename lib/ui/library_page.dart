import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show RenderAbstractViewport;
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/appearance.dart';
import '../core/tokens.dart';
import '../theme/app_tokens.dart';
import '../data/prefs.dart';
import '../services/speech.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'context_menu.dart';
import 'create_material_sheet.dart';
import 'dashboard_screen.dart';
import 'deck_actions.dart';
import 'deck_analytics.dart';
import 'deck_dialogs.dart';
import 'desk.dart' show DeskButton;
import 'folders_tab.dart';
import 'library_screen.dart';
import 'nav_menu.dart';
import 'podcasts_page.dart';
import 'quiz_screen.dart';
import 'study_screen.dart';
import '../theme/app_color_scheme.dart';

/// Width at which the Library becomes list and detail side by side.
const double kLibrarySplitWidth = 720;

/// The fixed list pane of the M3 list-detail layout.
const double kLibraryListWidth = 360;

/// Your decks. On a wide window: the list on the left and the selected deck
/// on the right. On a narrow one: the plain deck list.
class LibraryPage extends StatefulWidget {
  const LibraryPage({
    super.key,
    required this.prefs,
    required this.go,
    this.tab = 0,
    this.onTabChanged,
    this.showCreateButton = true,
    this.speech,
  });
  final Prefs prefs;

  /// Replaces the device voice for podcasts (tests).
  final SpeechService? speech;

  /// Jump to another page (the focus timer, the audio page…).
  final ValueChanged<NavItem> go;

  /// 0 = All decks, 1 = Folders, 2 = Audio.
  final int tab;
  final ValueChanged<int>? onTabChanged;
  final bool showCreateButton;

  @override
  State<LibraryPage> createState() => LibraryPageState();
}

class LibraryPageState extends State<LibraryPage> {
  final _plain = GlobalKey<DashboardScreenState>();
  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  final _listFocus = FocusNode(debugLabel: 'library list');

  String? _selected;
  String? _selectedFolder;
  String? _selectedPodcast;
  bool _autoPlay = false;
  int _playNonce = 0;
  bool _generating = false;

  Future<void> _newPodcast() async {
    setState(() => _generating = true);
    Podcast? p;
    try {
      p = await startNewPodcast(context);
    } finally {
      if (mounted) setState(() => _generating = false);
    }
    if (p == null || !mounted) return;
    setState(() {
      _selectedPodcast = p!.id;
      _autoPlay = false;
    });
  }

  /// Play from a list row: pick it, and start it.
  void _play(Podcast p) => setState(() {
    _selectedPodcast = p.id;
    _autoPlay = true;
    _playNonce++;
  });

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  /// Moves the cursor to the search box.
  void focusSearch() {
    _plain.currentState?.focusSearch();
    _searchFocus.requestFocus();
  }

  List<StudyMaterial> _decks(AppState s) {
    final q = _search.text.trim().toLowerCase();
    return q.isEmpty
        ? s.materials
        : [
            for (final m in s.materials)
              if (m.title.toLowerCase().contains(q)) m,
          ];
  }

  StudyMaterial? _current(AppState s, List<StudyMaterial> decks) {
    final picked = s.materialById(_selected ?? '');
    if (picked != null && decks.contains(picked)) return picked;
    // Nothing chosen yet: start on a deck that has cards waiting.
    return decks
            .where((m) => s.dueCards(materialId: m.id).isNotEmpty)
            .firstOrNull ??
        decks.firstOrNull;
  }

  KeyEventResult _onKey(AppState s, List<StudyMaterial> decks, KeyEvent e) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    final cur = _current(s, decks);
    if (cur == null) return KeyEventResult.ignored;
    final i = decks.indexOf(cur);
    if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = decks[(i + 1).clamp(0, decks.length - 1)].id);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(() => _selected = decks[(i - 1).clamp(0, decks.length - 1)].id);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.enter) {
      openDeck(context, cur.id);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final width = MediaQuery.sizeOf(context).width;
    if (width < kLibrarySplitWidth) {
      if (widget.tab == 2) return PodcastsPage(speech: widget.speech);
      return DashboardScreen(
        key: _plain,
        tab: widget.tab,
        onTabChanged: widget.onTabChanged,
        showCreateButton: widget.showCreateButton,
      );
    }
    final decks = _decks(s);
    final current = _current(s, decks);
    final q = _search.text.trim().toLowerCase();
    final folders = [
      for (final f in s.sortedFolders)
        if (q.isEmpty || f.name.toLowerCase().contains(q)) f,
    ];
    final folder =
        folders.where((f) => f.id == _selectedFolder).firstOrNull ??
        folders.firstOrNull;
    final podcasts = [
      for (final p in s.podcasts)
        if (q.isEmpty ||
            p.title.toLowerCase().contains(q) ||
            (s.materialById(p.materialId)?.title ?? '').toLowerCase().contains(
              q,
            ))
          p,
    ];
    final podcast =
        podcasts.where((p) => p.id == _selectedPodcast).firstOrNull ??
        podcasts.firstOrNull;
    return ValueListenableBuilder<bool>(
      valueListenable: libraryListOpen,
      builder: (context, open, _) {
        // M3 list-detail: a fixed 360dp list pane and a flexible detail pane,
        // each a rounded container, 24dp from the edges and from each other.
        return Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.sm,
            AppSpacing.lg,
            AppSpacing.lg,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (open) ...[
                SizedBox(
                  key: const ValueKey('library-list-pane'),
                  width: kLibraryListWidth,
                  child: _PaneSurface(
                    color: context.colors.surfaceContainerLow,
                    child: _ListPane(
                      decks: decks,
                      selected: current?.id,
                      search: _search,
                      searchFocus: _searchFocus,
                      listFocus: _listFocus,
                      tab: widget.tab,
                      onTab: (i) => widget.onTabChanged?.call(i),
                      onQuery: () => setState(() {}),
                      onSelect: (id) => setState(() => _selected = id),
                      selectedFolder: folder?.id,
                      onSelectFolder: (id) =>
                          setState(() => _selectedFolder = id),
                      podcasts: podcasts,
                      selectedPodcast: podcast?.id,
                      onSelectPodcast: (id) => setState(() {
                        _selectedPodcast = id;
                        _autoPlay = false;
                      }),
                      onPlayPodcast: _play,
                      onNewPodcast: _newPodcast,
                      generating: _generating,
                      onKey: (e) => _onKey(s, decks, e),
                      onHide: () => setListOpen(widget.prefs, false),
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.lg),
              ],
              Expanded(
                child: _PaneSurface(
                  outlined: true,
                  color: context.colors.surface,
                  child: widget.tab == 2
                      ? _AudioPane(
                          podcast: podcast,
                          speech: widget.speech,
                          autoPlay: _autoPlay,
                          nonce: _playNonce,
                          onNew: _newPodcast,
                        )
                      : widget.tab == 1
                      ? _FolderPane(
                          folder: folder,
                          listOpen: open,
                          onShowList: () => setListOpen(widget.prefs, true),
                        )
                      : _DetailPane(
                          deck: current,
                          listOpen: open,
                          onShowList: () => setListOpen(widget.prefs, true),
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// A pane of the list-detail layout: a large-shape container that clips its
/// content.
class _PaneSurface extends StatelessWidget {
  const _PaneSurface({
    required this.color,
    required this.child,
    this.outlined = false,
  });
  final Color color;
  final bool outlined;
  final Widget child;

  @override
  Widget build(BuildContext context) => Material(
    color: color,
    clipBehavior: Clip.antiAlias,
    shape: RoundedRectangleBorder(
      borderRadius: AppShape.largeBorder,
      side: outlined
          ? BorderSide(color: context.colors.outlineVariant)
          : BorderSide.none,
    ),
    child: child,
  );
}

// ---- List pane ----------------------------------------------------------------

class _ListPane extends StatelessWidget {
  const _ListPane({
    required this.decks,
    required this.selected,
    required this.search,
    required this.searchFocus,
    required this.listFocus,
    required this.tab,
    required this.onTab,
    required this.onQuery,
    required this.onSelect,
    required this.selectedFolder,
    required this.onSelectFolder,
    required this.onKey,
    required this.onHide,
    required this.podcasts,
    required this.selectedPodcast,
    required this.onSelectPodcast,
    required this.onPlayPodcast,
    required this.onNewPodcast,
    required this.generating,
  });
  final List<StudyMaterial> decks;
  final String? selected;
  final TextEditingController search;
  final FocusNode searchFocus;
  final FocusNode listFocus;
  final int tab;
  final ValueChanged<int> onTab;
  final VoidCallback onQuery;
  final ValueChanged<String> onSelect;
  final String? selectedFolder;
  final ValueChanged<String> onSelectFolder;
  final KeyEventResult Function(KeyEvent) onKey;
  final VoidCallback onHide;
  final List<Podcast> podcasts;
  final String? selectedPodcast;
  final ValueChanged<String> onSelectPodcast;
  final ValueChanged<Podcast> onPlayPodcast;
  final VoidCallback onNewPodcast;
  final bool generating;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final label = context.text.labelSmall!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    // On a short window the list needs the room: drop the extras.
    final short = MediaQuery.sizeOf(context).height < 840;
    final folders = s.sortedFolders;
    final q = search.text.trim().toLowerCase();
    final shownFolders = q.isEmpty
        ? folders
        : [
            for (final f in folders)
              if (f.name.toLowerCase().contains(q)) f,
          ];
    return Material(
      color: context.colors.surfaceContainerLow,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(Gutter.pane, 24, 20, 0),
            child: Row(
              children: [
                Expanded(child: Text('LIBRARY', style: label)),
                IconButton(
                  tooltip: 'Hide the list',
                  onPressed: onHide,
                  icon: const Icon(Icons.vertical_split_outlined, size: 20),
                  color: context.colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(Gutter.pane, 4, Gutter.pane, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  switch (tab) {
                    1 => 'Folders',
                    2 => 'Audio',
                    _ => 'All decks',
                  },
                  style: context.text.headlineMedium!.copyWith(
                    color: context.colors.onSurface,
                  ),
                ),
                const SizedBox(height: Space.lg),
                CallbackShortcuts(
                  bindings: {
                    const SingleActivator(LogicalKeyboardKey.escape): () {
                      search.clear();
                      onQuery();
                      searchFocus.unfocus();
                      listFocus.requestFocus();
                    },
                    const SingleActivator(LogicalKeyboardKey.arrowDown): () {
                      searchFocus.unfocus();
                      listFocus.requestFocus();
                    },
                  },
                  child: SearchBar(
                    controller: search,
                    focusNode: searchFocus,
                    onChanged: (_) => onQuery(),
                    hintText: switch (tab) {
                      1 => 'Search folders',
                      2 => 'Search audio',
                      _ => 'Search decks',
                    },
                    leading: const Icon(Icons.search),
                    trailing: [
                      if (search.text.isEmpty)
                        Text('/', style: label)
                      else
                        IconButton(
                          tooltip: 'Clear search',
                          icon: const Icon(Icons.close),
                          onPressed: () {
                            search.clear();
                            onQuery();
                          },
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: Space.md),
              ],
            ),
          ),
          Divider(height: 1, color: context.colors.outlineVariant),
          Expanded(
            child: !s.loaded
                ? const Center(child: CircularProgressIndicator())
                : tab == 1
                ? _folderRows(context, shownFolders, q)
                : tab == 2
                ? _audioRows(context, q)
                : s.materials.isEmpty
                ? const _ListEmpty('No decks yet. Create one below.')
                : decks.isEmpty
                ? _ListEmpty('No decks match "${search.text.trim()}".')
                : Focus(
                    focusNode: listFocus,
                    onKeyEvent: (_, e) => onKey(e),
                    child: ListView.builder(
                      padding: _listPadding,
                      itemCount: decks.length,
                      itemBuilder: (_, i) => _DeckRow(
                        deck: decks[i],
                        selected: decks[i].id == selected,
                        onTap: () {
                          onSelect(decks[i].id);
                          listFocus.requestFocus();
                        },
                      ),
                    ),
                  ),
          ),
          Divider(height: 1, color: context.colors.outlineVariant),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Gutter.pane,
              Space.compact,
              Gutter.pane,
              0,
            ),
            child: SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: switch (tab) {
                  1 => () => createFolderFlow(context),
                  2 => generating ? null : onNewPodcast,
                  _ => () => showCreateMaterialSheet(context),
                },
                icon: const Icon(Icons.add, size: 18),
                label: Text(switch (tab) {
                  1 => 'Create folder',
                  2 => generating ? 'Writing your podcast…' : 'New podcast',
                  _ => 'Create deck from notes',
                }),
              ),
            ),
          ),
          SizedBox(height: short ? Space.compact : Space.md),
        ],
      ),
    );
  }

  Widget _audioRows(BuildContext context, String q) {
    final s = context.read<AppState>();
    if (s.podcasts.isEmpty) {
      return const _ListEmpty('No podcasts yet. Turn a deck into one below.');
    }
    if (podcasts.isEmpty) return _ListEmpty('No episodes match "$q".');
    return ListView.builder(
      padding: _listPadding,
      itemCount: podcasts.length,
      itemBuilder: (_, i) {
        final p = podcasts[i];
        final deck = s.materialById(p.materialId);
        return GestureDetector(
          onDoubleTap: () => onPlayPodcast(p),
          child: _ListItem(
            leading: const Icon(Icons.headphones),
            title: p.title,
            supporting: [
              'From ${deck?.title ?? 'a deleted deck'} · ${clock(p.seconds)}',
            ],
            trailing: EpisodeMenu(podcast: p, onPlay: () => onPlayPodcast(p)),
            selected: p.id == selectedPodcast,
            onTap: () => onSelectPodcast(p.id),
          ),
        );
      },
    );
  }

  Widget _folderRows(BuildContext context, List<Folder> folders, String q) {
    final s = context.read<AppState>();
    if (s.folders.isEmpty) {
      return const _ListEmpty('No folders yet. Group related decks in one.');
    }
    if (folders.isEmpty) return _ListEmpty('No folders match "$q".');
    return ListView.builder(
      padding: _listPadding,
      itemCount: folders.length,
      itemBuilder: (_, i) {
        final f = folders[i];
        final n = s.decksIn(f.id).length;
        return ContextMenuRegion(
          actions: [
            MenuAction(
              'Open',
              Icons.open_in_new,
              () => openFolder(context, f.id),
            ),
            MenuAction(
              'Edit folder',
              Icons.edit_outlined,
              () => editFolderFlow(context, s, f),
            ),
            MenuAction(
              'Add decks',
              Icons.create_new_folder_outlined,
              () => showDeckPickerSheet(context, f.id),
            ),
            MenuAction(
              'Delete folder',
              Icons.delete_outline,
              () => confirmDeleteFolder(context, s, f),
              destructive: true,
            ),
          ],
          child: _ListItem(
            leading: FolderBadge(f, size: 24),
            title: f.name,
            supporting: ['$n ${n == 1 ? 'deck' : 'decks'}'],
            selected: f.id == selectedFolder,
            onTap: () => onSelectFolder(f.id),
          ),
        );
      },
    );
  }
}

/// The selected episode, in the pane beside the list.
class _AudioPane extends StatelessWidget {
  const _AudioPane({
    required this.podcast,
    required this.speech,
    required this.autoPlay,
    required this.nonce,
    required this.onNew,
  });
  final Podcast? podcast;
  final SpeechService? speech;
  final bool autoPlay;

  /// Changes when Play is chosen on the episode already shown, so the player
  /// starts afresh.
  final int nonce;
  final VoidCallback onNew;

  @override
  Widget build(BuildContext context) {
    final p = podcast;
    if (p == null) {
      final none = context.watch<AppState>().podcasts.isEmpty;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.headphones, size: 40, color: context.colors.secondary),
            const SizedBox(height: Space.md),
            Text(
              none
                  ? 'Turn any deck into a study podcast you can listen to anywhere.'
                  : 'Pick an episode to listen.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (none) ...[
              const SizedBox(height: Space.md),
              DeskButton(
                label: 'Create your first podcast',
                icon: Icons.add,
                onPressed: onNew,
              ),
            ],
          ],
        ),
      );
    }
    return EpisodeDetail(
      key: ValueKey('${p.id}/$nonce'),
      podcast: p,
      speech: speech,
      autoPlay: autoPlay,
    );
  }
}

/// The selected folder, in the pane beside the list.
class _FolderPane extends StatelessWidget {
  const _FolderPane({
    required this.folder,
    required this.listOpen,
    required this.onShowList,
  });
  final Folder? folder;
  final bool listOpen;
  final VoidCallback onShowList;

  @override
  Widget build(BuildContext context) {
    final f = folder;
    if (f == null) {
      final none = context.watch<AppState>().folders.isEmpty;
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.folder_open, size: 40, color: context.colors.secondary),
            const SizedBox(height: Space.md),
            Text(
              none
                  ? 'Folders group decks, like a course or a subject.'
                  : 'Pick a folder to see its decks.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            if (none) ...[
              const SizedBox(height: Space.md),
              DeskButton(
                label: 'Create your first folder',
                icon: Icons.add,
                onPressed: () => createFolderFlow(context),
              ),
            ],
          ],
        ),
      );
    }
    return FolderView(
      key: ValueKey(f.id),
      folderId: f.id,
      padding: const EdgeInsets.fromLTRB(
        Gutter.page,
        Space.lg,
        Gutter.page,
        40,
      ),
    );
  }
}

class _ListEmpty extends StatelessWidget {
  const _ListEmpty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(Gutter.pane),
    child: Text(
      text,
      style: context.text.bodyMedium!.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );
}

/// Padding around a list of items: 12dp from the pane edge, so the selected
/// item's rounded container has room.
const _listPadding = EdgeInsets.symmetric(
  horizontal: AppSpacing.sm + AppSpacing.xs,
  vertical: AppSpacing.sm,
);

/// A Material 3 list item: a 40dp circular leading element, a headline,
/// up to two lines of supporting text, and an optional trailing control.
/// One supporting line makes a two-line item (72dp); two make three (88dp).
/// The selected item sits in a secondary container.
class _ListItem extends StatelessWidget {
  const _ListItem({
    required this.leading,
    required this.title,
    required this.supporting,
    required this.selected,
    required this.onTap,
    this.trailing,
    this.supportingWidget,
  });
  final Widget leading;
  final String title;
  final List<String> supporting;

  /// Replaces the supporting lines, e.g. while a deck is still being made.
  final Widget? supportingWidget;
  final Widget? trailing;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.colors;
    final lines = supportingWidget == null
        ? supporting.length
        : supporting.length + 1;
    return ListTile(
      selected: selected,
      selectedTileColor: colors.secondaryContainer,
      selectedColor: colors.onSecondaryContainer,
      shape: RoundedRectangleBorder(borderRadius: AppShape.largeBorder),
      isThreeLine: lines >= 2,
      contentPadding: const EdgeInsets.only(
        left: AppSpacing.md,
        right: AppSpacing.sm,
      ),
      leading: CircleAvatar(
        backgroundColor: selected
            ? colors.surfaceContainerLowest
            : colors.primaryContainer,
        foregroundColor: colors.onPrimaryContainer,
        child: IconTheme.merge(
          data: IconThemeData(color: colors.onPrimaryContainer),
          child: DefaultTextStyle.merge(
            style: context.text.labelLarge!.copyWith(
              color: colors.onPrimaryContainer,
            ),
            child: leading,
          ),
        ),
      ),
      title: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: lines == 0
          ? null
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                for (final l in supporting)
                  Text(l, maxLines: 1, overflow: TextOverflow.ellipsis),
                ?supportingWidget,
              ],
            ),
      trailing: trailing,
      onTap: onTap,
    );
  }
}

String _count(int n, String one, String many) => n == 1 ? one : many;

String _initials(String title) {
  final words = title
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '··';
  if (words.length == 1) {
    return words.first
        .substring(0, words.first.length >= 2 ? 2 : 1)
        .toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

String _dayWord(DateTime? t, DateTime now) {
  if (t == null) return 'NOT STUDIED';
  final today = DateTime(now.year, now.month, now.day);
  final diff = today.difference(DateTime(t.year, t.month, t.day)).inDays;
  if (diff == 0) return 'TODAY';
  if (diff == 1) return 'YESTERDAY';
  return shortDate(t).toUpperCase();
}

class _DeckRow extends StatelessWidget {
  const _DeckRow({
    required this.deck,
    required this.selected,
    required this.onTap,
  });
  final StudyMaterial deck;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final cards = s.cardsFor(deck.id).length;
    final folder = s.foldersOf(deck.id).firstOrNull;
    final processing = deck.status == MaterialStatus.processing;
    final due = s.dueCards(materialId: deck.id).length;
    final questions = deck.quiz.length;
    return _KeepVisible(
      selected: selected,
      child: ContextMenuRegion(
        actions: [
          if (!processing)
            MenuAction(
              'Open',
              Icons.open_in_new,
              () => openDeck(context, deck.id),
            ),
          if (!processing && due > 0)
            MenuAction(
              'Study $due due ${due == 1 ? 'card' : 'cards'}',
              Icons.style_outlined,
              () => openStudy(context, materialId: deck.id),
            ),
          if (!processing)
            MenuAction(
              'Add to folder…',
              Icons.create_new_folder_outlined,
              () => showFolderPickerSheet(context, deck.id),
            ),
          MenuAction(
            'Delete deck',
            Icons.delete_outline,
            () => confirmDeleteDeck(context, s, deck),
            destructive: true,
          ),
        ],
        child: _ListItem(
          leading: Text(_initials(deck.title)),
          title: deck.title,
          supporting: [
            '${kindLabel(deck.kind)} · ${folder?.name ?? 'Unsorted'}',
            if (!processing)
              '$cards ${_count(cards, 'card', 'cards')} · '
                  '$questions ${_count(questions, 'question', 'questions')}',
          ],
          supportingWidget: processing
              ? const Padding(
                  padding: EdgeInsets.only(top: AppSpacing.xs),
                  child: Row(
                    children: [
                      Skeleton(width: 90, height: 10),
                      SizedBox(width: AppSpacing.sm),
                      Skeleton(width: 70, height: 10),
                    ],
                  ),
                )
              : null,
          trailing: DeckMenu(deck: deck, size: 24),
          selected: selected,
          onTap: onTap,
        ),
      ),
    );
  }
}

/// Scrolls its row into view when the selection lands on it (arrow keys).
class _KeepVisible extends StatefulWidget {
  const _KeepVisible({required this.selected, required this.child});
  final bool selected;
  final Widget child;

  @override
  State<_KeepVisible> createState() => _KeepVisibleState();
}

class _KeepVisibleState extends State<_KeepVisible> {
  @override
  void didUpdateWidget(_KeepVisible old) {
    super.didUpdateWidget(old);
    if (widget.selected && !old.selected) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  /// The least scrolling that shows the whole row.
  void _reveal() {
    if (!mounted) return;
    final box = context.findRenderObject();
    final scrollable = Scrollable.maybeOf(context);
    if (box is! RenderBox || scrollable == null) return;
    final viewport = RenderAbstractViewport.maybeOf(box);
    final pos = scrollable.position;
    if (viewport == null || !pos.hasContentDimensions) return;
    final top = viewport.getOffsetToReveal(box, 0).offset;
    final bottom = viewport.getOffsetToReveal(box, 1).offset;
    final to = pos.pixels > top
        ? top
        : pos.pixels < bottom
        ? bottom
        : null;
    if (to == null) return;
    pos.animateTo(
      to.clamp(pos.minScrollExtent, pos.maxScrollExtent),
      duration: const Duration(milliseconds: 140),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

/// The three-dot menu for a deck: share, settings, rename, export, move, delete.
class DeckMenu extends StatelessWidget {
  const DeckMenu({super.key, required this.deck, this.size = 22});
  final StudyMaterial deck;
  final double size;

  @override
  Widget build(BuildContext context) {
    PopupMenuItem<String> item(
      String v,
      IconData icon,
      String text, {
      bool danger = false,
    }) {
      final c = danger ? context.colors.error : context.colors.onSurface;
      return PopupMenuItem(
        value: v,
        child: Row(
          children: [
            Icon(icon, size: 18, color: c),
            const SizedBox(width: Space.compact),
            Text(text, style: context.text.bodyMedium!.copyWith(color: c)),
          ],
        ),
      );
    }

    return PopupMenuButton<String>(
      tooltip: 'Deck options',
      iconSize: size,
      icon: Icon(Icons.more_horiz, color: context.colors.onSurfaceVariant),
      onSelected: (v) async {
        final s = context.read<AppState>();
        switch (v) {
          case 'open':
            openDeck(context, deck.id);
          case 'share':
            await shareDeck(context, deck);
          case 'settings':
            await showStudySettings(context, deck);
          case 'rename':
            await showRenameDeck(context, deck);
          case 'export':
            await showExportDeck(context, deck);
          case 'move':
            await showMoveDeck(context, deck);
          case 'delete':
            await confirmDeleteDeck(context, s, deck);
        }
      },
      itemBuilder: (_) => [
        item('open', Icons.open_in_new, 'Open'),
        item('share', Icons.ios_share, 'Share'),
        item('settings', Icons.tune, 'Study settings'),
        item('rename', Icons.edit_outlined, 'Rename'),
        item('export', Icons.download_outlined, 'Export'),
        item('move', Icons.drive_file_move_outline, 'Move'),
        const PopupMenuDivider(),
        item('delete', Icons.delete_outline, 'Delete', danger: true),
      ],
    );
  }
}

// ---- Detail pane --------------------------------------------------------------

/// The selected deck. One thing to do here: study it. Everything else lives
/// in the "…" menu or on the deck's own page.
class _DetailPane extends StatelessWidget {
  const _DetailPane({
    required this.deck,
    required this.listOpen,
    required this.onShowList,
  });
  final StudyMaterial? deck;
  final bool listOpen;
  final VoidCallback onShowList;

  @override
  Widget build(BuildContext context) {
    final deck = this.deck;
    final s = context.watch<AppState>();
    if (!s.loaded) return const SizedBox();
    final scheme = context.colors;
    final showList = !listOpen
        ? IconButton(
            tooltip: 'Show the list',
            onPressed: onShowList,
            icon: const Icon(Icons.vertical_split_outlined),
          )
        : const SizedBox.shrink();
    if (deck == null) {
      return ListView(
        padding: const EdgeInsets.fromLTRB(
          Gutter.page,
          Space.md,
          Gutter.page,
          Space.xl,
        ),
        children: [
          Row(
            children: [
              showList,
              Text(
                'Selected deck',
                style: context.text.labelLarge!.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          if (s.materials.isEmpty)
            const EmptyLibrary()
          else
            Text(
              'Nothing matches your search.',
              style: context.text.bodyLarge!.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
        ],
      );
    }
    final stats = s.statsFor(deck.id);
    final due = s.dueCards(materialId: deck.id);
    final podcasts = s.podcastsFor(deck.id);
    final summary = deck.summary.trim();
    final blurb = summary.isEmpty
        ? '${kindLabel(deck.kind)}, added ${shortDate(deck.createdAt, year: true)}.'
        : summary.split(RegExp(r'(?<=[.!?])\s')).first;
    final making = deck.status == MaterialStatus.processing;
    final status = making
        ? 'Making cards'
        : stats.total == 0
        ? 'No cards yet'
        : due.isEmpty
        ? 'Caught up'
        : 'Ready to study';

    // The one action: the deck's own page, where notes, flashcards, the
    // quiz, the tutor, the podcast and the analytics live.
    final VoidCallback? onAction = making
        ? null
        : () => openDeck(context, deck.id);

    Widget fact(IconData icon, String text) =>
        Chip(avatar: Icon(icon), label: Text(text));

    return ListView(
      padding: const EdgeInsets.fromLTRB(
        Gutter.page,
        Space.md,
        Gutter.page,
        Space.lg,
      ),
      children: [
        Row(
          children: [
            showList,
            Expanded(
              child: Text(
                'Selected deck',
                style: context.text.labelLarge!.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ),
            Chip(
              label: Text(status),
              backgroundColor: scheme.secondaryContainer,
              labelStyle: context.text.labelMedium!.copyWith(
                color: scheme.onSecondaryContainer,
              ),
              side: BorderSide.none,
            ),
            const SizedBox(width: Space.xs),
            DeckMenu(deck: deck),
          ],
        ),
        const SizedBox(height: Space.md),
        LayoutBuilder(
          builder: (context, box) {
            final title = Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  deck.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.headlineLarge!.copyWith(
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Text(
                  blurb,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodyLarge!.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            );
            final action = FilledButton.icon(
              onPressed: onAction,
              iconAlignment: IconAlignment.end,
              icon: const Icon(Icons.arrow_forward),
              label: Text(making ? 'Making cards…' : 'Open deck'),
            );
            return box.maxWidth >= 640
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: title),
                      const SizedBox(width: Space.lg),
                      action,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      title,
                      const SizedBox(height: Space.md),
                      action,
                    ],
                  );
          },
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            fact(
              Icons.layers_outlined,
              '${stats.total} ${_count(stats.total, 'flashcard', 'flashcards')}',
            ),
            fact(
              Icons.checklist,
              '${deck.quiz.length} '
              '${_count(deck.quiz.length, 'question', 'questions')}',
            ),
            fact(
              Icons.headphones,
              '${podcasts.length} '
              '${_count(podcasts.length, 'podcast', 'podcasts')}',
            ),
            fact(Icons.schedule, '${due.length} due'),
          ],
        ),
        const SizedBox(height: Space.lg),
        DeckAnalytics(deck: deck, embedded: true),
        const SizedBox(height: Space.lg),
        Text(
          'Last studied: ${_lastStudied(s.lastStudied(deck.id), s.now)}',
          style: context.text.labelMedium!.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  String _lastStudied(DateTime? t, DateTime now) {
    if (t == null) return 'never';
    final h = t.hour.toString().padLeft(2, '0');
    final m = t.minute.toString().padLeft(2, '0');
    final day = _dayWord(t, now);
    return '$day, $h:$m';
  }
}
