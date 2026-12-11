import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/tokens.dart';
import '../state/app_state.dart';
import 'desk.dart';

/// Starter questions: a label, and what gets sent.
const tutorSuggestions = [
  'Explain this concept simply',
  'Test me on this deck',
  'Give me practice questions',
  'Create a study plan',
  'Summarize the hardest topics',
];

const _suggestionLabels = [
  'Understand',
  'Check yourself',
  'Practice',
  'Plan',
  'Focus',
];

/// The AI Tutor for one deck: chat grounded in the deck's own material, with
/// one-tap starting points and a note on how Socratic guidance works.
class TutorChat extends StatefulWidget {
  const TutorChat({super.key, required this.materialId, this.onViewNotes});
  final String materialId;
  final VoidCallback? onViewNotes;

  @override
  State<TutorChat> createState() => _TutorChatState();
}

class _TutorChatState extends State<TutorChat> {
  final _input = TextEditingController();

  @override
  void dispose() {
    _input.dispose();
    super.dispose();
  }

  void _send(String text) {
    if (text.trim().isEmpty) return;
    _input.clear();
    context.read<AppState>().askTutor(widget.materialId, text);
    setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final deck = s.materialById(widget.materialId);
    final messages = s.chatFor(widget.materialId);
    final busy = s.tutorBusy(widget.materialId);
    final cards = s.cardsFor(widget.materialId).length;
    final questions = deck?.quiz.length ?? 0;

    final conversation = messages.isNotEmpty || busy;
    final main = Panel(
      padding: const EdgeInsets.all(Space.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (!conversation) ...[
            Row(
              children: [
                Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: NauwooColors.tint,
                    borderRadius: BorderRadius.circular(Radii.md),
                  ),
                  child: const Icon(
                    Icons.auto_awesome,
                    color: NauwooColors.accentDeep,
                  ),
                ),
                const SizedBox(width: Space.md),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Start with a question, not an answer.',
                        style: TextStyle(
                          fontSize: 24,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                      SizedBox(height: 4),
                      Text(
                        'Explore a concept, try a scenario, or ask for a '
                        'gentler explanation.',
                        style: TextStyle(color: NauwooColors.muted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            for (var i = 0; i < tutorSuggestions.length; i++)
              Padding(
                padding: const EdgeInsets.only(bottom: Space.sm + 2),
                child: _Suggestion(
                  label: _suggestionLabels[i],
                  text: tutorSuggestions[i],
                  onTap: busy ? null : () => _send(tutorSuggestions[i]),
                ),
              ),
          ] else ...[
            const _Bubble(
              text:
                  "I've reviewed this study deck. Ask me anything about it, "
                  'request practice questions, ask for an explanation, or let '
                  'me create a study plan.',
              fromUser: false,
            ),
            for (final m in messages)
              _Bubble(text: m.text, fromUser: m.fromUser),
            if (busy) const _Bubble(text: 'Thinking…', fromUser: false),
            const SizedBox(height: Space.sm),
          ],
          const SizedBox(height: Space.sm),
          _Composer(controller: _input, busy: busy, onSend: _send),
        ],
      ),
    );

    final side = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Panel(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('How we’ll work'),
              const SizedBox(height: Space.md),
              const Text(
                'Make room for reasoning.',
                style: TextStyle(fontSize: 22, fontWeight: FontWeight.w500),
              ),
              const SizedBox(height: Space.md),
              const Text(
                'With Socratic guidance on, the tutor asks focused questions '
                'before offering a full explanation. You can switch it off at '
                'any time.',
                style: TextStyle(height: 1.45),
              ),
              const Divider(height: Space.xl),
              Row(
                children: [
                  const Expanded(child: Text('Socratic guidance')),
                  Switch(
                    value: s.socratic,
                    onChanged: s.setSocratic,
                    activeTrackColor: NauwooColors.accent,
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        Panel(
          tint: true,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Eyebrow('Context in use'),
              const SizedBox(height: Space.md),
              Text(
                deck?.title ?? 'This deck',
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  height: 1.3,
                ),
              ),
              const SizedBox(height: Space.md),
              Text(
                'Deck notes · $cards ${cards == 1 ? 'flashcard' : 'flashcards'}'
                ' · $questions quiz '
                '${questions == 1 ? 'question' : 'questions'}',
                style: const TextStyle(color: NauwooColors.muted),
              ),
              if (widget.onViewNotes != null) ...[
                const SizedBox(height: Space.md),
                ArrowLink('View notes', onTap: widget.onViewNotes!),
              ],
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        const Text(
          'AI can make mistakes. Check explanations against the source and '
          'use your own judgment.',
          style: TextStyle(
            color: NauwooColors.muted,
            fontSize: Type.caption + 1,
          ),
        ),
      ],
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Headline(
          title: 'Think it through, together.',
          sub: messages.isEmpty
              ? 'A new conversation grounded in this deck. No previous messages.'
              : 'Grounded in this deck · ${messages.length} '
                    '${messages.length == 1 ? 'message' : 'messages'}',
          actions: [
            DeskButton(
              label: 'Socratic guidance · ${s.socratic ? 'On' : 'Off'}',
              selected: s.socratic,
              onPressed: () => s.setSocratic(!s.socratic),
            ),
          ],
        ),
        const SizedBox(height: Space.lg),
        LayoutBuilder(
          builder: (context, box) => box.maxWidth >= 860
              ? Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(child: main),
                    const SizedBox(width: Space.lg),
                    SizedBox(width: 320, child: side),
                  ],
                )
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    main,
                    const SizedBox(height: Space.lg),
                    side,
                  ],
                ),
        ),
      ],
    );
  }
}

class _Suggestion extends StatelessWidget {
  const _Suggestion({
    required this.label,
    required this.text,
    required this.onTap,
  });
  final String label;
  final String text;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    label: text,
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.card),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(
          horizontal: Space.md + 2,
          vertical: Space.md - 2,
        ),
        decoration: BoxDecoration(
          color: NauwooColors.panel,
          borderRadius: BorderRadius.circular(Radii.card),
          border: Border.all(color: NauwooColors.line),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Eyebrow(label),
                  const SizedBox(height: 4),
                  Text(text, style: const TextStyle(fontSize: 16)),
                ],
              ),
            ),
            const Icon(Icons.north_east, size: 16, color: NauwooColors.ink),
          ],
        ),
      ),
    ),
  );
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.busy,
    required this.onSend,
  });
  final TextEditingController controller;
  final bool busy;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.md - 2),
    decoration: BoxDecoration(
      color: NauwooColors.card,
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: NauwooColors.accent, width: 1.5),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextField(
          controller: controller,
          minLines: 2,
          maxLines: 5,
          textInputAction: TextInputAction.send,
          onSubmitted: onSend,
          decoration: const InputDecoration(
            hintText: 'Ask the AI tutor anything…',
            border: InputBorder.none,
            enabledBorder: InputBorder.none,
            focusedBorder: InputBorder.none,
            filled: false,
          ),
        ),
        Row(
          children: [
            Expanded(
              child: Text(
                'ENTER / SEND',
                style: mono(color: NauwooColors.muted),
              ),
            ),
            DeskButton(
              label: 'Send',
              icon: Icons.arrow_upward,
              primary: true,
              onPressed: busy ? null : () => onSend(controller.text),
            ),
          ],
        ),
      ],
    ),
  );
}

class _Bubble extends StatelessWidget {
  const _Bubble({required this.text, required this.fromUser});
  final String text;
  final bool fromUser;

  @override
  Widget build(BuildContext context) => Align(
    alignment: fromUser ? Alignment.centerRight : Alignment.centerLeft,
    child: Container(
      margin: const EdgeInsets.only(bottom: Space.sm + 2),
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.sm + 2,
      ),
      constraints: const BoxConstraints(maxWidth: 560),
      decoration: BoxDecoration(
        color: fromUser ? NauwooColors.accent : NauwooColors.panel,
        borderRadius: BorderRadius.circular(Radii.lg),
        border: fromUser ? null : Border.all(color: NauwooColors.line),
      ),
      child: SelectableText(
        text,
        style: TextStyle(
          color: fromUser ? Colors.white : NauwooColors.ink,
          height: 1.4,
        ),
      ),
    ),
  );
}
