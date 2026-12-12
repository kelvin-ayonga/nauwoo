import 'package:flutter/material.dart';

/// Spacing on the Material 3 4dp baseline grid. Every value is a multiple
/// of 4. Use these, never a bare number.
class AppSpacing {
  const AppSpacing._();
  static const xs = 4.0;
  static const sm = 8.0;

  /// Between sm and md: tight rows, chip padding.
  static const compact = 12.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;
}

/// The seven Material 3 corner levels, and nothing in between.
class AppShape {
  const AppShape._();
  static const none = 0.0;
  static const extraSmall = 4.0; // text fields, menus, snackbars, tooltips
  static const small = 8.0; // chips, rich tooltips
  static const medium = 12.0; // cards, small dialogs
  static const large = 16.0; // extended FABs, drawer indicators, side sheets
  static const extraLarge = 28.0; // dialogs, bottom sheets, large containers
  static const full = 999.0; // buttons, badges, search bars, pills

  static const noneBorder = BorderRadius.zero;
  static const extraSmallBorder = BorderRadius.all(Radius.circular(extraSmall));
  static const smallBorder = BorderRadius.all(Radius.circular(small));
  static const mediumBorder = BorderRadius.all(Radius.circular(medium));
  static const largeBorder = BorderRadius.all(Radius.circular(large));
  static const extraLargeBorder = BorderRadius.all(Radius.circular(extraLarge));
  static const sheetTop = BorderRadius.vertical(
    top: Radius.circular(extraLarge),
  );
}

/// Tonal elevation levels. Depth comes from surface-container colours; these
/// only drive the tint, and no drop shadow is drawn at any of them.
class AppElevation {
  const AppElevation._();
  static const level0 = 0.0;
  static const level1 = 1.0;
  static const level2 = 3.0;
  static const level3 = 6.0;
  static const level4 = 8.0;
  static const level5 = 12.0;
}

/// How long things take, and how they ease (Material 3 motion).
class AppMotion {
  const AppMotion._();
  static const short = Duration(milliseconds: 150);
  static const medium = Duration(milliseconds: 250);
  static const long = Duration(milliseconds: 400);
  static const extraLong = Duration(milliseconds: 500);
  static const emphasized = Curves.easeInOutCubicEmphasized;
  static const emphasizedDecelerate = Curves.easeOutCubic;
  static const standard = Curves.easeInOut;
}

/// Heights and hit areas of controls.
class AppControl {
  const AppControl._();

  /// Buttons, fields and chips.
  static const height = 40.0;

  /// The smallest thing a finger or pointer may be asked to hit.
  static const minTarget = 48.0;
  static const iconSize = 24.0;
  static const buttonIconSize = 18.0;
  static const navigationBarHeight = 80.0;
}

/// Material 3 window width classes.
enum WindowSize {
  compact,
  medium,
  expanded;

  static const mediumStart = 600.0;
  static const expandedStart = 840.0;

  static WindowSize of(double width) => width < mediumStart
      ? compact
      : width < expandedStart
      ? medium
      : expanded;

  static WindowSize ofContext(BuildContext context) =>
      of(MediaQuery.sizeOf(context).width);

  /// Horizontal screen margin for this class: 16 on phones, 24 elsewhere.
  double get margin => this == compact ? AppSpacing.md : AppSpacing.lg;

  /// Space between panes.
  double get paneGap => AppSpacing.lg;
}
