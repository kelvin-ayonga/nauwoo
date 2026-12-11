import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/theme.dart';
import '../state/app_state.dart';
import 'folders_tab.dart' show openFolder;
import 'library_screen.dart' show openDeck;
import 'nav_menu.dart';

/// One thing the palette can do.
class _Entry {
  _Entry(this.icon, this.title, this.subtitle, this.run);
  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback run;
}

/// Quick switcher (Cmd/Ctrl+K): type to jump to a page, deck or folder, or
/// start an action.
Future<void> showCommandPalette(
  BuildContext context, {
  required ValueChanged<NavItem> go,
  required VoidCallback newDeck,
  required VoidCallback newFolder,
  required VoidCallback importDeck,
}) => showDialog<void>(
  context: context,
  barrierColor: Colors.black.withValues(alpha: 0.4),
  builder: (_) => ChangeNotifierProvider.value(
    value: context.read<AppState>(),
    child: CommandPalette(
      host: context,
      go: go,
      newDeck: newDeck,
      newFolder: newFolder,
      importDeck: importDeck,
    ),
  ),
);

class CommandPalette extends StatefulWidget {
  const CommandPalette({
    super.key,
    required this.host,
    required this.go,
    required this.newDeck,
    required this.newFolder,
    required this.importDeck,
  });

  /// The page the palette was opened from; decks and folders open there.
  final BuildContext host;
  final ValueChanged<NavItem> go;
  final VoidCallback newDeck;
  final VoidCallback newFolder;
  final VoidCallback importDeck;

  @override
  State<CommandPalette> createState() => _CommandPaletteState();
}

class _CommandPaletteState extends State<CommandPalette> {
  final _query = TextEditingController();
  final _scroll = ScrollController();
  int _selected = 0;

  @override
  void dispose() {
    _query.dispose();
    _scroll.dispose();
    super.dispose();
  }

  List<_Entry> _entries(AppState s) {
    final nav = Navigator.of(context);
    final root = widget.host;
    void close() => nav.pop();
    final all = <_Entry>[
      _Entry(Icons.add, 'Create deck', 'Action', () {
        close();
        widget.newDeck();
      }),
      _Entry(Icons.create_new_folder_outlined, 'New folder', 'Action', () {
        close();
        widget.newFolder();
      }),
      _Entry(Icons.file_open_outlined, 'Import deck file…', 'Action', () {
        close();
        widget.importDeck();
      }),
      for (final i in NavItem.values)
        _Entry(i.icon, i.label, 'Go to page', () {
          close();
          widget.go(i);
        }),
      for (final m in s.materials)
        _Entry(Icons.style_outlined, m.title, 'Deck', () {
          close();
          if (root.mounted) openDeck(root, m.id);
        }),
      for (final f in s.sortedFolders)
        _Entry(Icons.folder_outlined, f.name, 'Folder', () {
          close();
          if (root.mounted) openFolder(root, f.id);
        }),
    ];
    final q = _query.text.trim().toLowerCase();
    if (q.isEmpty) return all;
    // Titles that start with the text first, then ones that contain it.
    final starts = all.where((e) => e.title.toLowerCase().startsWith(q));
    final has = all.where(
      (e) =>
          !e.title.toLowerCase().startsWith(q) &&
          e.title.toLowerCase().contains(q),
    );
    return [...starts, ...has];
  }

  KeyEventResult _onKey(FocusNode node, KeyEvent e, int count) {
    if (e is! KeyDownEvent && e is! KeyRepeatEvent) {
      return KeyEventResult.ignored;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowDown) {
      setState(() => _selected = count == 0 ? 0 : (_selected + 1) % count);
      return KeyEventResult.handled;
    }
    if (e.logicalKey == LogicalKeyboardKey.arrowUp) {
      setState(
        () => _selected = count == 0 ? 0 : (_selected - 1 + count) % count,
      );
      return KeyEventResult.handled;
    }
    return KeyEventResult.ignored;
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final entries = _entries(s);
    final sel = entries.isEmpty ? 0 : _selected.clamp(0, entries.length - 1);
    return Dialog(
      alignment: const Alignment(0, -0.5),
      backgroundColor: NauwooColors.paper,
      insetPadding: const EdgeInsets.all(Space.lg),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560, maxHeight: 460),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Focus(
              onKeyEvent: (n, e) => _onKey(n, e, entries.length),
              child: TextField(
                key: const ValueKey('palette-input'),
                controller: _query,
                autofocus: true,
                textInputAction: TextInputAction.go,
                onChanged: (_) => setState(() => _selected = 0),
                onSubmitted: (_) {
                  if (entries.isNotEmpty) entries[sel].run();
                },
                decoration: const InputDecoration(
                  hintText: 'Search decks, folders and pages…',
                  prefixIcon: Icon(Icons.search),
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.symmetric(vertical: Space.md),
                ),
              ),
            ),
            const Divider(height: 1),
            Flexible(
              child: entries.isEmpty
                  ? const Padding(
                      padding: EdgeInsets.all(Space.lg),
                      child: Text(
                        'Nothing matches that.',
                        style: TextStyle(color: NauwooColors.muted),
                      ),
                    )
                  : ListView.builder(
                      controller: _scroll,
                      shrinkWrap: true,
                      itemCount: entries.length,
                      itemBuilder: (_, i) => ListTile(
                        dense: true,
                        selected: i == sel,
                        selectedTileColor: NauwooColors.tint.withValues(
                          alpha: 0.6,
                        ),
                        leading: Icon(entries[i].icon, size: 20),
                        title: Text(
                          entries[i].title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        trailing: Text(
                          entries[i].subtitle,
                          style: const TextStyle(
                            color: NauwooColors.muted,
                            fontSize: 12,
                          ),
                        ),
                        onTap: entries[i].run,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
