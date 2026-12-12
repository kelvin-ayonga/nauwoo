import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/tokens.dart';
import '../state/app_state.dart';
import '../theme/app_color_scheme.dart';
import '../theme/app_tokens.dart';
import 'nav_menu.dart';
import 'shortcuts_reference.dart' show modifierLabel;

/// One place you can go from the main navigation.
typedef _Dest = ({NavItem item, String label, IconData icon, IconData filled});

const _library = (
  item: NavItem.dashboard,
  label: 'Library',
  icon: Icons.menu_book_outlined,
  filled: Icons.menu_book,
);
const _cards = (
  item: NavItem.flashcards,
  label: 'Cards',
  icon: Icons.layers_outlined,
  filled: Icons.layers,
);
const _quizzes = (
  item: NavItem.quizzes,
  label: 'Quizzes',
  icon: Icons.checklist_outlined,
  filled: Icons.checklist,
);
const _focus = (
  item: NavItem.focus,
  label: 'Focus',
  icon: Icons.timer_outlined,
  filled: Icons.timer,
);
const _myDecks = (
  item: NavItem.myDecks,
  label: 'My decks',
  icon: Icons.local_library_outlined,
  filled: Icons.local_library,
);
const _analytics = (
  item: NavItem.analytics,
  label: 'Analytics',
  icon: Icons.bar_chart_outlined,
  filled: Icons.bar_chart,
);
const _settings = (
  item: NavItem.settings,
  label: 'Settings',
  icon: Icons.settings_outlined,
  filled: Icons.settings,
);

/// Phones: the five most used places (Material 3 allows 3 to 5).
const _compactDestinations = <_Dest>[
  _library,
  _cards,
  _quizzes,
  _focus,
  _analytics,
];

/// Tablets: a rail with every place.
const _mediumDestinations = <_Dest>[
  _library,
  _cards,
  _quizzes,
  _focus,
  _analytics,
  _settings,
];

/// Large windows: a drawer with every place and its full name.
const _expandedDestinations = <_Dest>[
  _library,
  _cards,
  _quizzes,
  _focus,
  _myDecks,
  _analytics,
  _settings,
];

/// Folders, Audio and the deck list are all part of the Library.
NavItem _group(NavItem i) => switch (i) {
  NavItem.folders || NavItem.podcasts || NavItem.myDecks => NavItem.dashboard,
  _ => i,
};

int? _indexOf(List<_Dest> list, NavItem selected) {
  final i = list.indexWhere((d) => d.item == selected);
  if (i >= 0) return i;
  final g = list.indexWhere((d) => d.item == _group(selected));
  return g >= 0 ? g : null;
}

/// A dot on Cards when cards are due.
Widget _cardsIcon(BuildContext context, Widget icon, int due) =>
    due > 0 ? Badge(smallSize: 8, child: icon) : icon;

/// Material 3 bottom navigation for compact windows (under 600dp).
class NavBar extends StatelessWidget {
  const NavBar({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.dueBadge,
  });
  final NavItem selected;
  final ValueChanged<NavItem> onSelect;
  final int dueBadge;

  @override
  Widget build(BuildContext context) {
    final list = _compactDestinations;
    final index = _indexOf(list, selected);
    return NavigationBar(
      selectedIndex: index ?? 0,
      indicatorColor: index == null ? Colors.transparent : null,
      onDestinationSelected: (i) => onSelect(list[i].item),
      destinations: [
        for (final d in list)
          NavigationDestination(
            icon: d.item == NavItem.flashcards
                ? _cardsIcon(context, Icon(d.icon), dueBadge)
                : Icon(d.icon),
            selectedIcon: d.item == NavItem.flashcards
                ? _cardsIcon(context, Icon(d.filled), dueBadge)
                : Icon(d.filled),
            label: d.label,
          ),
      ],
    );
  }
}

/// A view inside a destination that holds several: shown under it in the
/// drawer and in a small menu on the rail.
typedef _View = ({String label, IconData icon, bool on, VoidCallback go});

/// The Settings sections, in order.
const settingsSections = <({String label, IconData icon})>[
  (label: 'General', icon: Icons.tune),
  (label: 'AI models', icon: Icons.smart_toy_outlined),
  (label: 'Prompts', icon: Icons.edit_note),
];

/// The side navigation, collapsed to an icon rail by default and opened to a
/// Material 3 navigation drawer from the top bar's menu button (as in Gmail).
/// Library (All decks, Folders, Audio) and Settings (General, AI models,
/// Prompts) hold views: an expandable list in the drawer, a small menu on
/// the rail.
class NavRail extends StatefulWidget {
  const NavRail({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.dueBadge,
    this.expanded = false,
    this.settingsSection = 0,
    this.onSettingsSection,
  });
  final NavItem selected;
  final ValueChanged<NavItem> onSelect;

  /// Cards due, shown as a badge on Cards when above zero.
  final int dueBadge;

  /// False: an icon-only rail, out of the way. True: the full drawer with
  /// every name. The hamburger in the top bar switches between them.
  final bool expanded;

  /// Which Settings section is open, and how to change it.
  final int settingsSection;
  final ValueChanged<int>? onSettingsSection;

  @override
  State<NavRail> createState() => _NavRailState();
}

class _NavRailState extends State<NavRail> {
  final _menus = {
    NavItem.dashboard: MenuController(),
    NavItem.settings: MenuController(),
  };
  final _open = {NavItem.dashboard: true, NavItem.settings: true};

  NavItem get _selected => widget.selected;

  /// The views of a destination, or none when it has no views here.
  List<_View> _views(NavItem item) => switch (item) {
    NavItem.dashboard => [
      for (final v in const [
        (NavItem.dashboard, 'All decks', Icons.style_outlined),
        (NavItem.folders, 'Folders', Icons.folder_outlined),
        (NavItem.podcasts, 'Audio', Icons.headphones_outlined),
      ])
        (
          label: v.$2,
          icon: v.$3,
          on: _selected == v.$1,
          go: () => widget.onSelect(v.$1),
        ),
    ],
    NavItem.settings when widget.onSettingsSection != null => [
      for (var i = 0; i < settingsSections.length; i++)
        (
          label: settingsSections[i].label,
          icon: settingsSections[i].icon,
          on: _selected == NavItem.settings && widget.settingsSection == i,
          go: () {
            widget.onSettingsSection!(i);
            widget.onSelect(NavItem.settings);
          },
        ),
    ],
    _ => const [],
  };

  bool _holdsViews(NavItem item) => _views(item).isNotEmpty;

  /// Whether [item] is the page you are on, views included.
  bool _within(NavItem item) =>
      item == NavItem.dashboard ? _group(_selected) == item : _selected == item;

  Widget _icon(BuildContext context, _Dest d, {bool filled = false}) {
    final icon = Icon(filled ? d.filled : d.icon);
    return d.item == NavItem.flashcards
        ? _cardsIcon(context, icon, widget.dueBadge)
        : icon;
  }

  @override
  Widget build(BuildContext context) =>
      widget.expanded ? _drawer(context) : _rail(context);

  Widget _rail(BuildContext context) {
    final list = _mediumDestinations;
    final index = _indexOf(list, _selected);
    return DecoratedBox(
      decoration: BoxDecoration(
        border: Border(right: BorderSide(color: context.colors.outlineVariant)),
      ),
      child: NavigationRail(
        selectedIndex: index,
        onDestinationSelected: (i) {
          final d = list[i];
          if (!_holdsViews(d.item)) return widget.onSelect(d.item);
          if (!_within(d.item)) widget.onSelect(d.item);
          _menus[d.item]!.open();
        },
        groupAlignment: -1,
        labelType: NavigationRailLabelType.none,
        destinations: [
          for (final d in list)
            NavigationRailDestination(
              icon: _holdsViews(d.item)
                  ? _viewsMenu(context, d, filled: false)
                  : _icon(context, d),
              selectedIcon: _holdsViews(d.item)
                  ? _viewsMenu(context, d, filled: true)
                  : _icon(context, d, filled: true),
              label: Text(d.label),
              padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
            ),
        ],
      ),
    );
  }

  /// A destination's icon, anchoring the menu of its views.
  Widget _viewsMenu(BuildContext context, _Dest d, {required bool filled}) =>
      MenuAnchor(
        controller: _menus[d.item],
        alignmentOffset: const Offset(AppSpacing.xl, -AppSpacing.xl),
        menuChildren: [
          for (final v in _views(d.item))
            MenuItemButton(
              leadingIcon: Icon(v.icon),
              style: v.on
                  ? MenuItemButton.styleFrom(
                      backgroundColor: context.colors.secondaryContainer,
                    )
                  : null,
              onPressed: v.go,
              child: Text(v.label),
            ),
        ],
        child: Icon(filled ? d.filled : d.icon),
      );

  Widget _drawer(BuildContext context) {
    final list = _expandedDestinations;
    // With a destination open, its views carry the highlight, not the parent.
    final parentOpen = list.any(
      (d) => _holdsViews(d.item) && _within(d.item) && _open[d.item]!,
    );
    final index = parentOpen ? null : _indexOf(list, _selected);
    return SizedBox(
      width: 304,
      child: NavigationDrawer(
        selectedIndex: index,
        onDestinationSelected: (i) {
          final d = list[i];
          if (!_holdsViews(d.item)) return widget.onSelect(d.item);
          if (!_within(d.item)) {
            setState(() => _open[d.item] = true);
            widget.onSelect(d.item);
          } else {
            setState(() => _open[d.item] = !_open[d.item]!);
          }
        },
        children: [
          const SizedBox(height: AppSpacing.sm),
          for (final d in list) ...[
            NavigationDrawerDestination(
              icon: _icon(context, d),
              selectedIcon: _icon(context, d, filled: true),
              label: _holdsViews(d.item)
                  ? SizedBox(
                      width: 184,
                      child: Row(
                        children: [
                          Expanded(child: Text(d.label)),
                          Icon(
                            _open[d.item]!
                                ? Icons.expand_less
                                : Icons.expand_more,
                          ),
                        ],
                      ),
                    )
                  : Text(d.label),
            ),
            if (_holdsViews(d.item) && _open[d.item]!)
              for (final v in _views(d.item)) _viewTile(context, d.item, v),
          ],
        ],
      ),
    );
  }

  Widget _viewTile(BuildContext context, NavItem parent, _View v) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
    child: ListTile(
      key: ValueKey('nav-${parent.name}-${v.label}'),
      selected: v.on,
      selectedTileColor: context.colors.secondaryContainer,
      selectedColor: context.colors.onSecondaryContainer,
      shape: const StadiumBorder(),
      minTileHeight: 48,
      contentPadding: const EdgeInsets.only(
        left: AppSpacing.xl * 2,
        right: AppSpacing.md,
      ),
      title: Text(v.label, style: context.text.labelLarge),
      onTap: v.go,
    ),
  );
}

/// The top app bar of the medium and expanded layouts: wordmark, where you
/// are, search, streak and profile. A Material 3 small `AppBar`, so it takes
/// the tonal shift when content scrolls under it.
class TopBar extends StatelessWidget implements PreferredSizeWidget {
  const TopBar({
    super.key,
    required this.where,
    required this.streak,
    this.onSearch,
    this.onMenu,
    required this.onStreak,
    required this.onProfile,
  });

  /// Names the current page, e.g. "Library".
  final String where;
  final int streak;

  /// Null hides the search: it only belongs on the Library.
  final VoidCallback? onSearch;

  /// Collapses or expands the side navigation; null when there is none.
  final VoidCallback? onMenu;

  /// Opens the progress page.
  final VoidCallback onStreak;
  final VoidCallback onProfile;

  @override
  Size get preferredSize => const Size.fromHeight(64);

  @override
  Widget build(BuildContext context) {
    final roomy = MediaQuery.sizeOf(context).width >= Breakpoints.roomy;
    final keyboard = switch (Theme.of(context).platform) {
      TargetPlatform.macOS ||
      TargetPlatform.windows ||
      TargetPlatform.linux => true,
      _ => false,
    };
    return AppBar(
      automaticallyImplyLeading: false,
      leading: onMenu == null
          ? null
          : IconButton(
              tooltip: 'Main menu',
              icon: const Icon(Icons.menu),
              onPressed: onMenu,
            ),
      titleSpacing: onMenu == null ? AppSpacing.lg : AppSpacing.sm,
      title: Row(
        children: [
          const NauwooWordmark(size: 28),
          const SizedBox(width: AppSpacing.md),
          SizedBox(
            height: 28,
            child: VerticalDivider(
              width: 1,
              color: context.colors.outlineVariant,
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: Text(
              where,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: context.text.titleMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
      actions: [
        if (onSearch != null)
          IconButton(
            tooltip: keyboard
                ? 'Search everywhere  ${modifierLabel(context)} K'
                : 'Search everywhere',
            icon: const Icon(Icons.search),
            onPressed: onSearch,
          ),
        if (roomy)
          Tooltip(
            message: streak == 0
                ? 'Review a card today to start a streak.'
                : '$streak-day study streak. See your progress.',
            child: TextButton(
              onPressed: onStreak,
              child: Text(
                'Streak ${streak.toString().padLeft(2, '0')} '
                '${streak == 1 ? 'day' : 'days'}',
              ),
            ),
          ),
        IconButton(
          tooltip: 'Profile and settings',
          onPressed: onProfile,
          icon: CircleAvatar(
            radius: 16,
            backgroundColor: context.colors.secondaryContainer,
            child: Text(
              'G',
              style: context.text.labelLarge!.copyWith(
                color: context.colors.onSecondaryContainer,
              ),
            ),
          ),
        ),
        const SizedBox(width: AppSpacing.sm),
      ],
    );
  }
}

/// Count of cards due, for the shell.
int dueCount(BuildContext context) =>
    context.select<AppState, int>((s) => s.dueCards().length);
