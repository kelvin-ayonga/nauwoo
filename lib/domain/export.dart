import 'models.dart';

String _cell(String s) => s.replaceAll(RegExp(r'[\t\r\n]+'), ' ').trim();

/// Tab-separated text Anki can import: `front<TAB>back` per card. Cloze cards
/// from one text are written once, as the text with its `{{c1::…}}` markers.
/// Image-occlusion cards are skipped (they need their image).
({String text, int count}) exportCardsAsTsv(Iterable<Flashcard> cards) {
  final seenGroups = <String>{};
  final rows = <String>[];
  for (final c in cards) {
    switch (c.type) {
      case CardType.imageOcclusion:
        continue;
      case CardType.cloze:
        final text = c.clozeText;
        if (text != null) {
          final g = c.groupId;
          if (g != null && !seenGroups.add(g)) continue;
          rows.add('${_cell(text)}\t');
          continue;
        }
        rows.add('${_cell(c.front)}\t${_cell(c.back)}');
      case CardType.basic:
        rows.add('${_cell(c.front)}\t${_cell(c.back)}');
    }
  }
  return (text: rows.join('\n'), count: rows.length);
}
