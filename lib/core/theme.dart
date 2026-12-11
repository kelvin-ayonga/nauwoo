import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'tokens.dart';

class NauwooColors {
  /// Text and the darkest surfaces: deep ink-navy. Cool, low-glare tones
  /// suit long study sessions.
  static const ink = Color(0xFF1E2A3A);
  static const muted = Color(0xFF5A6778);

  /// The brand accent: filled buttons, the active rail item, highlights.
  static const accent = Color(0xFF3A5F8A);

  /// Accent for text and outlines on light surfaces.
  static const accentDeep = Color(0xFF2D4B70);

  /// A wash of the accent: selected rows, chips.
  static const tint = Color(0xFFE3EAF2);

  /// Page background.
  static const paper = Color(0xFFF4F6F8);

  /// Slightly deeper than paper: the list pane and the rail.
  static const panel = Color(0xFFEBEFF4);

  /// Hairlines and borders.
  static const line = Color(0xFFD5DCE5);

  /// Raised surfaces: cards and fields.
  static const card = Color(0xFFFAFBFC);

  /// Secondary blues: the active rail pill and what has been learned.
  static const mint = Color(0xFFD3E0EE);
  static const mintDeep = Color(0xFF4A74A3);
  static const green = Color(0xFF4CAF50);

  /// A card not yet learned: neutral, because new is not the same as failed.
  static const unseen = Color(0xFF7D8A9B);
}

/// The type scale, keeping the system font and the ink colour.
TextTheme _textTheme() {
  final base = Typography.material2021(platform: defaultTargetPlatform).black
      .apply(bodyColor: NauwooColors.ink, displayColor: NauwooColors.ink);
  TextStyle? sized(TextStyle? s, double size, [FontWeight? w]) =>
      s?.copyWith(fontSize: size, fontWeight: w);
  return base.copyWith(
    headlineMedium: sized(
      base.headlineMedium,
      Type.display,
      FontWeight.w600,
    )?.copyWith(height: 1.2),
    titleLarge: sized(base.titleLarge, Type.title, FontWeight.w600),
    titleMedium: sized(base.titleMedium, Type.section, FontWeight.w700),
    bodyLarge: sized(base.bodyLarge, Type.bodyLarge),
    bodyMedium: sized(base.bodyMedium, Type.body),
    bodySmall: sized(base.bodySmall, Type.caption),
    labelMedium: sized(base.labelMedium, Type.caption),
  );
}

ThemeData buildTheme({bool compact = false}) {
  final scheme = ColorScheme.fromSeed(
    seedColor: NauwooColors.accent,
    primary: NauwooColors.accentDeep,
    secondary: NauwooColors.mintDeep,
    surface: NauwooColors.card,
    surfaceTint: Colors.transparent,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: Colors.transparent,
    visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
    // The platform's own font: SF Pro on macOS, Segoe UI on Windows.
    typography: Typography.material2021(platform: defaultTargetPlatform),
    textTheme: _textTheme(),
    appBarTheme: const AppBarTheme(
      backgroundColor: Colors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      foregroundColor: NauwooColors.ink,
      systemOverlayStyle: SystemUiOverlayStyle.dark,
      titleTextStyle: TextStyle(
        color: NauwooColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w700,
      ),
    ),
    switchTheme: SwitchThemeData(
      thumbColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? Colors.white : null,
      ),
      trackColor: WidgetStateProperty.resolveWith(
        (s) => s.contains(WidgetState.selected) ? NauwooColors.accent : null,
      ),
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: Colors.white.withValues(alpha: 0.85),
      indicatorColor: NauwooColors.mint,
    ),
    // Keyboard focus is always visible: an orange ring on fields and a tint
    // on buttons and rows.
    focusColor: NauwooColors.accent.withValues(alpha: 0.16),
    inputDecorationTheme: InputDecorationTheme(
      isDense: true,
      border: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.18)),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: BorderSide(color: Colors.black.withValues(alpha: 0.18)),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: const BorderSide(color: NauwooColors.accent, width: 2),
      ),
      errorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: const BorderSide(color: Status.danger),
      ),
      focusedErrorBorder: OutlineInputBorder(
        borderRadius: BorderRadius.circular(Radii.md),
        borderSide: const BorderSide(color: Status.danger, width: 2),
      ),
    ),
    dialogTheme: DialogThemeData(
      backgroundColor: NauwooColors.paper,
      surfaceTintColor: Colors.transparent,
      titleTextStyle: const TextStyle(
        color: NauwooColors.ink,
        fontSize: 18,
        fontWeight: FontWeight.w600,
      ),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.xl),
      ),
    ),
    popupMenuTheme: PopupMenuThemeData(
      color: Colors.white,
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.lg),
      ),
    ),
    snackBarTheme: SnackBarThemeData(
      behavior: SnackBarBehavior.floating,
      backgroundColor: NauwooColors.ink,
      contentTextStyle: const TextStyle(color: Colors.white, fontSize: 14),
      actionTextColor: const Color(0xFFC6D9EE),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(Radii.card),
      ),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        backgroundColor: NauwooColors.accent,
        foregroundColor: Colors.white,
        minimumSize: const Size(64, Control.height),
        shape: _buttonShape,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        foregroundColor: NauwooColors.ink,
        backgroundColor: NauwooColors.card,
        side: const BorderSide(color: NauwooColors.line),
        minimumSize: const Size(64, Control.height),
        shape: _buttonShape,
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(
        foregroundColor: NauwooColors.accentDeep,
        minimumSize: const Size(48, Control.height),
        shape: _buttonShape,
      ),
    ),
  );
}

final _buttonShape = RoundedRectangleBorder(
  borderRadius: BorderRadius.circular(Radii.md),
);

/// Flat paper colour behind every screen.
class PaperBackground extends StatelessWidget {
  const PaperBackground({super.key, required this.child});
  final Widget child;

  @override
  Widget build(BuildContext context) =>
      ColoredBox(color: NauwooColors.paper, child: child);
}

class SoftCard extends StatefulWidget {
  const SoftCard({super.key, required this.child, this.onTap, this.padding});
  final Widget child;
  final VoidCallback? onTap;
  final EdgeInsetsGeometry? padding;

  @override
  State<SoftCard> createState() => _SoftCardState();
}

class _SoftCardState extends State<SoftCard> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final tappable = widget.onTap != null;
    final raised = tappable && (_hover || _focus);
    return AnimatedContainer(
      duration: Motion.fast,
      decoration: BoxDecoration(
        color: NauwooColors.card,
        borderRadius: BorderRadius.circular(Radii.card),
        border: Border.all(
          color: _focus
              ? NauwooColors.accent
              : raised
              ? NauwooColors.accent.withValues(alpha: 0.45)
              : NauwooColors.line,
          width: _focus ? 1.5 : 1,
        ),
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(Radii.card),
        child: InkWell(
          borderRadius: BorderRadius.circular(Radii.card),
          onTap: widget.onTap,
          onHover: (v) => setState(() => _hover = v),
          onFocusChange: (v) => setState(() => _focus = v),
          focusColor: Colors.transparent,
          child: Padding(
            padding: widget.padding ?? const EdgeInsets.all(16),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
