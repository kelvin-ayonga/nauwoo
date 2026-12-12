import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../domain/models.dart';
import '../services/speech.dart';
import '../state/app_state.dart';
import '../core/tokens.dart';
import 'common.dart';
import 'desk.dart';
import 'quiz_screen.dart' show clock;
import '../theme/app_color_scheme.dart';

/// Opens the podcast player and starts playing. [speech] replaces the device
/// voice (tests use a silent one).
Future<void> openPodcast(
  BuildContext context,
  String podcastId, {
  SpeechService? speech,
}) => showModalPanel<void>(
  context,
  (_) => PodcastPlayer(podcastId: podcastId, speech: speech),
);

/// Copies "Jill: …\nJack: …" to the clipboard.
void copyTranscript(BuildContext context, Podcast p) {
  Clipboard.setData(
    ClipboardData(
      text: p.lines.map((l) => '${l.speaker}: ${l.text}').join('\n'),
    ),
  );
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(
      const SnackBar(content: Text('Transcript copied to the clipboard.')),
    );
}

class PodcastPlayer extends StatefulWidget {
  const PodcastPlayer({
    super.key,
    required this.podcastId,
    this.speech,
    this.embedded = false,
    this.autoPlay,
    this.fill = false,
  });
  final String podcastId;
  final SpeechService? speech;

  /// Sits inside a page (the deck's Podcast tab): no header, does not start
  /// playing by itself, and the transcript scrolls with the page.
  final bool embedded;

  /// Start playing as soon as it opens. By default only the full player does.
  final bool? autoPlay;

  /// Embedded in a pane of fixed height: the player stays put on top and
  /// only the transcript scrolls, following the line being spoken.
  final bool fill;

  @override
  State<PodcastPlayer> createState() => _PodcastPlayerState();
}

class _PodcastPlayerState extends State<PodcastPlayer> {
  late final SpeechService _speech = widget.speech ?? DeviceSpeech();
  final _scroll = ScrollController();
  final Map<int, GlobalKey> _keys = {};
  final _lineWatch = Stopwatch();
  Timer? _ticker;

  int _index = 0;
  bool _playing = false;
  bool _ended = false;
  int _token = 0; // bumped to cancel the running playback loop

  @override
  void initState() {
    super.initState();
    _ticker = Timer.periodic(const Duration(milliseconds: 250), (_) {
      if (_playing && mounted) setState(() {});
    });
    if (widget.autoPlay ?? !widget.embedded) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _play());
    }
  }

  @override
  void dispose() {
    _token++;
    _ticker?.cancel();
    _speech.stop();
    if (widget.speech == null) _speech.dispose();
    _scroll.dispose();
    super.dispose();
  }

  Podcast? get _podcast => context
      .read<AppState>()
      .podcasts
      .where((p) => p.id == widget.podcastId)
      .firstOrNull;

  Future<void> _play() async {
    final p = _podcast;
    if (p == null || _playing || p.lines.isEmpty) return;
    if (_ended) {
      _index = 0;
      _ended = false;
    }
    final token = ++_token;
    setState(() => _playing = true);
    while (mounted && token == _token && _index < p.lines.length) {
      final line = p.lines[_index];
      _lineWatch
        ..reset()
        ..start();
      _scrollToCurrent();
      await _speech.speak(line.text, speaker: line.speaker);
      if (!mounted || token != _token) return; // paused or skipped meanwhile
      if (_index >= p.lines.length - 1) {
        setState(() {
          _playing = false;
          _ended = true;
        });
        return;
      }
      setState(() => _index++);
    }
  }

  Future<void> _pause() async {
    _token++;
    _lineWatch.stop();
    await _speech.stop();
    if (mounted) setState(() => _playing = false);
  }

  /// Jumps to line [to], keeping playing if it was playing.
  Future<void> _seek(int to) async {
    final p = _podcast;
    if (p == null || p.lines.isEmpty) return;
    final wasPlaying = _playing;
    _token++;
    await _speech.stop();
    if (!mounted) return;
    setState(() {
      _index = to.clamp(0, p.lines.length - 1);
      _ended = false;
      _playing = false;
      _lineWatch.reset();
    });
    _scrollToCurrent();
    if (wasPlaying) _play();
  }

  void _scrollToCurrent() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = _keys[_index]?.currentContext;
      if (ctx != null && ctx.mounted) {
        Scrollable.ensureVisible(
          ctx,
          duration: const Duration(milliseconds: 250),
          alignment: 0.3,
        );
      }
    });
  }

  /// Estimated seconds played so far.
  double _elapsed(Podcast p) {
    var done = 0.0;
    for (var i = 0; i < _index && i < p.lines.length; i++) {
      done += spokenDuration(p.lines[i].text).inMilliseconds / 1000;
    }
    if (_ended) return p.seconds.toDouble();
    final current =
        spokenDuration(p.lines[_index.clamp(0, p.lines.length - 1)].text)
            .inMilliseconds /
        1000;
    return done + (_lineWatch.elapsedMilliseconds / 1000).clamp(0, current);
  }

  Future<void> _regenerate(AppState s) async {
    await _pause();
    await s.regeneratePodcast(widget.podcastId);
    if (!mounted) return;
    setState(() {
      _index = 0;
      _ended = false;
      _keys.clear();
    });
    _play();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final p = _podcast;
    final narrow = MediaQuery.sizeOf(context).width < 760;
    if (p == null) {
      return const Center(child: Text('This podcast no longer exists.'));
    }
    final player = _playerPanel(context, s, p);
    final transcript = _transcript(p);
    if (widget.embedded && widget.fill) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _headerCard(context, s, p),
          const SizedBox(height: Space.md),
          Expanded(child: _transcript(p, scrolls: true)),
        ],
      );
    }
    if (widget.embedded) {
      return narrow
          ? Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                player,
                const SizedBox(height: Space.md),
                transcript,
              ],
            )
          : Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(width: 380, child: player),
                const SizedBox(width: Space.lg),
                Expanded(child: transcript),
              ],
            );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              20,
              Space.compact,
              Space.compact,
              Space.compact,
            ),
            child: Row(
              children: [
                Icon(Icons.headphones, size: 16, color: context.colors.primary),
                const SizedBox(width: Space.sm),
                const Text(
                  'AI Study Podcast',
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).maybePop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: narrow
                ? SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(Space.md),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        player,
                        const SizedBox(height: Space.md),
                        transcript,
                      ],
                    ),
                  )
                : SingleChildScrollView(
                    controller: _scroll,
                    padding: const EdgeInsets.all(Space.lg),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(width: 380, child: player),
                        const SizedBox(width: Space.lg),
                        Expanded(child: transcript),
                      ],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  /// One full-width card: what is playing, the progress, the controls and
  /// Regenerate.
  Widget _headerCard(BuildContext context, AppState s, Podcast p) {
    final total = p.seconds;
    final elapsed = _elapsed(p).round();
    final soft = context.colors.onPrimary.withValues(alpha: 0.85);
    final controls = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        IconButton(
          tooltip: 'Previous line',
          color: context.colors.onPrimary,
          onPressed: () => _seek(_index - 1),
          icon: const Icon(Icons.replay_10),
        ),
        IconButton.filled(
          tooltip: _playing ? 'Pause' : 'Play',
          iconSize: 28,
          style: IconButton.styleFrom(
            backgroundColor: context.colors.onPrimary,
            foregroundColor: context.colors.primary,
            minimumSize: const Size(56, 56),
          ),
          onPressed: _playing ? _pause : _play,
          icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
        ),
        IconButton(
          tooltip: 'Next line',
          color: context.colors.onPrimary,
          onPressed: () => _seek(_index + 1),
          icon: const Icon(Icons.forward_10),
        ),
      ],
    );
    final progress = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.xs),
          child: LinearProgressIndicator(
            key: const ValueKey('podcast-progress'),
            value: total == 0 ? 0 : (elapsed / total).clamp(0.0, 1.0),
            minHeight: 4,
            color: context.colors.onPrimary,
            backgroundColor: context.colors.onPrimary.withValues(alpha: 0.3),
          ),
        ),
        const SizedBox(height: Space.xs),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              clock(elapsed),
              key: const ValueKey('podcast-elapsed'),
              style: context.text.labelSmall!.copyWith(color: soft),
            ),
            Text(
              clock(total),
              style: context.text.labelSmall!.copyWith(color: soft),
            ),
          ],
        ),
      ],
    );
    final regenerate = OutlinedButton.icon(
      onPressed: () => _regenerate(s),
      icon: const Icon(Icons.refresh, size: 18),
      label: const Text('Regenerate'),
      style: OutlinedButton.styleFrom(
        backgroundColor: Colors.transparent,
        foregroundColor: context.colors.onPrimary,
        side: BorderSide(
          color: context.colors.onPrimary.withValues(alpha: 0.6),
        ),
      ),
    );
    return Container(
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: context.colors.primary,
        borderRadius: BorderRadius.circular(Radii.card),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.title,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: context.text.headlineMedium!.copyWith(
                        color: context.colors.onPrimary,
                      ),
                    ),
                    const SizedBox(height: Space.xs),
                    Text(
                      'From ${s.materialById(p.materialId)?.title ?? 'a deleted deck'}'
                      ' · JILL + JACK',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(color: soft),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: Space.md),
              Text(
                _playing ? 'NOW PLAYING' : 'READY',
                style: context.text.labelSmall!.copyWith(color: soft),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 640
                ? Row(
                    children: [
                      controls,
                      const SizedBox(width: Space.md),
                      Expanded(child: progress),
                      const SizedBox(width: Space.lg),
                      regenerate,
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      progress,
                      const SizedBox(height: Space.sm),
                      Row(children: [controls, const Spacer(), regenerate]),
                    ],
                  ),
          ),
        ],
      ),
    );
  }

  /// The dark cover card and the player controls under it.
  Widget _playerPanel(BuildContext context, AppState s, Podcast p) {
    final total = p.seconds;
    final elapsed = _elapsed(p).round();
    final label = context.text.labelSmall!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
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
                  Expanded(
                    child: Text(
                      'NAUWOO / AUDIO STUDY',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onPrimary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.headphones,
                    color: context.colors.onPrimary,
                    size: 20,
                  ),
                ],
              ),
              const SizedBox(height: Space.xl),
              Text(
                p.title,
                style: context.text.headlineMedium!.copyWith(
                  color: context.colors.onPrimary,
                ),
              ),
              const SizedBox(height: Space.sm),
              Text(
                'From ${s.materialById(p.materialId)?.title ?? 'a deleted deck'}',
                style: TextStyle(
                  color: context.colors.onPrimary.withValues(alpha: 0.85),
                ),
              ),
              const SizedBox(height: Space.lg),
              Container(
                height: 1,
                color: context.colors.onPrimary.withValues(alpha: 0.3),
              ),
              const SizedBox(height: Space.md),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'JILL + JACK',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.onPrimary.withValues(alpha: 0.8),
                      ),
                    ),
                  ),
                  Text(
                    clock(total),
                    style: context.text.labelSmall!.copyWith(
                      color: context.colors.onPrimary.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Panel(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      _playing ? 'NOW PLAYING' : 'READY',
                      style: label,
                    ),
                  ),
                  Text('1×', style: label),
                ],
              ),
              const SizedBox(height: Space.sm),
              ClipRRect(
                borderRadius: BorderRadius.circular(Radii.xs),
                child: LinearProgressIndicator(
                  key: const ValueKey('podcast-progress'),
                  value: total == 0 ? 0 : (elapsed / total).clamp(0.0, 1.0),
                  minHeight: 4,
                  color: context.colors.primary,
                  backgroundColor: context.colors.outlineVariant,
                ),
              ),
              const SizedBox(height: Space.sm),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    clock(elapsed),
                    key: const ValueKey('podcast-elapsed'),
                    style: label,
                  ),
                  Text(clock(total), style: label),
                ],
              ),
              const SizedBox(height: Space.md),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  IconButton(
                    tooltip: 'Previous line',
                    onPressed: () => _seek(_index - 1),
                    icon: const Icon(Icons.replay_10),
                  ),
                  const SizedBox(width: Space.sm),
                  IconButton.filled(
                    tooltip: _playing ? 'Pause' : 'Play',
                    iconSize: 28,
                    style: IconButton.styleFrom(
                      backgroundColor: context.colors.primary,
                      minimumSize: const Size(56, 56),
                    ),
                    onPressed: _playing ? _pause : _play,
                    icon: Icon(_playing ? Icons.pause : Icons.play_arrow),
                  ),
                  const SizedBox(width: Space.sm),
                  IconButton(
                    tooltip: 'Next line',
                    onPressed: () => _seek(_index + 1),
                    icon: const Icon(Icons.forward_10),
                  ),
                ],
              ),
              if (isDesktop) ...[
                const SizedBox(height: Space.sm),
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text('SPACE / PLAY OR PAUSE', style: label),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            DeskButton(
              label: 'Regenerate',
              icon: Icons.refresh,
              onPressed: () => _regenerate(s),
            ),
            if (!widget.embedded)
              DeskButton(
                label: 'Copy transcript',
                icon: Icons.copy,
                onPressed: () => copyTranscript(context, p),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        Text(
          'AI-generated audio based on this deck. Check important details '
          'against the source.',
          style: context.text.bodySmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _transcript(Podcast p, {bool scrolls = false}) {
    final lines = <Widget>[
      for (var i = 0; i < p.lines.length; i++)
        Padding(
          key: _keys.putIfAbsent(i, GlobalKey.new),
          padding: const EdgeInsets.only(bottom: Space.xs),
          child: InkWell(
            borderRadius: BorderRadius.circular(Radii.sm),
            onTap: () => _seek(i),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(
                horizontal: Space.compact,
                vertical: 14,
              ),
              decoration: BoxDecoration(
                color: i == _index
                    ? context.colors.secondaryContainer
                    : Colors.transparent,
                borderRadius: BorderRadius.circular(Radii.sm),
                border: Border(
                  left: BorderSide(
                    color: i == _index
                        ? context.colors.primary
                        : Colors.transparent,
                    width: 2,
                  ),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    i == _index && _playing
                        ? '${p.lines[i].speaker} · SPEAKING'
                        : p.lines[i].speaker,
                    style: context.text.labelMedium!.copyWith(
                      color: context.colors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(p.lines[i].text, style: context.text.bodyLarge!),
                ],
              ),
            ),
          ),
        ),
    ];
    if (!scrolls) {
      return Panel(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('Transcript'),
            const SizedBox(height: Space.md),
            ...lines,
          ],
        ),
      );
    }
    // Fixed height: the header stays, the lines scroll under it.
    return Panel(
      padding: EdgeInsets.zero,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 0),
            child: Eyebrow('Transcript'),
          ),
          const SizedBox(height: Space.sm),
          Divider(height: 1, color: context.colors.outlineVariant),
          Expanded(
            child: SingleChildScrollView(
              controller: _scroll,
              padding: const EdgeInsets.all(Space.md),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: lines,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
