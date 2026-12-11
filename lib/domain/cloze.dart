/// Anki-style cloze deletions: `{{c1::answer}}` or `{{c1::answer::hint}}`.
/// Gaps that share a number are hidden together; each distinct number
/// becomes its own card.
sealed class ClozeSegment {
  const ClozeSegment();
}

class ClozeText extends ClozeSegment {
  const ClozeText(this.text);
  final String text;
}

class ClozeGap extends ClozeSegment {
  const ClozeGap(this.num, this.answer, this.hint);
  final int num;
  final String answer;
  final String? hint;
}

final _gap = RegExp(r'\{\{c(\d+)::(.+?)(?:::(.+?))?\}\}', dotAll: true);

/// Matches the hint-less and hinted forms, e.g. to detect cloze syntax in a line.
bool hasCloze(String text) => _gap.hasMatch(text);

List<ClozeSegment> parseCloze(String text) {
  final out = <ClozeSegment>[];
  var last = 0;
  for (final m in _gap.allMatches(text)) {
    if (m.start > last) out.add(ClozeText(text.substring(last, m.start)));
    out.add(ClozeGap(int.parse(m.group(1)!), m.group(2)!, m.group(3)));
    last = m.end;
  }
  if (last < text.length) out.add(ClozeText(text.substring(last)));
  return out;
}

/// Distinct cloze numbers in ascending order.
List<int> clozeNumbers(String text) =>
    (parseCloze(text).whereType<ClozeGap>().map((g) => g.num).toSet().toList()
      ..sort());

/// Next unused number: 1 for no gaps, otherwise highest + 1.
int nextClozeNumber(String text) {
  final nums = clozeNumbers(text);
  return nums.isEmpty ? 1 : nums.last + 1;
}

/// Plain text for the question side of card [num]: its gaps become `[…]`
/// (or `[hint]`), every other gap shows its answer.
String clozeFront(String text, int num) {
  final b = StringBuffer();
  for (final seg in parseCloze(text)) {
    if (seg is ClozeText) {
      b.write(seg.text);
    } else if (seg is ClozeGap) {
      b.write(seg.num == num ? '[${seg.hint ?? '…'}]' : seg.answer);
    }
  }
  return b.toString();
}

/// Answers hidden by card [num], joined with ", ".
String clozeBack(String text, int num) =>
    parseCloze(text)
        .whereType<ClozeGap>()
        .where((g) => g.num == num)
        .map((g) => g.answer)
        .join(', ');

/// Wraps the characters between [start] and [end] in a cloze gap numbered
/// [num]. Returns null if nothing is selected.
({String text, int cursor})? wrapCloze(
  String text,
  int start,
  int end,
  int num,
) {
  final lo = start < end ? start : end;
  final hi = start < end ? end : start;
  if (lo < 0 || hi > text.length || lo == hi) return null;
  final wrapped = '{{c$num::${text.substring(lo, hi)}}}';
  return (
    text: text.replaceRange(lo, hi, wrapped),
    cursor: lo + wrapped.length,
  );
}
