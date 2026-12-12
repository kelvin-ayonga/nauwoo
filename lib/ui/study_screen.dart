import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai/ai_service.dart';
import '../core/format.dart';
import '../core/layout.dart';
import '../domain/export.dart';
import '../domain/models.dart';
import '../domain/stats.dart';
import '../state/app_state.dart';
import 'card_editor_screen.dart';
import 'card_face.dart';
import 'desk.dart';
import 'material_detail_screen.dart' show DeckTab, deckTabRequests;
import 'nav_menu.dart' show NavItem;
import '../theme/app_color_scheme.dart';

/// Opens the study panel for one deck, one folder, or every card (no ids).
Future<void> openStudy(
  BuildContext context, {
  String? materialId,
  String? folderId,
}) => Navigator.of(context).push<void>(
  MaterialPageRoute(
    builder: (_) => StudyScreen(materialId: materialId, folderId: folderId),
  ),
);

Color levelColor(BuildContext context, CardLevel l) => switch (l) {
  CardLevel.unfamiliar => context.colors.outline,
  CardLevel.learning => context.status.warning,
  CardLevel.familiar => context.status.info,
  CardLevel.mastered => context.status.success,
};

Color ratingColor(BuildContext context, Rating r) => switch (r) {
  // What you chose, so it keeps the warning colour.
  Rating.unfamiliar => context.colors.error,
  Rating.learning => levelColor(context, CardLevel.learning),
  Rating.familiar => levelColor(context, CardLevel.familiar),
  Rating.mastered => levelColor(context, CardLevel.mastered),
};

/// The flashcard study panel: flip cards, rate them in four levels, with
/// optional Socratic guidance that asks for your answer before revealing.
class StudyScreen extends StatefulWidget {
  const StudyScreen({super.key, this.materialId, this.folderId});
  final String? materialId;
  final String? folderId;

  @override
  State<StudyScreen> createState() => _StudyScreenState();
}

class _StudyScreenState extends State<StudyScreen> {
  final _focus = FocusNode(debugLabel: 'study');
  final _inputFocus = FocusNode(debugLabel: 'study-answer');
  final _answer = TextEditingController();

  bool _dueOnly = true;
  bool _shuffled = false;
  List<Flashcard> _queue = [];
  int _pos = 0;
  int _done = 0;
  final Map<Rating, int> _rated = {};
  bool _revealed = false;
  bool _finished = false;
  bool _busy = false;
  AnswerGrade? _grade;

  @override
  void initState() {
    super.initState();
    final s = context.read<AppState>();
    // Nothing due: start on all cards rather than an empty screen.
    final preferAll =
        widget.materialId != null &&
        s.materialById(widget.materialId!)?.settings.mode == StudyMode.all;
    _dueOnly = !preferAll && s.dueCards().any((c) => _inScope(s, c));
    _rebuildQueue(s);
  }

  @override
  void dispose() {
    _focus.dispose();
    _inputFocus.dispose();
    _answer.dispose();
    super.dispose();
  }

  bool _inScope(AppState s, Flashcard c) {
    if (widget.materialId != null) return c.materialId == widget.materialId;
    if (widget.folderId != null) {
      return s
              .materialById(c.materialId)
              ?.folderIds
              .contains(widget.folderId) ??
          false;
    }
    return true;
  }

  List<Flashcard> _scopeCards(AppState s) =>
      s.cards.where((c) => _inScope(s, c)).toList();

  void _rebuildQueue(AppState s) {
    final scope = _scopeCards(s);
    _queue = _dueOnly ? scope.where((c) => c.isDue(s.now)).toList() : scope;
    _queue.sort((a, b) => a.due.compareTo(b.due));
    if (_shuffled) _queue.shuffle(math.Random());
    _pos = 0;
    _done = 0;
    _rated.clear();
    _finished = false;
    _resetCard();
  }

  void _resetCard() {
    _revealed = false;
    _grade = null;
    _answer.clear();
  }

  Flashcard? get _card =>
      _queue.isEmpty ? null : _queue[_pos.clamp(0, _queue.length - 1)];

  /// Socratic guidance asks for an answer first, except for image cards.
  bool _gated(AppState s, Flashcard c) =>
      s.socratic && c.type != CardType.imageOcclusion;

  void _go(int to) {
    if (_queue.isEmpty) return;
    setState(() {
      _pos = to.clamp(0, _queue.length - 1);
      _resetCard();
    });
  }

  Future<void> _check(AppState s, Flashcard c) async {
    final text = _answer.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    final g = await s.gradeAnswer(c.front, c.back, text);
    if (!mounted) return;
    setState(() {
      _busy = false;
      _grade = g;
      _revealed = true;
    });
  }

  Future<void> _rate(AppState s, Rating r) async {
    final c = _card;
    if (c == null || !_revealed || _busy) return;
    _busy = true;
    await s.rate(c, r);
    _busy = false;
    if (!mounted) return;
    setState(() {
      _done++;
      _rated.update(r, (n) => n + 1, ifAbsent: () => 1);
      if (r == Rating.unfamiliar) {
        // Comes back later in this session.
        _queue
          ..remove(c)
          ..add(c);
        if (_pos >= _queue.length) _pos = 0;
      } else {
        _queue.remove(c);
        if (_queue.isEmpty) {
          _finished = true;
          _pos = 0;
        } else if (_pos >= _queue.length) {
          _pos = _queue.length - 1;
        }
      }
      _resetCard();
    });
    _focus.requestFocus();
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final s = context.read<AppState>();
    if (_inputFocus.hasFocus) {
      if (k == LogicalKeyboardKey.escape) {
        _inputFocus.unfocus();
        _focus.requestFocus();
        return KeyEventResult.handled;
      }
      return KeyEventResult.ignored; // let the text field type
    }
    if (k == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    final c = _card;
    if (c == null || _finished) return KeyEventResult.ignored;
    if (k == LogicalKeyboardKey.space) {
      if (!_revealed && _gated(s, c)) {
        _inputFocus.requestFocus();
      } else {
        setState(() {
          _revealed = !_revealed;
          if (!_revealed) _grade = null;
        });
      }
      return KeyEventResult.handled;
    }
    final digits = {
      LogicalKeyboardKey.digit1: Rating.unfamiliar,
      LogicalKeyboardKey.numpad1: Rating.unfamiliar,
      LogicalKeyboardKey.digit2: Rating.learning,
      LogicalKeyboardKey.numpad2: Rating.learning,
      LogicalKeyboardKey.digit3: Rating.familiar,
      LogicalKeyboardKey.numpad3: Rating.familiar,
      LogicalKeyboardKey.digit4: Rating.mastered,
      LogicalKeyboardKey.numpad4: Rating.mastered,
    };
    final r = digits[k];
    if (r != null) {
      _rate(s, r);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft) {
      _go(_pos - 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight) {
      _go(_pos + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  Future<void> _edit(Flashcard c) async {
    await Navigator.of(context).push(
      MaterialPageRoute<int>(
        builder: (_) => CardEditorScreen(materialId: c.materialId, editing: c),
      ),
    );
    if (mounted) setState(() {});
  }

  Future<void> _add(AppState s) async {
    final deckId =
        widget.materialId ?? _card?.materialId ?? s.materials.firstOrNull?.id;
    if (deckId == null) return;
    final n = await Navigator.of(context).push<int>(
      MaterialPageRoute(builder: (_) => CardEditorScreen(materialId: deckId)),
    );
    if (!mounted || n == null || n <= 0) return;
    setState(() => _rebuildQueue(s));
  }

  void _export(AppState s) {
    final r = exportCardsAsTsv(_scopeCards(s));
    Clipboard.setData(ClipboardData(text: r.text));
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(
            r.count == 0
                ? 'There are no cards to export.'
                : 'Copied ${r.count} ${r.count == 1 ? 'card' : 'cards'} to the clipboard.',
          ),
        ),
      );
  }

  /// What is being studied: the deck, the folder, or every card.
  String _scopeTitle(AppState s) {
    if (widget.materialId != null) {
      return s.materialById(widget.materialId!)?.title ?? 'Flashcards';
    }
    if (widget.folderId != null) {
      return s.folders
              .where((f) => f.id == widget.folderId)
              .firstOrNull
              ?.name ??
          'Folder';
    }
    return 'All decks';
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final scope = _scopeCards(s);
    final stats = DeckStats.of(scope);
    final c = _card;
    final crumb = widget.materialId != null
        ? 'SELECTED DECK'
        : widget.folderId != null
        ? 'FOLDER'
        : 'LIBRARY';
    return Focus(
      focusNode: _focus,
      autofocus: true,
      onKeyEvent: _onKey,
      child: DeskFrame(
        where: 'Focused study',
        rail: false,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FocusHeader(
              backLabel: 'Back to Flashcards',
              crumb: '$crumb / FLASHCARDS',
              title: _scopeTitle(s),
              onBack: () => Navigator.of(context).maybePop(),
              onLibrary: () => askShell(
                context,
                const ShellRequest(page: NavItem.dashboard),
              ),
            ),
            _subBar(context, s, stats),
            if (scope.isNotEmpty && !_finished && _queue.isNotEmpty)
              LinearProgressIndicator(
                key: const ValueKey('study-progress'),
                minHeight: 3,
                value: _done / (_done + _queue.length),
                color: context.colors.primary,
                backgroundColor: context.colors.outlineVariant,
              ),
            Expanded(
              child: ColoredBox(
                color: context.colors.surfaceContainer,
                child: scope.isEmpty
                    ? _empty(s)
                    : _finished
                    ? _summary(s)
                    : c == null
                    ? _caughtUp(s)
                    : _studyBody(context, s, c, stats),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- Sub bar --------------------------------------------------------------

  Widget _subBar(BuildContext context, AppState s, DeckStats stats) {
    final c = _card;
    final left = Wrap(
      spacing: Space.md,
      runSpacing: Space.sm,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        FilterChipButton(
          label:
              '${_dueOnly ? 'Due cards only' : 'All cards'} ${_queue.length}',
          selected: _dueOnly,
          onTap: () => setState(() {
            _dueOnly = !_dueOnly;
            _rebuildQueue(s);
          }),
        ),
        Text(
          '${stats.reviewed} REVIEWED · ${stats.mastered} MASTERED',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final right = Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        DeskButton(
          label: 'Export',
          icon: Icons.download_outlined,
          onPressed: () => _export(s),
        ),
        DeskButton(
          label: 'Edit',
          icon: Icons.edit_outlined,
          onPressed: c == null ? null : () => _edit(c),
        ),
        DeskButton(
          label: 'Add card',
          icon: Icons.add,
          onPressed: () => _add(s),
        ),
      ],
    );
    return Container(
      color: context.colors.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(
        Space.xl,
        Space.md,
        Space.xl,
        Space.md,
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 760
            ? Row(
                children: [
                  Expanded(child: left),
                  right,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  left,
                  const SizedBox(height: Space.sm),
                  right,
                ],
              ),
      ),
    );
  }

  // ---- Body -----------------------------------------------------------------

  Widget _studyBody(
    BuildContext context,
    AppState s,
    Flashcard c,
    DeckStats stats,
  ) {
    final gated = !_revealed && _gated(s, c);
    String two(int n) => n.toString().padLeft(2, '0');
    final head = Headline(
      title: 'One idea at a time.',
      size: 26,
      sub: null,
      actions: [
        DeskButton(
          label: 'Shuffle · ${_shuffled ? 'On' : 'Off'}',
          icon: Icons.shuffle,
          selected: _shuffled,
          onPressed: () => setState(() {
            _shuffled = !_shuffled;
            if (_shuffled) {
              _queue.shuffle(math.Random());
            } else {
              _queue.sort((a, b) => a.due.compareTo(b.due));
            }
            _pos = 0;
            _resetCard();
          }),
        ),
        Tooltip(
          message: 'Socratic guidance asks for your answer before showing the card back',
          child: DeskButton(
            label: 'Socratic guidance · ${s.socratic ? 'On' : 'Off'}',
            selected: s.socratic,
            onPressed: () => s.setSocratic(!s.socratic),
          ),
        ),
      ],
    );
    final card = Semantics(
      button: !gated,
      label: gated
          ? 'Flashcard question. Answer below to reveal.'
          : (_revealed
                ? 'Flashcard answer shown. Activate to hide.'
                : 'Flashcard question. Activate to reveal the answer.'),
      child: GestureDetector(
        onTap: gated
            ? null
            : () => setState(() {
                _revealed = !_revealed;
                if (!_revealed) _grade = null;
              }),
        child: Container(
          key: const ValueKey('study-card'),
          width: double.infinity,
          constraints: const BoxConstraints(minHeight: 300),
          padding: const EdgeInsets.all(Space.xl),
          decoration: BoxDecoration(
            color: context.colors.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(Radii.card),
            border: Border.all(color: context.colors.outlineVariant),
          ),
          alignment: Alignment.topLeft,
          // A new card slides in; showing the answer flips it.
          child: AnimatedSwitcher(
            duration: Motion.slow,
            transitionBuilder: (child, a) => FadeTransition(
              opacity: a,
              child: SlideTransition(
                position: Tween(
                  begin: const Offset(0.04, 0),
                  end: Offset.zero,
                ).animate(a),
                child: child,
              ),
            ),
            child: KeyedSubtree(
              key: ValueKey('face-${c.id}'),
              child: AnimatedSwitcher(
                duration: Motion.base,
                child: KeyedSubtree(
                  key: ValueKey('side-$_revealed'),
                  child: CardFace(card: c, revealed: _revealed),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final nav = Row(
      children: [
        Flexible(
          child: DeskButton(
            label: 'Previous',
            icon: Icons.chevron_left,
            onPressed: _pos > 0 ? () => _go(_pos - 1) : null,
          ),
        ),
        Expanded(
          child: Center(
            child: Text(
              isDesktop ? '← → / NAVIGATE CARDS' : '',
              style: context.text.labelSmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ),
        Flexible(
          child: DeskButton(
            label: 'Next card',
            icon: Icons.chevron_right,
            onPressed: _pos < _queue.length - 1 ? () => _go(_pos + 1) : null,
          ),
        ),
      ],
    );
    final main = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        head,
        const SizedBox(height: Space.xs),
        Text(
          'CARD ${two(_pos + 1)} / ${two(_queue.length)} · '
          '${_queue.length == 1 ? 'LAST CARD' : '${_queue.length} LEFT'}',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.md),
        card,
        const SizedBox(height: Space.md),
        if (gated) _socraticInput(s, c) else _afterReveal(s, c),
        const SizedBox(height: Space.md),
        nav,
      ],
    );
    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('This session'),
              const SizedBox(height: Space.sm),
              for (final l in CardLevel.values)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  child: Row(
                    children: [
                      CircleAvatar(
                        radius: 4,
                        backgroundColor: levelColor(context, l),
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(child: Text(l.label)),
                      Text(
                        '${stats.count(l)}',
                        style: context.text.labelSmall!.copyWith(
                          color: context.colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
              const Divider(height: Space.lg),
              Text(
                stats.reviewed == 0
                    ? 'These are new cards, not measured weaknesses.'
                    : '$_done ${_done == 1 ? 'card' : 'cards'} reviewed in '
                          'this session.',
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        const Eyebrow('Need a different approach?'),
        const SizedBox(height: Space.sm),
        Text(
          'Turn on Socratic guidance for a question that helps you reason '
          'toward the answer.',
          style: TextStyle(
            color: context.colors.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        if (widget.materialId != null) ...[
          const SizedBox(height: Space.sm),
          ArrowLink(
            'Ask AI Tutor',
            onTap: () {
              Navigator.of(context).maybePop();
              deckTabRequests.value = DeckTab.tutor;
            },
          ),
        ],
      ],
    );
    return SingleChildScrollView(
      padding: EdgeInsets.all(
        MediaQuery.sizeOf(context).width < 600 ? Space.md : Space.xl,
      ),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 860
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: main),
                      const SizedBox(width: Space.lg),
                      SizedBox(width: 260, child: side),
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
          ),
        ),
      ),
    );
  }

  Widget _hintLine(IconData icon, String text) => Row(
    children: [
      Icon(icon, size: 13, color: context.colors.onSurfaceVariant),
      const SizedBox(width: Space.sm),
      Flexible(
        child: Text(
          text,
          style: TextStyle(color: context.colors.onSurfaceVariant),
        ),
      ),
    ],
  );

  Widget _socraticInput(AppState s, Flashcard c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      _hintLine(
        Icons.keyboard_outlined,
        'Answer before the card back is revealed',
      ),
      const SizedBox(height: Space.compact),
      Row(
        children: [
          Expanded(
            child: TextField(
              controller: _answer,
              focusNode: _inputFocus,
              enabled: !_busy,
              textInputAction: TextInputAction.done,
              onChanged: (_) => setState(() {}),
              onSubmitted: (_) => _check(s, c),
              decoration: InputDecoration(
                hintText: 'Explain your answer or reasoning…',
                isDense: true,
                filled: true,
                fillColor: context.colors.surfaceContainerLowest,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: Space.compact,
                  vertical: Space.compact,
                ),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.md),
                  borderSide: BorderSide(color: context.colors.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(Radii.md),
                  borderSide: BorderSide(color: context.colors.outlineVariant),
                ),
              ),
            ),
          ),
          const SizedBox(width: Space.sm),
          DeskButton(
            label: 'Check',
            primary: true,
            onPressed: _answer.text.trim().isEmpty || _busy
                ? null
                : () => _check(s, c),
          ),
        ],
      ),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          onPressed: () => setState(() => _revealed = true),
          child: const Text('I need the solution'),
        ),
      ),
    ],
  );

  Widget _afterReveal(AppState s, Flashcard c) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (!_revealed)
        Row(
          children: [
            DeskButton(
              label: 'Reveal answer',
              icon: Icons.visibility_outlined,
              primary: true,
              onPressed: () => setState(() => _revealed = true),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: _hintLine(
                Icons.keyboard_outlined,
                isDesktop
                    ? 'Click card or press Space to reveal answer'
                    : 'Tap card to reveal answer',
              ),
            ),
          ],
        )
      else
        _hintLine(
          Icons.keyboard_outlined,
          'Click card or press Space to hide answer',
        ),
      if (_grade != null) ...[
        const SizedBox(height: Space.compact),
        _feedback(_grade!),
      ],
      if (_revealed) ...[
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [for (final r in Rating.values) _ratingButton(s, c, r)],
        ),
      ],
    ],
  );

  Widget _feedback(AnswerGrade g) {
    final color = g.correct ? context.status.success : context.status.warning;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.compact),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.1),
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            g.correct ? Icons.check_circle : Icons.info_outline,
            size: 18,
            color: color,
          ),
          const SizedBox(width: Space.sm),
          Expanded(child: Text(g.feedback)),
        ],
      ),
    );
  }

  Widget _ratingButton(AppState s, Flashcard c, Rating r) => Tooltip(
    message: 'Next review in ${s.previewFor(c, r)}',
    child: OutlinedButton(
      onPressed: () => _rate(s, r),
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, Control.height),
        foregroundColor: context.colors.onSurface,
        backgroundColor: context.colors.surfaceContainerLowest,
        side: BorderSide(color: context.colors.outlineVariant),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(Radii.md),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          CircleAvatar(radius: 4, backgroundColor: ratingColor(context, r)),
          const SizedBox(width: Space.sm),
          Text(r.label),
          if (isDesktop) ...[
            const SizedBox(width: Space.sm),
            Text(
              '${r.index + 1}',
              style: context.text.labelSmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ),
    ),
  );

  // ---- States ---------------------------------------------------------------

  Widget _state(
    IconData icon,
    String title,
    String body,
    List<Widget> actions,
  ) => Center(
    child: Padding(
      padding: const EdgeInsets.all(Space.xl),
      child: Panel(
        padding: const EdgeInsets.all(Space.xl),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: context.colors.secondary),
            const SizedBox(height: Space.md),
            Text(title, style: context.text.headlineSmall!),
            const SizedBox(height: Space.sm),
            Text(
              body,
              textAlign: TextAlign.center,
              style: TextStyle(color: context.colors.onSurfaceVariant),
            ),
            const SizedBox(height: Space.lg),
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              alignment: WrapAlignment.center,
              children: actions,
            ),
          ],
        ),
      ),
    ),
  );

  Widget _empty(AppState s) => _state(
    Icons.style_outlined,
    'No cards yet',
    'Add a card to start studying.',
    [
      DeskButton(
        label: 'Add card',
        icon: Icons.add,
        primary: true,
        onPressed: () => _add(s),
      ),
    ],
  );

  Widget _caughtUp(AppState s) => _state(
    Icons.check_circle_outline,
    'All caught up',
    'No cards are due right now.',
    [
      DeskButton(
        label: 'Study all cards',
        primary: true,
        onPressed: () => setState(() {
          _dueOnly = false;
          _rebuildQueue(s);
        }),
      ),
    ],
  );

  Widget _summary(AppState s) {
    final upcoming = [
      for (final c in _scopeCards(s))
        if (c.due.isAfter(s.now)) c.due,
    ]..sort();
    final next = upcoming.isEmpty
        ? null
        : formatUntil(upcoming.first.difference(s.now));
    Widget stat(String value, String label, {Color? color}) => Column(
      children: [
        Text(value, style: context.text.headlineSmall!.copyWith(color: color)),
        Text(label, style: TextStyle(color: context.colors.onSurfaceVariant)),
      ],
    );
    return _state(
      Icons.celebration_outlined,
      'Session complete',
      'You reviewed $_done ${_done == 1 ? 'card' : 'cards'}.',
      [
        Wrap(
          spacing: 28,
          runSpacing: 12,
          alignment: WrapAlignment.center,
          children: [
            for (final r in Rating.values)
              if ((_rated[r] ?? 0) > 0)
                stat('${_rated[r]}', r.label, color: ratingColor(context, r)),
          ],
        ),
        SizedBox(
          width: double.infinity,
          child: Text(
            [
              if (s.streak > 0) '${s.streak}-day streak',
              if (next != null) 'next review $next',
            ].join('  ·  '),
            textAlign: TextAlign.center,
            style: TextStyle(color: context.colors.onSurfaceVariant),
          ),
        ),
        DeskButton(
          label: 'Study all cards',
          onPressed: () => setState(() {
            _dueOnly = false;
            _rebuildQueue(s);
          }),
        ),
        DeskButton(
          label: 'Done',
          primary: true,
          onPressed: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }
}
