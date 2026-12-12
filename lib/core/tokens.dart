import '../theme/app_tokens.dart';

/// Spacing on the Material 3 4dp grid (see `AppSpacing`).
typedef Space = AppSpacing;

/// Heights of tappable controls.
class Control {
  /// Buttons, fields and chips.
  static const height = 40.0;

  /// The single main action on a page or card.
  static const tall = 48.0;
}

/// Horizontal page margins: inside a list pane, and on a full detail page.
class Gutter {
  static const pane = 24.0;
  static const page = 24.0;
}

/// Corner radii: only the seven Material 3 levels (see `AppShape`).
class Radii {
  const Radii._();
  static const xs = AppShape.extraSmall; // 4
  static const sm = AppShape.small; // 8
  static const md = AppShape.medium; // 12
  static const lg = AppShape.large; // 16
  static const card = AppShape.medium; // 12
  static const xl = AppShape.extraLarge; // 28
  static const pill = AppShape.full;
  static const sheet = AppShape.extraLarge; // 28
}

/// Motion (see `AppMotion`).
class Motion {
  const Motion._();
  static const fast = AppMotion.short;
  static const base = AppMotion.medium;
  static const slow = AppMotion.long;
  static const curve = AppMotion.emphasizedDecelerate;
}

/// Window sizes the layout is designed around.
class Breakpoints {
  /// Below this the sidebar becomes a drawer on phones and tablets.
  static const sidebar = 800.0;

  /// Desktop windows keep the sidebar down to this width.
  static const desktopSidebar = 560.0;

  /// From here the status bar and header search field show in full.
  static const roomy = 1100.0;
}
