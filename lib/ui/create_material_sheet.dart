import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../services/pickers.dart';
import '../services/sources.dart';
import '../state/app_state.dart';
import 'woo_flows.dart';
import 'library_screen.dart' show kindIcon;
import '../theme/app_color_scheme.dart';

Future<void> showCreateMaterialSheet(
  BuildContext context, {
  MaterialKind? startWith,
}) {
  final app = context.read<AppState>();
  // A centred panel on wide windows, a bottom sheet on phones.
  if (MediaQuery.sizeOf(context).width >= 700) {
    return showDialog<void>(
      context: context,
      barrierColor: context.colors.scrim.withValues(alpha: 0.4),
      builder: (_) => ChangeNotifierProvider.value(
        value: app,
        child: Dialog(
          insetPadding: const EdgeInsets.all(Space.lg),
          clipBehavior: Clip.antiAlias,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 900),
            child: _CreateSheet(startWith: startWith, panel: true),
          ),
        ),
      ),
    );
  }
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (_) => ChangeNotifierProvider.value(
      value: app,
      child: _CreateSheet(startWith: startWith),
    ),
  );
}

class _CreateSheet extends StatefulWidget {
  const _CreateSheet({this.startWith, this.panel = false});

  /// Skip the list and go straight to this source.
  final MaterialKind? startWith;

  /// True inside the centred panel (wide windows), false in a bottom sheet.
  final bool panel;
  @override
  State<_CreateSheet> createState() => _CreateSheetState();
}

enum _Step { pick, link, voice, review }

const _audioExtensions = ['mp3', 'm4a', 'wav', 'aac', 'flac', 'ogg'];
const _videoExtensions = ['mp4', 'mov', 'm4v', 'webm'];

class _CreateSheetState extends State<_CreateSheet> {
  _Step _step = _Step.pick;
  MaterialKind _kind = MaterialKind.textNote;
  String _sourceRef = '';

  /// True while a file or page is being read.
  bool _busy = false;

  /// Shown on the step you are on when something could not be read.
  String? _problem;

  final _title = TextEditingController();
  final _body = TextEditingController();
  final _link = TextEditingController();
  bool _listening = false;
  String _heard = '';

  @override
  void initState() {
    super.initState();
    final first = widget.startWith;
    if (first != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _choose(first));
    }
  }

  @override
  void dispose() {
    _title.dispose();
    _body.dispose();
    _link.dispose();
    if (_listening) context.read<AppState>().dictation.stop();
    super.dispose();
  }

  AppState get _app => context.read<AppState>();

  void _toReview({String? title, String? text}) => setState(() {
    if (title != null) _title.text = title;
    if (text != null) _body.text = text;
    _step = _Step.review;
  });

  /// Runs [read] with a spinner; a [SourceException] becomes the message.
  Future<void> _read(Future<void> Function() read) async {
    setState(() {
      _busy = true;
      _problem = null;
    });
    try {
      await read();
    } on SourceException catch (e) {
      if (mounted) setState(() => _problem = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _choose(MaterialKind kind) async {
    _kind = kind;
    _sourceRef = '';
    _problem = null;
    switch (kind) {
      case MaterialKind.textNote:
        _toReview();
      case MaterialKind.webArticle || MaterialKind.youtube:
        setState(() => _step = _Step.link);
      case MaterialKind.voiceMemo:
        setState(() => _step = _Step.voice);
      case MaterialKind.pdf:
        final path = await pickFilePath(const ['pdf']);
        if (path == null || !mounted) return;
        await _read(() async {
          final r = await _app.sources.pdf(path);
          _sourceRef = fileNameOf(path);
          _toReview(title: r.title, text: r.text);
        });
      case MaterialKind.audioFile:
        final path = await pickFilePath(_audioExtensions);
        if (path == null || !mounted) return;
        await _transcribeOrPaste(path, () => _app.ai.transcribeAudio(path));
      case MaterialKind.videoFile:
        final path = await pickFilePath(_videoExtensions);
        if (path == null || !mounted) return;
        await _transcribeOrPaste(path, () => _app.ai.transcribeVideo(path));
      case MaterialKind.image:
        final path = await pickPhotoPath();
        if (path == null || !mounted) return;
        await _transcribeOrPaste(path, () => _app.ai.readImage(path));
    }
  }

  /// Audio and pictures need the AI service. When it cannot help, keep the
  /// source and let the person paste the text themselves.
  Future<void> _transcribeOrPaste(
    String path,
    Future<String> Function() read,
  ) async {
    _sourceRef = fileNameOf(path);
    final name = _sourceRef.replaceFirst(RegExp(r'\.[^.]+$'), '');
    await _read(() async {
      try {
        _toReview(title: name, text: await read());
      } on SourceException catch (e) {
        _toReview(title: name);
        setState(() => _problem = e.message);
      }
    });
  }

  Future<void> _fetchLink() async {
    final url = _link.text.trim();
    await _read(() async {
      final r = _kind == MaterialKind.youtube
          ? await _app.sources.youtube(url)
          : await _app.sources.webArticle(url);
      _sourceRef = url;
      _toReview(title: r.title, text: r.text);
    });
  }

  Future<void> _toggleListening() async {
    final voice = _app.dictation;
    if (_listening) {
      await voice.stop();
      if (mounted) setState(() => _listening = false);
      return;
    }
    final why = await voice.start((t) {
      if (mounted) setState(() => _heard = t);
    });
    if (!mounted) return;
    setState(() {
      _problem = why;
      _listening = why == null;
    });
  }

  Future<void> _stopAndReview() async {
    if (_listening) {
      await _app.dictation.stop();
      _listening = false;
    }
    _sourceRef = 'Voice memo';
    _toReview(title: 'Voice memo', text: _heard);
  }

  @override
  Widget build(BuildContext context) {
    final inset = widget.panel ? 0.0 : MediaQuery.of(context).viewInsets.bottom;
    final side = widget.panel ? 32.0 : 20.0;
    final picking = _step == _Step.pick && !_busy;
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Flexible(
            child: SingleChildScrollView(
              padding: EdgeInsets.fromLTRB(
                side,
                widget.panel ? Space.lg : 20,
                side,
                20 + inset,
              ),
              child: switch (_step) {
                _Step.pick => _picker(),
                _Step.link => _linkStep(),
                _Step.voice => _voiceStep(),
                _Step.review => _review(),
              },
            ),
          ),
          if (picking) _pickerFooter(side),
        ],
      ),
    );
  }

  // ---- Shared bits ------------------------------------------------------------

  Widget _header(String title, {bool back = false}) => Row(
    children: [
      if (back)
        IconButton(
          tooltip: 'Back',
          onPressed: _busy
              ? null
              : () async {
                  if (_listening) await _app.dictation.stop();
                  setState(() {
                    _listening = false;
                    _problem = null;
                    _step = _Step.pick;
                  });
                },
          icon: const Icon(Icons.arrow_back),
        ),
      Expanded(child: Text(title, style: context.text.headlineMedium!)),
      IconButton(
        tooltip: 'Close',
        onPressed: () => Navigator.pop(context),
        icon: const Icon(Icons.close),
      ),
    ],
  );

  Widget _problemBox() => _problem == null
      ? const SizedBox()
      : Container(
          margin: const EdgeInsets.only(top: Space.compact),
          padding: const EdgeInsets.all(Space.compact),
          decoration: BoxDecoration(
            color: context.status.warning.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(
              color: context.status.warning.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Icon(Icons.info_outline, size: 18),
              const SizedBox(width: Space.sm),
              Expanded(child: Text(_problem!)),
            ],
          ),
        );

  // ---- Step 1: choose a source ------------------------------------------------

  /// Every source the picker offers; the footer counts this list.
  List<_Source> get _sources => [
    for (final (kind, label, hint) in _kindSources)
      _Source(kindIcon(kind), label, hint, () => _choose(kind)),
    _Source(
      Icons.inventory_2_outlined,
      'Deck file',
      'Open a .woo deck someone shared',
      () {
        final host = Navigator.of(context, rootNavigator: true).context;
        Navigator.pop(context);
        importWooFlow(host);
      },
    ),
  ];

  Widget _picker() {
    final sources = _sources;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header('Create deck'),
        Padding(
          padding: EdgeInsets.only(top: Space.xs, bottom: Space.xs),
          child: Text(
            'Pick where your material comes from. Cards, quizzes, notes and '
            'podcasts are made from it.',
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
        ),
        _problemBox(),
        const SizedBox(height: Space.md),
        if (_busy)
          const Padding(
            padding: EdgeInsets.symmetric(vertical: Space.lg),
            child: Center(child: CircularProgressIndicator()),
          )
        else
          LayoutBuilder(
            builder: (context, box) {
              final cols = box.maxWidth >= 600
                  ? 3
                  : (box.maxWidth >= 360 ? 2 : 1);
              return Column(
                children: [
                  for (var i = 0; i < sources.length; i += cols)
                    Padding(
                      padding: EdgeInsets.only(top: i == 0 ? 0 : Space.compact),
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            for (var c = 0; c < cols; c++) ...[
                              if (c > 0) const SizedBox(width: Space.compact),
                              Expanded(
                                child: i + c < sources.length
                                    ? _SourceTile(
                                        sources[i + c],
                                        autofocus: i + c == 0,
                                      )
                                    : const SizedBox(),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
      ],
    );
  }

  /// Hairline strip under the picker: how many sources, and Cancel.
  Widget _pickerFooter(double side) => Container(
    padding: EdgeInsets.symmetric(horizontal: side, vertical: Space.md),
    decoration: BoxDecoration(
      border: Border(top: BorderSide(color: context.colors.outlineVariant)),
    ),
    child: Row(
      children: [
        Expanded(
          child: Text(
            '${_sources.length} supported source types'.toUpperCase(),
            style: context.text.labelSmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        const SizedBox(width: Space.compact),
        OutlinedButton(
          onPressed: () => Navigator.pop(context),
          style: OutlinedButton.styleFrom(
            foregroundColor: context.colors.onSurface,
            backgroundColor: context.colors.onPrimary.withValues(alpha: 0.7),
            side: BorderSide(color: context.colors.outlineVariant),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.md),
            ),
          ),
          child: const Text('Cancel'),
        ),
      ],
    ),
  );

  // ---- Step 2a: a web link or YouTube link ----------------------------------

  Widget _linkStep() {
    final video = _kind == MaterialKind.youtube;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(video ? 'YouTube video' : 'Web article', back: true),
        const SizedBox(height: Space.compact),
        TextField(
          controller: _link,
          autofocus: true,
          enabled: !_busy,
          keyboardType: TextInputType.url,
          textInputAction: TextInputAction.go,
          onSubmitted: (_) => _link.text.trim().isEmpty ? null : _fetchLink(),
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: video ? 'Video link' : 'Page address',
            hintText: video ? 'https://www.youtube.com/watch?v=…' : 'https://…',
            border: const OutlineInputBorder(),
          ),
        ),
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Text(
            video
                ? 'Works for videos that have captions (most do).'
                : 'Works for pages whose text shows without signing in.',
            style: context.text.bodySmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
        _problemBox(),
        const SizedBox(height: Space.md),
        FilledButton.icon(
          onPressed: _busy || _link.text.trim().isEmpty ? null : _fetchLink,
          icon: _busy
              ? const SizedBox(
                  width: Space.md,
                  height: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.download_outlined),
          label: Text(
            _busy
                ? 'Reading…'
                : (video ? 'Get the captions' : 'Get the article'),
          ),
        ),
      ],
    );
  }

  // ---- Step 2b: speak ------------------------------------------------------------

  Widget _voiceStep() => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _header('Voice memo', back: true),
      const SizedBox(height: Space.md),
      Center(
        child: IconButton.filled(
          tooltip: _listening ? 'Stop' : 'Start talking',
          iconSize: 36,
          style: IconButton.styleFrom(
            backgroundColor: _listening
                ? context.colors.error
                : context.colors.primary,
            minimumSize: const Size(80, 80),
          ),
          onPressed: _toggleListening,
          icon: Icon(_listening ? Icons.stop : Icons.mic),
        ),
      ),
      const SizedBox(height: Space.sm),
      Center(
        child: Text(
          _listening ? 'Listening… tap to stop' : 'Tap the microphone and talk',
          style: TextStyle(color: context.colors.onSurfaceVariant),
        ),
      ),
      _problemBox(),
      const SizedBox(height: Space.compact),
      Container(
        constraints: const BoxConstraints(minHeight: 120, maxHeight: 220),
        padding: const EdgeInsets.all(Space.compact),
        decoration: BoxDecoration(
          color: context.colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: context.colors.outlineVariant),
        ),
        child: SingleChildScrollView(
          child: Text(
            _heard.isEmpty ? 'What you say shows up here.' : _heard,
            style: TextStyle(
              color: _heard.isEmpty
                  ? context.colors.onSurfaceVariant
                  : context.colors.onSurface,
            ),
          ),
        ),
      ),
      const SizedBox(height: Space.md),
      FilledButton(
        onPressed: _heard.trim().isEmpty ? null : _stopAndReview,
        child: const Text('Use this'),
      ),
    ],
  );

  // ---- Step 3: review and generate -----------------------------------------------

  Widget _review() {
    final text = _kind == MaterialKind.textNote;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _header(switch (_kind) {
          MaterialKind.textNote => 'Text note',
          MaterialKind.pdf => 'PDF',
          MaterialKind.webArticle => 'Web article',
          MaterialKind.youtube => 'YouTube video',
          MaterialKind.voiceMemo => 'Voice memo',
          MaterialKind.audioFile => 'Audio file',
          MaterialKind.videoFile => 'Video file',
          MaterialKind.image => 'Image',
        }, back: true),
        if (_sourceRef.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Row(
              children: [
                Icon(
                  kindIcon(_kind),
                  size: 14,
                  color: context.colors.onSurfaceVariant,
                ),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text(
                    _sourceRef,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.bodySmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
        _problemBox(),
        const SizedBox(height: Space.compact),
        TextField(
          controller: _title,
          decoration: const InputDecoration(
            labelText: 'Title',
            border: OutlineInputBorder(),
          ),
        ),
        const SizedBox(height: Space.compact),
        TextField(
          controller: _body,
          minLines: 6,
          maxLines: 10,
          onChanged: (_) => setState(() {}),
          decoration: InputDecoration(
            labelText: text
                ? 'Paste or type your notes'
                : 'Text we found (you can edit it)',
            alignLabelWithHint: true,
            border: const OutlineInputBorder(),
            helperMaxLines: 3,
            helperText: text
                ? 'Quick cards: write "Front :: Back" or "The {{c1::heart}} pumps blood" '
                      'on its own line. Everything else is turned into cards by AI.'
                : (_problem != null
                      ? 'Paste the text here to carry on.'
                      : 'Check it looks right, then generate.'),
          ),
        ),
        const SizedBox(height: Space.md),
        FilledButton.icon(
          icon: const Icon(Icons.auto_awesome),
          label: const Text('Generate flashcards'),
          onPressed: _body.text.trim().isEmpty
              ? null
              : () {
                  context.read<AppState>().addMaterial(
                    _kind,
                    _title.text,
                    _body.text,
                    sourceRef: _sourceRef,
                  );
                  Navigator.pop(context);
                },
        ),
      ],
    );
  }
}

const _kindSources = [
  (MaterialKind.textNote, 'Text note', 'Paste or type notes'),
  (MaterialKind.pdf, 'PDF', 'Read the text from a PDF file'),
  (MaterialKind.webArticle, 'Web article', 'Paste a link to a page'),
  (MaterialKind.youtube, 'YouTube video', 'Use the video\'s captions'),
  (MaterialKind.voiceMemo, 'Voice memo', 'Say it out loud, we write it'),
  (MaterialKind.audioFile, 'Audio file', 'A lecture or recording'),
  (MaterialKind.videoFile, 'Video file', 'A lecture recording'),
  (MaterialKind.image, 'Image', 'A photo of notes or slides'),
];

class _Source {
  const _Source(this.icon, this.label, this.hint, this.onTap);
  final IconData icon;
  final String label;
  final String hint;
  final VoidCallback onTap;
}

/// A bordered tile in the picker grid. Focusable, with a visible ring.
class _SourceTile extends StatefulWidget {
  const _SourceTile(this.source, {this.autofocus = false});
  final _Source source;
  final bool autofocus;
  @override
  State<_SourceTile> createState() => _SourceTileState();
}

class _SourceTileState extends State<_SourceTile> {
  bool _focused = false;
  bool _hover = false;

  @override
  Widget build(BuildContext context) {
    final s = widget.source;
    final lit = _focused || _hover;
    return Material(
      color: _hover
          ? context.colors.surfaceContainer
          : context.colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        side: BorderSide(
          color: _focused
              ? context.colors.primary
              : context.colors.outlineVariant,
          width: _focused ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        autofocus: widget.autofocus,
        borderRadius: BorderRadius.circular(Radii.md),
        onTap: s.onTap,
        onFocusChange: (v) => setState(() => _focused = v),
        onHover: (v) => setState(() => _hover = v),
        child: Padding(
          padding: const EdgeInsets.all(Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(s.icon, size: 22, color: context.colors.primary),
                  const Spacer(),
                  Icon(
                    Icons.chevron_right,
                    size: 18,
                    color: lit
                        ? context.colors.primary
                        : context.colors.onSurfaceVariant,
                  ),
                ],
              ),
              const SizedBox(height: Space.compact),
              Text(s.label, style: context.text.titleMedium!),
              const SizedBox(height: Space.xs),
              Text(
                s.hint,
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
