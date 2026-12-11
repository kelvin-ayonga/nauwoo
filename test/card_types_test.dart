import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';

AppState newState([Store? store]) => AppState(
  store: store ?? MemoryStore(),
  ai: MockAiService(delay: Duration.zero),
  clock: () => DateTime(2026, 5, 1, 9),
);

void main() {
  test(
    'inline syntax in a note creates basic and cloze cards immediately',
    () async {
      final s = newState();
      await s.init();
      final m = await s.addTextNote('Bio', '''
Capital of France :: Paris
The {{c1::heart}} pumps {{c2::blood}}.
''');
      // No AI wait needed: syntax cards exist as soon as the note is saved.
      final cards = s.cardsFor(m.id);
      expect(cards.where((c) => c.type == CardType.basic).length, 1);
      expect(cards.where((c) => c.type == CardType.cloze).length, 2);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(m.status, MaterialStatus.ready);
      expect(s.cardsFor(m.id).length, 3, reason: 'no prose left for the AI');
    },
  );

  test(
    'cloze cards: one per number, edits keep progress of surviving numbers',
    () async {
      final s = newState();
      await s.init();
      final m = await s.addTextNote('x', 'placeholder');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      final n = await s.addClozeCards(
        m.id,
        'The {{c1::heart}} pumps {{c2::blood}}.',
      );
      expect(n, 2);
      final c1 = s.cards.firstWhere((c) => c.clozeNum == 1);
      expect(c1.front, 'The […] pumps blood.');
      expect(c1.back, 'heart');
      await s.rate(c1, Rating.mastered);

      // Drop c2, add c3, keep c1.
      final ok = await s.updateClozeGroup(
        c1,
        'The {{c1::heart}} pumps blood to {{c3::organs}}.',
      );
      expect(ok, isTrue);
      final group = s.groupOf(c1);
      expect(group.map((c) => c.clozeNum).toSet(), {1, 3});
      expect(identical(group.firstWhere((c) => c.clozeNum == 1), c1), isTrue);
      expect(c1.state, CardState.review, reason: 'progress kept');
      expect(c1.front, 'The […] pumps blood to organs.');

      expect(await s.updateClozeGroup(c1, 'no gaps left'), isFalse);
      expect(await s.addClozeCards(m.id, 'no gaps'), 0);
    },
  );

  test(
    'image occlusion: card per mask, edits keep progress, delete removes media',
    () async {
      final store = MemoryStore();
      final s = newState(store);
      await s.init();
      final m = await s.addTextNote('Anatomy', 'placeholder');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      const a = OcclusionMask(0.1, 0.1, 0.3, 0.2);
      const b = OcclusionMask(0.5, 0.5, 0.8, 0.7);

      expect(
        await s.addImageOcclusion(m.id, '/tmp/heart.png', 1.5, const []),
        0,
      );
      expect(await s.addImageOcclusion(m.id, '/tmp/heart.png', 1.5, [a, b]), 2);
      final first = s.cards.firstWhere((c) => c.maskIndex == 0);
      expect(first.type, CardType.imageOcclusion);
      expect(first.masks, [a, b]);
      expect(first.imageAspect, 1.5);
      await s.rate(first, Rating.mastered);

      const c = OcclusionMask(0.0, 0.8, 0.2, 1.0);
      expect(await s.updateOcclusionMasks(first, [a, b, c]), isTrue);
      expect(s.groupOf(first).length, 3);
      expect(first.masks.length, 3);
      expect(first.state, CardState.review, reason: 'progress kept');

      expect(await s.updateOcclusionMasks(first, [a]), isTrue);
      expect(s.groupOf(first).length, 1);
      expect(await s.updateOcclusionMasks(first, const []), isFalse);

      final name = first.imageName!;
      expect(store.mediaPath(name), '/tmp/heart.png');
      expect(await s.deleteCard(first), 1);
      expect(
        store.mediaPath(name),
        name,
        reason: 'media removed with last card',
      );
    },
  );

  test(
    'mask questions and answers drive card text, with numbered fallbacks',
    () async {
      final s = newState();
      await s.init();
      final m = await s.addTextNote('x', 'placeholder');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.addImageOcclusion(m.id, '/tmp/a.png', 1.0, const [
        OcclusionMask(
          0,
          0,
          0.5,
          0.5,
          question: '  Which part pumps blood?  ',
          answer: 'Heart',
        ),
        OcclusionMask(0.5, 0.5, 1, 1),
        OcclusionMask(0.2, 0.6, 0.4, 0.9, answer: 'only answer'),
      ]);
      final byIndex = {
        for (final c in s.cards.where((c) => c.maskIndex != null))
          c.maskIndex!: c,
      };
      expect(byIndex[0]!.front, 'Which part pumps blood?');
      expect(byIndex[0]!.back, 'Heart');
      expect(byIndex[1]!.front, 'What is hidden here? (2 of 3)');
      expect(byIndex[1]!.back, 'Hidden area 2');
      expect(byIndex[2]!.front, 'What is hidden here? (3 of 3)');
      expect(byIndex[2]!.back, 'only answer');

      // Editing a question rewrites that card's text and keeps the others.
      final edited = [...byIndex[1]!.masks];
      edited[1] = edited[1].copyWith(question: 'Which half is this?');
      await s.updateOcclusionMasks(byIndex[1]!, edited);
      expect(byIndex[1]!.front, 'Which half is this?');
      expect(byIndex[0]!.front, 'Which part pumps blood?');
      expect(byIndex[0]!.masks[1].question, 'Which half is this?');
    },
  );

  test('OcclusionMask json keeps questions and still reads the old 4-number format', () {
    const q = OcclusionMask(0.1, 0.2, 0.3, 0.4, question: 'Q?', answer: 'A');
    expect(q.toJson(), [0.1, 0.2, 0.3, 0.4, 'Q?', 'A']);
    expect(OcclusionMask.fromJson(q.toJson()), q);

    const plain = OcclusionMask(0.1, 0.2, 0.3, 0.4);
    expect(plain.toJson(), [0.1, 0.2, 0.3, 0.4], reason: 'compact when unset');
    final legacy = OcclusionMask.fromJson([0.1, 0.2, 0.3, 0.4]);
    expect(legacy.question, '');
    expect(legacy.answer, '');
    expect(legacy, plain);
    expect(q.copyWith(question: 'New').answer, 'A');
    expect(q == q.copyWith(question: 'Other'), isFalse);
  });

  test('deleting a basic card removes only that card', () async {
    final s = newState();
    await s.init();
    final m = await s.addTextNote('x', 'placeholder');
    await Future<void>.delayed(const Duration(milliseconds: 20));
    await s.addCard(m.id, 'q1', 'a1');
    await s.addCard(m.id, 'q2', 'a2');
    final victim = s.cards.firstWhere((c) => c.front == 'q1');
    expect(await s.deleteCard(victim), 1);
    expect(s.cards.map((c) => c.front), contains('q2'));
    expect(s.cards.map((c) => c.front), isNot(contains('q1')));
  });

  test(
    'FileStore persists every card field, including lastReviewed and media',
    () async {
      final dir = await Directory.systemTemp.createTemp('nauwoo_test');
      addTearDown(() => dir.delete(recursive: true));
      final file = File('${dir.path}/data.json');
      final store = FileStore(file);
      final s = newState(store);
      await s.init();
      final m = await s.addTextNote('x', 'placeholder');
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final img = File('${dir.path}/pic.png')..writeAsBytesSync([1, 2, 3]);
      await s.addImageOcclusion(m.id, img.path, 2.0, const [
        OcclusionMask(0.1, 0.2, 0.3, 0.4, question: 'Q?', answer: 'A'),
      ]);
      await s.addClozeCards(m.id, 'A {{c1::b::hint}} c');
      final cloze = s.cards.firstWhere((c) => c.type == CardType.cloze);
      await s.rate(cloze, Rating.mastered);

      final s2 = newState(FileStore(file));
      await s2.init();
      final back = s2.cards.firstWhere((c) => c.type == CardType.cloze);
      expect(back.clozeText, 'A {{c1::b::hint}} c');
      expect(back.clozeNum, 1);
      expect(back.groupId, cloze.groupId);
      expect(back.lastReviewed, DateTime(2026, 5, 1, 9));
      expect(s2.lastStudied(m.id), DateTime(2026, 5, 1, 9));

      final occ = s2.cards.firstWhere((c) => c.type == CardType.imageOcclusion);
      expect(
        occ.masks.single,
        const OcclusionMask(0.1, 0.2, 0.3, 0.4, question: 'Q?', answer: 'A'),
      );
      expect(occ.imageAspect, 2.0);
      expect(File(s2.mediaPath(occ.imageName!)).readAsBytesSync(), [1, 2, 3]);

      await s2.deleteCard(occ);
      expect(File(s2.mediaPath(occ.imageName!)).existsSync(), isFalse);
    },
  );
}
