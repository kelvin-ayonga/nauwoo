import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'nav_menu.dart';

/// App-wide actions that keyboard shortcuts and the macOS menu bar trigger.
/// The home screen registers the real behaviour; until then they do nothing.
class AppCommands {
  VoidCallback? _newDeck;
  VoidCallback? _newFolder;
  VoidCallback? _find;
  ValueChanged<NavItem>? _go;
  VoidCallback? _importDeck;

  void attach({
    required VoidCallback newDeck,
    required VoidCallback newFolder,
    required VoidCallback find,
    required ValueChanged<NavItem> go,
    VoidCallback? importDeck,
  }) {
    _importDeck = importDeck;
    _newDeck = newDeck;
    _newFolder = newFolder;
    _find = find;
    _go = go;
  }

  void detach() {
    _newDeck = _newFolder = _find = _importDeck = null;
    _go = null;
  }

  void newDeck() => _newDeck?.call();
  void newFolder() => _newFolder?.call();
  void find() => _find?.call();
  void importDeck() => _importDeck?.call();
  void go(NavItem item) => _go?.call(item);
}

bool get _isMac => !kIsWeb && defaultTargetPlatform == TargetPlatform.macOS;

/// Menu items that get a number shortcut, in order (Cmd/Ctrl + 1, 2, …).
const _numbered = [
  NavItem.dashboard,
  NavItem.flashcards,
  NavItem.focus,
  NavItem.folders,
];

const _digits = [
  LogicalKeyboardKey.digit1,
  LogicalKeyboardKey.digit2,
  LogicalKeyboardKey.digit3,
  LogicalKeyboardKey.digit4,
];

SingleActivator _primary(LogicalKeyboardKey key, {bool shift = false}) =>
    SingleActivator(key, meta: _isMac, control: !_isMac, shift: shift);

/// Keyboard shortcuts for platforms without a native menu bar (Windows,
/// Linux, and our tests). On macOS the menu bar owns the same shortcuts.
Map<ShortcutActivator, VoidCallback> appShortcutBindings(AppCommands c) => {
  _primary(LogicalKeyboardKey.keyN): c.newDeck,
  _primary(LogicalKeyboardKey.keyN, shift: true): c.newFolder,
  _primary(LogicalKeyboardKey.keyF): c.find,
  _primary(LogicalKeyboardKey.keyO): c.importDeck,
  for (var i = 0; i < _numbered.length; i++)
    _primary(_digits[i]): () => c.go(_numbered[i]),
};

class AppShortcuts extends StatelessWidget {
  const AppShortcuts({super.key, required this.commands, required this.child});
  final AppCommands commands;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (_isMac) return child;
    return CallbackShortcuts(
      bindings: appShortcutBindings(commands),
      // Something must hold focus for shortcuts to reach this subtree.
      child: Focus(autofocus: true, child: child),
    );
  }
}

/// The macOS menu bar. Does nothing on other platforms.
class AppMenuBar extends StatelessWidget {
  const AppMenuBar({super.key, required this.commands, required this.child});
  final AppCommands commands;
  final Widget child;

  @override
  Widget build(BuildContext context) => _isMac
      ? PlatformMenuBar(menus: buildAppMenus(commands), child: child)
      : child;
}

List<PlatformMenuItem> buildAppMenus(AppCommands c) => [
  PlatformMenu(
    label: 'Nauwoo',
    menus: [
      if (PlatformProvidedMenuItem.hasMenu(PlatformProvidedMenuItemType.about))
        const PlatformProvidedMenuItem(
          type: PlatformProvidedMenuItemType.about,
        ),
      PlatformMenuItemGroup(
        members: [
          if (PlatformProvidedMenuItem.hasMenu(
            PlatformProvidedMenuItemType.servicesSubmenu,
          ))
            const PlatformProvidedMenuItem(
              type: PlatformProvidedMenuItemType.servicesSubmenu,
            ),
        ],
      ),
      PlatformMenuItemGroup(
        members: [
          for (final t in [
            PlatformProvidedMenuItemType.hide,
            PlatformProvidedMenuItemType.hideOtherApplications,
            PlatformProvidedMenuItemType.showAllApplications,
          ])
            if (PlatformProvidedMenuItem.hasMenu(t))
              PlatformProvidedMenuItem(type: t),
        ],
      ),
      if (PlatformProvidedMenuItem.hasMenu(PlatformProvidedMenuItemType.quit))
        const PlatformProvidedMenuItem(type: PlatformProvidedMenuItemType.quit),
    ],
  ),
  PlatformMenu(
    label: 'File',
    menus: [
      PlatformMenuItem(
        label: 'New Deck',
        shortcut: _primary(LogicalKeyboardKey.keyN),
        onSelected: c.newDeck,
      ),
      PlatformMenuItem(
        label: 'New Folder',
        shortcut: _primary(LogicalKeyboardKey.keyN, shift: true),
        onSelected: c.newFolder,
      ),
      PlatformMenuItem(
        label: 'Import Deck…',
        shortcut: _primary(LogicalKeyboardKey.keyO),
        onSelected: c.importDeck,
      ),
    ],
  ),
  PlatformMenu(
    label: 'View',
    menus: [
      PlatformMenuItem(
        label: 'Find',
        shortcut: _primary(LogicalKeyboardKey.keyF),
        onSelected: c.find,
      ),
      PlatformMenuItemGroup(
        members: [
          for (var i = 0; i < _numbered.length; i++)
            PlatformMenuItem(
              label: _numbered[i].label,
              shortcut: _primary(_digits[i]),
              onSelected: () => c.go(_numbered[i]),
            ),
        ],
      ),
      if (PlatformProvidedMenuItem.hasMenu(
        PlatformProvidedMenuItemType.toggleFullScreen,
      ))
        const PlatformProvidedMenuItem(
          type: PlatformProvidedMenuItemType.toggleFullScreen,
        ),
    ],
  ),
  PlatformMenu(
    label: 'Window',
    menus: [
      for (final t in [
        PlatformProvidedMenuItemType.minimizeWindow,
        PlatformProvidedMenuItemType.zoomWindow,
        PlatformProvidedMenuItemType.arrangeWindowsInFront,
      ])
        if (PlatformProvidedMenuItem.hasMenu(t))
          PlatformProvidedMenuItem(type: t),
    ],
  ),
];
