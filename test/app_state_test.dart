import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';

void main() {
  test(
    'text note generates cards, reviews update due queue and streak',
    () async {
      var t = DateTime(2026, 3, 1, 9);
      final store = MemoryStore();
      final s = AppState(
        store: store,
        ai: MockAiService(delay: Duration.zero),
        clock: () => t,
      );
      await s.init();
      final m = await s.addTextNote(
        'Biology',
        'The mitochondria produces energy for the cell. Ribosomes assemble proteins from amino acids.',
      );
      await Future<void>.delayed(const Duration(milliseconds: 50));
      expect(m.status, MaterialStatus.ready);
      expect(s.cards.length, 2);
      expect(s.dueCards().length, 2);

      await s.rate(s.dueCards().first, Rating.mastered);
      expect(s.dueCards().length, 1);
      expect(s.streak, 1);

      // Persistence round-trip.
      final s2 = AppState(
        store: store,
        ai: MockAiService(delay: Duration.zero),
        clock: () => t,
      );
      await s2.init();
      expect(s2.cards.length, 2);
      expect(s2.streak, 1);
      expect(s2.lastStudied(m.id), DateTime(2026, 3, 1, 9));
      expect(s2.lastStudied('none'), isNull);

      t = t.add(const Duration(days: 5));
      expect(s.dueCards().length, 2);
    },
  );
}
