import 'package:flutter/material.dart';

import '../core/theme.dart';
import '../core/tokens.dart';
import 'nav_menu.dart';
import 'shortcuts_reference.dart' show modifierLabel;

bool _hasKeyboard(BuildContext context) => switch (Theme.of(context).platform) {
  TargetPlatform.macOS ||
  TargetPlatform.windows ||
  TargetPlatform.linux => true,
  _ => false,
};

/// Top bar of the desktop layout: wordmark, where you are, search, streak and
/// profile. A hairline sits under it; nothing else frames the page.
class TopBar extends StatelessWidget {
  const TopBar({
    super.key,
    required this.where,
    required this.streak,
    this.onSearch,
    required this.onStreak,
    required this.onProfile,
  });

  /// Names the current page, e.g. "Library".
  final String where;
  final int streak;

  /// Null hides the search: it only belongs on the Library.
  final VoidCallback? onSearch;

  /// Opens the progress page.
  final VoidCallback onStreak;
  final VoidCallback onProfile;

  @override
  Widget build(BuildContext context) {
    final label = mono(color: NauwooColors.muted);
    final roomy = MediaQuery.sizeOf(context).width >= Breakpoints.roomy;
    // On a tablet the status bar sits over the top edge: keep clear of it.
    final inset = MediaQuery.viewPaddingOf(context).top;
    return Container(
      height: 64 + inset,
      padding: EdgeInsets.fromLTRB(Space.lg, inset, Space.lg, 0),
      decoration: const BoxDecoration(
        color: NauwooColors.paper,
        border: Border(bottom: BorderSide(color: NauwooColors.line)),
      ),
      child: Row(
        children: [
          NauwooWordmark(size: 28),
          const SizedBox(width: Space.md),
          Container(width: 1, height: 28, color: NauwooColors.line),
          const SizedBox(width: Space.md),
          Expanded(
            child: Text(
              'PERSONAL / ${where.toUpperCase()}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: label,
            ),
          ),
          if (onSearch != null) ...[
            Semantics(
              button: true,
              label: 'Search everywhere',
              child: InkWell(
                onTap: onSearch,
                borderRadius: BorderRadius.circular(Radii.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.sm,
                    vertical: Space.sm,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.search,
                        size: 20,
                        color: NauwooColors.ink,
                      ),
                      if (roomy) ...[
                        const SizedBox(width: Space.sm),
                        const Text(
                          'Search everywhere',
                          style: TextStyle(color: NauwooColors.muted),
                        ),
                        // The shortcut only means something with a keyboard.
                        if (_hasKeyboard(context)) ...[
                          const SizedBox(width: Space.sm),
                          Text('${modifierLabel(context)} K', style: label),
                        ],
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ],
          if (roomy) ...[
            const SizedBox(width: Space.lg),
            Tooltip(
              message: streak == 0
                  ? 'Review a card today to start a streak.'
                  : '$streak-day study streak. See your progress.',
              child: InkWell(
                onTap: onStreak,
                borderRadius: BorderRadius.circular(Radii.sm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: Space.sm),
                  child: Text(
                    'STREAK / ${streak.toString().padLeft(2, '0')} '
                    '${streak == 1 ? 'DAY' : 'DAYS'}',
                    style: label,
                  ),
                ),
              ),
            ),
          ],
          const SizedBox(width: Space.lg),
          Tooltip(
            message: 'Profile and settings',
            child: InkResponse(
              onTap: onProfile,
              radius: 22,
              child: CircleAvatar(
                radius: 16,
                backgroundColor: NauwooColors.tint,
                child: Text(
                  'G',
                  style: mono(
                    size: 12,
                    color: NauwooColors.ink,
                    spacing: 0,
                  ).copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The slim column of destinations down the left edge of the desktop layout.
class NavRail extends StatelessWidget {
  const NavRail({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.dueBadge,
  });
  final NavItem selected;
  final ValueChanged<NavItem> onSelect;

  /// Cards due, shown as a dot on Cards when above zero.
  final int dueBadge;

  static const _items = [
    (NavItem.dashboard, 'Library', Icons.menu_book_outlined, Icons.menu_book),
    (NavItem.flashcards, 'Cards', Icons.layers_outlined, Icons.layers),
    (NavItem.quizzes, 'Quizzes', Icons.checklist, Icons.checklist),
  ];

  @override
  Widget build(BuildContext context) => Container(
    width: 80,
    decoration: const BoxDecoration(
      color: NauwooColors.paper,
      border: Border(right: BorderSide(color: NauwooColors.line)),
    ),
    child: Column(
      children: [
        const SizedBox(height: Space.compact),
        for (final (item, label, icon, filled) in _items)
          _RailItem(
            label: label,
            icon: icon,
            selectedIcon: filled,
            // Folders and Audio are tabs of the Library.
            selected:
                selected == item ||
                (item == NavItem.dashboard &&
                    (selected == NavItem.folders ||
                        selected == NavItem.podcasts)),
            badge: item == NavItem.flashcards && dueBadge > 0,
            onTap: () => onSelect(item),
          ),
        const Spacer(),
        _RailIcon(
          tooltip: 'Settings',
          icon: Icons.tune,
          selected: selected == NavItem.settings,
          onTap: () => onSelect(NavItem.settings),
        ),
        const SizedBox(height: Space.md),
      ],
    ),
  );
}

/// The pill that holds a rail icon: filled when this is the current page,
/// faintly tinted under the pointer.
class _RailPill extends StatelessWidget {
  const _RailPill({
    required this.icon,
    required this.selected,
    required this.hovered,
    this.badge = false,
  });
  final IconData icon;
  final bool selected;
  final bool hovered;
  final bool badge;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      AnimatedContainer(
        duration: Motion.fast,
        curve: Motion.curve,
        width: 52,
        height: 30,
        decoration: BoxDecoration(
          color: selected
              ? NauwooColors.mint
              : hovered
              ? NauwooColors.tint
              : Colors.transparent,
          borderRadius: BorderRadius.circular(Radii.pill),
        ),
        child: Icon(
          icon,
          size: 22,
          color: selected ? NauwooColors.accentDeep : NauwooColors.muted,
        ),
      ),
      if (badge)
        const Positioned(
          top: 2,
          right: 8,
          child: CircleAvatar(radius: 4, backgroundColor: NauwooColors.accent),
        ),
    ],
  );
}

class _RailItem extends StatefulWidget {
  const _RailItem({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.selected,
    required this.onTap,
    this.badge = false,
  });
  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  @override
  State<_RailItem> createState() => _RailItemState();
}

class _RailItemState extends State<_RailItem> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.selected,
    label: widget.label,
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: Space.xs,
        vertical: Space.xs,
      ),
      child: InkWell(
        onTap: widget.onTap,
        onHover: (h) => setState(() => _hover = h),
        borderRadius: BorderRadius.circular(Radii.lg),
        splashFactory: NoSplash.splashFactory,
        hoverColor: Colors.transparent,
        highlightColor: Colors.transparent,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.xs),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _RailPill(
                icon: widget.selected ? widget.selectedIcon : widget.icon,
                selected: widget.selected,
                hovered: _hover,
                badge: widget.badge,
              ),
              const SizedBox(height: Space.xs),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.label,
                  style:
                      mono(
                        size: 10,
                        spacing: 0,
                        color: widget.selected
                            ? NauwooColors.ink
                            : NauwooColors.muted,
                      ).copyWith(
                        fontWeight: widget.selected
                            ? FontWeight.w700
                            : FontWeight.w400,
                      ),
                ),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _RailIcon extends StatefulWidget {
  const _RailIcon({
    required this.tooltip,
    required this.icon,
    required this.onTap,
    this.selected = false,
  });
  final String tooltip;
  final IconData icon;
  final VoidCallback onTap;
  final bool selected;

  @override
  State<_RailIcon> createState() => _RailIconState();
}

class _RailIconState extends State<_RailIcon> {
  bool _hover = false;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: widget.selected,
    label: widget.tooltip,
    child: Tooltip(
      message: widget.tooltip,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: Space.xs),
        child: InkWell(
          onTap: widget.onTap,
          onHover: (h) => setState(() => _hover = h),
          borderRadius: BorderRadius.circular(Radii.pill),
          splashFactory: NoSplash.splashFactory,
          hoverColor: Colors.transparent,
          highlightColor: Colors.transparent,
          child: _RailPill(
            icon: widget.icon,
            selected: widget.selected,
            hovered: _hover,
          ),
        ),
      ),
    ),
  );
}
