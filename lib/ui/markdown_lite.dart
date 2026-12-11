import 'package:flutter/material.dart';

import '../core/tokens.dart';

import '../core/theme.dart';

enum MdKind { heading, subheading, bullet, numbered, paragraph, gap }

class MdBlock {
  const MdBlock(this.kind, this.text, [this.number]);
  final MdKind kind;
  final String text;
  final int? number;
}

/// Splits light markdown into blocks: `## heading`, `### subheading`,
/// `- bullet`, `1. numbered`, paragraphs, and blank-line gaps.
List<MdBlock> parseMarkdownLite(String text) {
  final out = <MdBlock>[];
  for (final raw in text.split('\n')) {
    final line = raw.trimRight();
    final t = line.trimLeft();
    if (t.isEmpty) {
      if (out.isNotEmpty && out.last.kind != MdKind.gap) {
        out.add(const MdBlock(MdKind.gap, ''));
      }
    } else if (t.startsWith('### ')) {
      out.add(MdBlock(MdKind.subheading, t.substring(4)));
    } else if (t.startsWith('## ')) {
      out.add(MdBlock(MdKind.heading, t.substring(3)));
    } else if (t.startsWith('# ')) {
      out.add(MdBlock(MdKind.heading, t.substring(2)));
    } else if (t.startsWith('- ') || t.startsWith('* ')) {
      out.add(MdBlock(MdKind.bullet, t.substring(2)));
    } else if (RegExp(r'^\d+\.\s').hasMatch(t)) {
      final i = t.indexOf('.');
      out.add(
        MdBlock(
          MdKind.numbered,
          t.substring(i + 1).trim(),
          int.parse(t.substring(0, i)),
        ),
      );
    } else {
      out.add(MdBlock(MdKind.paragraph, t));
    }
  }
  while (out.isNotEmpty && out.last.kind == MdKind.gap) {
    out.removeLast();
  }
  return out;
}

/// `**bold**` segments become bold spans; everything else is plain.
List<InlineSpan> boldSpans(String text, TextStyle base) {
  final spans = <InlineSpan>[];
  final re = RegExp(r'\*\*(.+?)\*\*');
  var last = 0;
  for (final m in re.allMatches(text)) {
    if (m.start > last) {
      spans.add(TextSpan(text: text.substring(last, m.start)));
    }
    spans.add(
      TextSpan(
        text: m.group(1),
        style: base.copyWith(fontWeight: FontWeight.w600),
      ),
    );
    last = m.end;
  }
  if (last < text.length) spans.add(TextSpan(text: text.substring(last)));
  return spans;
}

/// Renders study notes written in light markdown.
class MarkdownLite extends StatelessWidget {
  const MarkdownLite(this.text, {super.key});
  final String text;

  @override
  Widget build(BuildContext context) {
    const body = TextStyle(fontSize: 14, height: 1.5, color: NauwooColors.ink);
    return SelectionArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          for (final b in parseMarkdownLite(text))
            switch (b.kind) {
              MdKind.gap => const SizedBox(height: Space.sm),
              MdKind.heading => Padding(
                padding: const EdgeInsets.only(top: Space.sm, bottom: Space.sm),
                child: Text(
                  b.text,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                    color: NauwooColors.accent,
                  ),
                ),
              ),
              MdKind.subheading => Padding(
                padding: const EdgeInsets.only(top: Space.xs, bottom: Space.xs),
                child: Text(
                  b.text,
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              MdKind.bullet => Padding(
                padding: const EdgeInsets.only(
                  left: Space.sm,
                  bottom: Space.xs,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(
                        top: Space.sm,
                        right: Space.compact,
                      ),
                      child: CircleAvatar(
                        radius: 2.5,
                        backgroundColor: NauwooColors.ink,
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: boldSpans(b.text, body)),
                        style: body,
                      ),
                    ),
                  ],
                ),
              ),
              MdKind.numbered => Padding(
                padding: const EdgeInsets.only(
                  left: Space.sm,
                  bottom: Space.xs,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: Space.lg,
                      child: Text(
                        '${b.number}.',
                        style: body.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ),
                    Expanded(
                      child: Text.rich(
                        TextSpan(children: boldSpans(b.text, body)),
                        style: body,
                      ),
                    ),
                  ],
                ),
              ),
              MdKind.paragraph => Padding(
                padding: const EdgeInsets.only(bottom: Space.xs),
                child: Text.rich(
                  TextSpan(children: boldSpans(b.text, body)),
                  style: body,
                ),
              ),
            },
        ],
      ),
    );
  }
}
