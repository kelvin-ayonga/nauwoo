import 'package:flutter/material.dart';

/// Whether the app is in dark mode. A global so the menu, the app root and
/// image widgets can all follow it without threading a parameter through.
final ValueNotifier<bool> darkMode = ValueNotifier(false);

/// Inverts lightness and turns hue back by 180°, so light surfaces go dark
/// while colours (the orange, greens, reds) stay recognisable. Applying it
/// twice gives back the original, which is how [UndoDark] restores photos.
const _darkMatrix = <double>[
  0.574, -1.430, -0.144, 0, 255, //
  -0.426, -0.430, -0.144, 0, 255, //
  -0.426, -1.430, 0.856, 0, 255, //
  0, 0, 0, 1, 0, //
];

const _filter = ColorFilter.matrix(_darkMatrix);

/// Dark mode for the whole app (see [_darkMatrix]).
class DarkModeScope extends StatelessWidget {
  const DarkModeScope({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: darkMode,
    child: child,
    builder: (context, dark, child) =>
        dark ? ColorFiltered(colorFilter: _filter, child: child) : child!,
  );
}

/// Keeps [child] (a photo or drawing) looking normal in dark mode.
class UndoDark extends StatelessWidget {
  const UndoDark({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
    valueListenable: darkMode,
    child: child,
    builder: (context, dark, child) =>
        dark ? ColorFiltered(colorFilter: _filter, child: child) : child!,
  );
}
