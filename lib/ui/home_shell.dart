import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/appearance.dart';
import '../core/dark_mode.dart';
import '../core/layout.dart';
import '../data/prefs.dart';
import 'command_palette.dart';

import '../state/app_state.dart';

import 'package:provider/provider.dart';

import 'app_commands.dart';
import 'desktop_chrome.dart';
import 'desk.dart' show shellRequests;
import 'settings_page.dart';
import 'shortcuts_reference.dart';
import 'create_material_sheet.dart';
import 'library_page.dart';
import 'woo_flows.dart';
import '../services/open_file.dart';

import 'package:desktop_drop/desktop_drop.dart';

import '../services/speech.dart';
import 'analytics_page.dart';
import 'flashcards_page.dart';
import 'focus_screen.dart';
import 'my_decks_page.dart';
import 'quizzes_page.dart';
import 'folders_tab.dart';
import 'nav_menu.dart';

/// Screens at least this wide get the permanent sidebar; narrower ones a drawer.
const double kSidebarBreakpoint = 800;

/// Desktop windows keep the sidebar down to this width.
const double kDesktopSidebarBreakpoint = 560;

/// App frame: a permanent sidebar on tablets, a drawer on phones.
class HomeShell extends StatefulWidget {
  const HomeShell({
    super.key,
    this.initialItem,
    this.commands,
    this.speech,
    this.prefs,
  });

  /// Page to open on; defaults to the one open last time, else Dashboard.
  final NavItem? initialItem;

  /// Where the last page and sidebar state are remembered.
  final Prefs? prefs;

  /// Where keyboard shortcuts and the menu bar send their actions.
  final AppCommands? commands;

  /// Replaces the device voice for podcasts (tests).
  final SpeechService? speech;

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  late final Prefs _prefs = widget.prefs ?? MemoryPrefs();
  late NavItem _item =
      widget.initialItem ??
      NavItem.values.asNameMap()[_prefs['page']] ??
      NavItem.dashboard;
  final _library = GlobalKey<LibraryPageState>();
  late final AppCommands _commands = widget.commands ?? AppCommands();
  bool _sheetOpen = false;
  StreamSubscription<String>? _notices;

  @override
  void initState() {
    super.initState();
    _commands.attach(
      newDeck: _newDeck,
      newFolder: _newFolder,
      find: _find,
      go: _select,
      importDeck: _importDeck,
    );
    shellRequests.addListener(_onShellRequest);
    OpenFileChannel.listen((path) {
      if (mounted) _importDeck(path);
    });
    _notices = context.read<AppState>().notices.listen((message) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(SnackBar(content: Text(message)));
    });
  }

  /// A page pushed over the shell asked for a page, or the palette.
  void _onShellRequest() {
    final r = shellRequests.value;
    if (r == null || !mounted) return;
    shellRequests.value = null;
    if (r.page != null) _select(r.page!);
    if (r.palette) _openPalette();
  }

  @override
  void dispose() {
    shellRequests.removeListener(_onShellRequest);
    _notices?.cancel();
    _commands.detach();
    super.dispose();
  }

  Future<void> _newDeck() async {
    if (_sheetOpen) return;
    _sheetOpen = true;
    try {
      await showCreateMaterialSheet(context);
    } finally {
      _sheetOpen = false;
    }
  }

  Future<void> _importDeck([String? path]) async {
    await importWooFlow(context, path: path);
  }

  Future<void> _newFolder() async {
    _select(NavItem.folders);
    await createFolderFlow(context);
  }

  void _find() {
    // Search lives on the dashboard; show it first if another page is open.
    if (_page != 0) _select(NavItem.dashboard);
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _library.currentState?.focusSearch(),
    );
  }

  /// Which page in the stack each menu item shows. Dashboard and Folders
  /// share one page (Folders opens its second tab).
  int get _page => switch (_item) {
    NavItem.dashboard || NavItem.folders || NavItem.podcasts => 0,
    NavItem.flashcards => 1,
    NavItem.focus => 2,
    NavItem.quizzes => 3,
    NavItem.analytics => 4,
    NavItem.myDecks => 5,
    NavItem.settings => 6,
  };

  void _select(NavItem item) {
    setState(() => _item = item);
    _prefs['page'] = item.name;
  }

  void _openPalette() {
    showCommandPalette(
      context,
      go: _select,
      newDeck: _newDeck,
      newFolder: _newFolder,
      importDeck: _importDeck,
    );
  }

  void _onDashboardTab(int tab) {
    // Keep the highlighted menu item in step with the visible tab.
    if (tab == 2) {
      _select(NavItem.podcasts);
    } else if (tab == 1) {
      _select(NavItem.folders);
    } else if (_item == NavItem.folders) {
      _select(NavItem.dashboard);
    }
  }

  void _soon(String feature) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text('$feature is coming soon.')));
  }

  void _toggleListPane() => setListOpen(_prefs, !libraryListOpen.value);

  Widget _menu({required bool closeDrawer}) => NavMenu(
    selected: _item,
    onToggleDark: () {
      setDark(_prefs, !darkMode.value);
    },
    onSearch: () {
      if (closeDrawer) Navigator.of(context).pop();
      _openPalette();
    },
    onSelect: (i) {
      if (closeDrawer) Navigator.of(context).pop();
      _select(i);
    },
    onCreateDeck: () {
      if (closeDrawer) Navigator.of(context).pop();
      _newDeck();
    },
    onSoon: (f) {
      if (closeDrawer) Navigator.of(context).pop();
      _soon(f);
    },
  );

  @override
  Widget build(BuildContext context) {
    final shell = _shell(context);
    if (!isDesktop) return shell;
    // Dropping a .woo file anywhere on the window imports it.
    return DropTarget(
      onDragDone: (d) {
        final deck = d.files
            .map((f) => f.path)
            .where((p) => p.toLowerCase().endsWith('.woo'))
            .firstOrNull;
        if (deck != null) _importDeck(deck);
      },
      child: shell,
    );
  }

  Widget _shell(BuildContext context) {
    // Desktop windows can be narrow; they still get the sidebar.
    final wide =
        MediaQuery.sizeOf(context).width >=
        (isDesktop ? kDesktopSidebarBreakpoint : kSidebarBreakpoint);
    final app = context.watch<AppState>();
    final pages = IndexedStack(
      index: _page,
      children: [
        LibraryPage(
          key: _library,
          prefs: _prefs,
          go: _select,
          tab: switch (_item) {
            NavItem.folders => 1,
            NavItem.podcasts => 2,
            _ => 0,
          },
          speech: widget.speech,
          onTabChanged: _onDashboardTab,
          showCreateButton: !wide,
        ),
        const FlashcardsPage(),
        const FocusScreen(),
        const QuizzesPage(),
        const AnalyticsPage(),
        const MyDecksPage(),
        SettingsPage(prefs: _prefs),
      ],
    );

    if (wide) {
      final mac = Theme.of(context).platform == TargetPlatform.macOS;
      return CallbackShortcuts(
        bindings: {
          SingleActivator(LogicalKeyboardKey.keyB, meta: mac, control: !mac):
              _toggleListPane,
          SingleActivator(LogicalKeyboardKey.keyK, meta: mac, control: !mac):
              _openPalette,
          SingleActivator(
            LogicalKeyboardKey.comma,
            meta: mac,
            control: !mac,
          ): () =>
              _select(NavItem.settings),
          SingleActivator(
            LogicalKeyboardKey.slash,
            meta: mac,
            control: !mac,
          ): () =>
              showShortcuts(context),
        },
        child: Focus(
          autofocus: true,
          child: Scaffold(
            body: Column(
              children: [
                TopBar(
                  where: _item.label,
                  streak: app.streak,
                  // Search belongs to the Library; elsewhere it only distracts.
                  onSearch:
                      _item == NavItem.dashboard ||
                          _item == NavItem.folders ||
                          _item == NavItem.podcasts
                      ? _openPalette
                      : null,
                  onStreak: () => _select(NavItem.analytics),
                  onProfile: () => _select(NavItem.settings),
                ),
                Expanded(
                  child: Row(
                    children: [
                      NavRail(
                        selected: _item,
                        onSelect: _select,
                        dueBadge: app.dueCards().length,
                      ),
                      Expanded(
                        // Pages lay out against the space beside the rail, not
                        // the whole screen, so their width caps stay correct.
                        child: LayoutBuilder(
                          builder: (context, box) => MediaQuery(
                            data: MediaQuery.of(
                              context,
                            ).copyWith(size: Size(box.maxWidth, box.maxHeight)),
                            child: pages,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final mac = Theme.of(context).platform == TargetPlatform.macOS;
    return CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.keyK, meta: mac, control: !mac):
            _openPalette,
        SingleActivator(
          LogicalKeyboardKey.comma,
          meta: mac,
          control: !mac,
        ): () =>
            _select(NavItem.settings),
        SingleActivator(
          LogicalKeyboardKey.slash,
          meta: mac,
          control: !mac,
        ): () =>
            showShortcuts(context),
      },
      child: Scaffold(
        appBar: AppBar(
          title: NauwooWordmark(size: 24),
          actions: [
            IconButton(
              tooltip: 'Search',
              icon: const Icon(Icons.search),
              onPressed: _openPalette,
            ),
          ],
        ),
        drawer: Drawer(
          width: 300,
          backgroundColor: Colors.transparent,
          child: _menu(closeDrawer: true),
        ),
        body: SafeArea(child: pages),
      ),
    );
  }
}
