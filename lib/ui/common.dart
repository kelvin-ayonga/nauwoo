import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_tokens.dart';

const _months = [
  'Jan',
  'Feb',
  'Mar',
  'Apr',
  'May',
  'Jun',
  'Jul',
  'Aug',
  'Sep',
  'Oct',
  'Nov',
  'Dec',
];

/// "Sep 3" or, with [year], "Sep 3, 2026".
String shortDate(DateTime d, {bool year = false}) =>
    '${_months[d.month - 1]} ${d.day}${year ? ', ${d.year}' : ''}';

/// "just now", "5m ago", "3h ago", "52d ago".
String timeAgo(DateTime then, DateTime now) {
  final d = now.difference(then);
  if (d.inMinutes < 1) return 'just now';
  if (d.inHours < 1) return '${d.inMinutes}m ago';
  if (d.inDays < 1) return '${d.inHours}h ago';
  return '${d.inDays}d ago';
}

/// Scrolling body for a top-level page: centred, with room at the bottom.
class PageBody extends StatelessWidget {
  const PageBody({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => ListView(
    padding: contentPadding(
      context,
      side: pageGutter(context),
      top: 24,
      bottom: 48,
      maxWidth: 1400,
    ),
    children: children,
  );
}

/// Page title with an optional subtitle and an action on the right.
class PageHeader extends StatelessWidget {
  const PageHeader({
    super.key,
    required this.title,
    this.subtitle,
    this.action,
  });
  final String title;
  final String? subtitle;
  final Widget? action;

  @override
  Widget build(BuildContext context) => Row(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      Expanded(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              title,
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontWeight: FontWeight.w600),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: Space.xs),
              Text(
                subtitle!,
                style: context.text.bodyMedium!.copyWith(
                  color: context.colors.onSurfaceVariant,
                ),
              ),
            ],
          ],
        ),
      ),
      ?action,
    ],
  );
}

/// In-page tabs, e.g. "All decks | Folders": an M3 secondary [TabBar].
class PillTabs extends StatefulWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
    this.counts,
    this.scrollable = true,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  /// A count shown beside each label.
  final List<int>? counts;

  /// False shares the width between the tabs (for narrow panes).
  final bool scrollable;

  @override
  State<PillTabs> createState() => _PillTabsState();
}

class _PillTabsState extends State<PillTabs>
    with SingleTickerProviderStateMixin {
  late final TabController _c = TabController(
    length: widget.labels.length,
    vsync: this,
    initialIndex: widget.selected.clamp(0, widget.labels.length - 1),
  );

  @override
  void didUpdateWidget(PillTabs old) {
    super.didUpdateWidget(old);
    if (_c.index != widget.selected && widget.selected < _c.length) {
      _c.animateTo(widget.selected);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => TabBar.secondary(
    controller: _c,
    isScrollable: widget.scrollable,
    tabAlignment: widget.scrollable ? TabAlignment.start : null,
    onTap: widget.onSelected,
    labelPadding: widget.scrollable
        ? null
        : const EdgeInsets.symmetric(horizontal: Space.xs),
    tabs: [
      for (var i = 0; i < widget.labels.length; i++)
        Tab(
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.labels[i]),
                if (widget.counts != null) ...[
                  const SizedBox(width: Space.sm),
                  Text(widget.counts![i].toString().padLeft(2, '0')),
                ],
              ],
            ),
          ),
        ),
    ],
  );
}

/// Search box used at the top of list pages.
class SearchBox extends StatelessWidget {
  const SearchBox({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.focusNode,
  });
  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final FocusNode? focusNode;

  @override
  Widget build(BuildContext context) => SearchBar(
    controller: controller,
    focusNode: focusNode,
    onChanged: onChanged,
    hintText: hint,
    leading: const Icon(Icons.search),
    trailing: [
      if (controller.text.isNotEmpty)
        IconButton(
          tooltip: 'Clear search',
          icon: const Icon(Icons.close),
          onPressed: () {
            controller.clear();
            onChanged('');
          },
        ),
    ],
  );
}

/// A bordered dropdown button with a check beside the chosen entry, e.g.
/// "All folders". [value] null selects the "all" entry.
class FilterDropdown<T> extends StatelessWidget {
  const FilterDropdown({
    super.key,
    required this.allLabel,
    required this.options,
    required this.value,
    required this.onChanged,
    required this.labelOf,
  });
  final String allLabel;
  final List<T> options;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String Function(T) labelOf;

  @override
  Widget build(BuildContext context) => PopupMenuButton<int>(
    tooltip: allLabel,
    onSelected: (i) => onChanged(i < 0 ? null : options[i]),
    itemBuilder: (_) => [
      PopupMenuItem(value: -1, child: _row(allLabel, value == null)),
      for (var i = 0; i < options.length; i++)
        PopupMenuItem(
          value: i,
          child: _row(labelOf(options[i]), options[i] == value),
        ),
    ],
    child: Chip(
      label: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(value == null ? allLabel : labelOf(value as T)),
          const SizedBox(width: Space.xs),
          const Icon(Icons.arrow_drop_down, size: 18),
        ],
      ),
    ),
  );

  Widget _row(String label, bool selected) => SizedBox(
    width: 150,
    child: Row(
      children: [
        Expanded(child: Text(label, overflow: TextOverflow.ellipsis)),
        if (selected) const Icon(Icons.check, size: 16),
      ],
    ),
  );
}

/// "Exam Sep 3": a non-interactive M3 chip in the warning container.
class ExamBadge extends StatelessWidget {
  const ExamBadge(this.date, {super.key});
  final DateTime date;

  @override
  Widget build(BuildContext context) => Chip(
    label: Text('Exam ${shortDate(date)}'),
    labelStyle: context.text.labelMedium!.copyWith(
      color: context.status.onWarningContainer,
    ),
    backgroundColor: context.status.warningContainer,
    side: BorderSide.none,
    visualDensity: VisualDensity.compact,
  );
}

/// "Notes · 20 Cards · 20 Questions" under a deck title.
class DeckMeta extends StatelessWidget {
  const DeckMeta({
    super.key,
    required this.hasNotes,
    required this.cards,
    required this.questions,
  });
  final bool hasNotes;
  final int cards;
  final int questions;

  @override
  Widget build(BuildContext context) {
    Widget item(IconData icon, String text) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: context.colors.onSurfaceVariant),
        const SizedBox(width: Space.xs),
        Text(
          text,
          style: context.text.bodySmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    return Wrap(
      spacing: 12,
      runSpacing: 4,
      children: [
        if (hasNotes) item(Icons.description_outlined, 'Notes'),
        item(Icons.layers_outlined, '$cards ${cards == 1 ? 'Card' : 'Cards'}'),
        item(
          Icons.checklist,
          '$questions ${questions == 1 ? 'Question' : 'Questions'}',
        ),
      ],
    );
  }
}

/// A circular percentage gauge with a caption, as on the deck page header.
class ProgressRing extends StatelessWidget {
  const ProgressRing({
    super.key,
    required this.fraction,
    required this.label,
    required this.caption,
    this.sub,
    this.color,
    this.icon,
  });
  final double fraction;
  final String label;
  final String caption;
  final String? sub;
  final Color? color;
  final IconData? icon;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisSize: MainAxisSize.min,
    children: [
      SizedBox(
        width: 64,
        height: 64,
        child: Stack(
          alignment: Alignment.center,
          children: [
            SizedBox.expand(
              child: CircularProgressIndicator(
                value: fraction.clamp(0.0, 1.0),
                strokeWidth: 5,
                color: color ?? context.colors.primary,
                backgroundColor: context.colors.surfaceContainerHighest,
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 12, color: context.colors.onSurfaceVariant),
                Text(label, style: context.text.titleSmall!),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: Space.sm),
      Text(caption, style: context.text.titleSmall!),
      if (sub != null)
        Text(
          sub!,
          style: context.text.bodySmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
    ],
  );
}

/// Lays [children] out in 1-3 equal columns depending on the width.
class CardGrid extends StatelessWidget {
  const CardGrid({
    super.key,
    required this.children,
    this.spacing = 12,
    this.tiles = false,
    this.columns,
  });
  final List<Widget> children;
  final double spacing;

  /// Small stat tiles: up to 4 across rather than 3, and 2 even on phones.
  final bool tiles;

  /// Most columns to use on wide screens (fewer when there is no room).
  final int? columns;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      var cols = tiles
          ? (box.maxWidth >= 820 ? 4 : 2)
          : gridColumns(box.maxWidth);
      if (columns != null && cols > columns!) cols = columns!;
      // Every row is as tall as its tallest card, so edges line up.
      final rows = <Widget>[];
      for (var i = 0; i < children.length; i += cols) {
        final row = children.skip(i).take(cols).toList();
        rows.add(
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var k = 0; k < cols; k++) ...[
                  if (k > 0) SizedBox(width: spacing),
                  Expanded(child: k < row.length ? row[k] : const SizedBox()),
                ],
              ],
            ),
          ),
        );
      }
      return Column(
        children: [
          for (var i = 0; i < rows.length; i++) ...[
            if (i > 0) SizedBox(height: spacing),
            rows[i],
          ],
        ],
      );
    },
  );
}

/// Section label with a count, e.g. "Ready to study · 7 decks".
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.title, {super.key, this.count});
  final String title;
  final String? count;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: Space.xl, bottom: Space.compact),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.baseline,
      textBaseline: TextBaseline.alphabetic,
      children: [
        Flexible(
          child: Text(
            title,
            overflow: TextOverflow.ellipsis,
            style: context.text.titleMedium!,
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: Space.compact),
          Text(
            count!,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );
}

/// Outlined full-width button used for "Generate flashcards" etc.
class OutlineActionButton extends StatelessWidget {
  const OutlineActionButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.busy = false,
  });
  final String label;
  final VoidCallback? onPressed;
  final IconData? icon;
  final bool busy;

  @override
  Widget build(BuildContext context) => OutlinedButton.icon(
    onPressed: busy ? null : onPressed,
    icon: busy
        ? const SizedBox(
            width: AppControl.buttonIconSize,
            height: AppControl.buttonIconSize,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon ?? Icons.add),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(AppControl.height),
    ),
  );
}

/// Opens [builder] as a centred panel on wide screens and full screen on
/// phones. Used for the study, quiz and podcast players.
Future<T?> showModalPanel<T>(BuildContext context, WidgetBuilder builder) {
  final size = MediaQuery.sizeOf(context);
  final wide = size.width >= 700;
  return showDialog<T>(
    context: context,
    barrierColor: context.colors.scrim.withValues(alpha: 0.4),
    builder: (c) => wide
        ? Dialog(
            insetPadding: const EdgeInsets.all(Space.lg),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: math.min(1180, size.width - 56),
                maxHeight: math.min(760, size.height - 56),
              ),
              child: SizedBox(
                width: math.min(1180, size.width - 56),
                height: math.min(760, size.height - 56),
                child: builder(c),
              ),
            ),
          )
        : Dialog.fullscreen(
            backgroundColor: context.colors.surface,
            child: SafeArea(child: builder(c)),
          ),
  );
}

/// Icon for a deck source (the deck's [MaterialKind]).
IconData sourceIcon(MaterialKind k) => switch (k) {
  MaterialKind.textNote => Icons.description_outlined,
  MaterialKind.pdf => Icons.picture_as_pdf_outlined,
  MaterialKind.image => Icons.image_outlined,
  MaterialKind.youtube => Icons.smart_display_outlined,
  MaterialKind.voiceMemo => Icons.mic_none,
  MaterialKind.audioFile => Icons.music_note_outlined,
  MaterialKind.videoFile => Icons.movie_outlined,
  MaterialKind.webArticle => Icons.link,
};

/// Shows "[message] · Undo". Runs [onUndo] if tapped, otherwise [onExpire]
/// once the message goes away.
void showUndo(
  BuildContext context,
  String message, {
  required Future<void> Function() onUndo,
  Future<void> Function()? onExpire,
}) {
  final messenger = ScaffoldMessenger.of(context);
  messenger.hideCurrentSnackBar();
  messenger
      .showSnackBar(
        SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 6),
          action: SnackBarAction(label: 'Undo', onPressed: () => onUndo()),
        ),
      )
      .closed
      .then((reason) {
        if (reason != SnackBarClosedReason.action) onExpire?.call();
      });
}

/// A pulsing grey block that stands in for content still being made.
class Skeleton extends StatefulWidget {
  const Skeleton({super.key, this.width, this.height = 12, this.radius = 6});
  final double? width;
  final double height;
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1100),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: AnimatedBuilder(
      animation: _c,
      builder: (context, _) => Container(
        width: widget.width,
        height: widget.height,
        decoration: BoxDecoration(
          color: context.colors.surfaceContainerHighest.withValues(
            alpha: 0.6 + 0.4 * _c.value,
          ),
          borderRadius: BorderRadius.circular(widget.radius),
        ),
      ),
    ),
  );
}

/// Skeleton lines shaped like a paragraph, for a card still loading.
class SkeletonLines extends StatelessWidget {
  const SkeletonLines({super.key, this.lines = 3});
  final int lines;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'Loading',
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (var i = 0; i < lines; i++)
          Padding(
            padding: const EdgeInsets.only(bottom: Space.compact),
            child: FractionallySizedBox(
              widthFactor: i == lines - 1 ? 0.6 : 1,
              child: const Skeleton(height: 12),
            ),
          ),
      ],
    ),
  );
}

/// One figure in a [StatStrip].
class Stat {
  const Stat(this.label, this.value, {this.note = '', this.color});
  final String label;
  final String value;

  /// Small line under the figure, e.g. "days in a row".
  final String note;
  final Color? color;
}

/// Several headline figures in a single card, divided by hairlines. Reads as
/// one group, unlike a row of separate tiles.
class StatStrip extends StatelessWidget {
  const StatStrip(this.stats, {super.key});
  final List<Stat> stats;

  Widget _cell(BuildContext context, Stat s) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: Space.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          s.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: context.text.bodyMedium!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: Space.sm),
        Text(
          s.value,
          style: context.text.headlineLarge!.copyWith(color: s.color),
        ),
        if (s.note.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          Text(
            s.note,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ],
      ],
    ),
  );

  Widget _row(BuildContext context, List<Stat> row, int width) =>
      IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < width; i++) ...[
              if (i > 0)
                VerticalDivider(
                  width: 1,
                  color: context.colors.onSurface.withValues(alpha: 0.08),
                ),
              Expanded(
                child: i < row.length
                    ? _cell(context, row[i])
                    : const SizedBox(),
              ),
            ],
          ],
        ),
      );

  @override
  Widget build(BuildContext context) => SoftCard(
    padding: const EdgeInsets.symmetric(vertical: Space.md),
    child: LayoutBuilder(
      builder: (context, box) {
        final per = box.maxWidth >= 640 ? stats.length : 2;
        final rows = <Widget>[];
        for (var i = 0; i < stats.length; i += per) {
          if (i > 0) {
            rows.add(Divider(height: 28, color: context.colors.outlineVariant));
          }
          rows.add(_row(context, stats.skip(i).take(per).toList(), per));
        }
        return Column(children: rows);
      },
    ),
  );
}

/// Label on the left, figure on the right, one per line.
class StatList extends StatelessWidget {
  const StatList(this.stats, {super.key});
  final List<Stat> stats;

  @override
  Widget build(BuildContext context) => Column(
    children: [
      for (var i = 0; i < stats.length; i++) ...[
        if (i > 0) Divider(height: 1, color: context.colors.outlineVariant),
        Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.compact),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(stats[i].label),
                    if (stats[i].note.isNotEmpty)
                      Text(
                        stats[i].note,
                        style: context.text.bodyMedium!.copyWith(
                          color: context.colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                stats[i].value,
                style: context.text.titleMedium!.copyWith(
                  color: stats[i].color,
                ),
              ),
            ],
          ),
        ),
      ],
    ],
  );
}

/// A set of related rows in one card, divided by hairlines. Use it instead of
/// a stack of identical cards when the rows belong together.
class ListGroup extends StatelessWidget {
  const ListGroup({super.key, required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => SoftCard(
    padding: EdgeInsets.zero,
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Radii.card),
      child: Column(
        children: [
          for (var i = 0; i < children.length; i++) ...[
            if (i > 0) Divider(height: 1, color: context.colors.outlineVariant),
            children[i],
          ],
        ],
      ),
    ),
  );
}

/// Asks before something is deleted or removed. Returns true only when the
/// person confirms; closing the dialog or choosing Cancel returns false.
Future<bool> confirmAction(
  BuildContext context, {
  required String title,
  required String message,
  String confirmLabel = 'Delete',
}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(c, false),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.pop(c, true),
          style: FilledButton.styleFrom(backgroundColor: context.colors.error),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}

/// The Material 3 exposed dropdown: a text-field-styled menu of choices.
/// [value] null shows [hint]; picking an entry calls [onChanged].
class SelectField<T> extends StatelessWidget {
  const SelectField({
    super.key,
    required this.entries,
    required this.value,
    required this.onChanged,
    this.label,
    this.hint,
  });
  final List<({T value, String label})> entries;
  final T? value;
  final ValueChanged<T?> onChanged;
  final String? label;
  final String? hint;

  @override
  Widget build(BuildContext context) => DropdownMenu<T>(
    key: ValueKey('select-$value-${entries.length}'),
    expandedInsets: EdgeInsets.zero,
    initialSelection: value,
    label: label == null ? null : Text(label!),
    hintText: hint,
    requestFocusOnTap: false,
    enableFilter: false,
    dropdownMenuEntries: [
      for (final e in entries)
        DropdownMenuEntry<T>(value: e.value, label: e.label),
    ],
    onSelected: onChanged,
  );
}
