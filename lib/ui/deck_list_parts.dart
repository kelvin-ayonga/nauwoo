import 'package:flutter/material.dart';

import '../core/layout.dart';
import '../core/tokens.dart';
import '../theme/app_tokens.dart';
import 'desk.dart';
import '../theme/app_color_scheme.dart';

/// The shared shape of the Cards and Quizzes pages: a headline, the decks
/// to study, and, only when there are enough decks to need it, a toolbar.
class DeckListScaffold extends StatelessWidget {
  const DeckListScaffold({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.sub,
    this.actions = const [],
    required this.chips,
    required this.search,
    required this.list,
    this.showToolbar = true,
  });

  final String eyebrow;
  final String title;
  final String sub;
  final List<Widget> actions;
  final List<Widget> chips;
  final Widget search;
  final Widget list;

  /// Filters and search are noise for a handful of decks.
  final bool showToolbar;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: contentPadding(
        context,
        side: pageGutter(context),
        top: Space.lg,
        bottom: Space.xl,
        maxWidth: 960,
      ),
      children: [
        Eyebrow(eyebrow),
        const SizedBox(height: Space.sm),
        Headline(title: title, sub: sub, size: 36, actions: actions),
        const SizedBox(height: Space.lg),
        if (showToolbar) ...[
          LayoutBuilder(
            builder: (context, box) => box.maxWidth >= 640
                ? Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        child: Wrap(
                          spacing: Space.sm,
                          runSpacing: Space.sm,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: chips,
                        ),
                      ),
                      const SizedBox(width: Space.md),
                      SizedBox(width: 320, child: search),
                    ],
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      search,
                      const SizedBox(height: Space.sm),
                      Wrap(
                        spacing: Space.sm,
                        runSpacing: Space.sm,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: chips,
                      ),
                    ],
                  ),
          ),
          const SizedBox(height: Space.md),
        ],
        list,
      ],
    );
  }
}

/// A filter chip that shows a check while on.
class ToolbarChip extends StatelessWidget {
  const ToolbarChip({
    super.key,
    required this.label,
    required this.selected,
    required this.onTap,
  });
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => FilterChip(
    label: Text(label),
    selected: selected,
    onSelected: (_) => onTap(),
  );
}

/// The bordered list of decks with a mono header line.
class DeckListPanel extends StatelessWidget {
  const DeckListPanel({
    super.key,
    required this.left,
    this.right,
    required this.rows,
  });
  final String left;
  final String? right;
  final List<Widget> rows;

  @override
  Widget build(BuildContext context) => Card.outlined(
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.md,
            vertical: Space.compact,
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  left,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelLarge!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (right != null)
                Text(
                  right!,
                  style: context.text.labelLarge!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        for (final row in rows) ...[
          Divider(height: 1, color: context.colors.outlineVariant),
          row,
        ],
      ],
    ),
  );
}

/// One deck in a [DeckListPanel]: a monogram, the title and a line of
/// details with a link into the deck, and [trailing] on the right.
class DeckRow extends StatelessWidget {
  const DeckRow({
    super.key,
    required this.title,
    required this.detail,
    this.onOpen,
    required this.trailing,
    this.openLabel = 'Open deck ↗',
  });
  final String title;
  final String detail;

  /// Opens the deck; without it the details show no link.
  final VoidCallback? onOpen;
  final String openLabel;
  final List<Widget> trailing;

  @override
  Widget build(BuildContext context) {
    final small = context.text.bodyMedium!.copyWith(
      color: context.colors.onSurfaceVariant,
    );
    return Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.md,
        vertical: Space.md,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final info = [
            Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.primaryContainer,
                borderRadius: AppShape.mediumBorder,
              ),
              child: Text(
                deckInitials(title),
                style: context.text.labelLarge!.copyWith(
                  color: context.colors.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: Space.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: context.text.titleMedium!.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  if (onOpen == null)
                    Text(detail, style: small)
                  else
                    Wrap(
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text('$detail · ', style: small),
                        TextButton(onPressed: onOpen, child: Text(openLabel)),
                      ],
                    ),
                ],
              ),
            ),
          ];
          if (box.maxWidth < 520) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(children: info),
                const SizedBox(height: Space.md),
                Wrap(
                  alignment: WrapAlignment.end,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  runSpacing: Space.sm,
                  children: trailing,
                ),
              ],
            );
          }
          return Row(
            children: [
              ...info,
              const SizedBox(width: Space.md),
              ...trailing,
            ],
          );
        },
      ),
    );
  }
}

String deckInitials(String title) {
  final words = title
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((w) => w.isNotEmpty)
      .toList();
  if (words.isEmpty) return '··';
  if (words.length == 1) {
    return words.first
        .substring(0, words.first.length >= 2 ? 2 : 1)
        .toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

/// A side note: a mono caption, then [children].
class RailCard extends StatelessWidget {
  const RailCard({super.key, required this.caption, required this.children});
  final String caption;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Panel(
    padding: const EdgeInsets.all(Space.md),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(caption),
        const SizedBox(height: Space.md),
        ...children,
      ],
    ),
  );
}

/// A search field with a "/" hint while it is empty.
class DeckSearch extends StatelessWidget {
  const DeckSearch({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;

  @override
  Widget build(BuildContext context) => TextField(
    controller: controller,
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search),
      suffixIcon: controller.text.isEmpty
          ? Padding(
              padding: const EdgeInsets.all(Space.compact),
              child: Text(
                '/',
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            )
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
    ),
  );
}
