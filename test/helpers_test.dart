import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/domain/export.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/domain/stats.dart';
import 'package:nauwoo/services/speech.dart';
import 'package:nauwoo/ui/common.dart';
import 'package:nauwoo/ui/markdown_lite.dart';

Flashcard basic(String q, String a) =>
    Flashcard(id: q, materialId: 'm', front: q, back: a);

void main() {
  group('Anki export (tab separated)', () {
    test('basic cards become front<TAB>back, one per line', () {
      final r = exportCardsAsTsv([
        basic('Capital of France?', 'Paris'),
        basic('2+2?', '4'),
      ]);
      expect(r.count, 2);
      expect(r.text, 'Capital of France?\tParis\n2+2?\t4');
    });

    test(
      'tabs and newlines inside a card are flattened so rows stay intact',
      () {
        final r = exportCardsAsTsv([basic('Line one\nLine two', 'a\tb')]);
        expect(r.text, 'Line one Line two\ta b');
        expect(r.text.split('\n').length, 1);
        expect(r.text.split('\t').length, 2);
      },
    );

    test('cloze cards from one text are exported once, with their markers', () {
      Flashcard cloze(int n) => Flashcard(
        id: 'c$n',
        materialId: 'm',
        front: 'x',
        back: 'y',
        type: CardType.cloze,
        groupId: 'g',
        clozeText: 'The {{c1::heart}} pumps {{c2::blood}}.',
        clozeNum: n,
      );
      final r = exportCardsAsTsv([cloze(1), cloze(2)]);
      expect(r.count, 1);
      expect(r.text, 'The {{c1::heart}} pumps {{c2::blood}}.\t');
    });

    test('old cloze cards without markers export as plain front/back', () {
      final r = exportCardsAsTsv([
        Flashcard(
          id: 'o',
          materialId: 'm',
          front: 'The […] pumps.',
          back: 'heart',
          type: CardType.cloze,
        ),
      ]);
      expect(r.text, 'The […] pumps.\theart');
    });

    test('image cards are skipped and nothing exports as an empty string', () {
      final r = exportCardsAsTsv([
        Flashcard(
          id: 'i',
          materialId: 'm',
          front: 'f',
          back: 'b',
          type: CardType.imageOcclusion,
        ),
      ]);
      expect(r.count, 0);
      expect(r.text, '');
      expect(exportCardsAsTsv(const []).count, 0);
    });
  });

  group('history helpers', () {
    test('lastDays lists days oldest first and fills gaps with zero', () {
      final days = lastDays(
        {'2026-05-01': 4, '2026-04-29': 2},
        DateTime(2026, 5, 1, 15),
        4,
      );
      expect(days.map((d) => d.day), [
        DateTime(2026, 4, 28),
        DateTime(2026, 4, 29),
        DateTime(2026, 4, 30),
        DateTime(2026, 5, 1),
      ]);
      expect(days.map((d) => d.value), [0, 2, 0, 4]);
    });

    test('lastDays crosses month and year boundaries', () {
      final days = lastDays({'2025-12-31': 7}, DateTime(2026, 1, 2), 3);
      expect(days.map((d) => d.value), [7, 0, 0]);
      expect(days.first.day, DateTime(2025, 12, 31));
    });

    test('formatMinutes', () {
      expect([0, 5, 59, 60, 61, 125, 600].map(formatMinutes), [
        '0m',
        '5m',
        '59m',
        '1h',
        '1h 1m',
        '2h 5m',
        '10h',
      ]);
    });

    test('timeAgo', () {
      final now = DateTime(2026, 5, 10, 12);
      expect(
        timeAgo(now.subtract(const Duration(seconds: 20)), now),
        'just now',
      );
      expect(timeAgo(now.subtract(const Duration(minutes: 5)), now), '5m ago');
      expect(timeAgo(now.subtract(const Duration(hours: 3)), now), '3h ago');
      expect(timeAgo(now.subtract(const Duration(days: 52)), now), '52d ago');
    });

    test('shortDate', () {
      expect(shortDate(DateTime(2026, 9, 3)), 'Sep 3');
      expect(shortDate(DateTime(2026, 9, 3), year: true), 'Sep 3, 2026');
    });
  });

  group('notes markdown', () {
    test('headings, bullets, numbered items, paragraphs and gaps', () {
      final b = parseMarkdownLite(
        '## Core\nIntro line\n\n- one\n* two\n1. first\n### Sub',
      );
      expect(b.map((x) => x.kind), [
        MdKind.heading,
        MdKind.paragraph,
        MdKind.gap,
        MdKind.bullet,
        MdKind.bullet,
        MdKind.numbered,
        MdKind.subheading,
      ]);
      expect(b[0].text, 'Core');
      expect(b[5].number, 1);
      expect(b[5].text, 'first');
    });

    test('repeated blank lines collapse and trailing ones vanish', () {
      final b = parseMarkdownLite('a\n\n\n\nb\n\n\n');
      expect(b.map((x) => x.kind), [
        MdKind.paragraph,
        MdKind.gap,
        MdKind.paragraph,
      ]);
      expect(parseMarkdownLite(''), isEmpty);
    });

    test('bold segments are picked out; unmatched markers stay literal', () {
      const base = TextStyle();
      final spans = boldSpans(
        'Revenue: **all money** made',
        base,
      ).cast<TextSpan>();
      expect(spans.map((s) => s.text), ['Revenue: ', 'all money', ' made']);
      expect(spans[1].style!.fontWeight, FontWeight.w600);
      expect(
        boldSpans('a ** b', base).map((s) => (s as TextSpan).text).join(),
        'a ** b',
      );
    });
  });

  group('speech timing', () {
    test('spoken length scales with word count', () {
      expect(spokenDuration(''), Duration.zero);
      expect(spokenDuration('one'), const Duration(milliseconds: 385));
      expect(
        spokenDuration('one two three four five six seven eight nine ten'),
        const Duration(milliseconds: 3846),
      );
    });

    test(
      'silent speech finishes after the line would have been said',
      () async {
        final speech = SilentSpeech(speedUp: 1000);
        final sw = Stopwatch()..start();
        await speech.speak(
          'a few words here for the test run',
          speaker: 'Jill',
        );
        expect(sw.elapsed, lessThan(const Duration(seconds: 1)));
        speech.dispose();
      },
    );

    test('stop ends a line early; a new line replaces the old one', () async {
      final speech = SilentSpeech();
      final long = speech.speak('word ' * 200, speaker: 'Jack');
      await speech.stop();
      await long.timeout(const Duration(seconds: 1)); // completes at once
      final first = speech.speak('word ' * 200, speaker: 'Jack');
      final second = speech.speak('short line', speaker: 'Jill');
      await first.timeout(const Duration(seconds: 1)); // superseded, so it ends
      await speech.stop();
      await second;
      speech.dispose();
    });
  });
}
