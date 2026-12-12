import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../theme/app_tokens.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../domain/export.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'exam_date_dialog.dart';
import 'woo_flows.dart';
import '../theme/app_color_scheme.dart';

void _toast(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));

// ---- Rename -------------------------------------------------------------------

Future<void> showRenameDeck(BuildContext context, StudyMaterial deck) async {
  final title = await showDialog<String>(
    context: context,
    builder: (_) => _RenameDialog(initial: deck.title),
  );
  if (title == null || !context.mounted) return;
  await context.read<AppState>().renameMaterial(deck.id, title);
}

class _RenameDialog extends StatefulWidget {
  const _RenameDialog({required this.initial});
  final String initial;

  @override
  State<_RenameDialog> createState() => _RenameDialogState();
}

class _RenameDialogState extends State<_RenameDialog> {
  late final _c = TextEditingController(text: widget.initial);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _save() {
    final t = _c.text.trim();
    if (t.isNotEmpty) Navigator.pop(context, t);
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('Rename deck'),
    content: TextField(
      controller: _c,
      autofocus: true,
      decoration: const InputDecoration(hintText: 'Deck name'),
      onSubmitted: (_) => _save(),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Cancel'),
      ),
      FilledButton(onPressed: _save, child: const Text('Save')),
    ],
  );
}

// ---- Move ---------------------------------------------------------------------

Future<void> showMoveDeck(BuildContext context, StudyMaterial deck) =>
    showDialog<void>(
      context: context,
      builder: (_) => _MoveDialog(deckId: deck.id),
    );

class _MoveDialog extends StatefulWidget {
  const _MoveDialog({required this.deckId});
  final String deckId;

  @override
  State<_MoveDialog> createState() => _MoveDialogState();
}

class _MoveDialogState extends State<_MoveDialog> {
  static const _unsorted = '';
  late String _choice;

  @override
  void initState() {
    super.initState();
    final folders = context.read<AppState>().foldersOf(widget.deckId);
    _choice = folders.isEmpty ? _unsorted : folders.first.id;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return AlertDialog(
      title: const Text('Move deck to folder'),
      content: SizedBox(
        width: 380,
        child: DropdownButtonFormField<String>(
          initialValue: _choice,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Folder'),
          items: [
            const DropdownMenuItem(value: _unsorted, child: Text('Unsorted')),
            for (final f in s.sortedFolders)
              DropdownMenuItem(value: f.id, child: Text(f.name)),
          ],
          onChanged: (v) => setState(() => _choice = v ?? _unsorted),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () async {
            await s.setDeckFolders(
              widget.deckId,
              _choice == _unsorted ? <String>{} : {_choice},
            );
            if (context.mounted) Navigator.pop(context);
          },
          child: const Text('Move'),
        ),
      ],
    );
  }
}

// ---- Share --------------------------------------------------------------------

/// Copies a short summary of the deck, ready to paste into a message.
Future<void> shareDeck(BuildContext context, StudyMaterial deck) async {
  final s = context.read<AppState>();
  final st = s.statsFor(deck.id);
  final text = StringBuffer(deck.title)
    ..writeln()
    ..writeln(
      '${st.total} flashcards · ${deck.quiz.length} quiz questions · '
      '${st.masteryPercent}% mastery',
    );
  if (deck.summary.trim().isNotEmpty) {
    text
      ..writeln()
      ..writeln(deck.summary.trim());
  }
  await Clipboard.setData(ClipboardData(text: text.toString().trim()));
  if (context.mounted) _toast(context, 'Deck summary copied to clipboard.');
}

// ---- Export -------------------------------------------------------------------

/// Builds the printable study guide as light markdown.
String studyGuide(
  AppState s,
  StudyMaterial deck, {
  bool notes = true,
  bool flashcards = true,
  bool questions = true,
  bool answers = true,
}) {
  final b = StringBuffer('# ${deck.title}\n');
  if (notes && deck.notes.trim().isNotEmpty) {
    b.write('\n## Notes\n\n${deck.notes.trim()}\n');
  }
  if (flashcards) {
    final cards = s
        .cardsFor(deck.id)
        .where((c) => c.type != CardType.imageOcclusion)
        .toList();
    if (cards.isNotEmpty) {
      b.write('\n## Flashcards\n');
      for (var i = 0; i < cards.length; i++) {
        final c = cards[i];
        b.write('\n${i + 1}. ${c.front}\n   → ${c.back}\n');
      }
    }
  }
  if (questions && deck.quiz.isNotEmpty) {
    b.write('\n## Quiz\n');
    for (var i = 0; i < deck.quiz.length; i++) {
      final q = deck.quiz[i];
      b.write('\n${i + 1}. ${q.question}\n');
      for (var o = 0; o < q.options.length; o++) {
        b.write('   ${String.fromCharCode(65 + o)}. ${q.options[o]}\n');
      }
    }
    if (answers) {
      b.write('\n### Answers\n\n');
      for (var i = 0; i < deck.quiz.length; i++) {
        final q = deck.quiz[i];
        b.write(
          '${i + 1}. ${String.fromCharCode(65 + q.correctIndex)}'
          '${q.explanation.isEmpty ? '' : ' — ${q.explanation}'}\n',
        );
      }
    }
  }
  return b.toString();
}

Future<void> showExportDeck(BuildContext context, StudyMaterial deck) =>
    showDialog<void>(
      context: context,
      builder: (_) => _ExportDialog(deckId: deck.id),
    );

class _ExportDialog extends StatefulWidget {
  const _ExportDialog({required this.deckId});
  final String deckId;

  @override
  State<_ExportDialog> createState() => _ExportDialogState();
}

enum _Format { guide, anki, woo }

class _ExportDialogState extends State<_ExportDialog> {
  _Format _format = _Format.guide;
  bool _notes = true, _cards = true, _questions = true, _answers = true;

  Widget _option(IconData icon, String title, String sub, _Format format) =>
      Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: () => setState(() => _format = format),
          child: Container(
            padding: const EdgeInsets.all(Space.compact),
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(Radii.card),
              color: _format == format
                  ? context.colors.secondaryContainer.withValues(alpha: 0.5)
                  : context.colors.onPrimary,
              border: Border.all(
                color: _format == format
                    ? context.colors.primary
                    : context.colors.onSurface.withValues(alpha: 0.1),
                width: _format == format ? 1.5 : 1,
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(icon, size: 18, color: context.colors.primary),
                const SizedBox(height: Space.sm),
                Text(
                  title,
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  sub,
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      );

  Future<void> _copy() async {
    final s = context.read<AppState>();
    final deck = s.materialById(widget.deckId)!;
    if (_format == _Format.woo) {
      final navigator = Navigator.of(context);
      final saved = await exportWooFlow(context, deck);
      if (saved && navigator.mounted) navigator.pop();
      return;
    }
    final String text;
    final String done;
    if (_format == _Format.anki) {
      final r = exportCardsAsTsv(s.cardsFor(deck.id));
      text = r.text;
      done =
          '${r.count} cards copied. In Anki: File → Import, paste into a .txt file.';
    } else {
      text = studyGuide(
        s,
        deck,
        notes: _notes,
        flashcards: _cards,
        questions: _questions,
        answers: _questions && _answers,
      );
      done = 'Study guide copied to clipboard.';
    }
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(done)));
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final count = s.cardsFor(widget.deckId).length;
    Widget check(String label, bool v, ValueChanged<bool> on) =>
        CheckboxListTile(
          dense: true,
          contentPadding: EdgeInsets.zero,
          controlAffinity: ListTileControlAffinity.leading,
          activeColor: context.colors.primary,
          title: Text(label, style: context.text.bodyMedium!),
          value: v,
          onChanged: (x) => setState(() => on(x ?? false)),
        );
    return AlertDialog(
      title: const Text('Export deck'),
      content: SizedBox(
        width: 440,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Save a deck file to share, copy a study guide, or copy cards '
              'for Anki. PDF and .apkg files are coming soon.',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.compact),
            Row(
              children: [
                _option(
                  Icons.inventory_2_outlined,
                  'Deck file',
                  'Share as a .woo',
                  _Format.woo,
                ),
                const SizedBox(width: Space.compact),
                _option(
                  Icons.description_outlined,
                  'Study guide',
                  'Notes, cards, quizzes',
                  _Format.guide,
                ),
                const SizedBox(width: Space.compact),
                _option(
                  Icons.layers_outlined,
                  'Anki (text)',
                  '$count flashcards',
                  _Format.anki,
                ),
              ],
            ),
            if (_format == _Format.woo) ...[
              const SizedBox(height: Space.compact),
              Text(
                'Everything in the deck: cards, notes, quiz and podcast scripts. '
                'Anyone can open the file in Nauwoo. Your study progress is not '
                'included.',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
            ],
            if (_format == _Format.guide) ...[
              const SizedBox(height: Space.compact),
              check('Notes', _notes, (v) => _notes = v),
              check('Flashcards', _cards, (v) => _cards = v),
              check('Quiz questions', _questions, (v) => _questions = v),
              if (_questions)
                check(
                  'Quiz answers and explanations',
                  _answers,
                  (v) => _answers = v,
                ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton.icon(
          onPressed: _copy,
          icon: Icon(
            _format == _Format.woo ? Icons.save_alt : Icons.copy,
            size: 16,
          ),
          label: Text(switch (_format) {
            _Format.woo => 'Save deck file',
            _Format.anki => 'Copy for Anki',
            _Format.guide => 'Copy study guide',
          }),
        ),
      ],
    );
  }
}

// ---- Study settings -----------------------------------------------------------

/// Slides in from the right on wide screens; full screen on phones.
Future<void> showStudySettings(BuildContext context, StudyMaterial deck) {
  final wide = MediaQuery.sizeOf(context).width >= 700;
  return showGeneralDialog<void>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Close',
    barrierColor: context.colors.scrim.withValues(alpha: 0.4),
    transitionDuration: const Duration(milliseconds: 200),
    transitionBuilder: (c, a, _, child) => SlideTransition(
      position: Tween(
        begin: const Offset(1, 0),
        end: Offset.zero,
      ).animate(CurvedAnimation(parent: a, curve: Curves.easeOutCubic)),
      child: child,
    ),
    pageBuilder: (c, _, _) => Align(
      alignment: Alignment.centerRight,
      child: Material(
        color: context.colors.surfaceContainerLow,
        borderRadius: wide
            ? const BorderRadius.horizontal(
                left: Radius.circular(AppShape.large),
              )
            : BorderRadius.zero,
        clipBehavior: Clip.antiAlias,
        child: SizedBox(
          width: wide ? 480 : double.infinity,
          height: double.infinity,
          child: SafeArea(child: StudySettingsPanel(deckId: deck.id)),
        ),
      ),
    ),
  );
}

class StudySettingsPanel extends StatefulWidget {
  const StudySettingsPanel({super.key, required this.deckId});
  final String deckId;

  @override
  State<StudySettingsPanel> createState() => _StudySettingsPanelState();
}

class _StudySettingsPanelState extends State<StudySettingsPanel> {
  late final StudySettings _initial;
  late StudySettings _v;
  DateTime? _exam;
  late final _learn = TextEditingController();
  late final _relearn = TextEditingController();
  late final _max = TextEditingController();

  @override
  void initState() {
    super.initState();
    final deck = context.read<AppState>().materialById(widget.deckId)!;
    _initial = deck.settings.copy();
    _v = deck.settings.copy();
    _exam = deck.examDate;
    _sync();
  }

  void _sync() {
    _learn.text = '${_v.learningMinutes}';
    _relearn.text = '${_v.relearnMinutes}';
    _max.text = '${_v.maxIntervalDays}';
  }

  @override
  void dispose() {
    _learn.dispose();
    _relearn.dispose();
    _max.dispose();
    super.dispose();
  }

  int _num(TextEditingController c, int fallback, int min, int max) =>
      (int.tryParse(c.text.trim()) ?? fallback).clamp(min, max);

  bool get _examMissing => _v.target == ScheduleTarget.exam && _exam == null;

  bool get _dirty {
    final now = StudySettings(
      target: _v.target,
      mode: _v.mode,
      desiredRetention: _v.desiredRetention,
      learningMinutes: _num(_learn, _v.learningMinutes, 1, 1440),
      relearnMinutes: _num(_relearn, _v.relearnMinutes, 1, 1440),
      hardMultiplier: _v.hardMultiplier,
      easyBonus: _v.easyBonus,
      maxIntervalDays: _num(_max, _v.maxIntervalDays, 1, 3650),
    );
    final deck = context.read<AppState>().materialById(widget.deckId);
    return now.toJson().toString() != _initial.toJson().toString() ||
        _exam != deck?.examDate;
  }

  Future<void> _save() async {
    final s = context.read<AppState>();
    _v
      ..learningMinutes = _num(_learn, _v.learningMinutes, 1, 1440)
      ..relearnMinutes = _num(_relearn, _v.relearnMinutes, 1, 1440)
      ..maxIntervalDays = _num(_max, _v.maxIntervalDays, 1, 3650);
    await s.updateStudySettings(widget.deckId, _v);
    await s.setExamDate(widget.deckId, _exam);
    if (!mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    Navigator.pop(context);
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(const SnackBar(content: Text('Study settings saved.')));
  }

  Future<void> _pickExam() async {
    final pick = await showExamDateDialog(
      context,
      now: context.read<AppState>().now,
      current: _exam,
    );
    if (pick != null) setState(() => _exam = pick.date);
  }

  Widget _heading(String t, {String? trailing}) => Padding(
    padding: const EdgeInsets.only(top: Space.md, bottom: Space.sm),
    child: Row(
      children: [
        Text(t, style: const TextStyle(fontWeight: FontWeight.w700)),
        if (trailing != null) const SizedBox(width: Space.compact),
        if (trailing == null) const Spacer(),
        if (trailing != null)
          Expanded(
            child: Text(
              trailing,
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
      ],
    ),
  );

  Widget _hint(String t) => Padding(
    padding: const EdgeInsets.only(top: Space.xs),
    child: Text(
      t,
      style: context.text.bodySmall!.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    ),
  );

  Widget _choice(
    IconData icon,
    String title,
    String sub,
    bool selected,
    VoidCallback onTap,
  ) => Expanded(
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.card),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.all(Space.compact),
        constraints: const BoxConstraints(minHeight: 96),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(Radii.card),
          color: selected
              ? context.colors.secondaryContainer.withValues(alpha: 0.5)
              : context.colors.onPrimary,
          border: Border.all(
            color: selected
                ? context.colors.primary
                : context.colors.onSurface.withValues(alpha: 0.1),
            width: selected ? 1.5 : 1,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: context.colors.primary),
                const SizedBox(width: Space.sm),
                Flexible(child: Text(title, style: context.text.titleSmall!)),
              ],
            ),
            const SizedBox(height: Space.sm),
            Text(
              sub,
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _slider(
    String label,
    String value,
    double v,
    double min,
    double max,
    ValueChanged<double> on,
    String hint, {
    Key? key,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      _heading(label, trailing: value),
      Slider(
        key: key,
        value: v.clamp(min, max),
        min: min,
        max: max,
        activeColor: context.colors.primary,
        onChanged: (x) => setState(() => on(x)),
      ),
      _hint(hint),
    ],
  );

  Widget _field(String label, TextEditingController c, {String? suffix}) =>
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              label,
              style: context.text.bodySmall!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.xs),
            TextField(
              controller: c,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(isDense: true, suffixText: suffix),
            ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final deck = context.watch<AppState>().materialById(widget.deckId);
    if (deck == null) return const SizedBox();
    final canSave = _dirty && !_examMissing;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            20,
            Space.md,
            Space.compact,
            Space.xs,
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.tune,
                          size: 18,
                          color: context.colors.primary,
                        ),
                        SizedBox(width: Space.sm),
                        Text(
                          'Study settings',
                          style: context.text.titleMedium!,
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      'Tune spaced-repetition intervals for “${deck.title}”.',
                      style: context.text.bodyMedium!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              IconButton(
                tooltip: 'Close',
                onPressed: () => Navigator.pop(context),
                icon: const Icon(Icons.close),
              ),
            ],
          ),
        ),
        Expanded(
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20),
            children: [
              _heading('Scheduling target'),
              Row(
                children: [
                  _choice(
                    Icons.all_inclusive,
                    'Continuous',
                    'Keep expanding intervals as your memory strengthens.',
                    _v.target == ScheduleTarget.continuous,
                    () => setState(() => _v.target = ScheduleTarget.continuous),
                  ),
                  const SizedBox(width: Space.compact),
                  _choice(
                    Icons.school_outlined,
                    'Exam date',
                    'Balance daily reviews to peak on a fixed test date.',
                    _v.target == ScheduleTarget.exam,
                    () => setState(() => _v.target = ScheduleTarget.exam),
                  ),
                ],
              ),
              if (_v.target == ScheduleTarget.exam) ...[
                _heading('Exam date'),
                OutlinedButton.icon(
                  onPressed: _pickExam,
                  icon: const Icon(Icons.event_outlined, size: 18),
                  label: Text(
                    _exam == null
                        ? 'Choose a date'
                        : shortDate(_exam!, year: true),
                  ),
                  style: OutlinedButton.styleFrom(
                    alignment: Alignment.centerLeft,
                    minimumSize: const Size.fromHeight(Control.height),
                    foregroundColor: context.colors.onSurface,
                  ),
                ),
                _hint(
                  _examMissing ? 'Choose the exam date to save.' : 'Reviews are capped so the last one lands the day before the exam.',
                ),
              ],
              _heading(
                'Default study mode',
                trailing: 'used when you open Flashcards',
              ),
              Row(
                children: [
                  _choice(
                    Icons.schedule,
                    'Due cards',
                    'Review only cards the algorithm recommends right now.',
                    _v.mode == StudyMode.due,
                    () => setState(() => _v.mode = StudyMode.due),
                  ),
                  const SizedBox(width: Space.compact),
                  _choice(
                    Icons.layers_outlined,
                    'All cards',
                    'Go through every card in the deck, regardless of schedule.',
                    _v.mode == StudyMode.all,
                    () => setState(() => _v.mode = StudyMode.all),
                  ),
                ],
              ),
              _slider(
                'Desired retention',
                '${(_v.desiredRetention * 100).round()}%',
                _v.desiredRetention,
                0.7,
                0.97,
                (x) => _v.desiredRetention = (x * 100).round() / 100,
                'How likely you want to recall a card when it comes due. Higher means shorter intervals and more reviews.',
                key: const ValueKey('retention'),
              ),
              _heading('Learning steps (minutes)'),
              Row(
                children: [
                  _field('Unfamiliar (new card)', _learn),
                  const SizedBox(width: Space.compact),
                  _field('Relearning step', _relearn),
                ],
              ),
              _hint('How soon a card comes back after you rate it Unfamiliar.'),
              _slider(
                'Learning multiplier',
                '×${_v.hardMultiplier.toStringAsFixed(2)}',
                _v.hardMultiplier,
                1.0,
                1.5,
                (x) => _v.hardMultiplier = (x * 20).round() / 20,
                'How much the wait grows when you rate a review card Learning. Lower keeps cards closer.',
                key: const ValueKey('hard'),
              ),
              _slider(
                'Mastered bonus',
                '×${_v.easyBonus.toStringAsFixed(2)}',
                _v.easyBonus,
                1.0,
                2.0,
                (x) => _v.easyBonus = (x * 20).round() / 20,
                'Extra growth when you rate a review card Mastered. Higher lengthens intervals for easy cards.',
                key: const ValueKey('easy'),
              ),
              _heading('Maximum interval', trailing: 'days'),
              Row(children: [_field('', _max)]),
              _hint('The longest a card can be scheduled out.'),
              const SizedBox(height: 20),
            ],
          ),
        ),
        const Divider(height: 1),
        Padding(
          padding: const EdgeInsets.all(Space.compact),
          child: Row(
            children: [
              Expanded(
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: TextButton.icon(
                      onPressed: () => setState(() {
                        _v = StudySettings();
                        _exam = null;
                        _sync();
                      }),
                      icon: const Icon(Icons.restart_alt, size: 18),
                      label: const Text('Reset to defaults'),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: Space.sm),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Cancel'),
              ),
              const SizedBox(width: Space.sm),
              FilledButton(
                onPressed: canSave ? _save : null,
                style: FilledButton.styleFrom(
                  minimumSize: const Size(0, Control.height),
                ),
                child: const Text('Save settings'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
