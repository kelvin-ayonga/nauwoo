import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/tokens.dart';
import '../domain/cloze.dart';
import '../domain/models.dart';
import '../state/app_state.dart';
import 'card_editor_screen.dart' show cardTypeLabel;
import 'occlusion.dart';
import '../theme/app_color_scheme.dart';

/// What a flashcard shows: a "QUESTION" or "ANSWER" label and the content for
/// its type (basic text, cloze sentence, or an image with hidden areas).
class CardFace extends StatelessWidget {
  const CardFace({super.key, required this.card, required this.revealed});
  final Flashcard card;
  final bool revealed;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Text(
        '${cardTypeLabel(card.type)} / ${revealed ? 'answer' : 'question'}'
            .toUpperCase(),
        style: context.text.labelSmall!.copyWith(
          color: context.colors.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: Space.lg),
      Flexible(child: _body(context)),
    ],
  );

  Widget _body(BuildContext context) {
    final big = context.text.headlineLarge!;
    if (card.type == CardType.imageOcclusion && card.imageName != null) {
      final path = context.read<AppState>().mediaPath(card.imageName!);
      final i = card.maskIndex ?? 0;
      final mask = i < card.masks.length ? card.masks[i] : null;
      final question = mask?.question.trim() ?? '';
      final answer = mask?.answer.trim() ?? '';
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (question.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: Space.compact),
              child: Text(question, textAlign: TextAlign.start, style: big),
            ),
          Flexible(
            child: OcclusionView(
              imagePath: path,
              aspect: card.imageAspect ?? 1,
              masks: card.masks,
              target: i,
              revealed: revealed,
            ),
          ),
          if (revealed && answer.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: Space.compact),
              child: Text(
                answer,
                textAlign: TextAlign.center,
                style: context.text.titleMedium!,
              ),
            ),
        ],
      );
    }
    if (card.type == CardType.cloze &&
        card.clozeText != null &&
        card.clozeNum != null) {
      return Text.rich(
        TextSpan(
          children: _clozeSpans(context, card.clozeText!, card.clozeNum!),
        ),
        textAlign: TextAlign.start,
        style: big,
      );
    }
    // Basic cards, and cloze cards made before cloze markers existed.
    return Text(
      revealed ? card.back : card.front,
      textAlign: TextAlign.start,
      style: big,
    );
  }

  List<InlineSpan> _clozeSpans(BuildContext context, String text, int target) =>
      [
        for (final seg in parseCloze(text))
          if (seg is ClozeText)
            TextSpan(text: seg.text)
          else if (seg is ClozeGap)
            if (seg.num != target)
              TextSpan(text: seg.answer)
            else
              TextSpan(
                text: revealed ? seg.answer : '[${seg.hint ?? '…'}]',
                style: TextStyle(
                  color: revealed
                      ? context.colors.onSurface
                      : context.colors.primary,
                  fontWeight: FontWeight.w600,
                  backgroundColor: context.colors.secondaryContainer.withValues(
                    alpha: 0.5,
                  ),
                ),
              ),
      ];
}
