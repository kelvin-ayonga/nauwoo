import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../domain/stats.dart';
import '../state/app_state.dart';
import 'desk.dart';
import 'library_screen.dart';
import 'study_screen.dart' show openStudy;

const _monthNames = [
  'January',
  'February',
  'March',
  'April',
  'May',
  'June',
  'July',
  'August',
  'September',
  'October',
  'November',
  'December',
];
const _shortMonths = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];
const _shortWeekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];

/// Longest run of consecutive days with reviews.
int longestStreak(Iterable<String> dayKeys) {
  final days = dayKeys.map(DateTime.parse).toList()..sort();
  var best = 0, run = 0;
  DateTime? prev;
  for (final d in days) {
    run = prev != null && d.difference(prev).inDays == 1 ? run + 1 : 1;
    if (run > best) best = run;
    prev = d;
  }
  return best;
}

const _levelNames = ['Seed', 'Seedling', 'Sprout', 'Sapling', 'Tree', 'Grove'];

/// Greens from pale to deep, for how well cards are known.
const _levelShades = {
  CardLevel.unfamiliar: Color(0xFFCBD3CA),
  CardLevel.learning: Color(0xFF8FB0A3),
  CardLevel.familiar: NauwooColors.accent,
  CardLevel.mastered: NauwooColors.ink,
};

String _plural(int n, String one, [String? many]) =>
    '$n ${n == 1 ? one : (many ?? '${one}s')}';

String _minutes(int m) => m < 60 ? '$m min' : formatMinutes(m);

/// How you are doing overall. Dashboard shows the numbers; Garden turns the
/// same activity into XP, a streak calendar and milestones.
class AnalyticsPage extends StatefulWidget {
  const AnalyticsPage({super.key, this.initialView = 0});

  /// 0 = Dashboard, 1 = Garden.
  final int initialView;

  @override
  State<AnalyticsPage> createState() => _AnalyticsPageState();
}

class _AnalyticsPageState extends State<AnalyticsPage> {
  late int _view = widget.initialView;

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final data = _Totals.of(s);
    final width = MediaQuery.sizeOf(context).width;
    final side = math.max(width >= 700 ? 40.0 : 20.0, (width - 1400) / 2);
    final garden = _view == 1;
    return ColoredBox(
      color: NauwooColors.panel,
      child: ListView(
        padding: EdgeInsets.fromLTRB(side, width >= 700 ? 40 : 24, side, 48),
        children: [
          Eyebrow(
            garden ? 'Analytics / Garden' : 'Analytics / Global overview',
          ),
          const SizedBox(height: Space.md),
          Headline(
            title: garden
                ? 'Good things grow with practice.'
                : 'A clearer view of your learning.',
            sub: garden
                ? 'Your learning garden. A quiet record of the work you put in.'
                : 'Your workspace, in perspective. Small steps count.',
            size: 34,
            actions: [
              _ViewChip(
                label: 'Dashboard',
                selected: !garden,
                onTap: () => setState(() => _view = 0),
              ),
              _ViewChip(
                label: 'Garden',
                selected: garden,
                onTap: () => setState(() => _view = 1),
              ),
            ],
          ),
          const SizedBox(height: Space.lg),
          if (garden) ..._garden(context, s, data) else ..._dashboard(s, data),
        ],
      ),
    );
  }

  // ---- dashboard --------------------------------------------------------------

  List<Widget> _dashboard(AppState s, _Totals t) {
    final today = s.now;
    // Four weeks of focus minutes, oldest first.
    final focus = lastDays(s.focusMinutes, today, 28);
    final weeks = [
      for (var w = 0; w < 4; w++)
        focus.skip(w * 7).take(7).fold<int>(0, (a, d) => a + d.value),
    ];
    final decks = [for (final m in s.materials) (m, s.statsFor(m.id))]
      ..sort((a, b) {
        final d = s
            .dueCards(materialId: b.$1.id)
            .length
            .compareTo(s.dueCards(materialId: a.$1.id).length);
        return d != 0 ? d : a.$1.title.compareTo(b.$1.title);
      });
    final quiz = s.quizStats;
    final lastWeek = focus[21];

    return [
      Panel(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md + 4,
        ),
        child: _StatRow([
          ('Due today', '${t.due}'),
          ('Current streak', _plural(s.streak, 'day')),
          ('Reviewed today', '${t.reviewsToday}'),
          ('Focus time today', formatMinutes(t.focusToday)),
        ]),
      ),
      const SizedBox(height: Space.md),
      _Columns(
        columns: (w) => w >= 1000 ? 4 : (w >= 640 ? 2 : 1),
        children: [
          _FocusPanel(weeks: weeks, focus: focus, lastWeekStart: lastWeek.day),
          _ActivityPanel(counts: s.reviewCounts, today: today),
          _MasteryPanel(stats: t.stats),
          _Titled(
            'Lifetime / Since you started',
            Column(
              children: [
                _Line('Cards reviewed', '${t.totalReviews}'),
                _Line('Quizzes completed', '${quiz.taken}'),
                _Line(
                  'Average quiz score',
                  quiz.taken == 0 ? '—' : '${(quiz.average * 100).round()}%',
                ),
                _Line('Study time', _minutes(t.focusTotal)),
                _Line('Longest streak', _plural(t.longest, 'day')),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.lg),
      Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          const Expanded(
            child: Text(
              'Your decks',
              style: TextStyle(
                fontSize: Type.title,
                fontWeight: FontWeight.w400,
              ),
            ),
          ),
          const Eyebrow('Sorted by cards due'),
        ],
      ),
      const SizedBox(height: Space.md),
      if (decks.isEmpty)
        const Text(
          'Decks will appear here.',
          style: TextStyle(color: NauwooColors.muted),
        )
      else
        Panel(
          padding: EdgeInsets.zero,
          child: Column(
            children: [
              const _DeckRow(header: true),
              for (final (m, st) in decks)
                _DeckRow(
                  deck: m,
                  stats: st,
                  due: s.dueCards(materialId: m.id).length,
                ),
            ],
          ),
        ),
      const SizedBox(height: Space.md),
      const Text(
        'Unfamiliar cards are new material, not evidence of weak '
        'understanding. Retention appears only where review data is '
        'available.',
        style: TextStyle(color: NauwooColors.muted, fontSize: Type.caption + 1),
      ),
    ];
  }

  // ---- garden -----------------------------------------------------------------

  List<Widget> _garden(BuildContext context, AppState s, _Totals t) {
    final xp = t.xp;
    final level = xp ~/ 1000 + 1;
    final name = _levelNames[(level - 1).clamp(0, _levelNames.length - 1)];
    final next = _levelNames[level.clamp(0, _levelNames.length - 1)];
    final into = xp % 1000;
    final week = lastDays(s.reviewCounts, s.now, 7);
    final badges = _achievements(s, t);
    final unlocked = badges.where((b) => b.done).length;

    final levelPanel = _LevelPanel(
      level: level,
      name: name,
      next: next,
      into: into,
      reviewsToday: t.reviewsToday,
      due: t.due,
      onStudy: () => openStudy(context),
    );
    final calendar = Panel(
      child: _CalendarPanel(
        now: s.now,
        counts: s.reviewCounts,
        streak: s.streak,
      ),
    );
    final today = Panel(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Eyebrow('Today / ${_shortMonths[s.now.month - 1]} ${s.now.day}'),
          const SizedBox(height: Space.md),
          _Line('Cards reviewed', '${t.reviewsToday}', big: true),
          _Line('Quizzes', '${t.quizzesToday}', big: true),
          _Line('Focus time', formatMinutes(t.focusToday), big: true),
          _Line('Decks studied', '${t.decksToday}', big: true),
          const Divider(height: Space.lg, color: NauwooColors.line),
          Text(
            'Current streak: ${_plural(s.streak, 'day')}. '
            'Your longest is ${_plural(t.longest, 'day')}.',
            style: const TextStyle(
              color: NauwooColors.muted,
              fontSize: Type.body,
            ),
          ),
        ],
      ),
    );

    return [
      LayoutBuilder(
        builder: (context, box) {
          if (box.maxWidth >= 1000) {
            return Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 708, child: levelPanel),
                const SizedBox(width: Space.md + 4),
                Expanded(flex: 313, child: calendar),
                const SizedBox(width: Space.md + 4),
                Expanded(flex: 217, child: today),
              ],
            );
          }
          if (box.maxWidth >= 640) {
            return Column(
              children: [
                levelPanel,
                const SizedBox(height: Space.md),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(flex: 3, child: calendar),
                    const SizedBox(width: Space.md),
                    Expanded(flex: 2, child: today),
                  ],
                ),
              ],
            );
          }
          return Column(
            children: [
              levelPanel,
              const SizedBox(height: Space.md),
              calendar,
              const SizedBox(height: Space.md),
              today,
            ],
          );
        },
      ),
      const SizedBox(height: Space.md + 4),
      _WeekPanel(days: week),
      const SizedBox(height: Space.lg + 8),
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.end,
        spacing: Space.md,
        runSpacing: Space.sm,
        children: [
          const Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Milestones along the way',
                style: TextStyle(
                  fontSize: Type.title,
                  fontWeight: FontWeight.w400,
                ),
              ),
              SizedBox(height: Space.xs),
              Text(
                'Achievements earned through study.',
                style: TextStyle(color: NauwooColors.muted),
              ),
            ],
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: NauwooColors.tint,
              borderRadius: BorderRadius.circular(Radii.md),
              border: Border.all(color: NauwooColors.accent),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.check, size: 14, color: NauwooColors.accent),
                const SizedBox(width: 6),
                Text(
                  '$unlocked/${badges.length} earned',
                  style: const TextStyle(
                    fontSize: Type.caption + 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.md),
      _Columns(
        columns: (w) => w >= 1000 ? 4 : (w >= 640 ? 2 : 1),
        equalHeight: true,
        children: [
          for (final b in badges) _Milestone(b),
          const Padding(
            padding: EdgeInsets.fromLTRB(Space.lg, Space.lg, 0, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Eyebrow('Grow at your own pace'),
                SizedBox(height: Space.sm),
                Text(
                  'A little attention today is enough to begin again.',
                  style: TextStyle(
                    color: NauwooColors.muted,
                    fontSize: Type.bodyLarge,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      const SizedBox(height: Space.lg),
      const Eyebrow('Progress is based on your recorded study activity'),
    ];
  }

  List<_Achievement> _achievements(AppState s, _Totals t) {
    _Achievement a(
      IconData icon,
      String name,
      String desc,
      int have,
      int goal,
      int xp,
    ) => _Achievement(icon, name, desc, have, goal, xp);
    return [
      a(
        Icons.directions_walk,
        'First Steps',
        'Complete your first study session',
        t.totalReviews,
        1,
        50,
      ),
      a(
        Icons.local_fire_department_outlined,
        'Week Warrior',
        'Maintain a 7-day study streak',
        t.longest,
        7,
        100,
      ),
      a(
        Icons.school_outlined,
        'Card Master',
        'Master 50 flashcards',
        t.stats.mastered,
        50,
        150,
      ),
      a(
        Icons.edit_outlined,
        'Quiz Whiz',
        'Complete 5 quiz sessions',
        s.quizResults.length,
        5,
        150,
      ),
      a(
        Icons.alarm,
        'Time Lord',
        'Study for 10 total hours',
        t.focusTotal,
        600,
        200,
      ),
      a(
        Icons.style_outlined,
        'Century',
        'Review 100 flashcards',
        t.totalReviews,
        100,
        100,
      ),
      a(
        Icons.calendar_month_outlined,
        'Fortnight',
        'Reach a 14-day streak',
        t.longest,
        14,
        200,
      ),
      a(
        Icons.construction_outlined,
        'Deck Builder',
        'Create 5 study decks',
        s.materials.length,
        5,
        100,
      ),
      a(
        Icons.menu_book_outlined,
        'Scholar',
        'Master 200 flashcards',
        t.stats.mastered,
        200,
        300,
      ),
      a(
        Icons.directions_run,
        'Marathon',
        'Study for 25 total hours',
        t.focusTotal,
        1500,
        400,
      ),
      a(
        Icons.fitness_center,
        'Month Master',
        'Reach a 30-day streak',
        t.longest,
        30,
        400,
      ),
      a(
        Icons.emoji_events_outlined,
        'Quiz Champion',
        'Complete 20 quiz sessions',
        s.quizResults.length,
        20,
        300,
      ),
      a(
        Icons.star_outline,
        'Card Expert',
        'Master 500 flashcards',
        t.stats.mastered,
        500,
        500,
      ),
      a(
        Icons.workspace_premium_outlined,
        'Legend',
        'Review 1000 flashcards',
        t.totalReviews,
        1000,
        600,
      ),
    ];
  }
}

class _Totals {
  _Totals({
    required this.stats,
    required this.due,
    required this.totalReviews,
    required this.reviewsToday,
    required this.focusTotal,
    required this.focusToday,
    required this.longest,
    required this.quizzesToday,
    required this.decksToday,
    required this.xp,
  });

  factory _Totals.of(AppState s) {
    final key = AppState.dayKeyOf(s.now);
    final totalReviews = s.reviewCounts.values.fold<int>(0, (a, b) => a + b);
    final focusTotal = s.focusMinutes.values.fold<int>(0, (a, b) => a + b);
    final day = DateTime(s.now.year, s.now.month, s.now.day);
    final quizzesToday = s.quizResults.where((r) => !r.at.isBefore(day)).length;
    final decksToday = {
      for (final c in s.cards)
        if (c.lastReviewed != null && !c.lastReviewed!.isBefore(day))
          c.materialId,
    }.length;
    return _Totals(
      stats: DeckStats.of(s.cards),
      due: s.dueCards().length,
      totalReviews: totalReviews,
      reviewsToday: s.reviewCounts[key] ?? 0,
      focusTotal: focusTotal,
      focusToday: s.focusMinutes[key] ?? 0,
      longest: longestStreak(s.reviewCounts.keys),
      quizzesToday: quizzesToday,
      decksToday: decksToday,
      xp:
          totalReviews * 10 +
          s.quizResults.length * 50 +
          s.materials.length * 20 +
          focusTotal,
    );
  }

  final DeckStats stats;
  final int due, totalReviews, reviewsToday, focusTotal, focusToday, longest;
  final int quizzesToday, decksToday, xp;
}

class _Achievement {
  _Achievement(this.icon, this.name, this.desc, this.have, this.goal, this.xp);
  final IconData icon;
  final String name, desc;
  final int have, goal, xp;
  bool get done => have >= goal;
  double get fraction => (have / goal).clamp(0.0, 1.0);
}

// ---- shared pieces ------------------------------------------------------------

/// Dashboard / Garden switch in the page header.
class _ViewChip extends StatelessWidget {
  const _ViewChip({
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.md),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: selected ? NauwooColors.tint : NauwooColors.card,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: selected ? NauwooColors.accent : NauwooColors.line,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (selected) ...[
              const Icon(Icons.check, size: 14, color: NauwooColors.accent),
              const SizedBox(width: 6),
            ],
            Text(
              label,
              style: TextStyle(
                fontSize: Type.caption + 1,
                color: NauwooColors.ink,
                fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

/// Lays [children] out in a grid whose column count follows the width. Rows
/// are top-aligned unless [equalHeight].
class _Columns extends StatelessWidget {
  const _Columns({
    required this.columns,
    required this.children,
    this.equalHeight = false,
  });
  final int Function(double width) columns;
  final List<Widget> children;
  final bool equalHeight;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final n = columns(box.maxWidth);
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += n) {
        final row = Row(
          crossAxisAlignment: equalHeight
              ? CrossAxisAlignment.stretch
              : CrossAxisAlignment.start,
          children: [
            for (var k = 0; k < n; k++) ...[
              if (k > 0) const SizedBox(width: Space.md),
              Expanded(
                child: i + k < children.length
                    ? children[i + k]
                    : const SizedBox.shrink(),
              ),
            ],
          ],
        );
        if (i > 0) rows.add(const SizedBox(height: Space.md));
        rows.add(equalHeight ? IntrinsicHeight(child: row) : row);
      }
      return Column(children: rows);
    },
  );
}

/// A panel headed by a mono caption.
class _Titled extends StatelessWidget {
  const _Titled(this.title, this.child);
  final String title;
  final Widget child;

  @override
  Widget build(BuildContext context) => Panel(
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(title),
        const SizedBox(height: Space.md),
        child,
      ],
    ),
  );
}

/// A label on the left, a figure on the right.
class _Line extends StatelessWidget {
  const _Line(this.label, this.value, {this.big = false});
  final String label, value;
  final bool big;

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.symmetric(vertical: big ? 11 : 8),
    child: Row(
      children: [
        Expanded(child: Text(label)),
        Text(
          value,
          style: big
              ? const TextStyle(fontSize: 22, fontWeight: FontWeight.w300)
              : null,
        ),
      ],
    ),
  );
}

/// Headline figures in one row; two to a row on narrow screens.
class _StatRow extends StatelessWidget {
  const _StatRow(this.stats);
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final per = box.maxWidth >= 640 ? stats.length : 2;
      final w = box.maxWidth / per;
      return Wrap(
        runSpacing: Space.md,
        children: [
          for (final (label, value) in stats)
            SizedBox(
              width: w,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow(label),
                  const SizedBox(height: Space.sm),
                  Text(
                    value,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.w300,
                      height: 1.1,
                    ),
                  ),
                ],
              ),
            ),
        ],
      );
    },
  );
}

// ---- dashboard panels -----------------------------------------------------------

class _FocusPanel extends StatelessWidget {
  const _FocusPanel({
    required this.weeks,
    required this.focus,
    required this.lastWeekStart,
  });
  final List<int> weeks;
  final List<({DateTime day, int value})> focus;
  final DateTime lastWeekStart;

  @override
  Widget build(BuildContext context) {
    final max = weeks.fold<int>(0, (m, v) => v > m ? v : m);
    final total = weeks.fold<int>(0, (a, b) => a + b);
    final earlier = weeks[0] + weeks[1] + weeks[2];
    return _Titled(
      'Focus / Past four weeks',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                formatMinutes(total),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w300,
                ),
              ),
              const SizedBox(width: Space.sm),
              const Expanded(
                child: Text(
                  'Weekly totals',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: NauwooColors.muted,
                    fontSize: Type.body,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          SizedBox(
            height: 90,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (var i = 0; i < 4; i++)
                  Expanded(
                    child: Tooltip(
                      message: formatMinutes(weeks[i]),
                      child: Column(
                        mainAxisAlignment: MainAxisAlignment.end,
                        children: [
                          Container(
                            margin: const EdgeInsets.symmetric(horizontal: 6),
                            height: weeks[i] == 0 || max == 0
                                ? 2
                                : (weeks[i] / max * 66).clamp(3.0, 66.0),
                            decoration: BoxDecoration(
                              color: weeks[i] == 0
                                  ? NauwooColors.line
                                  : NauwooColors.accent.withValues(
                                      alpha: i == 3 ? 1 : 0.6,
                                    ),
                              borderRadius: BorderRadius.circular(2),
                            ),
                          ),
                          const SizedBox(height: Space.sm),
                          Text(
                            '${focus[i * 7].day.day} '
                            '${_shortMonths[focus[i * 7].day.month - 1]}',
                            style: mono(color: NauwooColors.muted, size: 10),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: Space.md),
          Text(
            'Week of ${_shortMonths[lastWeekStart.month - 1]} '
            '${lastWeekStart.day}: ${weeks[3]} min. '
            'Earlier weeks: $earlier min.',
            style: const TextStyle(
              color: NauwooColors.muted,
              fontSize: Type.caption + 1,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActivityPanel extends StatelessWidget {
  const _ActivityPanel({required this.counts, required this.today});
  final Map<String, int> counts;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final end = DateTime(today.year, today.month, today.day);
    final monday = end.subtract(Duration(days: end.weekday - 1));
    final start = monday.subtract(const Duration(days: 11 * 7));
    var total = 0, active = 0;
    DateTime? latest;
    for (var i = 0; i < 12 * 7; i++) {
      final d = DateTime(start.year, start.month, start.day + i);
      if (d.isAfter(end)) break;
      final n = counts[AppState.dayKeyOf(d)] ?? 0;
      if (n > 0) {
        total += n;
        active++;
        latest = d;
      }
    }
    final String first, second;
    if (active == 0) {
      first = 'No reviews in the last 12 weeks';
      second = 'Reviews you do will light up this map.';
    } else if (active == 1) {
      first =
          '${_plural(total, 'review')} · ${_shortMonths[latest!.month - 1]} '
          '${latest.day}, ${latest.year}';
      second = 'All other days: no recorded reviews.';
    } else {
      first = '${_plural(total, 'review')} on $active days';
      second = 'Darker squares mean more reviews.';
    }
    return _Titled(
      'Review activity / 12 weeks',
      Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _Heatmap(counts: counts, today: today),
          const SizedBox(height: Space.md),
          Row(
            children: [
              Container(width: 10, height: 10, color: NauwooColors.accent),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  first,
                  style: const TextStyle(
                    color: NauwooColors.muted,
                    fontSize: Type.caption + 1,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.sm),
          Text(
            second,
            style: const TextStyle(
              color: NauwooColors.muted,
              fontSize: Type.caption + 1,
            ),
          ),
        ],
      ),
    );
  }
}

/// 12 weeks × 7 days, columns are weeks (oldest left), rows Monday to Sunday.
class _Heatmap extends StatelessWidget {
  const _Heatmap({required this.counts, required this.today});
  final Map<String, int> counts;
  final DateTime today;

  @override
  Widget build(BuildContext context) {
    final end = DateTime(today.year, today.month, today.day);
    // Start on the Monday 11 weeks before this week's Monday.
    final monday = end.subtract(Duration(days: end.weekday - 1));
    final start = monday.subtract(const Duration(days: 11 * 7));
    final max = counts.values.fold<int>(0, (m, v) => v > m ? v : m);
    Color shade(int v) => v == 0
        ? NauwooColors.line.withValues(alpha: 0.6)
        : NauwooColors.accent.withValues(
            alpha: 0.35 + 0.65 * (v / (max == 0 ? 1 : max)),
          );
    return Row(
      key: const ValueKey('heatmap'),
      children: [
        for (var w = 0; w < 12; w++)
          Expanded(
            child: Column(
              children: [
                for (var d = 0; d < 7; d++)
                  Builder(
                    builder: (_) {
                      final day = DateTime(
                        start.year,
                        start.month,
                        start.day + w * 7 + d,
                      );
                      final future = day.isAfter(end);
                      return Tooltip(
                        message:
                            '${day.day} ${_shortMonths[day.month - 1]}: '
                            '${counts[AppState.dayKeyOf(day)] ?? 0} cards',
                        child: Container(
                          margin: const EdgeInsets.all(1.5),
                          height: 12,
                          decoration: BoxDecoration(
                            color: future
                                ? Colors.transparent
                                : shade(counts[AppState.dayKeyOf(day)] ?? 0),
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _MasteryPanel extends StatelessWidget {
  const _MasteryPanel({required this.stats});
  final DeckStats stats;

  @override
  Widget build(BuildContext context) {
    final total = stats.total;
    return _Titled(
      'Card mastery / ${_plural(total, 'card')}',
      Column(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(2),
            child: SizedBox(
              height: 8,
              child: total == 0
                  ? const ColoredBox(
                      color: NauwooColors.line,
                      child: SizedBox.expand(),
                    )
                  : Row(
                      children: [
                        for (final l in CardLevel.values)
                          if (stats.count(l) > 0)
                            Expanded(
                              flex: stats.count(l),
                              child: ColoredBox(
                                color: _levelShades[l]!,
                                child: const SizedBox.expand(),
                              ),
                            ),
                      ],
                    ),
            ),
          ),
          const SizedBox(height: Space.md),
          for (final l in CardLevel.values)
            _Line(
              l.label,
              '${stats.count(l)} · ${total == 0 ? 0 : (stats.count(l) / total * 100).round()}%',
            ),
        ],
      ),
    );
  }
}

class _DeckRow extends StatelessWidget {
  const _DeckRow({this.deck, this.stats, this.due = 0, this.header = false});
  final StudyMaterial? deck;
  final DeckStats? stats;
  final int due;
  final bool header;

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 700;
    Widget cell(Widget child, int flex) => Expanded(flex: flex, child: child);
    const head = TextStyle(color: NauwooColors.muted, fontSize: Type.caption);
    if (header) {
      return Padding(
        padding: const EdgeInsets.fromLTRB(Space.lg, Space.md, Space.lg, 12),
        child: Row(
          children: [
            cell(const Text('Deck', style: head), 15),
            if (wide) cell(const Text('Mastery', style: head), 4),
            cell(const Text('Cards', style: head), 2),
            if (wide) cell(const Text('Mastered', style: head), 2),
            if (wide) cell(const Text('Retention', style: head), 2),
            cell(const Text('Due', style: head), 2),
          ],
        ),
      );
    }
    final st = stats!;
    const body = TextStyle(fontSize: Type.bodyLarge);
    return InkWell(
      onTap: () => openDeck(context, deck!.id),
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.lg,
          vertical: Space.md + 4,
        ),
        decoration: const BoxDecoration(
          border: Border(top: BorderSide(color: NauwooColors.line)),
        ),
        child: Row(
          children: [
            cell(
              Text(
                deck!.title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.w500,
                  fontSize: Type.bodyLarge,
                ),
              ),
              15,
            ),
            if (wide)
              cell(
                Text(
                  '${st.reviewed == 0 ? 'New' : st.masteryLabel} · '
                  '${st.masteryPercent}%',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: NauwooColors.muted,
                    fontSize: Type.body,
                  ),
                ),
                4,
              ),
            cell(Text('${st.total}', style: body), 2),
            if (wide) cell(Text('${st.mastered}', style: body), 2),
            if (wide)
              cell(
                Text(
                  st.retentionPercent == null ? '—' : '${st.retentionPercent}%',
                  style: body,
                ),
                2,
              ),
            cell(
              Text(
                '$due ↗',
                style: const TextStyle(
                  fontSize: Type.bodyLarge,
                  fontWeight: FontWeight.w500,
                ),
              ),
              2,
            ),
          ],
        ),
      ),
    );
  }
}

// ---- garden panels ----------------------------------------------------------------

class _LevelPanel extends StatelessWidget {
  const _LevelPanel({
    required this.level,
    required this.name,
    required this.next,
    required this.into,
    required this.reviewsToday,
    required this.due,
    required this.onStudy,
  });
  final int level, into, reviewsToday, due;
  final String name, next;
  final VoidCallback onStudy;

  @override
  Widget build(BuildContext context) {
    final tree = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        SizedBox(
          width: 84,
          height: 124,
          child: CustomPaint(
            painter: _LeafPainter(
              stage: level.clamp(1, 6),
              color: NauwooColors.accentDeep,
            ),
          ),
        ),
        const SizedBox(height: Space.lg),
        Eyebrow('Stage ${level.toString().padLeft(2, '0')} / $name'),
      ],
    );
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Eyebrow('Level $level / $name'),
        const SizedBox(height: Space.sm + 4),
        Text(
          reviewsToday == 0 ? 'Every beginning matters.' : 'Keep it going.',
          style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w400),
        ),
        const SizedBox(height: Space.sm),
        Text(
          reviewsToday == 0
              ? 'No activity yet today — start studying to grow your tree.'
              : '${_plural(reviewsToday, 'card')} reviewed today.',
          style: const TextStyle(color: NauwooColors.muted),
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            Expanded(
              child: Text(
                '$into/1000 XP to $next',
                style: const TextStyle(fontWeight: FontWeight.w500),
              ),
            ),
            Text(
              '${(into / 10).round()}%',
              style: const TextStyle(color: NauwooColors.muted),
            ),
          ],
        ),
        const SizedBox(height: Space.sm),
        ClipRRect(
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: into / 1000,
            minHeight: 5,
            color: NauwooColors.accent,
            backgroundColor: Colors.white.withValues(alpha: 0.7),
          ),
        ),
        const SizedBox(height: Space.md),
        DeskButton(
          label: due > 0 ? 'Study now · $due due' : 'Study now',
          icon: Icons.arrow_forward,
          primary: true,
          onPressed: onStudy,
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.all(Space.xl),
      decoration: BoxDecoration(
        color: NauwooColors.tint,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: NauwooColors.line),
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 480
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 2, child: Center(child: tree)),
                  Expanded(flex: 5, child: text),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Center(child: tree),
                  const SizedBox(height: Space.lg),
                  text,
                ],
              ),
      ),
    );
  }
}

/// A line drawing of a plant. Each stage adds a leaf.
class _LeafPainter extends CustomPainter {
  _LeafPainter({required this.stage, required this.color});
  final int stage;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6
      ..strokeJoin = StrokeJoin.round
      ..strokeCap = StrokeCap.round
      ..color = color;
    final w = size.width, h = size.height;
    // Main leaf, with its vein.
    final leaf = Path()
      ..moveTo(w * .42, h)
      ..cubicTo(w * -.12, h * .72, w * .02, h * .2, w * .62, 0)
      ..cubicTo(w * .78, h * .3, w * .62, h * .75, w * .42, h);
    canvas.drawPath(leaf, p);
    canvas.drawPath(
      Path()
        ..moveTo(w * .42, h)
        ..quadraticBezierTo(w * .3, h * .5, w * .6, h * .04),
      p,
    );
    // Small side leaves, from the vein outwards.
    for (var i = 0; i < stage; i++) {
      final y = h * (.5 - i * .12);
      final right = i.isEven;
      final dx = right ? 1.0 : -1.0;
      final base = Offset(w * (right ? .5 : .36), y);
      final tip = Offset(base.dx + dx * w * .5, y - h * .18);
      canvas.drawPath(
        Path()
          ..moveTo(base.dx, base.dy)
          ..quadraticBezierTo(
            base.dx + dx * w * .15,
            y - h * .22,
            tip.dx,
            tip.dy,
          )
          ..quadraticBezierTo(
            base.dx + dx * w * .35,
            y + h * .02,
            base.dx,
            base.dy,
          ),
        p,
      );
    }
  }

  @override
  bool shouldRepaint(_LeafPainter old) =>
      old.stage != stage || old.color != color;
}

class _CalendarPanel extends StatelessWidget {
  const _CalendarPanel({
    required this.now,
    required this.counts,
    required this.streak,
  });
  final DateTime now;
  final Map<String, int> counts;
  final int streak;

  @override
  Widget build(BuildContext context) {
    final first = DateTime(now.year, now.month, 1);
    final days = DateTime(now.year, now.month + 1, 0).day;
    final lead = first.weekday - 1;
    int? lastStudied;
    for (var d = 1; d <= now.day; d++) {
      if ((counts[AppState.dayKeyOf(DateTime(now.year, now.month, d))] ?? 0) >
          0) {
        lastStudied = d;
      }
    }
    final cells = <Widget>[
      for (var i = 0; i < lead; i++) const SizedBox(),
      for (var d = 1; d <= days; d++)
        Builder(
          builder: (_) {
            final date = DateTime(now.year, now.month, d);
            final studied = (counts[AppState.dayKeyOf(date)] ?? 0) > 0;
            final isToday = d == now.day;
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 2, vertical: 3.5),
              decoration: BoxDecoration(
                color: studied
                    ? NauwooColors.accent
                    : NauwooColors.tint.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(3),
                border: isToday
                    ? Border.all(color: NauwooColors.accent, width: 1.5)
                    : null,
              ),
              alignment: Alignment.center,
              child: Text(
                '$d',
                style: TextStyle(
                  fontSize: Type.caption,
                  color: studied ? Colors.white : NauwooColors.ink,
                ),
              ),
            );
          },
        ),
    ];
    const small = TextStyle(fontSize: Type.caption, color: NauwooColors.muted);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: Text(
                '${_monthNames[now.month - 1]} ${now.year}',
                style: const TextStyle(
                  fontSize: Type.section,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            Eyebrow(_plural(streak, 'day')),
          ],
        ),
        const SizedBox(height: Space.md),
        Row(
          children: [
            for (final l in ['M', 'T', 'W', 'T', 'F', 'S', 'S'])
              Expanded(
                child: Center(child: Text(l, style: small)),
              ),
          ],
        ),
        const SizedBox(height: Space.xs),
        for (var w = 0; w < cells.length; w += 7)
          SizedBox(
            height: 29,
            child: Row(
              children: [
                for (var k = 0; k < 7; k++)
                  Expanded(
                    child: w + k < cells.length
                        ? cells[w + k]
                        : const SizedBox(),
                  ),
              ],
            ),
          ),
        const SizedBox(height: Space.sm),
        if (lastStudied != null) Text('$lastStudied · Studied', style: small),
        Text('${now.day} · Today, outlined', style: small),
      ],
    );
  }
}

class _WeekPanel extends StatelessWidget {
  const _WeekPanel({required this.days});
  final List<({DateTime day, int value})> days;

  @override
  Widget build(BuildContext context) {
    final total = days.fold<int>(0, (a, d) => a + d.value);
    final active = days.where((d) => d.value > 0).toList();
    final max = days.fold<int>(0, (m, d) => d.value > m ? d.value : m);
    final first = days.first.day, last = days.last.day;
    String short(DateTime d) => '${_shortMonths[d.month - 1]} ${d.day}';
    final range = first.month == last.month
        ? '${short(first)}–${last.day}'
        : '${short(first)}–${short(last)}';
    final summary = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow('This week / $range'),
        const SizedBox(height: Space.sm),
        Text(
          '${_plural(total, 'card')} reviewed',
          style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w400),
        ),
        const SizedBox(height: Space.xs),
        Text(
          '${active.length} of 7 days active'
          '${active.isEmpty ? '' : ' · ${short(active.last.day)}'}',
          style: const TextStyle(
            color: NauwooColors.muted,
            fontSize: Type.body,
          ),
        ),
      ],
    );
    final bars = SizedBox(
      height: 100,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Tooltip(
                message:
                    '${days[i].day.day}/${days[i].day.month}: '
                    '${days[i].value} cards',
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 7),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.end,
                    children: [
                      Text(
                        '${days[i].value}',
                        style: mono(color: NauwooColors.muted, size: 10),
                      ),
                      const SizedBox(height: 4),
                      Container(
                        key: ValueKey('week-bar-$i'),
                        height: max == 0 || days[i].value == 0
                            ? 2
                            : (days[i].value / max * 46).clamp(3.0, 46.0),
                        color: days[i].value == 0
                            ? NauwooColors.line
                            : NauwooColors.accent,
                      ),
                      const SizedBox(height: Space.sm),
                      Text(
                        '${_shortWeekdays[days[i].day.weekday - 1]} '
                        '${days[i].day.day}',
                        maxLines: 1,
                        style: mono(color: NauwooColors.muted, size: 10),
                      ),
                    ],
                  ),
                ),
              ),
            ),
        ],
      ),
    );
    return Panel(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.lg - 4,
        vertical: Space.md + 4,
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth >= 720
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  SizedBox(width: 260, child: summary),
                  const SizedBox(width: Space.lg),
                  Expanded(child: bars),
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  summary,
                  const SizedBox(height: Space.md),
                  bars,
                ],
              ),
      ),
    );
  }
}

class _Milestone extends StatelessWidget {
  const _Milestone(this.a);
  final _Achievement a;

  @override
  Widget build(BuildContext context) {
    const small = TextStyle(color: NauwooColors.muted, fontSize: Type.caption);
    return Container(
      padding: const EdgeInsets.all(Space.md + 2),
      decoration: BoxDecoration(
        color: a.done ? NauwooColors.tint : NauwooColors.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: a.done ? NauwooColors.accent : NauwooColors.line,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(a.icon, size: 20, color: NauwooColors.accentDeep),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      a.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontWeight: FontWeight.w500,
                        fontSize: Type.bodyLarge,
                      ),
                    ),
                  ),
                  if (a.done)
                    const Icon(
                      Icons.check_circle_outline,
                      size: 18,
                      color: NauwooColors.accentDeep,
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(
                a.desc,
                style: const TextStyle(
                  color: NauwooColors.muted,
                  fontSize: Type.body,
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          if (a.done)
            Row(
              children: [
                Expanded(
                  child: Text(
                    '+${a.xp} XP earned',
                    style: const TextStyle(
                      fontSize: Type.body - 1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const Eyebrow('Earned'),
              ],
            )
          else
            Column(
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(2),
                  child: LinearProgressIndicator(
                    value: a.fraction,
                    minHeight: 3,
                    color: NauwooColors.accent,
                    backgroundColor: NauwooColors.line,
                  ),
                ),
                const SizedBox(height: Space.sm),
                Row(
                  children: [
                    Expanded(child: Text('${a.have}/${a.goal}', style: small)),
                    Text('${(a.fraction * 100).round()}%', style: small),
                  ],
                ),
              ],
            ),
        ],
      ),
    );
  }
}
