import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../domain/models.dart';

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
                style: const TextStyle(color: NauwooColors.muted),
              ),
            ],
          ],
        ),
      ),
      ?action,
    ],
  );
}

/// Text tabs with an underline under the current one, e.g. "All decks | Folders".
class PillTabs extends StatelessWidget {
  const PillTabs({
    super.key,
    required this.labels,
    required this.selected,
    required this.onSelected,
  });
  final List<String> labels;
  final int selected;
  final ValueChanged<int> onSelected;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    alignment: Alignment.centerLeft,
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < labels.length; i++)
          Semantics(
            button: true,
            selected: i == selected,
            child: InkWell(
              onTap: () => onSelected(i),
              child: AnimatedContainer(
                duration: Motion.fast,
                margin: const EdgeInsets.only(right: 20),
                padding: const EdgeInsets.symmetric(vertical: Space.sm),
                decoration: BoxDecoration(
                  border: Border(
                    bottom: BorderSide(
                      color: i == selected
                          ? NauwooColors.accent
                          : Colors.transparent,
                      width: 2,
                    ),
                  ),
                ),
                child: Text(
                  labels[i],
                  style: TextStyle(
                    fontWeight: i == selected
                        ? FontWeight.w700
                        : FontWeight.w500,
                    fontSize: 14,
                    color: i == selected
                        ? NauwooColors.ink
                        : NauwooColors.muted,
                  ),
                ),
              ),
            ),
          ),
      ],
    ),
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
  Widget build(BuildContext context) => TextField(
    controller: controller,
    focusNode: focusNode,
    onChanged: onChanged,
    decoration: InputDecoration(
      hintText: hint,
      prefixIcon: const Icon(Icons.search, size: 20),
      suffixIcon: controller.text.isEmpty
          ? null
          : IconButton(
              tooltip: 'Clear search',
              icon: const Icon(Icons.close, size: 18),
              onPressed: () {
                controller.clear();
                onChanged('');
              },
            ),
      filled: true,
      fillColor: Colors.white.withValues(alpha: 0.85),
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
    child: Container(
      constraints: const BoxConstraints(minHeight: Control.height),
      padding: const EdgeInsets.symmetric(horizontal: Space.compact),
      decoration: BoxDecoration(
        color: NauwooColors.card,
        borderRadius: BorderRadius.circular(Radii.md),
        border: Border.all(color: NauwooColors.line),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            value == null ? allLabel : labelOf(value as T),
            style: const TextStyle(fontSize: 14),
          ),
          const SizedBox(width: Space.sm),
          const Icon(Icons.keyboard_arrow_down, size: 18),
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

/// Red "EXAM SEP 3" pill.
class ExamBadge extends StatelessWidget {
  const ExamBadge(this.date, {super.key});
  final DateTime date;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(
      horizontal: Space.sm,
      vertical: Space.xs,
    ),
    decoration: BoxDecoration(
      color: const Color(0xFFFBEFD9),
      borderRadius: BorderRadius.circular(Radii.md),
    ),
    child: Text(
      'Exam ${shortDate(date)}',
      style: const TextStyle(
        color: Status.warning,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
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
        Icon(icon, size: 13, color: NauwooColors.muted),
        const SizedBox(width: Space.xs),
        Text(
          text,
          style: const TextStyle(color: NauwooColors.muted, fontSize: 12),
        ),
      ],
    );
    return Wrap(
      spacing: 10,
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
    this.color = NauwooColors.accent,
    this.icon,
  });
  final double fraction;
  final String label;
  final String caption;
  final String? sub;
  final Color color;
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
                color: color,
                backgroundColor: Colors.black.withValues(alpha: 0.06),
              ),
            ),
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (icon != null)
                  Icon(icon, size: 12, color: NauwooColors.muted),
                Text(
                  label,
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    fontSize: 14,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
      const SizedBox(height: Space.sm),
      Text(
        caption,
        style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700),
      ),
      if (sub != null)
        Text(
          sub!,
          style: const TextStyle(fontSize: 12, color: NauwooColors.muted),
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
            style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 18),
          ),
        ),
        if (count != null) ...[
          const SizedBox(width: Space.compact),
          Text(
            count!,
            style: const TextStyle(color: NauwooColors.muted, fontSize: 14),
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
            width: Space.md,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon ?? Icons.add, size: 18),
    label: Text(label),
    style: OutlinedButton.styleFrom(
      minimumSize: const Size.fromHeight(Control.height),
      foregroundColor: NauwooColors.ink,
      backgroundColor: Colors.white.withValues(alpha: 0.7),
      side: BorderSide(color: NauwooColors.line),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
      ),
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
    barrierColor: Colors.black.withValues(alpha: 0.55),
    builder: (c) => wide
        ? Dialog(
            backgroundColor: NauwooColors.paper,
            insetPadding: const EdgeInsets.all(Space.lg),
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(Radii.xl),
            ),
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
            backgroundColor: NauwooColors.paper,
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
          color: Colors.black.withValues(alpha: 0.05 + 0.06 * _c.value),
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

  Widget _cell(Stat s) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: Space.xs),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          s.label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(color: NauwooColors.muted, fontSize: 14),
        ),
        const SizedBox(height: Space.sm),
        Text(
          s.value,
          style: TextStyle(
            fontSize: 32,
            fontWeight: FontWeight.w300,
            height: 1.1,
            color: s.color,
          ),
        ),
        if (s.note.isNotEmpty) ...[
          const SizedBox(height: Space.xs),
          Text(
            s.note,
            style: const TextStyle(color: NauwooColors.muted, fontSize: 14),
          ),
        ],
      ],
    ),
  );

  Widget _row(List<Stat> row, int width) => IntrinsicHeight(
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < width; i++) ...[
          if (i > 0)
            VerticalDivider(
              width: 1,
              color: Colors.black.withValues(alpha: 0.08),
            ),
          Expanded(child: i < row.length ? _cell(row[i]) : const SizedBox()),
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
            rows.add(Divider(height: 28, color: NauwooColors.line));
          }
          rows.add(_row(stats.skip(i).take(per).toList(), per));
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
        if (i > 0) Divider(height: 1, color: NauwooColors.line),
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
                        style: const TextStyle(
                          color: NauwooColors.muted,
                          fontSize: 13,
                        ),
                      ),
                  ],
                ),
              ),
              Text(
                stats[i].value,
                style: TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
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
            if (i > 0) Divider(height: 1, color: NauwooColors.line),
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
          style: FilledButton.styleFrom(backgroundColor: Status.danger),
          child: Text(confirmLabel),
        ),
      ],
    ),
  );
  return ok == true;
}
