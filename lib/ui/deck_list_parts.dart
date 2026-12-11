import 'package:flutter/material.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import 'desk.dart';

/// The shared shape of the Cards and Quizzes pages: a headline, a band of
/// figures, a toolbar, a list of decks, and a rail of side notes.
class DeckListScaffold extends StatelessWidget {
  const DeckListScaffold({
    super.key,
    required this.eyebrow,
    required this.title,
    required this.sub,
    this.actions = const [],
    required this.stats,
    required this.chips,
    required this.search,
    required this.list,
    required this.rail,
    this.footerLeft,
    this.footerRight,
  });

  final String eyebrow;
  final String title;
  final String sub;
  final List<Widget> actions;
  final List<(String, String)> stats;
  final List<Widget> chips;
  final Widget search;
  final Widget list;
  final List<Widget> rail;
  final String? footerLeft;
  final String? footerRight;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: contentPadding(
        context,
        side: pageGutter(context),
        top: Space.lg,
        bottom: Space.xl,
        maxWidth: 1400,
      ),
      children: [
        Eyebrow(eyebrow),
        const SizedBox(height: Space.sm),
        Headline(title: title, sub: sub, size: 36, actions: actions),
        const SizedBox(height: Space.lg),
        _StatBand(stats),
        const SizedBox(height: Space.lg),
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
        LayoutBuilder(
          builder: (context, box) {
            final railColumn = Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < rail.length; i++) ...[
                  if (i > 0) const SizedBox(height: Space.md),
                  rail[i],
                ],
              ],
            );
            if (box.maxWidth >= 900) {
              return Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: list),
                  const SizedBox(width: Space.md),
                  SizedBox(width: 314, child: railColumn),
                ],
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                list,
                const SizedBox(height: Space.md),
                railColumn,
              ],
            );
          },
        ),
        if (footerLeft != null) ...[
          const SizedBox(height: Space.lg),
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Flexible(
                child: Text(
                  footerLeft!.toUpperCase(),
                  style: mono(color: NauwooColors.muted),
                ),
              ),
              if (footerRight != null) ...[
                const SizedBox(width: Space.md),
                Flexible(
                  child: Text(
                    footerRight!.toUpperCase(),
                    textAlign: TextAlign.end,
                    style: mono(color: NauwooColors.muted),
                  ),
                ),
              ],
            ],
          ),
        ],
      ],
    );
  }
}

class _StatBand extends StatelessWidget {
  const _StatBand(this.stats);
  final List<(String, String)> stats;

  @override
  Widget build(BuildContext context) => Panel(
    tint: true,
    padding: const EdgeInsets.symmetric(
      horizontal: Space.md,
      vertical: Space.md,
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final (label, value) in stats)
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: Space.sm),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: mono(color: NauwooColors.muted),
                  ),
                  const SizedBox(height: Space.sm),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: const TextStyle(
                        fontSize: 36,
                        fontWeight: FontWeight.w300,
                        height: 1.1,
                        color: NauwooColors.ink,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
      ],
    ),
  );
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
        constraints: const BoxConstraints(minHeight: Control.height),
        padding: const EdgeInsets.symmetric(horizontal: Space.compact),
        decoration: BoxDecoration(
          color: selected ? NauwooColors.tint : NauwooColors.card,
          borderRadius: BorderRadius.circular(Radii.md),
          border: Border.all(
            color: selected ? NauwooColors.accent : NauwooColors.line,
          ),
        ),
        child: Center(
          widthFactor: 1,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (selected) ...[
                const Icon(Icons.check, size: 14, color: NauwooColors.accent),
                const SizedBox(width: Space.sm),
              ],
              Text(
                label,
                style: TextStyle(
                  fontSize: Type.caption + 1,
                  color: NauwooColors.ink,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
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
      color: NauwooColors.card,
      borderRadius: BorderRadius.circular(Radii.card),
      border: Border.all(color: NauwooColors.line),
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
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: NauwooColors.line)),
          ),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  left.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(color: NauwooColors.muted),
                ),
              ),
              if (right != null)
                Text(
                  right!.toUpperCase(),
                  style: mono(color: NauwooColors.muted),
                ),
            ],
          ),
        ),
        for (var i = 0; i < rows.length; i++) ...[
          if (i > 0) const Divider(height: 1, color: NauwooColors.line),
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
    final small = const TextStyle(
      fontSize: Type.body,
      color: NauwooColors.muted,
      height: 1.4,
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
                color: NauwooColors.card,
                borderRadius: BorderRadius.circular(Radii.sm),
                border: Border.all(color: NauwooColors.line),
              ),
              child: Text(
                deckInitials(title),
                style: mono(color: NauwooColors.ink, spacing: 0),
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
                    style: const TextStyle(
                      fontSize: 20,
                      fontWeight: FontWeight.w500,
                      color: NauwooColors.ink,
                      height: 1.2,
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
                        InkWell(
                          onTap: onOpen,
                          child: Text(
                            openLabel,
                            style: small.copyWith(
                              color: NauwooColors.accentDeep,
                            ),
                          ),
                        ),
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
              child: Text('/', style: mono(color: NauwooColors.muted)),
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
      fillColor: NauwooColors.card,
      isDense: true,
      constraints: const BoxConstraints(minHeight: Control.height),
      prefixIconConstraints: const BoxConstraints(
        minWidth: 44,
        minHeight: Control.height,
      ),
      suffixIconConstraints: const BoxConstraints(
        minWidth: 44,
        minHeight: Control.height,
      ),
      contentPadding: const EdgeInsets.symmetric(vertical: Space.compact),
    ),
  );
}
