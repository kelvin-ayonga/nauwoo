import 'package:flutter/material.dart';

/// The one seed every colour grows from. Nauwoo's slate blue.
const Color kSeedColor = Color(0xFF3A5F8A);

/// Light and dark Material 3 tonal schemes made from [kSeedColor]. Widgets
/// never name a colour: they read `context.colors` (the active scheme).
class AppColorScheme {
  const AppColorScheme._();

  static final ColorScheme light = ColorScheme.fromSeed(
    seedColor: kSeedColor,
    brightness: Brightness.light,
  );

  static final ColorScheme dark = ColorScheme.fromSeed(
    seedColor: kSeedColor,
    brightness: Brightness.dark,
  );

  static ColorScheme of(Brightness b) => b == Brightness.dark ? dark : light;
}

/// Colours with a meaning that Material 3 has no role for (success, warning,
/// info, and the state of a deck). Defined once per brightness and read with
/// `context.status`. Every pair meets WCAG AA (4.5:1) text on its container.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.onSuccess,
    required this.successContainer,
    required this.onSuccessContainer,
    required this.warning,
    required this.onWarning,
    required this.warningContainer,
    required this.onWarningContainer,
    required this.info,
    required this.onInfo,
    required this.infoContainer,
    required this.onInfoContainer,
  });

  final Color success,
      onSuccess,
      successContainer,
      onSuccessContainer,
      warning,
      onWarning,
      warningContainer,
      onWarningContainer,
      info,
      onInfo,
      infoContainer,
      onInfoContainer;

  static const light = StatusColors(
    success: Color(0xFF0C6B4A),
    onSuccess: Color(0xFFFFFFFF),
    successContainer: Color(0xFFC8F0DE),
    onSuccessContainer: Color(0xFF002114),
    warning: Color(0xFF8A4A00),
    onWarning: Color(0xFFFFFFFF),
    warningContainer: Color(0xFFFFDDB8),
    onWarningContainer: Color(0xFF2D1600),
    info: Color(0xFF1F4FB8),
    onInfo: Color(0xFFFFFFFF),
    infoContainer: Color(0xFFDAE2FF),
    onInfoContainer: Color(0xFF001848),
  );

  static const dark = StatusColors(
    success: Color(0xFF7CD9AE),
    onSuccess: Color(0xFF003824),
    successContainer: Color(0xFF00513A),
    onSuccessContainer: Color(0xFFC8F0DE),
    warning: Color(0xFFFFB86B),
    onWarning: Color(0xFF4A2800),
    warningContainer: Color(0xFF6A3A00),
    onWarningContainer: Color(0xFFFFDDB8),
    info: Color(0xFFB1C5FF),
    onInfo: Color(0xFF002E7C),
    infoContainer: Color(0xFF123C94),
    onInfoContainer: Color(0xFFDAE2FF),
  );

  @override
  StatusColors copyWith() => this;

  @override
  StatusColors lerp(StatusColors? other, double t) =>
      t < 0.5 ? this : (other ?? this);
}

/// Short, readable access to the theme from any widget.
extension ThemeAccess on BuildContext {
  /// The active Material 3 colour scheme.
  ColorScheme get colors => Theme.of(this).colorScheme;

  /// The Material 3 type scale (15 roles).
  TextTheme get text => Theme.of(this).textTheme;

  /// Success, warning and info colours.
  StatusColors get status =>
      Theme.of(this).extension<StatusColors>() ?? StatusColors.light;
}
