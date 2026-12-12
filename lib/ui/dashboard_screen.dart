import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../core/layout.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'create_material_sheet.dart';
import 'folders_tab.dart';
import 'library_screen.dart';
import 'today_banner.dart';
import '../theme/app_color_scheme.dart';

/// Default view: "All decks" and "Folders" tabs.
class DashboardScreen extends StatefulWidget {
  const DashboardScreen({
    super.key,
    this.tab = 0,
    this.onTabChanged,
    this.showCreateButton = true,
  });

  /// 0 = All decks, 1 = Folders.
  final int tab;
  final ValueChanged<int>? onTabChanged;

  /// Floating "Create deck" button; hidden when the sidebar already has one.
  final bool showCreateButton;

  @override
  State<DashboardScreen> createState() => DashboardScreenState();
}

class DashboardScreenState extends State<DashboardScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabs = TabController(
    length: 2,
    vsync: this,
    initialIndex: widget.tab,
  )..addListener(_onTab);

  final _search = TextEditingController();
  final _searchFocus = FocusNode();
  String _query = '';

  /// Moves the cursor to the search box (Cmd/Ctrl+F).
  void focusSearch() {
    _searchFocus.requestFocus();
    _search.selection = TextSelection(
      baseOffset: 0,
      extentOffset: _search.text.length,
    );
  }

  void _clearSearch() {
    _search.clear();
    setState(() => _query = '');
  }

  void _onTab() {
    if (mounted) setState(() {});
    if (!_tabs.indexIsChanging) widget.onTabChanged?.call(_tabs.index);
  }

  @override
  void didUpdateWidget(DashboardScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.tab != _tabs.index) _tabs.animateTo(widget.tab);
  }

  @override
  void dispose() {
    _search.dispose();
    _searchFocus.dispose();
    _tabs
      ..removeListener(_onTab)
      ..dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final streak = context.select<AppState, int>((s) => s.streak);
    return Stack(
      children: [
        Column(
          children: [
            Padding(
              padding: contentPadding(
                context,
                top: 16,
                maxWidth: kWideContentMaxWidth,
              ),
              child: Row(
                children: [
                  Text(
                    'Library',
                    style: Theme.of(context).textTheme.headlineMedium
                        ?.copyWith(fontWeight: FontWeight.w600),
                  ),
                  const Spacer(),
                  // The desktop header already shows the streak.
                  if (streak > 0 && widget.showCreateButton)
                    Chip(
                      avatar: Icon(
                        Icons.local_fire_department,
                        color: context.colors.primary,
                        size: 18,
                      ),
                      label: Text('$streak day${streak == 1 ? '' : 's'}'),
                      backgroundColor: context.colors.secondaryContainer,
                      side: BorderSide.none,
                    ),
                ],
              ),
            ),
            Padding(
              padding: contentPadding(
                context,
                top: 16,
                maxWidth: kWideContentMaxWidth,
              ),
              child: const TodayBanner(),
            ),
            Padding(
              padding: contentPadding(
                context,
                top: 16,
                maxWidth: kWideContentMaxWidth,
              ),
              child: CallbackShortcuts(
                bindings: {
                  const SingleActivator(LogicalKeyboardKey.escape): () {
                    _clearSearch();
                    _searchFocus.unfocus();
                  },
                },
                child: TextField(
                  controller: _search,
                  focusNode: _searchFocus,
                  textInputAction: TextInputAction.search,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search decks and folders',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isEmpty
                        ? null
                        : IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.close),
                            onPressed: _clearSearch,
                          ),
                    filled: true,
                    fillColor: context.colors.onPrimary.withValues(alpha: 0.8),
                    contentPadding: const EdgeInsets.symmetric(
                      vertical: Space.compact,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(Radii.lg),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
            ),
            Padding(
              padding: contentPadding(
                context,
                top: 12,
                maxWidth: kWideContentMaxWidth,
              ),
              child: Align(
                alignment: Alignment.centerLeft,
                child: PillTabs(
                  labels: const ['All Decks', 'Folders'],
                  selected: _tabs.index,
                  onSelected: (i) => _tabs.animateTo(i),
                ),
              ),
            ),
            const SizedBox(height: Space.sm),
            Expanded(
              child: TabBarView(
                controller: _tabs,
                children: [
                  AllDecksTab(query: _query),
                  FoldersTab(query: _query),
                ],
              ),
            ),
          ],
        ),
        if (widget.showCreateButton)
          Positioned(
            right: sidePadding(context, maxWidth: kWideContentMaxWidth),
            bottom: 20,
            child: FloatingActionButton.extended(
              backgroundColor: context.colors.primary,
              foregroundColor: context.colors.onPrimary,
              onPressed: () => showCreateMaterialSheet(context),
              icon: const Icon(Icons.add),
              label: const Text('Create deck'),
            ),
          ),
      ],
    );
  }
}
