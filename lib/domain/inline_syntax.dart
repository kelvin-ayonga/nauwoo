import 'cloze.dart';

/// A card typed directly inside a note using quick syntax.
class InlineCard {
  const InlineCard.basic(this.front, this.back) : clozeText = null;
  const InlineCard.cloze(String text) : clozeText = text, front = '', back = '';

  final String front;
  final String back;
  final String? clozeText;
  bool get isCloze => clozeText != null;
}

class InlineParseResult {
  const InlineParseResult(this.cards, this.remainder);

  /// Cards found in syntax lines.
  final List<InlineCard> cards;

  /// The lines that were not card syntax, for AI generation.
  final String remainder;
}

/// Quick syntax, one card per line:
///   `Front :: Back`              -> basic card
///   `The {{c1::heart}} pumps…`   -> cloze card(s)
InlineParseResult parseInlineCards(String notes) {
  final cards = <InlineCard>[];
  final rest = <String>[];
  for (final raw in notes.split('\n')) {
    final line = raw.trim();
    if (line.isEmpty) {
      rest.add(raw);
      continue;
    }
    if (hasCloze(line)) {
      cards.add(InlineCard.cloze(line));
      continue;
    }
    final i = line.indexOf(' :: ');
    if (i > 0) {
      final front = line.substring(0, i).trim();
      final back = line.substring(i + 4).trim();
      if (front.isNotEmpty && back.isNotEmpty) {
        cards.add(InlineCard.basic(front, back));
        continue;
      }
    }
    rest.add(raw);
  }
  return InlineParseResult(cards, rest.join('\n').trim());
}
