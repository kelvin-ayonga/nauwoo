import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../state/app_state.dart';
import 'desktop_chrome.dart';
import 'home_shell.dart' show kDesktopSidebarBreakpoint, kSidebarBreakpoint;
import 'nav_menu.dart';

/// Something a pushed page asks the home shell to do (the shell is not an
/// ancestor of pages pushed on the navigator, so they cannot call it).
class ShellRequest {
  const ShellRequest({this.page, this.palette = false});
  final NavItem? page;
  final bool palette;
}

/// The home shell listens; pages push requests with [askShell].
final shellRequests = ValueNotifier<ShellRequest?>(null);

/// Returns to the first route, then lets the shell act on [request].
void askShell(BuildContext context, ShellRequest request) {
  Navigator.of(context).popUntil((r) => r.isFirst);
  shellRequests.value = request;
}

/// True when windows are wide enough for the top bar and rail.
bool deskWide(BuildContext context) =>
    MediaQuery.sizeOf(context).width >=
    (isDesktop ? kDesktopSidebarBreakpoint : kSidebarBreakpoint);

/// Page chrome for screens pushed over the home shell: the top bar, and
/// optionally the rail, so a deck keeps its surroundings. On narrow screens
/// it is a plain scaffold with the [compactBar].
class DeskFrame extends StatelessWidget {
  const DeskFrame({
    super.key,
    required this.where,
    required this.child,
    this.rail = true,
    this.footer,
    this.compactBar,
    this.panel = false,
  });

  /// Names the page in the top bar, e.g. "Learning workspace".
  final String where;
  final Widget child;

  /// Whether the left rail shows (focused study hides it).
  final bool rail;

  /// A hairline strip of hints along the bottom.
  final Widget? footer;

  /// App bar used where the window is narrow.
  final PreferredSizeWidget? compactBar;

  /// Paints the body on the deeper panel colour.
  final bool panel;

  @override
  Widget build(BuildContext context) {
    final body = ColoredBox(
      color: panel ? NauwooColors.panel : NauwooColors.paper,
      child: child,
    );
    if (!deskWide(context)) {
      return Scaffold(
        backgroundColor: NauwooColors.paper,
        appBar: compactBar,
        body: SafeArea(child: body),
      );
    }
    final s = context.watch<AppState>();
    return Scaffold(
      backgroundColor: NauwooColors.paper,
      body: Column(
        children: [
          TopBar(
            where: where,
            streak: s.streak,
            onStreak: () =>
                askShell(context, const ShellRequest(page: NavItem.analytics)),
            onProfile: () =>
                askShell(context, const ShellRequest(page: NavItem.settings)),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (rail)
                  NavRail(
                    selected: NavItem.dashboard,
                    onSelect: (i) => askShell(context, ShellRequest(page: i)),
                    dueBadge: s.dueCards().length,
                  ),
                Expanded(
                  child: LayoutBuilder(
                    builder: (context, box) => MediaQuery(
                      data: MediaQuery.of(context)
                          .copyWith(size: Size(box.maxWidth, box.maxHeight)),
                      child: body,
                    ),
                  ),
                ),
              ],
            ),
          ),
          ?footer,
        ],
      ),
    );
  }
}

/// Mono caption in capitals: section markers and counts.
class Eyebrow extends StatelessWidget {
  const Eyebrow(this.text, {super.key, this.color});
  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) =>
      Text(text.toUpperCase(), style: mono(color: color ?? NauwooColors.muted));
}

/// A bordered surface, the building block of every desk page.
class Panel extends StatelessWidget {
  const Panel({
    super.key,
    required this.child,
    this.padding = const EdgeInsets.all(Space.lg),
    this.tint = false,
    this.onTap,
  });
  final Widget child;
  final EdgeInsetsGeometry padding;

  /// Uses the paper colour instead of the card colour.
  final bool tint;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final box = Container(
      padding: padding,
      decoration: BoxDecoration(
        color: tint ? NauwooColors.panel : NauwooColors.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(color: NauwooColors.line),
      ),
      child: child,
    );
    if (onTap == null) return box;
    return InkWell(
      borderRadius: BorderRadius.circular(Radii.card),
      onTap: onTap,
      child: box,
    );
  }
}

/// Title (and optional line under it) on the left, actions on the right.
class Headline extends StatelessWidget {
  const Headline({
    super.key,
    required this.title,
    this.sub,
    this.actions = const [],
    this.size = 28,
  });
  final String title;
  final String? sub;
  final List<Widget> actions;
  final double size;

  @override
  Widget build(BuildContext context) {
    final text = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: TextStyle(
            fontSize: size,
            fontWeight: FontWeight.w500,
            height: 1.15,
            color: NauwooColors.ink,
          ),
        ),
        if (sub != null) ...[
          const SizedBox(height: Space.sm),
          Text(sub!, style: const TextStyle(color: NauwooColors.muted)),
        ],
      ],
    );
    if (actions.isEmpty) return text;
    // The title sits left and the actions right while they fit on one line;
    // otherwise the actions drop below, still left-aligned.
    return LayoutBuilder(
      builder: (context, box) => SizedBox(
        // A Wrap is only as wide as its children, so without this the
        // actions would sit right next to the title instead of at the edge.
        width: box.hasBoundedWidth ? box.maxWidth : null,
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.start,
          spacing: Space.md,
          runSpacing: Space.md,
          children: [
            text,
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: actions,
            ),
          ],
        ),
      ),
    );
  }
}

/// The button of the desk pages: an outlined 40px button, or filled when
/// [primary].
class DeskButton extends StatelessWidget {
  const DeskButton({
    super.key,
    required this.label,
    this.icon,
    this.onPressed,
    this.primary = false,
    this.selected = false,
    this.busy = false,
  });
  final String label;
  final IconData? icon;
  final VoidCallback? onPressed;
  final bool primary;

  /// Shows as switched on (tinted), for toggles.
  final bool selected;
  final bool busy;

  @override
  Widget build(BuildContext context) {
    final shape = RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(Radii.md),
    );
    final glyph = busy
        ? SizedBox(
            width: Space.md,
            height: 16,
            child: CircularProgressIndicator(
              strokeWidth: 2,
              color: primary ? Colors.white : NauwooColors.accent,
            ),
          )
        : (icon == null ? null : Icon(icon, size: 18));
    final text = Text(label, maxLines: 1, overflow: TextOverflow.ellipsis);
    final action = busy ? null : onPressed;
    if (primary) {
      return FilledButton.icon(
        onPressed: action,
        icon: glyph ?? const SizedBox.shrink(),
        label: text,
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, Control.height),
          backgroundColor: NauwooColors.accent,
          foregroundColor: Colors.white,
          shape: shape,
          iconAlignment: IconAlignment.start,
        ),
      );
    }
    return OutlinedButton.icon(
      onPressed: action,
      icon: glyph ?? const SizedBox.shrink(),
      label: text,
      style: OutlinedButton.styleFrom(
        minimumSize: const Size(0, Control.height),
        foregroundColor: NauwooColors.ink,
        backgroundColor: selected ? NauwooColors.tint : NauwooColors.card,
        side: BorderSide(
          color: selected ? NauwooColors.accent : NauwooColors.line,
        ),
        shape: shape,
      ),
    );
  }
}

/// Small toggle chip for filters: "All 22", "Unfamiliar 22".
class FilterChipButton extends StatelessWidget {
  const FilterChipButton({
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
          child: Text(
            label,
            style: TextStyle(
              fontSize: Type.caption + 1,
              color: NauwooColors.ink,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w400,
            ),
          ),
        ),
      ),
    ),
  );
}

/// Quiet text link with an arrow, e.g. "Return to Library ↗".
class ArrowLink extends StatelessWidget {
  const ArrowLink(this.label, {super.key, required this.onTap});
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: BorderRadius.circular(Radii.sm),
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: Space.xs),
      child: Text(
        '$label ↗',
        style: const TextStyle(
          color: NauwooColors.accentDeep,
          fontWeight: FontWeight.w600,
        ),
      ),
    ),
  );
}

/// Hairline hint strip along the foot of focused pages.
class HintBar extends StatelessWidget {
  const HintBar({super.key, required this.left, this.right});
  final String left;
  final String? right;

  @override
  Widget build(BuildContext context) => Container(
    height: 52,
    padding: const EdgeInsets.symmetric(horizontal: Space.xl),
    decoration: const BoxDecoration(
      color: NauwooColors.paper,
      border: Border(top: BorderSide(color: NauwooColors.line)),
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
          Text(right!.toUpperCase(), style: mono(color: NauwooColors.muted)),
      ],
    ),
  );
}

/// Top of a focused page (study, quiz): a back button, where you are, the
/// deck title, and a way out to the library.
class FocusHeader extends StatelessWidget {
  const FocusHeader({
    super.key,
    required this.backLabel,
    required this.crumb,
    required this.title,
    required this.onBack,
    this.onLibrary,
  });
  final String backLabel;
  final String crumb;
  final String title;
  final VoidCallback onBack;
  final VoidCallback? onLibrary;

  @override
  Widget build(BuildContext context) {
    final back = DeskButton(
      label: backLabel,
      icon: Icons.arrow_back,
      onPressed: onBack,
    );
    final name = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Eyebrow(crumb),
        const SizedBox(height: Space.xs),
        Text(
          title,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontSize: Type.section + 2,
            fontWeight: FontWeight.w500,
          ),
        ),
      ],
    );
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xl,
        vertical: Space.md,
      ),
      decoration: const BoxDecoration(
        color: NauwooColors.paper,
        border: Border(bottom: BorderSide(color: NauwooColors.line)),
      ),
      child: LayoutBuilder(
        builder: (context, box) => box.maxWidth < 560
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  back,
                  const SizedBox(height: Space.sm),
                  name,
                ],
              )
            : Row(
                children: [
                  back,
                  const SizedBox(width: Space.lg),
                  Expanded(child: name),
                  if (onLibrary != null)
                    ArrowLink('Return to Library', onTap: onLibrary!),
                ],
              ),
      ),
    );
  }
}

/// The Library's three views: its decks, its folders and its audio. Used where
/// a view is a page of its own (Audio), so there is always a way back.
class LibraryTabs extends StatelessWidget {
  const LibraryTabs({super.key, required this.selected});

  /// 0 = decks, 1 = folders, 2 = audio.
  final int selected;

  @override
  Widget build(BuildContext context) {
    Widget tab(String text, int index, NavItem page) => Semantics(
      button: true,
      selected: selected == index,
      child: InkWell(
        onTap: selected == index
            ? null
            : () => askShell(context, ShellRequest(page: page)),
        child: Container(
          padding: const EdgeInsets.only(top: Space.sm, bottom: Space.sm),
          margin: const EdgeInsets.only(right: Space.lg),
          decoration: BoxDecoration(
            border: Border(
              bottom: BorderSide(
                color: selected == index
                    ? NauwooColors.accent
                    : Colors.transparent,
                width: 2,
              ),
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontWeight: selected == index ? FontWeight.w700 : FontWeight.w500,
              color: selected == index ? NauwooColors.ink : NauwooColors.muted,
            ),
          ),
        ),
      ),
    );
    return Wrap(
      children: [
        tab('Decks', 0, NavItem.dashboard),
        tab('Folders', 1, NavItem.folders),
        tab('Audio', 2, NavItem.podcasts),
      ],
    );
  }
}
