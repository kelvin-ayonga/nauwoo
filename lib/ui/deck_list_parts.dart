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
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    child: InkWell(
      borderRadius: BorderRadius.circular(Radii.md),
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(minHeight: AppControl.minTarget),
        padding: const EdgeInsets.symmetric(horizontal: Space.compact),
        decoration: BoxDecoration(
          color: selected
              ? context.colors.secondaryContainer
              : context.colors.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: selected
                ? context.colors.primary
                : context.colors.outlineVariant,
          ),
        ),
        child: Center(
          widthFactor: 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                Icon(Icons.check, size: 14, color: context.colors.primary),
                const SizedBox(width: Space.sm),
              ],
              Text(
                label,
                style: context.text.titleSmall!.copyWith(
                  color: context.colors.onSurface,
                ),
              ),
            ],
          ),
        ),
      ),
    ),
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
  Widget build(BuildContext context) => Container(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: context.colors.outlineVariant),
    ),
    clipBehavior: Clip.antiAlias,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(
            horizontal: Space.lg - 4,
            vertical: Space.compact,
          ),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(color: context.colors.outlineVariant),
            ),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  left.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              ),
              if (right != null)
                Text(
                  right!.toUpperCase(),
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) Divider(height: 1, color: context.colors.outlineVariant),
          rows[i],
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
        horizontal: Space.lg - 4,
        vertical: Space.md,
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final info = [
            Container(
              width: 44,
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: context.colors.surfaceContainerLowest,
                borderRadius: BorderRadius.circular(Radii.sm),
                border: Border.all(color: context.colors.outlineVariant),
              ),
              child: Text(
                deckInitials(title),
                style: context.text.labelSmall!.copyWith(
                  color: context.colors.onSurface,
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
                    style: context.text.titleLarge!.copyWith(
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
    padding: const EdgeInsets.all(Space.lg - 4),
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
      prefixIcon: const Icon(Icons.search, size: 20),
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
              icon: const Icon(Icons.close, size: 18),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
      filled: true,
      fillColor: context.colors.surfaceContainerLowest,
      isDense: true,
      constraints: const BoxConstraints(minHeight: Control.height),
      prefixIconConstraints: const BoxConstraints(
        minWidth: 48,
        minHeight: Control.height,
      ),
      suffixIconConstraints: const BoxConstraints(
        minWidth: 48,
        minHeight: Control.height,
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: Space.compact),
    ),
  );
}
