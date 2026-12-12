import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../services/speech.dart';
import '../state/app_state.dart';
import 'ai_origin_banner.dart';
import 'common.dart';
import 'desk.dart';
import 'library_screen.dart';
import 'podcast_player.dart';
import 'quiz_screen.dart' show clock;
import '../theme/app_color_scheme.dart';

/// Asks which deck to turn into a podcast and makes it. Returns the new
/// podcast, or null if cancelled.
Future<Podcast?> generatePodcastFlow(
  BuildContext context, {
  String? materialId,
}) async {
  final s = context.read<AppState>();
  final id =
      materialId ??
      await showDialog<String>(
        context: context,
        builder: (_) => const _NewPodcastDialog(),
      );
  if (id == null || !context.mounted) return null;
  if (s.cardsFor(id).isEmpty && (s.materialById(id)?.notes.isEmpty ?? true)) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('Add notes or flashcards to this deck first.'),
        ),
      );
    return null;
  }
  return s.generatePodcast(id);
}

/// "Generate a podcast": pick a deck.
class _NewPodcastDialog extends StatefulWidget {
  const _NewPodcastDialog();
  @override
  State<_NewPodcastDialog> createState() => _NewPodcastDialogState();
}

class _NewPodcastDialogState extends State<_NewPodcastDialog> {
  String? _deck;

  @override
  Widget build(BuildContext context) {
    final decks = context.read<AppState>().materials;
    return AlertDialog(
      title: const Text('Generate a podcast'),
      content: SizedBox(
        width: 360,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Choose a study deck to generate a two-host study podcast.',
              style: TextStyle(color: context.colors.onSurfaceVariant),
            ),
            const SizedBox(height: Space.md),
            DropdownButtonFormField<String>(
              key: const ValueKey('podcast-deck'),
              initialValue: _deck,
              isExpanded: true,
              hint: const Text('Select a deck'),
              decoration: const InputDecoration(
                border: OutlineInputBorder(),
                isDense: true,
              ),
              items: [
                for (final m in decks)
                  DropdownMenuItem(
                    value: m.id,
                    child: Text(m.title, overflow: TextOverflow.ellipsis),
                  ),
              ],
              onChanged: (v) => setState(() => _deck = v),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _deck == null ? null : () => Navigator.pop(context, _deck),
          style: FilledButton.styleFrom(
            backgroundColor: context.colors.primary,
          ),
          child: const Text('Generate'),
        ),
      ],
    );
  }
}

class PodcastsPage extends StatefulWidget {
  const PodcastsPage({super.key, this.speech});

  /// Replaces the device voice (tests).
  final SpeechService? speech;

  @override
  State<PodcastsPage> createState() => _PodcastsPageState();
}

class _PodcastsPageState extends State<PodcastsPage> {
  bool _generating = false;
  String? _selectedId;
  String? _deckId;
  final _search = TextEditingController();
  final _listFocus = FocusNode(debugLabel: 'podcast list');

  @override
  void dispose() {
    _search.dispose();
    _listFocus.dispose();
    super.dispose();
  }

  Future<void> _new() async {
    final s = context.read<AppState>();
    if (s.materials.isEmpty) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(content: Text('Create a deck first.')));
      return;
    }
    final id = await showDialog<String>(
      context: context,
      builder: (_) => const _NewPodcastDialog(),
    );
    if (id == null || !mounted) return;
    setState(() => _generating = true);
    final p = await generatePodcastFlow(context, materialId: id);
    if (!mounted) return;
    setState(() {
      _generating = false;
      if (p != null) _selectedId = p.id;
    });
    if (p != null) await openPodcast(context, p.id, speech: widget.speech);
  }

  void _play(Podcast p) => openPodcast(context, p.id, speech: widget.speech);

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _search.text.trim().toLowerCase();
    final all = s.podcasts;
    final deckIds = <String>{for (final p in all) p.materialId};
    final deckId = deckIds.contains(_deckId) ? _deckId : null;
    final shown = [
      for (final p in all)
        if ((deckId == null || p.materialId == deckId) &&
            (q.isEmpty ||
                p.title.toLowerCase().contains(q) ||
                (s.materialById(p.materialId)?.title ?? '')
                    .toLowerCase()
                    .contains(q)))
          p,
    ];
    final selected =
        shown.where((p) => p.id == _selectedId).firstOrNull ??
        shown.firstOrNull;
    final label = context.text.labelSmall!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    // Filters and search are noise for a short list.
    final showTools = all.length > 4;

    final header = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const LibraryTabs(selected: 2),
        const SizedBox(height: Space.sm),
        Headline(
          title: 'Another way into your ideas.',
          sub: 'Turn any deck into a study podcast you can listen to anywhere.',
          size: 34,
          actions: [
            DeskButton(
              label: 'New podcast',
              icon: Icons.add,
              primary: true,
              busy: _generating,
              onPressed: _new,
            ),
          ],
        ),
      ],
    );

    Widget body;
    if (all.isEmpty) {
      body = _generating
          ? const SizedBox.shrink()
          : Padding(
              padding: EdgeInsets.symmetric(vertical: Space.xxl),
              child: Column(
                children: [
                  Icon(
                    Icons.headphones,
                    size: 48,
                    color: context.colors.secondary,
                  ),
                  SizedBox(height: Space.compact),
                  Text('No podcasts yet', style: context.text.titleMedium!),
                  SizedBox(height: Space.xs),
                  Text(
                    'Tap "New podcast" to turn a deck into a conversation.',
                    style: TextStyle(color: context.colors.onSurfaceVariant),
                  ),
                ],
              ),
            );
    } else {
      final controls = Row(
        children: [
          Expanded(
            child: Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilterChipButton(
                  label: 'All episodes · ${all.length}',
                  selected: deckId == null,
                  onTap: () => setState(() => _deckId = null),
                ),
                _DeckFilter(
                  decks: [
                    for (final id in deckIds)
                      (id, s.materialById(id)?.title ?? 'A deleted deck'),
                  ],
                  value: deckId,
                  onChanged: (v) => setState(() => _deckId = v),
                ),
              ],
            ),
          ),
        ],
      );
      final searchBox = TextField(
        controller: _search,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          hintText: 'Search episodes',
          prefixIcon: const Icon(Icons.search, size: 20),
          suffixIcon: _search.text.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(Space.compact),
                  child: Text('/', style: label),
                )
              : IconButton(
                  tooltip: 'Clear search',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => setState(_search.clear),
                ),
          filled: true,
          fillColor: context.colors.surfaceContainerLowest,
          contentPadding: const EdgeInsets.symmetric(vertical: Space.compact),
        ),
      );
      final list = Focus(
        focusNode: _listFocus,
        onKeyEvent: (_, e) {
          if (e is KeyDownEvent &&
              e.logicalKey == LogicalKeyboardKey.space &&
              selected != null) {
            _play(selected);
            return KeyEventResult.handled;
          }
          return KeyEventResult.ignored;
        },
        child: Panel(
          padding: EdgeInsets.zero,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  Space.md,
                  Space.md,
                  Space.md,
                  Space.sm,
                ),
                child: Row(
                  children: [
                    const Expanded(child: Eyebrow('Your audio study library')),
                    const Eyebrow('Duration'),
                  ],
                ),
              ),
              if (shown.isEmpty)
                NoMatches(what: 'episodes', query: _search.text.trim())
              else
                for (final p in shown)
                  _EpisodeRow(
                    podcast: p,
                    selected: p.id == selected?.id,
                    onSelect: () {
                      setState(() => _selectedId = p.id);
                      _listFocus.requestFocus();
                    },
                    onPlay: () => _play(p),
                  ),
            ],
          ),
        ),
      );
      final rail = selected == null
          ? const SizedBox.shrink()
          : _SelectedRail(podcast: selected, onPlay: () => _play(selected));
      body = LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 820;
          final left = Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (showTools) ...[
                if (wide)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(child: controls),
                      const SizedBox(width: Space.md),
                      SizedBox(width: 320, child: searchBox),
                    ],
                  )
                else ...[
                  controls,
                  const SizedBox(height: Space.md),
                  searchBox,
                ],
                const SizedBox(height: Space.md),
              ],
              if (wide)
                list
              else ...[
                rail,
                const SizedBox(height: Space.md),
                list,
              ],
            ],
          );
          if (!wide) return left;
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: left),
              const SizedBox(width: Space.lg),
              SizedBox(
                width: 320,
                // Lines up with the top of the list, below the controls.
                child: Padding(
                  padding: EdgeInsets.only(top: showTools ? Space.xxl : 0),
                  child: rail,
                ),
              ),
            ],
          );
        },
      );
    }

    return Column(
      children: [
        Expanded(
          child: ListView(
            padding: contentPadding(
              context,
              side: pageGutter(context),
              top: Space.lg,
              bottom: Space.xl,
              maxWidth: 1400,
            ),
            children: [
              header,
              const SizedBox(height: Space.lg),
              if (_generating)
                const Padding(
                  padding: EdgeInsets.only(bottom: Space.compact),
                  child: SoftCard(
                    child: Row(
                      children: [
                        SizedBox(
                          width: Space.md,
                          height: 18,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        ),
                        SizedBox(width: Space.compact),
                        Text('Writing your podcast…'),
                      ],
                    ),
                  ),
                ),
              body,
            ],
          ),
        ),
      ],
    );
  }
}

/// "All decks" chip that opens a list of the decks that have episodes.
class _DeckFilter extends StatelessWidget {
  const _DeckFilter({
    required this.decks,
    required this.value,
    required this.onChanged,
  });
  final List<(String, String)> decks;
  final String? value;
  final ValueChanged<String?> onChanged;

  @override
  Widget build(BuildContext context) {
    final current = decks.where((d) => d.$1 == value).firstOrNull;
    return PopupMenuButton<String>(
      tooltip: 'Filter by deck',
      onSelected: (v) => onChanged(v.isEmpty ? null : v),
      itemBuilder: (_) => [
        const PopupMenuItem(value: '', child: Text('All decks')),
        for (final d in decks) PopupMenuItem(value: d.$1, child: Text(d.$2)),
      ],
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.compact,
          vertical: Space.sm,
        ),
        constraints: const BoxConstraints(maxWidth: 240),
        decoration: BoxDecoration(
          color: current == null
              ? context.colors.surfaceContainerLowest
              : context.colors.secondaryContainer,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: current == null
                ? context.colors.outlineVariant
                : context.colors.primary,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Flexible(
              child: Text(
                current?.$2 ?? 'All decks',
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
            ),
            const Icon(Icons.arrow_drop_down, size: 18),
          ],
        ),
      ),
    );
  }
}

/// One episode in the library list: play, title, source and age, length, menu.
class _EpisodeRow extends StatelessWidget {
  const _EpisodeRow({
    required this.podcast,
    required this.selected,
    required this.onSelect,
    required this.onPlay,
  });
  final Podcast podcast;
  final bool selected;
  final VoidCallback onSelect;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = s.materialById(podcast.materialId);
    return Container(
      decoration: BoxDecoration(
        color: selected ? context.colors.secondaryContainer : null,
        border: Border(
          top: BorderSide(color: context.colors.outlineVariant),
          left: BorderSide(
            color: selected ? context.colors.primary : Colors.transparent,
            width: 2,
          ),
        ),
      ),
      child: InkWell(
        onTap: onSelect,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.md,
            Space.compact,
            Space.sm,
            Space.compact,
          ),
          child: Row(
            children: [
              IconButton.outlined(
                tooltip: 'Play ${podcast.title}',
                onPressed: onPlay,
                color: context.colors.primary,
                style: IconButton.styleFrom(
                  shape: const CircleBorder(),
                  side: BorderSide(color: context.colors.outlineVariant),
                  backgroundColor: context.colors.surfaceContainerLowest,
                ),
                icon: const Icon(Icons.play_arrow_outlined),
              ),
              const SizedBox(width: Space.sm),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      podcast.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.titleMedium!,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'From ${deck?.title ?? 'a deleted deck'} · '
                      '${timeAgo(podcast.createdAt, s.now)}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.bodyMedium!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                clock(podcast.seconds),
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              EpisodeMenu(podcast: podcast, onPlay: onPlay),
            ],
          ),
        ),
      ),
    );
  }
}

class EpisodeMenu extends StatelessWidget {
  const EpisodeMenu({super.key, required this.podcast, required this.onPlay});
  final Podcast podcast;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final s = context.read<AppState>();
    final deck = s.materialById(podcast.materialId);
    return PopupMenuButton<String>(
      tooltip: 'Podcast options',
      onSelected: (v) {
        switch (v) {
          case 'play':
            onPlay();
          case 'copy':
            copyTranscript(context, podcast);
          case 'deck':
            openDeck(context, podcast.materialId);
          case 'delete':
            confirmAction(
              context,
              title: 'Delete this audio lesson?',
              message: 'The lesson and its transcript will be deleted.',
            ).then((ok) {
              if (ok) s.deletePodcast(podcast.id);
            });
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(value: 'play', child: Text('Play')),
        const PopupMenuItem(value: 'copy', child: Text('Copy transcript')),
        if (deck != null)
          const PopupMenuItem(value: 'deck', child: Text('Open deck')),
        PopupMenuItem(
          value: 'delete',
          child: Text(
            'Delete',
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ),
      ],
    );
  }
}

/// The right-hand column: a dark card for the selected episode and a panel
/// with what you can do with it.
class _SelectedRail extends StatelessWidget {
  const _SelectedRail({required this.podcast, required this.onPlay});
  final Podcast podcast;
  final VoidCallback onPlay;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = s.materialById(podcast.materialId);
    final onDark = context.text.labelSmall!.copyWith(
      color: context.colors.onPrimary.withValues(alpha: 0.7),
    );
    final secs = podcast.seconds;
    final why = podcast.offlineReason;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('episode-card'),
          padding: const EdgeInsets.all(Space.lg),
          decoration: BoxDecoration(
            color: context.colors.primary,
            borderRadius: BorderRadius.circular(Radii.card),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(child: Text('NAUWOO / AUDIO STUDY', style: onDark)),
                  Icon(
                    Icons.headphones,
                    size: 16,
                    color: context.colors.onPrimary.withValues(alpha: 0.7),
                  ),
                ],
              ),
              const SizedBox(height: Space.lg),
              Text(
                podcast.title,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: context.text.headlineLarge!.copyWith(
                  color: context.colors.onPrimary,
                ),
              ),
              const SizedBox(height: Space.lg),
              _Waveform(seed: podcast.id.hashCode),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(child: Text('JILL + JACK', style: onDark)),
                  Text(
                    '${(secs ~/ 60).toString().padLeft(2, '0')}:'
                    '${(secs % 60).toString().padLeft(2, '0')}',
                    style: onDark,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Selected / Ready to listen'),
              const SizedBox(height: Space.md),
              Align(
                alignment: Alignment.centerLeft,
                child: DeskButton(
                  label: 'Play episode',
                  icon: Icons.play_arrow_outlined,
                  primary: true,
                  onPressed: onPlay,
                ),
              ),
              if (deck != null) ...[
                const SizedBox(height: Space.sm),
                ArrowLink(
                  'Open deck & transcript',
                  onTap: () => openDeck(context, podcast.materialId),
                ),
              ],
              const SizedBox(height: Space.md),
              Divider(height: 1, color: context.colors.outlineVariant),
              const SizedBox(height: Space.md),
              if (why == null)
                Text(
                  'AI-generated audio. Check important details against your '
                  'source.',
                  style: context.text.bodyMedium!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                )
              else
                AiOriginBanner(
                  what: 'This audio lesson',
                  reason: why,
                  onRetry: () => s.retryPodcast(podcast.id),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

/// The selected episode in the Library's detail pane: the player itself,
/// ready to play, with the transcript beside it. It never starts by itself
/// unless [autoPlay] is set (the list's Play action).
class EpisodeDetail extends StatelessWidget {
  const EpisodeDetail({
    super.key,
    required this.podcast,
    this.speech,
    this.autoPlay = false,
  });
  final Podcast podcast;
  final SpeechService? speech;
  final bool autoPlay;

  @override
  Widget build(BuildContext context) {
    final why = podcast.offlineReason;
    return LayoutBuilder(
      builder: (context, box) => MediaQuery(
        // The player lays out against this pane, not the whole window.
        data: MediaQuery.of(context)
            .copyWith(size: Size(box.maxWidth, box.maxHeight)),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            Gutter.page,
            Space.lg,
            Gutter.page,
            Space.lg,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (why != null) ...[
                AiOriginBanner(
                  what: 'This audio lesson',
                  reason: why,
                  onRetry: () =>
                      context.read<AppState>().retryPodcast(podcast.id),
                ),
                const SizedBox(height: Space.md),
              ],
              Expanded(
                child: PodcastPlayer(
                  podcastId: podcast.id,
                  speech: speech,
                  embedded: true,
                  fill: true,
                  autoPlay: autoPlay,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Asks which deck, writes the podcast, and returns it (null if cancelled or
/// there is no deck to start from).
Future<Podcast?> startNewPodcast(BuildContext context) async {
  final s = context.read<AppState>();
  if (s.materials.isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Create a deck first.')));
    return null;
  }
  final id = await showDialog<String>(
    context: context,
    builder: (_) => const _NewPodcastDialog(),
  );
  if (id == null || !context.mounted) return null;
  return generatePodcastFlow(context, materialId: id);
}

/// Decorative bars; the same episode always draws the same shape.
class _Waveform extends StatelessWidget {
  const _Waveform({required this.seed});
  final int seed;

  @override
  Widget build(BuildContext context) {
    final rnd = math.Random(seed);
    return SizedBox(
      height: 44,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          for (var i = 0; i < 28; i++)
            Container(
              width: 4,
              height: 8 + rnd.nextInt(37).toDouble(),
              decoration: BoxDecoration(
                color: context.colors.onPrimary.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(Radii.xs),
              ),
            ),
        ],
      ),
    );
  }
}

/// One podcast in a list: play button, title, source and age, length, menu.
class PodcastRow extends StatelessWidget {
  const PodcastRow({super.key, required this.podcast, this.speech});
  final Podcast podcast;
  final SpeechService? speech;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = s.materialById(podcast.materialId);
    void play() => openPodcast(context, podcast.id, speech: speech);
    return InkWell(
      onTap: play,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          Space.md,
          Space.compact,
          Space.sm,
          Space.compact,
        ),
        child: Row(
          children: [
            IconButton.outlined(
              tooltip: 'Play ${podcast.title}',
              onPressed: play,
              color: context.colors.primary,
              icon: const Icon(Icons.play_arrow),
            ),
            const SizedBox(width: Space.sm),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    podcast.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'From ${deck?.title ?? 'a deleted deck'}, ${timeAgo(podcast.createdAt, s.now)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            Text(
              clock(podcast.seconds),
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            PopupMenuButton<String>(
              tooltip: 'Podcast options',
              onSelected: (v) {
                switch (v) {
                  case 'play':
                    play();
                  case 'copy':
                    copyTranscript(context, podcast);
                  case 'deck':
                    openDeck(context, podcast.materialId);
                  case 'delete':
                    confirmAction(
                      context,
                      title: 'Delete this audio lesson?',
                      message: 'The lesson and its transcript will be deleted.',
                    ).then((ok) {
                      if (ok) s.deletePodcast(podcast.id);
                    });
                }
              },
              itemBuilder: (_) => [
                const PopupMenuItem(value: 'play', child: Text('Play')),
                const PopupMenuItem(
                  value: 'copy',
                  child: Text('Copy transcript'),
                ),
                if (deck != null)
                  const PopupMenuItem(value: 'deck', child: Text('Open deck')),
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
      ),
    );
  }
}
