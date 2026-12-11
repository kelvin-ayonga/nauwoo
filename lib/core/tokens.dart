import 'package:flutter/material.dart';

/// Spacing on an 8pt grid (4 is the half step for tight pairs).
class Space {
  static const xs = 4.0;
  static const sm = 8.0;
  static const md = 16.0;
  static const lg = 24.0;
  static const xl = 32.0;
  static const xxl = 48.0;

  /// The one step between sm and md: tight rows, chip padding.
  static const compact = 12.0;
}

/// Heights of tappable controls.
class Control {
  /// Buttons, fields and chips.
  static const height = 40.0;

  /// The single main action on a page or card.
  static const tall = 48.0;
}

/// Horizontal page margins: inside a list pane, and on a full detail page.
class Gutter {
  static const pane = 28.0;
  static const page = 48.0;
}

/// Corner radii.
class Radii {
  /// Hairline bars and tiny tags.
  static const xs = 4.0;
  static const sm = 6.0;
  static const md = 8.0;
  static const lg = 12.0;
  static const card = 10.0;

  /// Dialogs.
  static const xl = 16.0;

  /// Fully rounded ends: pills and indicators.
  static const pill = 999.0;

  /// Top corners of bottom sheets.
  static const sheet = 24.0;
}

/// How long things take to move. Short for feedback, longer for surfaces.
class Motion {
  static const fast = Duration(milliseconds: 150);
  static const base = Duration(milliseconds: 220);
  static const slow = Duration(milliseconds: 300);
  static const curve = Curves.easeOutCubic;
}

/// Type scale, in logical pixels. Text uses the system font (SF Pro on
/// macOS, Segoe UI on Windows, Roboto elsewhere).
class Type {
  static const caption = 12.0;
  static const body = 14.0;
  static const bodyLarge = 16.0;
  static const section = 18.0;
  static const title = 22.0;
  static const display = 28.0;
}

/// Meaning-bearing colours. Each is at least 4.5:1 against white, so it can
/// colour text as well as fills.
class Status {
  static const success = Color(0xFF0C7F58);
  static const warning = Color(0xFFB45309);
  static const danger = Color(0xFFD92D20);
  static const info = Color(0xFF2563EB);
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

/// Small monospaced label: counts, dates, key hints, section markers. Uses the
/// platform's own monospace face (Menlo, Consolas, …) so nothing is bundled.
TextStyle mono({double size = 11, Color? color, double spacing = 0.6}) =>
    TextStyle(
      fontFamily: 'Menlo',
      fontFamilyFallback: const ['Consolas', 'DejaVu Sans Mono', 'monospace'],
      fontSize: size,
      letterSpacing: spacing,
      color: color,
      height: 1.3,
    );
