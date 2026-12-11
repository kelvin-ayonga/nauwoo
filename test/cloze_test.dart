import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/domain/cloze.dart';
import 'package:nauwoo/domain/inline_syntax.dart';

void main() {
  const t =
      'The {{c1::heart}} pumps {{c2::blood::fluid}} through {{c1::vessels}}.';

  test('numbers are distinct and ordered; next number follows highest', () {
    expect(clozeNumbers(t), [1, 2]);
    expect(nextClozeNumber(t), 3);
    expect(nextClozeNumber('plain'), 1);
  });

  test('front hides only the tested number and uses hints', () {
    expect(clozeFront(t, 1), 'The […] pumps blood through […].');
    expect(clozeFront(t, 2), 'The heart pumps [fluid] through vessels.');
    expect(clozeBack(t, 1), 'heart, vessels');
    expect(clozeBack(t, 2), 'blood');
  });

  test('wrapCloze wraps the selection and ignores empty selections', () {
    final r = wrapCloze('Paris is in France', 0, 5, 1)!;
    expect(r.text, '{{c1::Paris}} is in France');
    expect(r.cursor, 13);
    expect(wrapCloze('abc', 1, 1, 1), isNull);
    expect(wrapCloze('abc', 2, 9, 1), isNull);
    // Reversed selection (dragged right-to-left) still works.
    expect(wrapCloze('abc def', 7, 4, 2)!.text, 'abc {{c2::def}}');
  });

  test('malformed markers are left as plain text', () {
    expect(clozeNumbers('A {{c1:: unclosed'), isEmpty);
    expect(hasCloze('no gaps :: here'), isFalse);
  });

  test('inline syntax splits cards from prose', () {
    final r = parseInlineCards('''
Capital of France :: Paris
The {{c1::liver}} filters blood.
Plain sentence about the body.
 :: no front
''');
    expect(r.cards.length, 2);
    expect(r.cards[0].front, 'Capital of France');
    expect(r.cards[0].back, 'Paris');
    expect(r.cards[1].clozeText, 'The {{c1::liver}} filters blood.');
    expect(r.remainder, contains('Plain sentence'));
    expect(r.remainder, contains('no front'));
    expect(r.remainder, isNot(contains('Paris')));
  });
}
