import 'package:flutter/material.dart';

/// Whether the app is in dark mode. A global so the menu and the app root
/// can follow it; the app switches between the light and dark Material 3
/// themes (see `AppTheme`), so nothing is inverted or filtered.
final ValueNotifier<bool> darkMode = ValueNotifier(false);

/// Kept for photos and drawings: they are never recoloured in dark mode.
class UndoDark extends StatelessWidget {
  const UndoDark({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) => child;
}
