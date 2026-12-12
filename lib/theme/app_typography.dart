import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// The 15 Material 3 type roles, at the official sizes, line heights,
/// weights and tracking. The platform's own font is kept (SF Pro, Segoe UI,
/// Roboto). Sizes follow the user's text scale; nothing here is locked.
class AppTypography {
  const AppTypography._();

  static TextTheme textTheme(ColorScheme scheme) {
    final base = Typography.material2021(
      platform: defaultTargetPlatform,
      colorScheme: scheme,
    );
    final t = scheme.brightness == Brightness.dark ? base.white : base.black;
    TextStyle? role(
      TextStyle? s,
      double size,
      double line,
      FontWeight w,
      double tracking,
    ) => s?.copyWith(
      fontSize: size,
      height: line / size,
      fontWeight: w,
      letterSpacing: tracking,
    );
    const r = FontWeight.w400;
    const m = FontWeight.w500;
    return t.copyWith(
      displayLarge: role(t.displayLarge, 57, 64, r, -0.25),
      displayMedium: role(t.displayMedium, 45, 52, r, 0),
      displaySmall: role(t.displaySmall, 36, 44, r, 0),
      headlineLarge: role(t.headlineLarge, 32, 40, r, 0),
      headlineMedium: role(t.headlineMedium, 28, 36, r, 0),
      headlineSmall: role(t.headlineSmall, 24, 32, r, 0),
      titleLarge: role(t.titleLarge, 22, 28, r, 0),
      titleMedium: role(t.titleMedium, 16, 24, m, 0.15),
      titleSmall: role(t.titleSmall, 14, 20, m, 0.1),
      bodyLarge: role(t.bodyLarge, 16, 24, r, 0.5),
      bodyMedium: role(t.bodyMedium, 14, 20, r, 0.25),
      bodySmall: role(t.bodySmall, 12, 16, r, 0.4),
      labelLarge: role(t.labelLarge, 14, 20, m, 0.1),
      labelMedium: role(t.labelMedium, 12, 16, m, 0.5),
      labelSmall: role(t.labelSmall, 11, 16, m, 0.5),
    );
  }
}

/// The type role nearest a size, for the few places where a size is chosen by
/// the caller (page headline, wordmark). Returns a Material 3 role, never a
/// free size.
TextStyle roleForSize(BuildContext context, double size) {
  final t = Theme.of(context).textTheme;
  return (size <= 11
      ? t.labelSmall
      : size <= 12
      ? t.bodySmall
      : size <= 14
      ? t.bodyMedium
      : size <= 16
      ? t.bodyLarge
      : size <= 22
      ? t.titleLarge
      : size <= 24
      ? t.headlineSmall
      : size <= 28
      ? t.headlineMedium
      : size <= 32
      ? t.headlineLarge
      : size <= 36
      ? t.displaySmall
      : size <= 45
      ? t.displayMedium
      : t.displayLarge)!;
}
