import 'package:flutter/material.dart';

import '../core/tokens.dart';
import 'common.dart';
import 'desk.dart';
import '../theme/app_color_scheme.dart';

/// What the exam-date dialog returned: a date, or null for "clear it".
/// Cancelling returns no [ExamPick] at all.
class ExamPick {
  const ExamPick(this.date);
  final DateTime? date;
}

/// Picks (or clears) an exam date. Nothing is chosen until the person picks a
/// day or a quick option, past days are not offered, and it says what the
/// date is for.
Future<ExamPick?> showExamDateDialog(
  BuildContext context, {
  required DateTime now,
  DateTime? current,
}) => showDialog<ExamPick>(
  context: context,
  builder: (_) => _ExamDateDialog(now: now, current: current),
);

class _ExamDateDialog extends StatefulWidget {
  const _ExamDateDialog({required this.now, this.current});
  final DateTime now;
  final DateTime? current;

  @override
  State<_ExamDateDialog> createState() => _ExamDateDialogState();
}

class _ExamDateDialogState extends State<_ExamDateDialog> {
  late DateTime _today;
  DateTime? _picked;

  @override
  void initState() {
    super.initState();
    _today = DateTime(widget.now.year, widget.now.month, widget.now.day);
    _picked = widget.current;
  }

  /// An old exam date can still be shown and replaced.
  DateTime get _first {
    final c = widget.current;
    return c != null && c.isBefore(_today) ? c : _today;
  }

  List<(String, DateTime)> get _quick => [
    ('1 week', _today.add(const Duration(days: 7))),
    ('2 weeks', _today.add(const Duration(days: 14))),
    ('1 month', DateTime(_today.year, _today.month + 1, _today.day)),
    ('3 months', DateTime(_today.year, _today.month + 3, _today.day)),
  ];

  bool _same(DateTime? a, DateTime b) =>
      a != null && a.year == b.year && a.month == b.month && a.day == b.day;

  String _readout(DateTime d) {
    final days = d.difference(_today).inDays;
    final when = days == 0
        ? 'today'
        : days == 1
        ? 'tomorrow'
        : days < 0
        ? '${-days} days ago'
        : 'in $days days';
    return '${shortDate(d, year: true)} · $when';
  }

  Future<void> _clear() async {
    final ok = await confirmAction(
      context,
      title: 'Clear the exam date?',
      message: 'Readiness and your study plan will stop counting down to it.',
      confirmLabel: 'Clear',
    );
    if (ok && mounted) Navigator.pop(context, const ExamPick(null));
  }

  @override
  Widget build(BuildContext context) {
    final picked = _picked;
    return Dialog(
      insetPadding: const EdgeInsets.all(Space.lg),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 400),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Exam date'),
              const SizedBox(height: Space.sm),
              Text(
                'When is the exam?',
                style: context.text.titleLarge!.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
              const SizedBox(height: Space.xs),
              Text(
                'Readiness and your study plan count down to this date.',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final (label, date) in _quick)
                    FilterChipButton(
                      label: label,
                      selected: _same(picked, date),
                      onTap: () => setState(() => _picked = date),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              CalendarDatePicker(
                key: ValueKey(picked?.millisecondsSinceEpoch ?? 0),
                initialDate: picked ?? _today,
                firstDate: _first,
                lastDate: DateTime(_today.year + 5),
                onDateChanged: (d) => setState(() => _picked = d),
              ),
              Divider(height: Space.lg, color: context.colors.outlineVariant),
              Text(
                picked == null ? 'Choose a day' : _readout(picked),
                style: TextStyle(
                  fontWeight: FontWeight.w600,
                  color: picked == null
                      ? context.colors.onSurfaceVariant
                      : context.colors.onSurface,
                ),
              ),
              const SizedBox(height: Space.md),
              SizedBox(
                width: double.infinity,
                child: Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: Space.sm,
                  runSpacing: Space.xs,
                  children: [
                    if (widget.current != null)
                      TextButton(
                        onPressed: _clear,
                        child: const Text('Clear date'),
                      ),
                    TextButton(
                      onPressed: () => Navigator.pop(context),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: picked == null
                          ? null
                          : () => Navigator.pop(context, ExamPick(picked)),
                      child: const Text('Set date'),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
