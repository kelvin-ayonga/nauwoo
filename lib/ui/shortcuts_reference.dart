import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/tokens.dart';

/// One keyboard shortcut: what it does and the keys, written with `{mod}`
/// where Command (macOS) or Ctrl (elsewhere) goes.
typedef Shortcut = ({String action, String keys});

const shortcutGroups = <String, List<Shortcut>>{
  'Anywhere': [
    (action: 'Search and commands', keys: '{mod} K'),
    (action: 'New deck', keys: '{mod} N'),
    (action: 'New folder', keys: 'Shift {mod} N'),
    (action: 'Find a deck', keys: '{mod} F'),
    (action: 'Show or hide the sidebar', keys: '{mod} B'),
    (action: 'Settings', keys: '{mod} ,'),
    (action: 'Keyboard shortcuts', keys: '{mod} /'),
  ],
  'Go to': [
    (action: 'Library', keys: '{mod} 1'),
    (action: 'Flashcards', keys: '{mod} 2'),
    (action: 'Focus timer', keys: '{mod} 3'),
    (action: 'Folders', keys: '{mod} 4'),
  ],
  'Studying flashcards': [
    (action: 'Show or hide the answer', keys: 'Space'),
    (
      action: 'Rate Unfamiliar, Learning, Familiar, Mastered',
      keys: '1  2  3  4',
    ),
    (action: 'Previous or next card', keys: '←  →'),
    (action: 'Leave the session', keys: 'Esc'),
  ],
  'Taking a quiz': [
    (action: 'Choose an option', keys: 'A  B  C  D  or  1  2  3  4'),
    (action: 'Previous or next question', keys: '←  →'),
    (action: 'Leave the quiz', keys: 'Esc'),
  ],
};

/// The Command or Ctrl label for this platform.
String modifierLabel(BuildContext context) =>
    Theme.of(context).platform == TargetPlatform.macOS ? '⌘' : 'Ctrl';

String _keys(BuildContext context, String keys) =>
    keys.replaceAll('{mod}', modifierLabel(context));

/// A small keyboard-key look for one shortcut.
class KeyCaps extends StatelessWidget {
  const KeyCaps(this.keys, {super.key});
  final String keys;

  @override
  Widget build(BuildContext context) => Wrap(
    spacing: Space.xs,
    runSpacing: Space.xs,
    children: [
      for (final k in _keys(context, keys).split(' '))
        if (k.isNotEmpty)
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.sm,
              vertical: 2,
            ),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.05),
              borderRadius: BorderRadius.circular(Radii.xs),
              border: Border.all(color: NauwooColors.line),
            ),
            child: Text(
              k,
              style: const TextStyle(
                fontSize: Type.caption,
                fontWeight: FontWeight.w600,
                color: NauwooColors.ink,
              ),
            ),
          ),
    ],
  );
}

/// Every group with its shortcuts, as rows.
class ShortcutList extends StatelessWidget {
  const ShortcutList({super.key});

  @override
  Widget build(BuildContext context) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      for (final g in shortcutGroups.entries) ...[
        Padding(
          padding: const EdgeInsets.only(top: Space.md, bottom: Space.xs),
          child: Text(
            g.key,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: NauwooColors.muted,
              fontSize: Type.body,
            ),
          ),
        ),
        for (final s in g.value)
          Padding(
            padding: const EdgeInsets.symmetric(vertical: Space.sm),
            child: Row(
              children: [
                Expanded(child: Text(s.action)),
                const SizedBox(width: Space.md),
                KeyCaps(s.keys),
              ],
            ),
          ),
      ],
    ],
  );
}

Future<void> showShortcuts(BuildContext context) => showDialog<void>(
  context: context,
  builder: (_) => Dialog(
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 520, maxHeight: 640),
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Expanded(
                  child: Text(
                    'Keyboard shortcuts',
                    style: TextStyle(
                      fontSize: Type.section,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            const Flexible(child: SingleChildScrollView(child: ShortcutList())),
          ],
        ),
      ),
    ),
  ),
);
