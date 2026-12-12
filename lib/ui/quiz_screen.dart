import 'dart:async';

import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import '../core/layout.dart';
import '../core/tokens.dart';
import 'common.dart';
import 'desk.dart';
import 'nav_menu.dart' show NavItem;
import '../theme/app_color_scheme.dart';

/// Opens the quiz for one deck, or for every deck in a folder.
Future<void> openQuiz(
  BuildContext context, {
  String? materialId,
  String? folderId,
  bool shuffle = false,
}) {
  final s = context.read<AppState>();
  if (quizQuestionsFor(s, materialId: materialId, folderId: folderId).isEmpty) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text(
            'There are no quiz questions yet. Generate a quiz first.',
          ),
        ),
      );
    return Future.value();
  }
  return Navigator.of(context).push<void>(
    MaterialPageRoute(
      builder: (_) => QuizScreen(
        materialId: materialId,
        folderId: folderId,
        shuffle: shuffle,
      ),
    ),
  );
}

/// Questions in scope, each with the deck it belongs to.
List<(String deckId, QuizQuestion q)> quizQuestionsFor(
  AppState s, {
  String? materialId,
  String? folderId,
}) {
  final decks = materialId != null
      ? [s.materialById(materialId)].whereType<StudyMaterial>()
      : folderId != null
      ? s.decksIn(folderId)
      : s.materials;
  return [
    for (final d in decks)
      for (final q in d.quiz) (d.id, q),
  ];
}

String clock(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

enum _Answer { unanswered, right, wrong }

class QuizScreen extends StatefulWidget {
  const QuizScreen({
    super.key,
    this.materialId,
    this.folderId,
    this.shuffle = false,
  });
  final String? materialId;
  final String? folderId;
  final bool shuffle;

  @override
  State<QuizScreen> createState() => _QuizScreenState();
}

class _QuizScreenState extends State<QuizScreen> {
  final _focus = FocusNode(debugLabel: 'quiz');
  late List<(String, QuizQuestion)> _qs;
  final Map<String, _Answer> _result = {};
  final Set<int> _tried = {}; // wrong options already tried on this question
  Timer? _ticker;
  int _seconds = 0;
  int _i = 0;
  int? _picked; // chosen, not yet checked
  bool _revealed = false;
  String? _hint;
  String? _explanation;
  bool _finished = false;
  bool _saved = false;

  @override
  void initState() {
    super.initState();
    _qs = quizQuestionsFor(
      context.read<AppState>(),
      materialId: widget.materialId,
      folderId: widget.folderId,
    );
    if (widget.shuffle) _qs = [..._qs]..shuffle(math.Random());
    _ticker = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!_finished && mounted) setState(() => _seconds++);
    });
  }

  @override
  void dispose() {
    _ticker?.cancel();
    _focus.dispose();
    super.dispose();
  }

  QuizQuestion get _q => _qs[_i].$2;
  _Answer get _state => _result[_q.id] ?? _Answer.unanswered;
  int get _correct => _result.values.where((a) => a == _Answer.right).length;
  int get _wrong => _result.values.where((a) => a == _Answer.wrong).length;

  void _resetQuestion() {
    _tried.clear();
    _picked = null;
    _revealed = false;
    _hint = null;
    _explanation = null;
  }

  void _go(int to) => setState(() {
    _i = to.clamp(0, _qs.length - 1);
    _resetQuestion();
    // Coming back to an answered question shows its answer.
    _revealed = _state != _Answer.unanswered;
  });

  void _select(int option) {
    if (_state != _Answer.unanswered || _revealed) return;
    if (_tried.contains(option)) return;
    setState(() => _picked = option);
  }

  /// Marks the picked option.
  void _check(AppState s) {
    final option = _picked;
    if (option == null || _revealed) return;
    final right = option == _q.correctIndex;
    setState(() {
      _picked = null;
      if (right) {
        // Finding it only after a miss still counts as a miss.
        _result[_q.id] = _tried.isEmpty ? _Answer.right : _Answer.wrong;
        _revealed = true;
        _hint = null;
      } else if (s.socratic) {
        // Guide instead of telling: nudge, and let them try another option.
        _tried.add(option);
        _result.putIfAbsent(_q.id, () => _Answer.wrong);
        _hint = 'Not quite. Re-read the question and try another option.';
      } else {
        _result[_q.id] = _Answer.wrong;
        _tried.add(option);
        _revealed = true;
      }
    });
  }

  void _reveal() => setState(() {
    _result.putIfAbsent(_q.id, () => _Answer.wrong);
    _picked = null;
    _revealed = true;
    _hint = null;
  });

  Future<void> _hintTapped(AppState s) async {
    final h = await s.hintFor(_q.question, _q.options[_q.correctIndex]);
    if (mounted) setState(() => _hint = h);
  }

  Future<void> _explainTapped(AppState s) async {
    final e = _q.explanation.isNotEmpty
        ? _q.explanation
        : await s.explainAnswer(_q.question, _q.options[_q.correctIndex]);
    if (mounted) setState(() => _explanation = e);
  }

  Future<void> _finish(AppState s) async {
    setState(() => _finished = true);
    if (_saved) return;
    _saved = true;
    // Unanswered questions count as not correct.
    await s.recordQuizResult(
      materialId: widget.materialId,
      correct: _correct,
      total: _qs.length,
      seconds: _seconds,
    );
  }

  void _retake() => setState(() {
    _result.clear();
    _qs = [..._qs]..shuffle(math.Random());
    _i = 0;
    _seconds = 0;
    _finished = false;
    _saved = false;
    _resetQuestion();
  });

  Future<void> _edit(AppState s) async {
    final q = _q;
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => _QuestionEditDialog(question: q),
    );
    if (saved == true) {
      await s.saveQuizQuestion(q);
      if (mounted) setState(() {});
    }
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e) {
    if (e is! KeyDownEvent || _finished) return KeyEventResult.ignored;
    final k = e.logicalKey;
    final s = context.read<AppState>();
    if (k == LogicalKeyboardKey.escape) {
      Navigator.of(context).maybePop();
      return KeyEventResult.handled;
    }
    final keys = [
      [
        LogicalKeyboardKey.digit1,
        LogicalKeyboardKey.numpad1,
        LogicalKeyboardKey.keyA,
      ],
      [
        LogicalKeyboardKey.digit2,
        LogicalKeyboardKey.numpad2,
        LogicalKeyboardKey.keyB,
      ],
      [
        LogicalKeyboardKey.digit3,
        LogicalKeyboardKey.numpad3,
        LogicalKeyboardKey.keyC,
      ],
      [
        LogicalKeyboardKey.digit4,
        LogicalKeyboardKey.numpad4,
        LogicalKeyboardKey.keyD,
      ],
    ];
    for (var o = 0; o < keys.length && o < _q.options.length; o++) {
      if (keys[o].contains(k)) {
        _select(o);
        return KeyEventResult.handled;
      }
    }
    if (k == LogicalKeyboardKey.enter || k == LogicalKeyboardKey.numpadEnter) {
      _check(s);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowLeft && _i > 0) {
      _go(_i - 1);
      return KeyEventResult.handled;
    }
    if (k == LogicalKeyboardKey.arrowRight && _i < _qs.length - 1) {
      _go(_i + 1);
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  /// What the quiz covers: the deck, the folder, or everything.
  String _scopeTitle(AppState s) {
    if (widget.materialId != null) {
      return s.materialById(widget.materialId!)?.title ?? 'Quiz';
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
    final scope = widget.materialId != null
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
        child: _qs.isEmpty
            ? const Center(child: Text('No questions.'))
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  FocusHeader(
                    backLabel: 'Back to Quiz',
                    crumb: '$scope / QUIZ',
                    title: _scopeTitle(s),
                    onBack: () => Navigator.of(context).maybePop(),
                    onLibrary: () => askShell(
                      context,
                      const ShellRequest(page: NavItem.dashboard),
                    ),
                  ),
                  if (!_finished) _subBar(s),
                  Expanded(
                    child: ColoredBox(
                      color: context.colors.surfaceContainer,
                      child: _finished ? _summary(s) : _body(s),
                    ),
                  ),
                ],
              ),
      ),
    );
  }

  Widget _subBar(AppState s) {
    final stats = Wrap(
      spacing: Space.lg,
      runSpacing: Space.xs,
      children: [
        Text(
          '$_correct CORRECT',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        Text(
          '$_wrong WRONG',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        Text(
          'TIME / ${clock(_seconds)}',
          style: context.text.labelSmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final actions = Wrap(
      spacing: Space.sm,
      runSpacing: Space.sm,
      children: [
        DeskButton(
          label: 'Socratic guidance · ${s.socratic ? 'On' : 'Off'}',
          selected: s.socratic,
          onPressed: () => s.setSocratic(!s.socratic),
        ),
        DeskButton(
          label: 'Shuffle',
          icon: Icons.shuffle,
          onPressed: () => setState(() {
            _qs = [..._qs]..shuffle(math.Random());
            _i = 0;
            _resetQuestion();
          }),
        ),
        DeskButton(
          label: 'Edit',
          icon: Icons.edit_outlined,
          onPressed: () => _edit(s),
        ),
      ],
    );
    return Container(
      color: context.colors.surfaceContainer,
      padding: const EdgeInsets.fromLTRB(
        Space.xl,
        Space.md,
        Space.xl,
        Space.sm,
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 760
            ? Row(
                children: [
                  Expanded(child: stats),
                  actions,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  stats,
                  const SizedBox(height: Space.sm),
                  actions,
                ],
              ),
      ),
    );
  }

  Widget _body(AppState s) {
    final side = _place(s);
    final main = _question(s);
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

  Widget _question(AppState s) {
    final q = _q;
    final done = _state != _Answer.unanswered;
    String two(int n) => n.toString().padLeft(2, '0');
    final last = _i == _qs.length - 1;
    final canFinish = last || _result.length == _qs.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Eyebrow(
                      'Question ${two(_i + 1)} / ${two(_qs.length)}',
                    ),
                  ),
                  const Eyebrow('Choose one answer'),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(q.question, style: context.text.headlineLarge!),
              const SizedBox(height: Space.lg),
              for (var o = 0; o < q.options.length; o++) _option(o),
              if (_hint != null)
                _note(Icons.lightbulb_outline, _hint!, context.status.warning),
              if (_explanation != null)
                _note(
                  Icons.auto_awesome,
                  _explanation!,
                  context.colors.secondary,
                ),
              if (_revealed && _state == _Answer.right)
                _note(Icons.check_circle, 'Correct!', context.status.success),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (!done && !_revealed && !s.socratic) ...[
                    DeskButton(
                      label: 'Hint',
                      icon: Icons.lightbulb_outline,
                      onPressed: () => _hintTapped(s),
                    ),
                    DeskButton(
                      label: 'Reveal',
                      icon: Icons.visibility_outlined,
                      onPressed: _reveal,
                    ),
                    DeskButton(
                      label: 'Explain',
                      icon: Icons.auto_awesome,
                      onPressed: () => _explainTapped(s),
                    ),
                  ] else if (!done && !_revealed)
                    TextButton.icon(
                      onPressed: _reveal,
                      icon: const Icon(Icons.visibility_outlined, size: 16),
                      label: const Text('I need the solution'),
                    )
                  else if (_explanation == null)
                    DeskButton(
                      label: 'Explain',
                      icon: Icons.auto_awesome,
                      onPressed: () => _explainTapped(s),
                    ),
                  if (!_revealed && !done || _picked != null) ...[
                    const SizedBox(width: Space.md),
                    DeskButton(
                      label: 'Check answer',
                      primary: _picked != null,
                      onPressed: _picked == null ? null : () => _check(s),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            Flexible(
              child: DeskButton(
                label: 'Previous',
                icon: Icons.chevron_left,
                onPressed: _i > 0 ? () => _go(_i - 1) : null,
              ),
            ),
            Expanded(
              child: Center(
                child: Text(
                  isDesktop ? '← → / NAVIGATE QUESTIONS' : '',
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
            ),
            if (canFinish)
              DeskButton(
                label: 'Finish',
                primary: true,
                onPressed: () => _finish(s),
              )
            else
              Flexible(
                child: DeskButton(
                  label: 'Next question',
                  icon: Icons.chevron_right,
                  onPressed: () => _go(_i + 1),
                ),
              ),
          ],
        ),
      ],
    );
  }

  /// Numbered boxes to jump between questions, and a plain status line.
  Widget _place(AppState s) {
    final answered = _result.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Your place'),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [for (var n = 0; n < _qs.length; n++) _placeBox(n)],
              ),
              const SizedBox(height: Space.md),
              Text(
                '$answered answered · ${_qs.length - answered} remaining',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              const Divider(height: Space.xl),
              Text(
                answered == 0
                    ? 'No answer selected. Nothing has been scored yet.'
                    : '$_correct correct so far.',
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        const Eyebrow('Learning, not just testing'),
        const SizedBox(height: Space.sm),
        Text(
          'Use a hint to get unstuck, reveal the answer, or ask for an '
          'explanation. Take a moment to understand the reasoning.',
          style: TextStyle(
            color: context.colors.onSurfaceVariant,
            height: 1.45,
          ),
        ),
        const SizedBox(height: Space.sm),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: const Text('End quiz & return to Quiz'),
        ),
      ],
    );
  }

  Widget _placeBox(int n) {
    final current = n == _i;
    final a = _result[_qs[n].$2.id];
    final color = a == _Answer.right
        ? context.status.success
        : a == _Answer.wrong
        ? context.colors.error
        : null;
    return Semantics(
      button: true,
      selected: current,
      label: 'Question ${n + 1}',
      child: InkWell(
        borderRadius: BorderRadius.circular(Radii.sm),
        onTap: () => _go(n),
        child: Container(
          width: 34,
          height: 34,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: current
                ? context.colors.secondaryContainer
                : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.sm),
            border: Border.all(
              color: current
                  ? context.colors.primary
                  : (color ?? context.colors.outlineVariant),
              width: current ? 1.5 : 1,
            ),
          ),
          child: Text(
            (n + 1).toString().padLeft(2, '0'),
            style: context.text.labelSmall!.copyWith(
              color: color ?? context.colors.onSurfaceVariant,
            ),
          ),
        ),
      ),
    );
  }

  Widget _note(IconData icon, String text, Color color) => Container(
    margin: const EdgeInsets.only(top: Space.sm),
    padding: const EdgeInsets.all(Space.compact),
    width: double.infinity,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.1),
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: color.withValues(alpha: 0.4)),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: Space.sm),
        Expanded(child: Text(text)),
      ],
    ),
  );

  Widget _option(int o) {
    final q = _q;
    final isCorrect = o == q.correctIndex;
    final chosenWrong = _tried.contains(o);
    final showRight = _revealed && isCorrect;
    final picked = _picked == o;
    final color = showRight
        ? context.status.success
        : chosenWrong
        ? context.colors.error
        : null;
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.compact),
      child: Semantics(
        button: true,
        selected: picked,
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: chosenWrong || _revealed ? null : () => _select(o),
          child: Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.compact,
              vertical: Space.compact,
            ),
            decoration: BoxDecoration(
              color: color != null
                  ? color.withValues(alpha: 0.08)
                  : picked
                  ? context.colors.secondaryContainer
                  : context.colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(Radii.card),
              border: Border.all(
                color:
                    color ??
                    (picked
                        ? context.colors.primary
                        : context.colors.outlineVariant),
                width: color != null || picked ? 1.5 : 1,
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 28,
                  height: 28,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: color ?? context.colors.surfaceContainer,
                    borderRadius: BorderRadius.circular(Radii.sm),
                  ),
                  child: Text(
                    String.fromCharCode(65 + o),
                    style: context.text.labelMedium!.copyWith(
                      color: color == null
                          ? context.colors.onSurfaceVariant
                          : context.colors.onPrimary,
                    ),
                  ),
                ),
                const SizedBox(width: Space.md),
                Expanded(
                  child: Text(q.options[o], style: context.text.bodyLarge!),
                ),
                if (showRight) Icon(Icons.check_circle, size: 18, color: color),
                if (chosenWrong) Icon(Icons.cancel, size: 18, color: color),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _summary(AppState s) {
    final pct = _qs.isEmpty ? 0 : (_correct / _qs.length * 100).round();
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(Space.xl),
        child: Panel(
          padding: const EdgeInsets.all(Space.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ProgressRing(
                fraction: pct / 100,
                label: '$pct%',
                caption: 'Score',
                color: pct >= 60
                    ? context.status.success
                    : context.colors.primary,
              ),
              const SizedBox(height: Space.md),
              Text(
                '$_correct of ${_qs.length} correct',
                style: context.text.headlineSmall!,
              ),
              const SizedBox(height: Space.xs),
              Text(
                'Finished in ${clock(_seconds)}',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: Space.lg),
              Wrap(
                spacing: Space.sm,
                children: [
                  DeskButton(label: 'Retake', onPressed: _retake),
                  DeskButton(
                    label: 'Done',
                    primary: true,
                    onPressed: () => Navigator.of(context).maybePop(),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Edits [q] in place; true if saved.
Future<bool> showQuestionEditDialog(
  BuildContext context,
  QuizQuestion q,
) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _QuestionEditDialog(question: q),
    ) ??
    false;

/// Edit a question's text, its options, and which option is right.
class _QuestionEditDialog extends StatefulWidget {
  const _QuestionEditDialog({required this.question});
  final QuizQuestion question;

  @override
  State<_QuestionEditDialog> createState() => _QuestionEditDialogState();
}

class _QuestionEditDialogState extends State<_QuestionEditDialog> {
  late final _question = TextEditingController(text: widget.question.question);
  late final List<TextEditingController> _options = [
    for (final o in widget.question.options) TextEditingController(text: o),
  ];
  late int _correct = widget.question.correctIndex;
  String? _error;

  @override
  void dispose() {
    _question.dispose();
    for (final c in _options) {
      c.dispose();
    }
    super.dispose();
  }

  void _save() {
    final q = _question.text.trim();
    final opts = _options.map((c) => c.text.trim()).toList();
    if (q.isEmpty || opts.any((o) => o.isEmpty)) {
      setState(() => _error = 'The question and every option need text.');
      return;
    }
    widget.question
      ..question = q
      ..options = opts
      ..correctIndex = _correct;
    Navigator.pop(context, true);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Edit question'),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _question,
              minLines: 2,
              maxLines: 4,
              decoration: const InputDecoration(
                labelText: 'Question',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: Space.compact),
            RadioGroup<int>(
              groupValue: _correct,
              onChanged: (v) => setState(() => _correct = v ?? _correct),
              child: Column(
                children: [
                  for (var i = 0; i < _options.length; i++)
                    Row(
                      children: [
                        Radio<int>(value: i),
                        Expanded(
                          child: TextField(
                            controller: _options[i],
                            decoration: InputDecoration(
                              labelText:
                                  'Option ${String.fromCharCode(65 + i)}${i == _correct ? ' (correct)' : ''}',
                              isDense: true,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
            if (_error != null)
              Padding(
                padding: const EdgeInsets.only(top: Space.sm),
                child: Text(
                  _error!,
                  style: TextStyle(color: Theme.of(context).colorScheme.error),
                ),
              ),
          ],
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      TextButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}
