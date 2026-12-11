import 'package:flutter/material.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';

/// Asks, then deletes [deck] and its cards with an Undo message. Returns true
/// when the deck was deleted.
Future<bool> confirmDeleteDeck(
  BuildContext context,
  AppState s,
  StudyMaterial deck,
) async {
  final ok = await confirmAction(
    context,
    title: 'Delete this deck?',
    message:
        '"${deck.title}" and all of its cards, quiz and audio lessons will be '
        'deleted.',
  );
  if (!ok || !context.mounted) return false;
  final removed = await s.removeDeck(deck.id);
  if (context.mounted) {
    showUndo(
      context,
      'Deleted "${deck.title}"',
      onUndo: () => s.restore(removed),
      onExpire: () => s.purge(removed),
    );
  }
  return true;
}
