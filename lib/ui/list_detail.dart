import 'package:flutter/material.dart';

import '../theme/app_color_scheme.dart';
import '../theme/app_tokens.dart';
import 'library_page.dart' show kLibraryListWidth, kLibrarySplitWidth;

/// One entry of a [ListDetail]: a row in the list and the page it opens.
class ListDetailItem {
  const ListDetailItem({
    required this.id,
    required this.title,
    required this.icon,
    required this.builder,
    this.subtitle,
    this.detailSubtitle,
    this.trailing,
  });
  final String id;
  final String title;
  final String? subtitle;

  /// An optional line under the title of the detail page.
  final String? detailSubtitle;
  final IconData icon;
  final Widget? trailing;
  final WidgetBuilder builder;
}

/// The Material 3 list-detail layout (two panes from 720dp, one below).
///
/// Two panes: a fixed list pane and a flexible detail pane, each a rounded
/// container, with the selected row highlighted in the list. One pane: the
/// list alone; choosing a row opens its detail on a page with a back button.
class ListDetail extends StatefulWidget {
  const ListDetail({super.key, required this.items, this.header});
  final List<ListDetailItem> items;

  /// Pinned above the rows of the list.
  final Widget? header;

  @override
  State<ListDetail> createState() => _ListDetailState();
}

class _ListDetailState extends State<ListDetail> {
  String? _selected;

  ListDetailItem? _current() {
    for (final i in widget.items) {
      if (i.id == _selected) return i;
    }
    return widget.items.isEmpty ? null : widget.items.first;
  }

  Widget _page(
    BuildContext context,
    ListDetailItem item, {
    bool title = true,
  }) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      if (title) Text(item.title, style: context.text.headlineSmall),
      if (item.detailSubtitle?.isNotEmpty ?? false)
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Text(
            item.detailSubtitle!,
            style: context.text.bodyMedium!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
      if (title || (item.detailSubtitle?.isNotEmpty ?? false))
        const SizedBox(height: AppSpacing.lg),
      item.builder(context),
    ],
  );

  void _open(BuildContext context, ListDetailItem item, bool twoPane) {
    if (twoPane) {
      setState(() => _selected = item.id);
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(title: Text(item.title)),
          body: SafeArea(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(AppSpacing.md),
              child: _page(context, item, title: false),
            ),
          ),
        ),
      ),
    );
  }

  Widget _list(BuildContext context, bool twoPane) {
    final current = twoPane ? _current() : null;
    final rows = ListView(
      padding: const EdgeInsets.all(AppSpacing.sm),
      children: [
        for (final item in widget.items)
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.xs),
            child: ListTile(
              key: ValueKey('list-detail-${item.id}'),
              selected: item.id == current?.id,
              selectedTileColor: context.colors.secondaryContainer,
              selectedColor: context.colors.onSecondaryContainer,
              shape: RoundedRectangleBorder(
                borderRadius: AppShape.mediumBorder,
              ),
              leading: Icon(item.icon),
              title: Text(item.title),
              subtitle: item.subtitle == null ? null : Text(item.subtitle!),
              trailing:
                  item.trailing ??
                  (twoPane ? null : const Icon(Icons.chevron_right)),
              onTap: () => _open(context, item, twoPane),
            ),
          ),
      ],
    );
    if (widget.header == null) return rows;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        widget.header!,
        Expanded(child: rows),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final twoPane = MediaQuery.sizeOf(context).width >= kLibrarySplitWidth;
    if (!twoPane) {
      return Material(
        color: context.colors.surfaceContainerLow,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(borderRadius: AppShape.largeBorder),
        child: _list(context, false),
      );
    }
    final current = _current();
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(
          key: const ValueKey('list-detail-list'),
          width: kLibraryListWidth,
          child: Material(
            color: context.colors.surfaceContainerLow,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: AppShape.largeBorder),
            child: _list(context, true),
          ),
        ),
        const SizedBox(width: AppSpacing.lg),
        Expanded(
          child: Material(
            color: context.colors.surface,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(
              borderRadius: AppShape.largeBorder,
              side: BorderSide(color: context.colors.outlineVariant),
            ),
            child: current == null
                ? const SizedBox()
                : SingleChildScrollView(
                    key: ValueKey('list-detail-page-${current.id}'),
                    padding: const EdgeInsets.all(AppSpacing.lg),
                    child: _page(context, current),
                  ),
          ),
        ),
      ],
    );
  }
}
