import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/domain/scheduler.dart';
import 'package:nauwoo/domain/stats.dart';

Flashcard card() => Flashcard(id: '1', materialId: 'm', front: 'q', back: 'a');

Flashcard inReview(double days) => card()
  ..state = CardState.review
  ..intervalDays = days;

void main() {
  final now = DateTime(2026, 1, 1, 12);
  final s = AnkiScheduler();

  group('new cards', () {
    test('each rating schedules a distinct, growing interval', () {
      final waits = <Rating, Duration>{};
      for (final r in Rating.values) {
        final c = card();
        s.review(c, r, now);
        waits[r] = c.due.difference(now);
      }
      expect(waits[Rating.unfamiliar], const Duration(minutes: 10));
      expect(waits[Rating.learning], const Duration(days: 1));
      expect(waits[Rating.familiar], const Duration(days: 2));
      expect(waits[Rating.mastered], const Duration(days: 4));
    });

    test(
      'unfamiliar keeps the card in learning; the rest graduate to review',
      () {
        final a = card();
        s.review(a, Rating.unfamiliar, now);
        expect(a.state, CardState.learning);
        for (final r in [Rating.learning, Rating.familiar, Rating.mastered]) {
          final c = card();
          s.review(c, r, now);
          expect(c.state, CardState.review, reason: r.name);
        }
      },
    );
  });

  group('review cards (10 day interval)', () {
    test('learning grows slowly, familiar by ease, mastered fastest', () {
      final l = inReview(10), f = inReview(10), m = inReview(10);
      s.review(l, Rating.learning, now);
      s.review(f, Rating.familiar, now);
      s.review(m, Rating.mastered, now);
      expect(l.intervalDays, closeTo(12, 1e-9));
      expect(f.intervalDays, closeTo(25, 1e-9));
      expect(m.intervalDays, closeTo(32.5, 1e-9));
      expect(l.intervalDays, lessThan(f.intervalDays));
      expect(f.intervalDays, lessThan(m.intervalDays));
    });

    test('a tiny interval still grows by at least a day', () {
      final c = inReview(1);
      s.review(c, Rating.learning, now);
      expect(c.intervalDays, 2);
    });

    test('ease moves with the rating and stays within 1.3 .. 3.0', () {
      final l = inReview(5), f = inReview(5), m = inReview(5);
      s.review(l, Rating.learning, now);
      s.review(f, Rating.familiar, now);
      s.review(m, Rating.mastered, now);
      expect(l.ease, closeTo(2.35, 1e-9));
      expect(f.ease, 2.5);
      expect(m.ease, closeTo(2.65, 1e-9));

      final low = card()..ease = 1.35;
      s.review(low, Rating.unfamiliar, now);
      s.review(low, Rating.unfamiliar, now);
      expect(low.ease, 1.3);
      final high = card()..ease = 2.95;
      s.review(high, Rating.mastered, now);
      s.review(high, Rating.mastered, now);
      expect(high.ease, 3.0);
    });

    test('unfamiliar lapses a review card and returns it in 10 minutes', () {
      final c = inReview(10);
      s.review(c, Rating.unfamiliar, now);
      expect(c.lapses, 1);
      expect(c.ease, closeTo(2.3, 1e-9));
      expect(c.state, CardState.learning);
      expect(c.due, now.add(const Duration(minutes: 10)));
    });
  });

  group('bookkeeping', () {
    test('reps count every answer; misses and lapses only the right ones', () {
      final c = card();
      s.review(c, Rating.unfamiliar, now); // new card: a miss, not a lapse
      expect([c.reps, c.misses, c.lapses], [1, 1, 0]);
      s.review(c, Rating.familiar, now);
      expect([c.reps, c.misses, c.lapses], [2, 1, 0]);
      s.review(c, Rating.unfamiliar, now); // now in review: miss and lapse
      expect([c.reps, c.misses, c.lapses], [3, 2, 1]);
      final r = inReview(5);
      s.review(r, Rating.unfamiliar, now);
      expect([r.reps, r.misses, r.lapses], [1, 1, 1]);
    });
  });

  group('previews', () {
    test('labels for a new card', () {
      expect(s.preview(card(), Rating.unfamiliar, now), '10m');
      expect(s.preview(card(), Rating.learning, now), '1d');
      expect(s.preview(card(), Rating.familiar, now), '2d');
      expect(s.preview(card(), Rating.mastered, now), '4d');
    });

    test('previews never change the card', () {
      final c = inReview(10);
      for (final r in Rating.values) {
        s.preview(c, r, now);
      }
      expect([c.reps, c.intervalDays, c.ease], [0, 10, 2.5]);
    });

    test('long intervals read as months and years', () {
      expect(s.preview(inReview(100), Rating.familiar, now), '8mo');
      // Capped at the default maximum interval of 365 days.
      expect(s.preview(inReview(400), Rating.familiar, now), '1.0y');
    });
  });

  group('card levels', () {
    test('derive from state and interval', () {
      expect(card().level, CardLevel.unfamiliar);
      expect((card()..state = CardState.learning).level, CardLevel.unfamiliar);
      expect(inReview(1).level, CardLevel.learning);
      expect(inReview(2).level, CardLevel.familiar);
      expect(inReview(6.9).level, CardLevel.familiar);
      expect(inReview(7).level, CardLevel.mastered);
      expect(inReview(7).mastered, isTrue);
      expect(inReview(6).mastered, isFalse);
    });

    test('a missed card drops back to unfamiliar', () {
      final c = inReview(30);
      expect(c.level, CardLevel.mastered);
      s.review(c, Rating.unfamiliar, now);
      expect(c.level, CardLevel.unfamiliar);
    });
  });

  group('deck stats', () {
    test('an empty deck is zero everywhere and not started', () {
      final st = DeckStats.of(const []);
      expect(
        [st.total, st.reviewed, st.masteryPercent, st.mastered],
        [0, 0, 0, 0],
      );
      expect(st.masteryLabel, 'Not started');
      expect(st.retentionPercent, isNull);
    });

    test('counts levels, mastery, reviewed and retention', () {
      final cards = [
        card(), // unfamiliar, never reviewed
        inReview(1)..reps = 2, // learning
        inReview(3)..reps = 2, // familiar
        inReview(30)..reps = 4, // mastered
      ];
      cards[1].misses = 1;
      final st = DeckStats.of(cards);
      expect([for (final l in CardLevel.values) st.count(l)], [1, 1, 1, 1]);
      expect(st.reviewed, 3);
      // (0 + 1/3 + 2/3 + 1) / 4 = 0.5
      expect(st.mastery, closeTo(0.5, 1e-9));
      expect(st.masteryPercent, 50);
      expect(st.masteryLabel, 'Familiar');
      // 8 answers, 1 miss.
      expect(st.retentionPercent, 88);
    });

    test('labels follow mastery', () {
      Flashcard rev(double d) => inReview(d)..reps = 1;
      expect(DeckStats.of([rev(1)]).masteryLabel, 'Learning'); // 33%
      expect(DeckStats.of([rev(3)]).masteryLabel, 'Familiar'); // 67%
      expect(DeckStats.of([rev(30)]).masteryLabel, 'Mastered');
    });

    test('retention is clamped when misses exceed reps', () {
      final c = card()
        ..reps = 1
        ..misses = 5;
      expect(DeckStats.of([c]).retentionPercent, 0);
    });
  });

  group('deck settings', () {
    test(
      'learning and relearning steps set how soon a missed card returns',
      () {
        final cfg = StudySettings(learningMinutes: 3, relearnMinutes: 20);
        final fresh = card();
        s.review(fresh, Rating.unfamiliar, now, settings: cfg);
        expect(fresh.due.difference(now), const Duration(minutes: 3));
        final lapsed = inReview(10);
        s.review(lapsed, Rating.unfamiliar, now, settings: cfg);
        expect(lapsed.due.difference(now), const Duration(minutes: 20));
      },
    );

    test('hard multiplier and easy bonus change growth', () {
      final cfg = StudySettings(hardMultiplier: 1.5, easyBonus: 2.0);
      final hard = inReview(10);
      s.review(hard, Rating.learning, now, settings: cfg);
      expect(hard.intervalDays, closeTo(15, 0.01));
      final easy = inReview(10)..ease = 2.0;
      s.review(easy, Rating.mastered, now, settings: cfg);
      expect(easy.intervalDays, closeTo(40, 0.01));
    });

    test('higher desired retention means shorter intervals', () {
      final low = inReview(10), high = inReview(10);
      s.review(
        low,
        Rating.familiar,
        now,
        settings: StudySettings(desiredRetention: 0.8),
      );
      s.review(
        high,
        Rating.familiar,
        now,
        settings: StudySettings(desiredRetention: 0.95),
      );
      expect(high.intervalDays, lessThan(low.intervalDays));
    });

    test('nothing is scheduled past the maximum interval', () {
      final c = inReview(100);
      s.review(
        c,
        Rating.mastered,
        now,
        settings: StudySettings(maxIntervalDays: 120),
      );
      expect(c.intervalDays, 120);
    });

    test('exam mode keeps the last review before the exam date', () {
      final cfg = StudySettings(target: ScheduleTarget.exam);
      final exam = now.add(const Duration(days: 5));
      final c = inReview(30);
      s.review(c, Rating.familiar, now, settings: cfg, examDate: exam);
      expect(c.due.isAfter(exam.subtract(const Duration(days: 1))), isFalse);
      expect(
        s.preview(
          inReview(30),
          Rating.familiar,
          now,
          settings: cfg,
          examDate: exam,
        ),
        '4d',
      );
      // Continuous mode ignores the exam date.
      final free = inReview(30);
      s.review(free, Rating.familiar, now, examDate: exam);
      expect(free.due.isAfter(exam), isTrue);
    });
  });
}
