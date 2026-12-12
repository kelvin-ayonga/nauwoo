import 'package:flutter/material.dart';

import '../theme/app_color_scheme.dart';
import '../theme/app_typography.dart';

enum NavItem {
  dashboard,
  flashcards,
  quizzes,
  podcasts,
  focus,
  folders,
  myDecks,
  analytics,
  settings;

  String get label => switch (this) {
    dashboard => 'Library',
    flashcards => 'Flashcards',
    quizzes => 'Quizzes',
    podcasts => 'Podcasts',
    focus => 'Focus timer',
    folders => 'Folders',
    myDecks => 'My Decks',
    analytics => 'Analytics',
    settings => 'Settings',
  };

  IconData get icon => switch (this) {
    dashboard => Icons.grid_view_outlined,
    flashcards => Icons.layers_outlined,
    quizzes => Icons.checklist,
    podcasts => Icons.headphones,
    focus => Icons.timer_outlined,
    folders => Icons.folder_outlined,
    myDecks => Icons.local_library_outlined,
    analytics => Icons.bar_chart,
    settings => Icons.settings_outlined,
  };
}

/// "nauwoo." wordmark.
class NauwooWordmark extends StatelessWidget {
  const NauwooWordmark({super.key, this.size = 26});
  final double size;

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      children: [
        const TextSpan(text: 'nauwoo'),
        TextSpan(
          text: '.',
          style: TextStyle(color: context.colors.primary),
        ),
      ],
    ),
    style: roleForSize(
      context,
      size,
    ).copyWith(fontWeight: FontWeight.w600, color: context.colors.onSurface),
  );
}
