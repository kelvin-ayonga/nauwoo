import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../domain/models.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'create_material_sheet.dart';
import 'library_screen.dart';
import '../theme/app_color_scheme.dart';

/// Every deck, with search, folder and source filters, and grid or list view.
class MyDecksPage extends StatefulWidget {
  const MyDecksPage({super.key});
  @override
  State<MyDecksPage> createState() => _MyDecksPageState();
}

class _MyDecksPageState extends State<MyDecksPage> {
  static const sources = ['PDF', 'Image', 'Text', 'Audio', 'Video'];
  final _search = TextEditingController();
  Folder? _folder;
  String? _source;
  bool _grid = true;

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final q = _search.text.trim().toLowerCase();
    final decks = [
      for (final m in s.materials)
        if ((q.isEmpty || m.title.toLowerCase().contains(q)) &&
            (_folder == null || m.folderIds.contains(_folder!.id)) &&
            (_source == null || m.kind.source == _source))
          m,
    ];
    final filtered = q.isNotEmpty || _folder != null || _source != null;
    return PageBody(
      children: [
        PageHeader(
          title: 'My Decks',
          subtitle: 'All your study decks in one place.',
          action: FilledButton.icon(
            onPressed: () => showCreateMaterialSheet(context),
            icon: const Icon(Icons.add, size: 18),
            label: const Text('Create deck'),
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, Control.height),
              backgroundColor: context.colors.primary,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(Radii.card),
              ),
            ),
          ),
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 360,
              child: SearchBox(
                controller: _search,
                hint: 'Search decks…',
                onChanged: (_) => setState(() {}),
              ),
            ),
            FilterDropdown<Folder>(
              allLabel: 'All folders',
              options: s.sortedFolders,
              value: _folder,
              onChanged: (f) => setState(() => _folder = f),
              labelOf: (f) => f.name,
            ),
            FilterDropdown<String>(
              allLabel: 'All sources',
              options: sources,
              value: _source,
              onChanged: (v) => setState(() => _source = v),
              labelOf: (v) => v,
            ),
            _viewToggle(),
          ],
        ),
        const SizedBox(height: Space.md),
        if (s.materials.isEmpty)
          Padding(
            padding: EdgeInsets.symmetric(vertical: Space.xxl),
            child: Center(
              child: Text(
                'You have no decks yet. Create one to get started.',
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
            ),
          )
        else if (decks.isEmpty)
          NoMatches(what: 'decks', query: filtered ? _search.text.trim() : '')
        else if (_grid)
          CardGrid(children: [for (final m in decks) DeckTile(m: m)])
        else
          Column(
            children: [
              for (final m in decks)
                Padding(
                  padding: const EdgeInsets.only(bottom: Space.compact),
                  child: DeckTile(m: m),
                ),
            ],
          ),
      ],
    );
  }

  Widget _viewToggle() => Container(
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLowest,
      borderRadius: BorderRadius.circular(Radii.lg),
      border: Border.all(color: context.colors.outlineVariant),
    ),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (final (grid, icon, tip) in [
          (true, Icons.grid_view, 'Grid view'),
          (false, Icons.view_list, 'List view'),
        ])
          IconButton(
            tooltip: tip,
            color: _grid == grid
                ? context.colors.primary
                : context.colors.onSurfaceVariant,
            onPressed: () => setState(() => _grid = grid),
            icon: Icon(icon, size: 20),
          ),
      ],
    ),
  );
}
