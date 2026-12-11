import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../core/tokens.dart';
import '../data/woo.dart';
import '../domain/models.dart';
import '../services/pickers.dart';
import '../state/app_state.dart';
import 'library_screen.dart' show kindLabel, openDeck;

String _fileName(String title) {
  final base = title
      .toLowerCase()
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return '${base.isEmpty ? 'deck' : (base.length > 50 ? base.substring(0, 50) : base)}.woo';
}

void _say(BuildContext context, String message) => ScaffoldMessenger.of(context)
  ..hideCurrentSnackBar()
  ..showSnackBar(SnackBar(content: Text(message)));

/// Saves [deck] as a shareable .woo file. Returns true once it is saved.
Future<bool> exportWooFlow(BuildContext context, StudyMaterial deck) async {
  final s = context.read<AppState>();
  final Uint8List bytes;
  try {
    bytes = await s.exportWoo(deck.id);
  } on WooException catch (e) {
    if (context.mounted) _say(context, e.message);
    return false;
  }
  final name = _fileName(deck.title);
  final where = await saveFileBytes(name, bytes);
  if (where == null || !context.mounted) return false;
  _say(context, 'Saved ${where.split(RegExp(r'[\\/]')).last}.');
  return true;
}

/// Asks for a .woo file (unless [path] is given), shows what is inside, and
/// imports it on a yes. Returns the new deck, or null.
Future<StudyMaterial?> importWooFlow(
  BuildContext context, {
  String? path,
}) async {
  final s = context.read<AppState>();
  final chosen = path ?? await pickFilePath(const ['woo']);
  if (chosen == null || !context.mounted) return null;
  final WooDeck deck;
  try {
    final bytes = await readFileBytes(chosen);
    deck = decodeWoo(
      bytes,
      fallbackTitle: fileNameOf(chosen)
          .replaceFirst(RegExp(r'\.woo$', caseSensitive: false), ''),
    );
  } on WooException catch (e) {
    if (context.mounted) await _problem(context, e.message);
    return null;
  } catch (_) {
    if (context.mounted) {
      await _problem(context, 'This file could not be read.');
    }
    return null;
  }
  if (!context.mounted) return null;
  final existing = s.deckFromSameFile(deck);
  final choice = await showDialog<_Choice>(
    context: context,
    builder: (_) => _PreviewDialog(deck: deck, duplicate: existing),
  );
  if (choice == null || choice == _Choice.cancel || !context.mounted) {
    return null;
  }
  final made = await s.importWoo(deck, replace: choice == _Choice.replace);
  if (context.mounted) {
    _say(context, 'Imported "${made.title}".');
    openDeck(context, made.id);
  }
  return made;
}

Future<void> _problem(BuildContext context, String message) => showDialog<void>(
  context: context,
  builder: (_) => AlertDialog(
    title: const Text('This deck can\'t be opened'),
    content: Text(message),
    actions: [
      FilledButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('OK'),
      ),
    ],
  ),
);

enum _Choice { cancel, keepBoth, replace }

class _PreviewDialog extends StatefulWidget {
  const _PreviewDialog({required this.deck, required this.duplicate});
  final WooDeck deck;
  final StudyMaterial? duplicate;

  @override
  State<_PreviewDialog> createState() => _PreviewDialogState();
}

class _PreviewDialogState extends State<_PreviewDialog> {
  bool _replace = true;

  String _size(int b) => b < 1024 * 1024
      ? '${(b / 1024).ceil()} KB'
      : '${(b / (1024 * 1024)).toStringAsFixed(1)} MB';

  @override
  Widget build(BuildContext context) {
    final d = widget.deck;
    Widget line(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Row(
        children: [
          Icon(icon, size: 18, color: NauwooColors.muted),
          const SizedBox(width: Space.compact),
          Expanded(child: Text(text)),
        ],
      ),
    );
    final cards = d.cardCount;
    return AlertDialog(
      title: const Text('Import this deck?'),
      content: SizedBox(
        width: 420,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                d.title,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (d.description.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(top: Space.xs),
                  child: Text(
                    d.description,
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: NauwooColors.muted),
                  ),
                ),
              const SizedBox(height: Space.md),
              line(
                Icons.layers_outlined,
                '$cards ${cards == 1 ? 'flashcard' : 'flashcards'}',
              ),
              if (d.quiz.isNotEmpty)
                line(
                  Icons.checklist,
                  '${d.quiz.length} quiz ${d.quiz.length == 1 ? 'question' : 'questions'}',
                ),
              if (d.notes.isNotEmpty)
                line(Icons.description_outlined, 'Study notes'),
              if (d.podcasts.isNotEmpty)
                line(
                  Icons.headphones,
                  '${d.podcasts.length} ${d.podcasts.length == 1 ? 'podcast' : 'podcasts'}',
                ),
              if (d.sourceRef.isNotEmpty || d.kind != MaterialKind.textNote)
                line(
                  Icons.link,
                  '${kindLabel(d.kind)}${d.sourceRef.isEmpty ? '' : ': ${d.sourceRef}'}',
                ),
              line(Icons.inventory_2_outlined, _size(d.fileBytes)),
              if (d.warnings.isNotEmpty) ...[
                const SizedBox(height: Space.md),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(Space.compact),
                  decoration: BoxDecoration(
                    color: Status.warning.withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(Radii.sm),
                    border: Border.all(
                      color: Status.warning.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (final w in d.warnings)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 2),
                          child: Text(w, style: const TextStyle(fontSize: 13)),
                        ),
                    ],
                  ),
                ),
              ],
              if (widget.duplicate != null) ...[
                const SizedBox(height: Space.md),
                Text(
                  'You already imported this deck as "${widget.duplicate!.title}".',
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
                RadioGroup<bool>(
                  groupValue: _replace,
                  onChanged: (v) => setState(() => _replace = v ?? true),
                  child: const Column(
                    children: [
                      RadioListTile<bool>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: true,
                        title: Text('Replace it (your progress on it is lost)'),
                      ),
                      RadioListTile<bool>(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        value: false,
                        title: Text('Keep both'),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Space.sm),
              const Text(
                'Cards start fresh, with no study history.',
                style: TextStyle(color: NauwooColors.muted, fontSize: 13),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, _Choice.cancel),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(
            context,
            widget.duplicate != null && _replace
                ? _Choice.replace
                : _Choice.keepBoth,
          ),
          child: const Text('Import deck'),
        ),
      ],
    );
  }
}
