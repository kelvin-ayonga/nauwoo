import '../theme/app_tokens.dart';

import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../domain/stats.dart';
import '../state/app_state.dart';
import 'charts.dart';
import 'common.dart';
import 'desk.dart';
import 'quiz_screen.dart' show clock;
import 'study_screen.dart' show levelColor, openStudy;
import '../theme/app_color_scheme.dart';

enum _Range { week, month, all }

/// Deck analytics tab: readiness, consistency, accuracy, weak cards, totals.
class DeckAnalytics extends StatefulWidget {
  const DeckAnalytics({super.key, required this.deck, this.embedded = false});
  final StudyMaterial deck;

  /// Inside the Library's detail pane: the pane already has a title and its
  /// own one action, so there is no headline and no Study button here.
  final bool embedded;

  @override
  State<DeckAnalytics> createState() => _DeckAnalyticsState();
}

class _DeckAnalyticsState extends State<DeckAnalytics> {
  _Range _range = _Range.month;

  int? get _days => switch (_range) {
    _Range.week => 7,
    _Range.month => 30,
    _Range.all => null,
  };

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = widget.deck;
    final cards = s.cardsFor(deck.id);
    final st = s.statsFor(deck.id);
    final today = DateTime(s.now.year, s.now.month, s.now.day);
    final since = _days == null
        ? null
        : today.subtract(Duration(days: _days! - 1));

    // Days a card from this deck was last reviewed on (the best we know per deck).
    final perDay = <String, int>{};
    for (final c in cards) {
      final t = c.lastReviewed;
      if (t == null) continue;
      perDay.update(AppState.dayKeyOf(t), (n) => n + 1, ifAbsent: () => 1);
    }
    final studyDays = perDay.length;
    final inRange = since == null
        ? studyDays
        : perDay.keys.where((k) => !DateTime.parse(k).isBefore(since)).length;
    final rangeLen = _days ?? (studyDays == 0 ? 1 : studyDays);
    final consistency = (inRange / rangeLen).clamp(0.0, 1.0);

    final results = s.quizResults
        .where(
          (r) =>
              r.materialId == deck.id &&
              (since == null || !r.at.isBefore(since)),
        )
        .toList();
    final answered = results.fold<int>(0, (n, r) => n + r.total);
    final right = results.fold<int>(0, (n, r) => n + r.correct);

    final exam = deck.examDate;
    final remaining = exam?.difference(today).inDays;

    final weak =
        [
          for (final c in cards)
            if (c.level != CardLevel.mastered) c,
        ]..sort((a, b) {
          final m = b.misses.compareTo(a.misses);
          return m != 0 ? m : a.level.index.compareTo(b.level.index);
        });

    Widget panel(String title, String sub, Widget child) => Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(title, style: context.text.titleMedium!),
          Text(
            sub,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: Space.md),
          child,
        ],
      ),
    );

    final barDays = lastDays(perDay, s.now, _days ?? 14).takeLast(14);
    final trend = results.reversed.take(10).toList().reversed.toList();
    final estMinutes = (st.reps * 20 / 60).ceil();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (widget.embedded)
          Align(alignment: Alignment.centerLeft, child: _rangeChips())
        else
          Headline(
            title: st.reviewed == 0 && results.isEmpty
                ? 'A starting point, not a score.'
                : exam == null
                ? 'Your progress'
                : 'Progress toward exam day',
            sub: st.reviewed == 0 && results.isEmpty
                ? 'Your progress will take shape as you study this deck.'
                : 'Daily workload, performance trends, and the topics that '
                      'need attention.',
            actions: [_rangeChips()],
          ),
        const SizedBox(height: Space.lg),
        StatStrip([
          Stat(
            'Exam readiness',
            '${st.masteryPercent}%',
            note: remaining == null
                ? 'No exam date set'
                : remaining < 0
                ? 'Exam has passed'
                : '$remaining ${remaining == 1 ? 'day' : 'days'} left',
          ),
          Stat(
            'Plan consistency',
            '${(consistency * 100).round()}%',
            note: '$inRange active ${inRange == 1 ? 'day' : 'days'}',
          ),
          Stat(
            'Flashcard accuracy',
            st.retentionPercent == null ? '—' : '${st.retentionPercent}%',
            note: '${st.reps} reviews',
          ),
          Stat(
            'Quiz accuracy',
            answered == 0 ? '—' : '${(right / answered * 100).round()}%',
            note: '$answered answered',
          ),
        ]),
        const SizedBox(height: Space.md),
        CardGrid(
          columns: 2,
          children: [
            panel(
              'Study activity',
              'Cards last reviewed, per day.',
              perDay.isEmpty
                  ? const _Empty(
                      'Review some cards to start building this chart.',
                    )
                  : DayBars(days: barDays, unit: 'cards'),
            ),
            panel(
              'Quiz trend',
              'Score of your most recent attempts.',
              trend.isEmpty
                  ? const _Empty('Take a quiz to start building this trend.')
                  : Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final r in trend)
                          Padding(
                            padding: const EdgeInsets.only(bottom: Space.sm),
                            child: Row(
                              children: [
                                SizedBox(
                                  width: 44,
                                  child: Text(
                                    '${(r.score * 100).round()}%',
                                    style: context.text.bodyMedium!.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: ClipRRect(
                                    borderRadius: BorderRadius.circular(
                                      Radii.xs,
                                    ),
                                    child: LinearProgressIndicator(
                                      value: r.score,
                                      minHeight: 8,
                                      color: context.status.success,
                                      backgroundColor: context
                                          .colors
                                          .surfaceContainerHighest,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: Space.compact),
                                Text(
                                  clock(r.seconds),
                                  style: context.text.bodySmall!.copyWith(
                                    color: context.colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Where your cards stand',
                      style: context.text.titleMedium!,
                    ),
                  ),
                  DecoratedBox(
                    decoration: ShapeDecoration(
                      color: context.colors.surfaceContainerHigh,
                      shape: const StadiumBorder(),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.sm + AppSpacing.xs,
                        vertical: AppSpacing.xs,
                      ),
                      child: Text(
                        '${st.mastered} / ${st.total} mastered',
                        style: context.text.labelSmall!.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              SegmentedBar(
                segments: [
                  for (final l in CardLevel.values)
                    (
                      label: l.label,
                      count: st.count(l),
                      color: levelColor(context, l),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        LayoutBuilder(
          builder: (context, box) {
            final begin = _begin(context, s, deck, weak, st);
            final stats = panel(
              'All statistics',
              'Cumulative deck activity and coverage.',
              StatList([
                Stat('Study days', '$studyDays', note: 'Days with reviews'),
                Stat(
                  'Estimated study time',
                  formatMinutes(estMinutes),
                  note: 'About 20 seconds per review',
                ),
                Stat(
                  'Card coverage',
                  st.total == 0
                      ? '—'
                      : '${(st.reviewed / st.total * 100).round()}%',
                  note: '${st.reviewed} of ${st.total} cards reviewed',
                ),
                Stat(
                  'Predicted retention',
                  st.retentionPercent == null ? '—' : '${st.retentionPercent}%',
                  note: 'From your answers',
                ),
              ]),
            );
            return box.maxWidth >= 860
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: begin),
                      const SizedBox(width: Space.md),
                      Expanded(child: stats),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      begin,
                      const SizedBox(height: Space.md),
                      stats,
                    ],
                  );
          },
        ),
      ],
    );
  }

  /// 7 days / 30 days / All time, as single-select choice chips.
  Widget _rangeChips() => Wrap(
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: [
      for (final (r, label) in const [
        (_Range.week, '7 days'),
        (_Range.month, '30 days'),
        (_Range.all, 'All time'),
      ])
        ChoiceChip(
          label: Text(label),
          selected: _range == r,
          showCheckmark: true,
          onSelected: (_) => setState(() => _range = r),
        ),
    ],
  );

  /// With nothing reviewed yet there is no evidence of weak areas, so it
  /// says where to begin; afterwards it lists the cards missed most.
  Widget _begin(
    BuildContext context,
    AppState s,
    StudyMaterial deck,
    List<Flashcard> weak,
    DeckStats st,
  ) {
    if (st.reviewed == 0) {
      final due = s.dueCards(materialId: deck.id).length;
      return Panel(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Eyebrow('Where to begin'),
            const SizedBox(height: Space.sm),
            Text('New doesn’t mean weak.', style: context.text.titleLarge!),
            const SizedBox(height: Space.md),
            Text(
              'None of these cards has been reviewed yet. There’s no '
              'evidence of weak areas to rank. Start with a first pass to '
              'discover what needs more attention.',
              style: context.text.bodyLarge!,
            ),
            if (due > 0 && !widget.embedded) ...[
              const SizedBox(height: Space.md),
              DeskButton(
                label: 'Study $due due ${due == 1 ? 'card' : 'cards'}',
                icon: Icons.arrow_forward,
                primary: true,
                onPressed: () => openStudy(context, materialId: deck.id),
              ),
            ],
          ],
        ),
      );
    }
    return Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Expanded(child: Eyebrow('Weak areas')),
              Text(
                'MOST MISSED FIRST',
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          if (weak.isEmpty)
            const _Empty('Nothing needs work — every card is mastered.')
          else
            for (final c in weak.take(6))
              Padding(
                padding: const EdgeInsets.only(bottom: Space.compact),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            c.type == CardType.imageOcclusion
                                ? 'Image card'
                                : c.front,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: context.text.bodyMedium!.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Text(
                          c.misses == 0 ? c.level.label : '${c.misses} missed',
                          style: context.text.bodyMedium!.copyWith(
                            color: context.colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: Space.sm),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(Radii.xs),
                      child: LinearProgressIndicator(
                        value: 1 - c.level.weight,
                        minHeight: 4,
                        color: levelColor(context, c.level),
                        backgroundColor: context.colors.outlineVariant,
                      ),
                    ),
                  ],
                ),
              ),
        ],
      ),
    );
  }
}

extension on List<({DateTime day, int value})> {
  List<({DateTime day, int value})> takeLast(int n) =>
      length <= n ? this : sublist(length - n);
}

class _Empty extends StatelessWidget {
  const _Empty(this.text);
  final String text;
  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.lg),
    child: Center(
      child: Text(
        text,
        textAlign: TextAlign.center,
        style: context.text.bodyMedium!.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
    ),
  );
}
