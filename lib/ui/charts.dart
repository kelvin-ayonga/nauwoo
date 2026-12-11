import 'package:flutter/material.dart';

import '../core/tokens.dart';

import '../core/theme.dart';

const _weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];

/// A small bar chart: one bar per day, the last one highlighted as today.
class DayBars extends StatelessWidget {
  const DayBars({
    super.key,
    required this.days,
    required this.unit,
    this.color = NauwooColors.accent,
    this.height = 120,
  });
  final List<({DateTime day, int value})> days;
  final String unit;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final max = days.fold<int>(0, (m, d) => d.value > m ? d.value : m);
    return SizedBox(
      height: height + 30,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          for (var i = 0; i < days.length; i++)
            Expanded(
              child: Tooltip(
                message:
                    '${days[i].day.day}/${days[i].day.month}: ${days[i].value} $unit',
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    Container(
                      key: ValueKey('bar-$i'),
                      margin: const EdgeInsets.symmetric(horizontal: Space.xs),
                      height: max == 0
                          ? 3
                          : (days[i].value / max * height).clamp(3.0, height),
                      decoration: BoxDecoration(
                        color: days[i].value == 0
                            ? Colors.black.withValues(alpha: 0.08)
                            : (i == days.length - 1
                                  ? color
                                  : color.withValues(alpha: 0.55)),
                        borderRadius: BorderRadius.circular(Radii.xs),
                      ),
                    ),
                    const SizedBox(height: Space.sm),
                    Text(
                      _weekdays[days[i].day.weekday - 1],
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: i == days.length - 1
                            ? FontWeight.w600
                            : FontWeight.w400,
                        color: NauwooColors.muted,
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// One horizontal bar split into coloured segments, with a legend.
class SegmentedBar extends StatelessWidget {
  const SegmentedBar({super.key, required this.segments, this.rows = false});
  final List<({String label, int count, Color color})> segments;

  /// List each level on its own line, with its count on the right, instead
  /// of a wrapped legend.
  final bool rows;

  @override
  Widget build(BuildContext context) {
    final total = segments.fold<int>(0, (n, s) => n + s.count);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(Radii.sm),
          child: SizedBox(
            height: Space.compact,
            child: total == 0
                ? ColoredBox(
                    color: Colors.black.withValues(alpha: 0.08),
                    child: const SizedBox.expand(),
                  )
                : Row(
                    children: [
                      for (final s in segments)
                        if (s.count > 0)
                          Expanded(
                            flex: s.count,
                            child: ColoredBox(
                              color: s.color,
                              child: const SizedBox.expand(),
                            ),
                          ),
                    ],
                  ),
          ),
        ),
        const SizedBox(height: Space.compact),
        if (rows)
          for (var i = 0; i < segments.length; i++) ...[
            if (i > 0) Divider(height: 1, color: NauwooColors.line),
            Padding(
              padding: const EdgeInsets.symmetric(vertical: Space.compact),
              child: Row(
                children: [
                  CircleAvatar(radius: 5, backgroundColor: segments[i].color),
                  const SizedBox(width: Space.compact),
                  Expanded(child: Text(segments[i].label)),
                  Text(
                    '${segments[i].count}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w600,
                      fontSize: 16,
                    ),
                  ),
                ],
              ),
            ),
          ]
        else
          Wrap(
            spacing: 14,
            runSpacing: 6,
            children: [
              for (final s in segments)
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    CircleAvatar(radius: 4, backgroundColor: s.color),
                    const SizedBox(width: Space.sm),
                    Text(
                      '${s.count} ${s.label}',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ],
                ),
            ],
          ),
      ],
    );
  }
}
