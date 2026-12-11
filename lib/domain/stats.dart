import 'models.dart';

/// Progress figures for a set of cards (usually one deck).
class DeckStats {
  DeckStats._(this.total, this.levels, this.reviewed, this.reps, this.misses);

  factory DeckStats.of(Iterable<Flashcard> cards) {
    final levels = {for (final l in CardLevel.values) l: 0};
    var total = 0, reviewed = 0, reps = 0, misses = 0;
    for (final c in cards) {
      total++;
      levels[c.level] = levels[c.level]! + 1;
      if (c.reps > 0) reviewed++;
      reps += c.reps;
      misses += c.misses;
    }
    return DeckStats._(total, levels, reviewed, reps, misses);
  }

  final int total;
  final Map<CardLevel, int> levels;

  /// Cards answered at least once.
  final int reviewed;
  final int reps;
  final int misses;

  int count(CardLevel l) => levels[l]!;
  int get mastered => count(CardLevel.mastered);

  /// 0..1, weighting cards by how well they are known.
  double get mastery {
    if (total == 0) return 0;
    var sum = 0.0;
    for (final l in CardLevel.values) {
      sum += l.weight * count(l);
    }
    return sum / total;
  }

  int get masteryPercent => (mastery * 100).round();

  String get masteryLabel {
    if (reviewed == 0) return 'Not started';
    if (mastery < 0.34) return 'Learning';
    if (mastery < 0.67) return 'Familiar';
    return 'Mastered';
  }

  /// Share of answers that were not "Unfamiliar"; null before any review.
  int? get retentionPercent =>
      reps == 0 ? null : ((1 - misses / reps).clamp(0.0, 1.0) * 100).round();
}

/// The last [days] days ending [today] (inclusive), oldest first, with the
/// value recorded for each in [perDay] (keyed yyyy-MM-dd; missing = 0).
List<({DateTime day, int value})> lastDays(
  Map<String, int> perDay,
  DateTime today,
  int days,
) {
  String key(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  final end = DateTime(today.year, today.month, today.day);
  return [
    for (var i = days - 1; i >= 0; i--)
      (
        day: DateTime(end.year, end.month, end.day - i),
        value: perDay[key(DateTime(end.year, end.month, end.day - i))] ?? 0,
      ),
  ];
}

/// "1h 25m", "40m", "0m".
String formatMinutes(int minutes) {
  if (minutes < 60) return '${minutes}m';
  final h = minutes ~/ 60, m = minutes % 60;
  return m == 0 ? '${h}h' : '${h}h ${m}m';
}
