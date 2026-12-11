import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../core/dark_mode.dart';
import '../core/theme.dart';
import '../state/app_state.dart';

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

const _menuBackground = NauwooColors.panel;
const _selectedBackground = NauwooColors.tint;
const _menuText = Color(0xFF6B6560);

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
          style: TextStyle(color: NauwooColors.accent),
        ),
      ],
    ),
    style: TextStyle(
      fontSize: size,
      fontWeight: FontWeight.w600,
      color: NauwooColors.ink,
      letterSpacing: -0.5,
    ),
  );
}

/// The app's main menu: permanent sidebar on tablets, drawer on phones.
class NavMenu extends StatelessWidget {
  const NavMenu({
    super.key,
    required this.selected,
    required this.onSelect,
    required this.onCreateDeck,
    required this.onSoon,
    this.onSearch,
    this.onToggleDark,
  });

  /// Switches between light and dark mode.
  final VoidCallback? onToggleDark;

  /// Opens the quick switcher.
  final VoidCallback? onSearch;

  final NavItem selected;
  final ValueChanged<NavItem> onSelect;
  final VoidCallback onCreateDeck;

  /// Called with a feature name for items that are not built yet.
  final ValueChanged<String> onSoon;

  @override
  Widget build(BuildContext context) => ColoredBox(
    color: _menuBackground,
    child: SafeArea(
      child: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              20,
              Space.sm,
              Space.sm,
              Space.sm,
            ),
            child: Row(children: [NauwooWordmark(), const Spacer()]),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.md,
              Space.md,
              Space.md,
              Space.sm,
            ),
            child: _CreateDeckButton(onTap: onCreateDeck),
          ),
          Expanded(
            // One scrolling block: on short screens it scrolls, on tall ones
            // the spacer pushes Dark mode and Help to the bottom.
            child: CustomScrollView(
              slivers: [
                SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(
                      Space.md,
                      Space.xs,
                      Space.md,
                      Space.sm,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (onSearch != null)
                          _NavTile(
                            icon: Icons.search,
                            label: 'Search',
                            onTap: onSearch!,
                            trailing: Text(
                              Theme.of(context).platform == TargetPlatform.macOS
                                  ? '⌘K'
                                  : 'Ctrl K',
                              style: const TextStyle(
                                fontSize: 12,
                                color: NauwooColors.muted,
                              ),
                            ),
                          ),
                        _NavTile(
                          icon: Icons.mic_none,
                          label: 'Record audio',
                          onTap: () => onSoon('Record audio'),
                        ),
                        const _SectionLabel('Learning'),
                        _item(context, NavItem.dashboard),
                        _item(context, NavItem.flashcards, showDue: true),
                        _item(context, NavItem.quizzes),
                        _item(context, NavItem.podcasts),
                        _item(context, NavItem.focus),
                        const _SectionLabel('Library'),
                        _item(context, NavItem.folders),
                        _item(context, NavItem.myDecks),
                        const _SectionLabel('Insights'),
                        _item(context, NavItem.analytics),
                        const Spacer(),
                        const SizedBox(height: Space.compact),
                        ValueListenableBuilder<bool>(
                          valueListenable: darkMode,
                          builder: (context, dark, _) => _NavTile(
                            icon: dark
                                ? Icons.light_mode_outlined
                                : Icons.dark_mode_outlined,
                            label: dark ? 'Light mode' : 'Dark mode',
                            onTap: onToggleDark ?? () {},
                          ),
                        ),
                        _NavTile(
                          icon: Icons.support_outlined,
                          label: 'Help & feedback',
                          onTap: () => onSoon('Help & feedback'),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 16),
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, Space.sm, Space.md),
            child: Row(
              children: [
                const CircleAvatar(
                  radius: 20,
                  backgroundColor: NauwooColors.accent,
                  child: Text(
                    'G',
                    style: TextStyle(
                      color: Colors.white,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: Space.compact),
                const Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Guest',
                        style: TextStyle(fontWeight: FontWeight.w700),
                      ),
                      Text(
                        'Sign in coming soon',
                        style: TextStyle(color: _menuText, fontSize: 14),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: 'Settings',
                  onPressed: () => onSelect(NavItem.settings),
                  icon: const Icon(Icons.settings_outlined, color: _menuText),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );

  Widget _item(BuildContext context, NavItem item, {bool showDue = false}) {
    Widget? trailing;
    if (showDue) {
      final due = context.select<AppState, int>((s) => s.dueCards().length);
      if (due > 0) trailing = _CountBadge(due);
    }
    return _NavTile(
      icon: item.icon,
      label: item.label,
      selected: item == selected,
      trailing: trailing,
      onTap: () => onSelect(item),
    );
  }
}

class _CreateDeckButton extends StatelessWidget {
  const _CreateDeckButton({required this.onTap});
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Material(
    borderRadius: BorderRadius.circular(Radii.lg),
    clipBehavior: Clip.antiAlias,
    color: Colors.transparent,
    child: Ink(
      decoration: const BoxDecoration(color: NauwooColors.accent),
      child: InkWell(
        onTap: onTap,
        child: const SizedBox(
          height: Space.xxl,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.add, color: Colors.white),
              SizedBox(width: Space.sm),
              Flexible(
                child: Text(
                  'Create deck',
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w700,
                    fontSize: 16,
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

class _SectionLabel extends StatelessWidget {
  const _SectionLabel(this.text);
  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(
      Space.compact,
      Space.compact,
      Space.compact,
      Space.xs,
    ),
    child: Text(
      text,
      style: const TextStyle(
        fontSize: 13,
        fontWeight: FontWeight.w600,
        color: NauwooColors.muted,
      ),
    ),
  );
}

class _NavTile extends StatelessWidget {
  const _NavTile({
    required this.icon,
    required this.label,
    required this.onTap,
    this.selected = false,
    this.trailing,
  });
  final IconData icon;
  final String label;
  final VoidCallback onTap;
  final bool selected;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final color = selected ? NauwooColors.accent : _menuText;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Material(
        color: selected ? _selectedBackground : Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.lg),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.lg),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: Space.compact,
              vertical: Space.compact,
            ),
            child: Row(
              children: [
                Icon(icon, size: 22, color: color),
                const SizedBox(width: Space.compact),
                Expanded(
                  child: Text(
                    label,
                    style: TextStyle(
                      color: color,
                      fontSize: 16,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                ?trailing,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CountBadge extends StatelessWidget {
  const _CountBadge(this.count);
  final int count;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: Space.sm, vertical: 2),
    decoration: BoxDecoration(
      color: NauwooColors.accent,
      borderRadius: BorderRadius.circular(Radii.card),
    ),
    child: Text(
      '$count',
      style: const TextStyle(
        color: Colors.white,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
  );
}
