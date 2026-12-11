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
    required this.onSearch,
    required this.onProfile,
  });

  /// Names the current page, e.g. "Library".
  final String where;
  final int streak;
  final VoidCallback onSearch;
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
                    const Icon(Icons.search, size: 20, color: NauwooColors.ink),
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
          if (roomy) ...[
            const SizedBox(width: Space.lg),
            Tooltip(
              message: streak == 0
                  ? 'Review a card today to start a streak.'
                  : '$streak-day study streak',
              child: Text(
                'STREAK / ${streak.toString().padLeft(2, '0')} '
                '${streak == 1 ? 'DAY' : 'DAYS'}',
                style: label,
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
    required this.onHelp,
  });
  final NavItem selected;
  final ValueChanged<NavItem> onSelect;

  /// Cards due, shown as a dot on Cards when above zero.
  final int dueBadge;
  final VoidCallback onHelp;

  static const _items = [
    (NavItem.dashboard, 'Library', Icons.menu_book_outlined),
    (NavItem.flashcards, 'Cards', Icons.layers_outlined),
    (NavItem.quizzes, 'Quizzes', Icons.checklist),
    (NavItem.podcasts, 'Audio', Icons.headphones),
    (NavItem.folders, 'Folders', Icons.folder_outlined),
    (NavItem.analytics, 'Insights', Icons.bar_chart),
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
        const SizedBox(height: Space.sm + 4),
        for (final (item, label, icon) in _items)
          _RailItem(
            label: label,
            icon: icon,
            selected: selected == item,
            badge: item == NavItem.flashcards && dueBadge > 0,
            onTap: () => onSelect(item),
          ),
        const Spacer(),
        _RailIcon(
          tooltip: 'Help and feedback',
          icon: Icons.help_outline,
          onTap: onHelp,
        ),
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

class _RailItem extends StatelessWidget {
  const _RailItem({
    required this.label,
    required this.icon,
    required this.selected,
    required this.onTap,
    this.badge = false,
  });
  final String label;
  final IconData icon;
  final bool selected;
  final bool badge;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: selected,
    label: label,
    child: Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(Radii.lg),
        child: AnimatedContainer(
          duration: Motion.fast,
          constraints: const BoxConstraints(minHeight: 56),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: selected ? NauwooColors.tint : Colors.transparent,
            borderRadius: BorderRadius.circular(Radii.lg),
          ),
          child: Stack(
            alignment: Alignment.center,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(
                    icon,
                    size: 22,
                    color: selected ? NauwooColors.ink : NauwooColors.muted,
                  ),
                  const SizedBox(height: 4),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: mono(
                        size: 10,
                        spacing: 0,
                        color: selected ? NauwooColors.ink : NauwooColors.muted,
                      ),
                    ),
                  ),
                ],
              ),
              if (badge)
                const Positioned(
                  top: 8,
                  right: 16,
                  child: CircleAvatar(
                    radius: 4,
                    backgroundColor: NauwooColors.accent,
                  ),
                ),
            ],
          ),
        ),
      ),
    ),
  );
}

class _RailIcon extends StatelessWidget {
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
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: IconButton(
      tooltip: tooltip,
      onPressed: onTap,
      style: IconButton.styleFrom(
        backgroundColor: selected ? NauwooColors.tint : Colors.transparent,
        foregroundColor: selected ? NauwooColors.ink : NauwooColors.muted,
      ),
      icon: Icon(icon, size: 22),
    ),
  );
}
