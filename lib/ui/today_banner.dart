import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/format.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../state/app_state.dart';
import 'study_screen.dart' show openStudy;

/// The first thing on the Dashboard: what is waiting today, and the one
/// button that starts it. A dark panel so it outranks everything below it.
class TodayBanner extends StatelessWidget {
  const TodayBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    if (s.cards.isEmpty) return const SizedBox();
    final due = s.dueCards();
    final decks = {for (final c in due) c.materialId}.length;
    final today = DateTime(s.now.year, s.now.month, s.now.day);
    // The soonest exam still ahead of us, if any deck has one.
    final exams = [
      for (final m in s.materials)
        if (m.examDate != null && !m.examDate!.isBefore(today)) m,
    ]..sort((a, b) => a.examDate!.compareTo(b.examDate!));
    final exam = exams.firstOrNull;
    final examDays = exam?.examDate!.difference(today).inDays;
    final examLine = exam == null
        ? null
        : examDays == 0
        ? '${exam.title} exam is today.'
        : '${exam.title} exam in $examDays ${examDays == 1 ? 'day' : 'days'}.';

    if (due.isEmpty) {
      final next = [
        for (final c in s.cards)
          if (c.due.isAfter(s.now)) c.due,
      ]..sort();
      return _Panel(
        dark: false,
        headline: 'You are caught up',
        detail: [
          if (next.isNotEmpty)
            'Next review ${formatUntil(next.first.difference(s.now))}.',
          ?examLine,
        ].join(' '),
        action: OutlinedButton(
          onPressed: () => openStudy(context),
          child: const Text('Study ahead'),
        ),
      );
    }
    final minutes = (due.length * 0.5).ceil();
    return _Panel(
      dark: true,
      headline:
          '${due.length} ${due.length == 1 ? 'card is' : 'cards are'} due today',
      detail: [
        'From $decks ${decks == 1 ? 'deck' : 'decks'}, about $minutes '
            '${minutes == 1 ? 'minute' : 'minutes'}.',
        ?examLine,
      ].join(' '),
      action: FilledButton.icon(
        onPressed: () => openStudy(context),
        icon: const Icon(Icons.play_arrow, size: 20),
        label: const Text('Start review'),
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 48),
          padding: const EdgeInsets.symmetric(horizontal: Space.lg),
        ),
      ),
    );
  }
}

class _Panel extends StatelessWidget {
  const _Panel({
    required this.dark,
    required this.headline,
    required this.detail,
    required this.action,
  });
  final bool dark;
  final String headline;
  final String detail;
  final Widget action;

  @override
  Widget build(BuildContext context) {
    final fg = dark ? Colors.white : NauwooColors.ink;
    final sub = dark ? const Color(0xFFD4DAE6) : NauwooColors.muted;
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          headline,
          style: TextStyle(
            color: fg,
            fontSize: Type.title,
            fontWeight: FontWeight.w600,
            height: 1.2,
          ),
        ),
        if (detail.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(
            detail,
            style: TextStyle(color: sub, fontSize: Type.body),
          ),
        ],
      ],
    );
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(Space.lg),
      decoration: BoxDecoration(
        color: dark ? NauwooColors.ink : Colors.white.withValues(alpha: 0.9),
        borderRadius: BorderRadius.circular(Radii.card),
        border: dark
            ? null
            : Border.all(color: Colors.black.withValues(alpha: 0.06)),
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 560
            ? Row(
                children: [
                  Expanded(child: text),
                  const SizedBox(width: Space.md),
                  action,
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  text,
                  const SizedBox(height: Space.md),
                  action,
                ],
              ),
      ),
    );
  }
}
