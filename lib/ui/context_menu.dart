import 'package:flutter/material.dart';

import '../core/tokens.dart';

import '../theme/app_color_scheme.dart';

class MenuAction {
  const MenuAction(
    this.label,
    this.icon,
    this.onSelected, {
    this.destructive = false,
  });
  final String label;
  final IconData icon;
  final VoidCallback onSelected;
  final bool destructive;
}

/// Shows [actions] in a menu on right-click (or two-finger click) and on
/// long-press, anchored where the pointer is.
class ContextMenuRegion extends StatelessWidget {
  const ContextMenuRegion({
    super.key,
    required this.actions,
    required this.child,
  });
  final List<MenuAction> actions;
  final Widget child;

  Future<void> _show(BuildContext context, Offset at) async {
    final overlay =
        Overlay.of(context).context.findRenderObject()! as RenderBox;
    final error = Theme.of(context).colorScheme.error;
    final picked = await showMenu<int>(
      context: context,
      position: RelativeRect.fromRect(
        Rect.fromLTWH(at.dx, at.dy, 0, 0),
        Offset.zero & overlay.size,
      ),
      items: [
        for (var i = 0; i < actions.length; i++)
          PopupMenuItem(
            value: i,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  actions[i].icon,
                  size: 20,
                  color: actions[i].destructive
                      ? error
                      : context.colors.onSurfaceVariant,
                ),
                const SizedBox(width: Space.compact),
                Flexible(
                  child: Text(
                    actions[i].label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      color: actions[i].destructive ? error : null,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
    if (picked != null) actions[picked].onSelected();
  }

  @override
  Widget build(BuildContext context) => GestureDetector(
    onSecondaryTapUp: (d) => _show(context, d.globalPosition),
    onLongPressStart: (d) => _show(context, d.globalPosition),
    child: child,
  );
}
