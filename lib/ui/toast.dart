import 'dart:async';

import 'package:flutter/material.dart';

import '../core/tokens.dart';
import '../theme/app_tokens.dart';
import '../theme/app_color_scheme.dart';

/// Where the small error notice appears on screen.
enum ToastPosition {
  topLeft('Top left', Alignment.topLeft),
  top('Top', Alignment.topCenter),
  topRight('Top right', Alignment.topRight),
  bottomLeft('Bottom left', Alignment.bottomLeft),
  bottom('Bottom', Alignment.bottomCenter),
  bottomRight('Bottom right', Alignment.bottomRight);

  const ToastPosition(this.label, this.alignment);
  final String label;
  final Alignment alignment;

  bool get isTop =>
      this == ToastPosition.topLeft ||
      this == ToastPosition.top ||
      this == ToastPosition.topRight;
}

/// The notice currently on screen, if any. One at a time: a new one replaces
/// the old.
class ToastController extends ChangeNotifier {
  String? title;
  String? message;
  int serial = 0;
  Timer? _timer;

  void show(
    String title,
    String message, {
    Duration stay = const Duration(seconds: 12),
  }) {
    this.title = title;
    this.message = message;
    serial++;
    _timer?.cancel();
    _timer = Timer(stay, dismiss);
    notifyListeners();
  }

  void dismiss() {
    _timer?.cancel();
    if (message == null) return;
    title = null;
    message = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }
}

/// Draws the current [ToastController] notice over [child]: small, in the
/// corner or edge chosen in Settings, about a quarter of a wide screen.
class ToastHost extends StatelessWidget {
  const ToastHost({
    super.key,
    required this.controller,
    required this.position,
    required this.child,
  });
  final ToastController controller;
  final ToastPosition position;
  final Widget child;

  /// Wide enough to read, never more than a quarter of a big window, and the
  /// full width (less a margin) on a phone.
  static double widthFor(double screen) {
    if (screen < 640) return screen - 2 * Space.md;
    return (screen * 0.25).clamp(300.0, 380.0);
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      child,
      Positioned.fill(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.all(Space.md),
            child: IgnorePointer(
              ignoring: false,
              child: Align(
                alignment: position.alignment,
                child: ListenableBuilder(
                  listenable: controller,
                  builder: (context, _) {
                    final w = widthFor(MediaQuery.sizeOf(context).width);
                    return AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      transitionBuilder: (c, a) => FadeTransition(
                        opacity: a,
                        child: SlideTransition(
                          position: Tween(
                            begin: Offset(0, position.isTop ? -0.15 : 0.15),
                            end: Offset.zero,
                          ).animate(a),
                          child: c,
                        ),
                      ),
                      child: controller.message == null
                          ? const SizedBox.shrink()
                          : SizedBox(
                              key: ValueKey(controller.serial),
                              width: w,
                              child: _Toast(
                                title: controller.title ?? '',
                                message: controller.message!,
                                onClose: controller.dismiss,
                              ),
                            ),
                    );
                  },
                ),
              ),
            ),
          ),
        ),
      ),
    ],
  );
}

class _Toast extends StatelessWidget {
  const _Toast({
    required this.title,
    required this.message,
    required this.onClose,
  });
  final String title;
  final String message;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) => Material(
    key: const ValueKey('model-error'),
    color: context.colors.errorContainer,
    elevation: AppElevation.level2,
    borderRadius: BorderRadius.circular(Radii.md),
    child: Padding(
      padding: const EdgeInsets.fromLTRB(
        Space.md,
        Space.sm,
        Space.xs,
        Space.sm,
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.only(top: 4),
            child: Icon(
              Icons.error_outline,
              size: 18,
              color: context.colors.onErrorContainer,
            ),
          ),
          const SizedBox(width: Space.sm),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: context.text.titleSmall!.copyWith(
                    color: context.colors.onErrorContainer,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  message,
                  maxLines: 6,
                  overflow: TextOverflow.ellipsis,
                  style: context.text.bodySmall!.copyWith(
                    color: context.colors.onErrorContainer,
                  ),
                ),
              ],
            ),
          ),
          // Not an IconButton: this sits above the Navigator, where there is
          // no Overlay for a tooltip.
          Semantics(
            button: true,
            label: 'Dismiss',
            child: InkResponse(
              onTap: onClose,
              radius: 24,
              child: SizedBox(
                width: AppControl.minTarget,
                height: AppControl.minTarget,
                child: Icon(
                  Icons.close,
                  size: 16,
                  color: context.colors.onErrorContainer,
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );
}
