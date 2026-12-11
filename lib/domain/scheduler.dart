import 'dart:math' as math;

import 'models.dart';

/// Pluggable scheduling algorithm. The default is Anki-style (SM-2 family);
/// FSRS can be added later behind this same interface.
abstract class Scheduler {
  /// Applies [rating] to [card] in place. [settings] tune the deck's
  /// intervals; with an [examDate], no card is scheduled past it.
  void review(
    Flashcard card,
    Rating rating,
    DateTime now, {
    StudySettings? settings,
    DateTime? examDate,
  });

  /// Human label for the next interval if [rating] were chosen, e.g. "10m", "3d".
  String preview(
    Flashcard card,
    Rating rating,
    DateTime now, {
    StudySettings? settings,
    DateTime? examDate,
  });
}

class AnkiScheduler implements Scheduler {
  static const _minEase = 1.3;

  @override
  void review(
    Flashcard card,
    Rating rating,
    DateTime now, {
    StudySettings? settings,
    DateTime? examDate,
  }) {
    final next = _next(card, rating, settings ?? StudySettings());
    final missed = rating == Rating.unfamiliar;
    final lapsed = missed && card.state == CardState.review;
    card
      ..state = next.state
      ..ease = next.ease
      ..intervalDays = next.intervalDays
      ..reps = card.reps + 1
      ..lapses = card.lapses + (lapsed ? 1 : 0)
      ..misses = card.misses + (missed ? 1 : 0)
      ..due = now.add(_capped(next.wait, now, settings, examDate));
  }

  @override
  String preview(
    Flashcard card,
    Rating rating,
    DateTime now, {
    StudySettings? settings,
    DateTime? examDate,
  }) {
    final s = settings ?? StudySettings();
    return _label(_capped(_next(card, rating, s).wait, now, s, examDate));
  }

  /// With an exam date, the last review lands the day before it.
  Duration _capped(
    Duration wait,
    DateTime now,
    StudySettings? settings,
    DateTime? examDate,
  ) {
    if (settings?.target != ScheduleTarget.exam || examDate == null) {
      return wait;
    }
    final latest = examDate.subtract(const Duration(days: 1));
    if (!now.add(wait).isAfter(latest)) return wait;
    final room = latest.difference(now);
    // Past the exam (or the day before): keep the short learning steps.
    return room.isNegative || room < const Duration(hours: 1)
        ? (wait > const Duration(hours: 1) ? const Duration(hours: 1) : wait)
        : room;
  }

  _Result _next(Flashcard c, Rating r, StudySettings s) {
    final inReview = c.state == CardState.review;
    // Wanting to remember more means coming back sooner, and the reverse.
    final spacing =
        math.log(s.desiredRetention.clamp(0.7, 0.99)) / math.log(0.9);
    final scale = spacing;
    double grow(double days) => days.clamp(1.0, s.maxIntervalDays.toDouble());
    switch (r) {
      case Rating.unfamiliar:
        return _Result(
          CardState.learning,
          (c.ease - 0.2).clamp(_minEase, 3.0),
          0,
          Duration(minutes: inReview ? s.relearnMinutes : s.learningMinutes),
        );
      case Rating.learning:
        final days = grow(
          inReview
              ? _atLeastOneMore(
                  c.intervalDays,
                  c.intervalDays * s.hardMultiplier * scale,
                )
              : 1.0,
        );
        return _Result(
          CardState.review,
          (c.ease - 0.15).clamp(_minEase, 3.0),
          days,
          _days(days),
        );
      case Rating.familiar:
        final days = grow(
          inReview
              ? _atLeastOneMore(c.intervalDays, c.intervalDays * c.ease * scale)
              : 2.0,
        );
        return _Result(CardState.review, c.ease, days, _days(days));
      case Rating.mastered:
        final days = grow(
          inReview
              ? _atLeastOneMore(
                  c.intervalDays,
                  c.intervalDays * c.ease * s.easyBonus * scale,
                )
              : 4.0,
        );
        return _Result(
          CardState.review,
          (c.ease + 0.15).clamp(_minEase, 3.0),
          days,
          _days(days),
        );
    }
  }

  double _atLeastOneMore(double current, double candidate) =>
      candidate < current + 1 ? current + 1 : candidate;

  Duration _days(double d) => Duration(minutes: (d * 24 * 60).round());

  String _label(Duration d) {
    if (d.inMinutes < 60) return '${d.inMinutes}m';
    if (d.inHours < 24) return '${d.inHours}h';
    final days = d.inHours / 24;
    if (days < 30) return '${days.round()}d';
    if (days < 365) {
      return '${(days / 30).toStringAsFixed(days < 90 ? 1 : 0)}mo';
    }
    return '${(days / 365).toStringAsFixed(1)}y';
  }
}

class _Result {
  _Result(this.state, this.ease, this.intervalDays, this.wait);
  final CardState state;
  final double ease;
  final double intervalDays;
  final Duration wait;
}
