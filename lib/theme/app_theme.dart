import 'package:flutter/cupertino.dart' show CupertinoPageTransitionsBuilder;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app_color_scheme.dart';
import 'app_tokens.dart';
import 'app_typography.dart';

/// The single source of truth for Nauwoo's Material 3 theme. Light and dark
/// are built the same way from the same seed; every component theme is set
/// here, so screens inherit the spec instead of restyling widgets.
class AppTheme {
  const AppTheme._();

  static ThemeData light({bool compact = false}) =>
      _build(AppColorScheme.light, StatusColors.light, compact);

  static ThemeData dark({bool compact = false}) =>
      _build(AppColorScheme.dark, StatusColors.dark, compact);

  static ThemeData _build(ColorScheme c, StatusColors status, bool compact) {
    final text = AppTypography.textTheme(c);
    final stadium = const StadiumBorder();
    final dark = c.brightness == Brightness.dark;

    return ThemeData(
      useMaterial3: true,
      colorScheme: c,
      brightness: c.brightness,
      scaffoldBackgroundColor: c.surface,
      canvasColor: c.surface,
      textTheme: text,
      extensions: [status],
      visualDensity: compact ? VisualDensity.compact : VisualDensity.standard,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      splashFactory: InkSparkle.splashFactory,
      dividerColor: c.outlineVariant,
      dividerTheme: DividerThemeData(
        color: c.outlineVariant,
        space: 1,
        thickness: 1,
      ),
      pageTransitionsTheme: const PageTransitionsTheme(
        builders: {
          TargetPlatform.android: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.iOS: CupertinoPageTransitionsBuilder(),
          TargetPlatform.macOS: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.windows: FadeForwardsPageTransitionsBuilder(),
          TargetPlatform.linux: FadeForwardsPageTransitionsBuilder(),
        },
      ),

      // ---- App bars: flat, with a tonal shift once content scrolls under.
      appBarTheme: AppBarTheme(
        backgroundColor: c.surface,
        foregroundColor: c.onSurface,
        surfaceTintColor: c.surfaceTint,
        elevation: AppElevation.level0,
        scrolledUnderElevation: AppElevation.level2,
        centerTitle: false,
        titleTextStyle: text.titleLarge?.copyWith(color: c.onSurface),
        systemOverlayStyle: dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
      ),

      // ---- Navigation.
      navigationBarTheme: NavigationBarThemeData(
        height: AppControl.navigationBarHeight,
        backgroundColor: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level2,
        indicatorColor: c.secondaryContainer,
        indicatorShape: stadium,
        labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelMedium?.copyWith(
            color: s.contains(WidgetState.selected)
                ? c.onSurface
                : c.onSurfaceVariant,
          ),
        ),
        iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(
            size: AppControl.iconSize,
            color: s.contains(WidgetState.selected)
                ? c.onSecondaryContainer
                : c.onSurfaceVariant,
          ),
        ),
      ),
      navigationRailTheme: NavigationRailThemeData(
        backgroundColor: c.surface,
        indicatorColor: c.secondaryContainer,
        indicatorShape: stadium,
        labelType: NavigationRailLabelType.all,
        selectedIconTheme: IconThemeData(color: c.onSecondaryContainer),
        unselectedIconTheme: IconThemeData(color: c.onSurfaceVariant),
        selectedLabelTextStyle: text.labelMedium?.copyWith(color: c.onSurface),
        unselectedLabelTextStyle: text.labelMedium?.copyWith(
          color: c.onSurfaceVariant,
        ),
      ),
      navigationDrawerTheme: NavigationDrawerThemeData(
        backgroundColor: c.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        indicatorColor: c.secondaryContainer,
        indicatorShape: const StadiumBorder(),
        tileHeight: 56,
        labelTextStyle: WidgetStateProperty.resolveWith(
          (s) => text.labelLarge?.copyWith(
            color: s.contains(WidgetState.selected)
                ? c.onSecondaryContainer
                : c.onSurfaceVariant,
          ),
        ),
      ),
      tabBarTheme: TabBarThemeData(
        labelColor: c.primary,
        unselectedLabelColor: c.onSurfaceVariant,
        indicatorColor: c.primary,
        dividerColor: c.outlineVariant,
        labelStyle: text.titleSmall,
        unselectedLabelStyle: text.titleSmall,
      ),

      // ---- Buttons.
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: const Size(64, AppControl.height),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          iconSize: AppControl.buttonIconSize,
          shape: stadium,
          textStyle: text.labelLarge,
        ),
      ),
      elevatedButtonTheme: ElevatedButtonThemeData(
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(64, AppControl.height),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          iconSize: AppControl.buttonIconSize,
          shape: stadium,
          textStyle: text.labelLarge,
          elevation: AppElevation.level1,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: const Size(64, AppControl.height),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
          iconSize: AppControl.buttonIconSize,
          shape: stadium,
          side: BorderSide(color: c.outline),
          textStyle: text.labelLarge,
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: const Size(48, AppControl.height),
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.compact),
          iconSize: AppControl.buttonIconSize,
          shape: stadium,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size(AppControl.minTarget, AppControl.minTarget),
          tapTargetSize: MaterialTapTargetSize.padded,
          iconSize: AppControl.iconSize,
        ),
      ),
      segmentedButtonTheme: SegmentedButtonThemeData(
        style: SegmentedButton.styleFrom(
          minimumSize: const Size(48, AppControl.height),
          side: BorderSide(color: c.outline),
          textStyle: text.labelLarge,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: c.primaryContainer,
        foregroundColor: c.onPrimaryContainer,
        elevation: AppElevation.level3,
        shape: RoundedRectangleBorder(borderRadius: AppShape.largeBorder),
        extendedTextStyle: text.labelLarge,
      ),

      // ---- Cards, lists, chips.
      cardTheme: CardThemeData(
        color: c.surfaceContainerLowest,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level0,
        margin: EdgeInsets.zero,
        shape: RoundedRectangleBorder(
          borderRadius: AppShape.mediumBorder,
          side: BorderSide(color: c.outlineVariant),
        ),
      ),
      listTileTheme: ListTileThemeData(
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        iconColor: c.onSurfaceVariant,
        textColor: c.onSurface,
        titleTextStyle: text.bodyLarge?.copyWith(color: c.onSurface),
        subtitleTextStyle: text.bodyMedium?.copyWith(color: c.onSurfaceVariant),
        shape: RoundedRectangleBorder(borderRadius: AppShape.noneBorder),
      ),
      chipTheme: ChipThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppShape.smallBorder),
        side: BorderSide(color: c.outlineVariant),
        labelStyle: text.labelLarge?.copyWith(color: c.onSurfaceVariant),
        selectedColor: c.secondaryContainer,
        backgroundColor: Colors.transparent,
        secondaryLabelStyle: text.labelLarge?.copyWith(
          color: c.onSecondaryContainer,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
      ),

      // ---- Inputs and selection.
      inputDecorationTheme: InputDecorationTheme(
        isDense: false,
        filled: false,
        border: OutlineInputBorder(
          borderRadius: AppShape.extraSmallBorder,
          borderSide: BorderSide(color: c.outline),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: AppShape.extraSmallBorder,
          borderSide: BorderSide(color: c.outline),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppShape.extraSmallBorder,
          borderSide: BorderSide(color: c.primary, width: 2),
        ),
        errorBorder: OutlineInputBorder(
          borderRadius: AppShape.extraSmallBorder,
          borderSide: BorderSide(color: c.error),
        ),
        focusedErrorBorder: OutlineInputBorder(
          borderRadius: AppShape.extraSmallBorder,
          borderSide: BorderSide(color: c.error, width: 2),
        ),
        labelStyle: text.bodyLarge?.copyWith(color: c.onSurfaceVariant),
        hintStyle: text.bodyLarge?.copyWith(color: c.onSurfaceVariant),
        helperStyle: text.bodySmall?.copyWith(color: c.onSurfaceVariant),
        errorStyle: text.bodySmall?.copyWith(color: c.error),
        prefixIconColor: c.onSurfaceVariant,
        suffixIconColor: c.onSurfaceVariant,
      ),
      searchBarTheme: SearchBarThemeData(
        backgroundColor: WidgetStatePropertyAll(c.surfaceContainerHigh),
        elevation: const WidgetStatePropertyAll(AppElevation.level0),
        shape: const WidgetStatePropertyAll(StadiumBorder()),
        constraints: const BoxConstraints(minHeight: 56),
      ),
      switchTheme: SwitchThemeData(
        thumbIcon: WidgetStateProperty.resolveWith(
          (s) =>
              s.contains(WidgetState.selected) ? const Icon(Icons.check) : null,
        ),
      ),
      checkboxTheme: CheckboxThemeData(
        shape: RoundedRectangleBorder(borderRadius: AppShape.extraSmallBorder),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: c.primary,
        linearTrackColor: c.surfaceContainerHighest,
        circularTrackColor: c.surfaceContainerHighest,
      ),

      // ---- Dialogs, sheets, menus and feedback.
      dialogTheme: DialogThemeData(
        backgroundColor: c.surfaceContainerHigh,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level3,
        shape: RoundedRectangleBorder(borderRadius: AppShape.extraLargeBorder),
        titleTextStyle: text.headlineSmall?.copyWith(color: c.onSurface),
        contentTextStyle: text.bodyMedium?.copyWith(color: c.onSurfaceVariant),
        actionsPadding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: c.surfaceContainerLow,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level1,
        showDragHandle: true,
        dragHandleColor: c.onSurfaceVariant,
        shape: const RoundedRectangleBorder(borderRadius: AppShape.sheetTop),
        clipBehavior: Clip.antiAlias,
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: c.surfaceContainer,
        surfaceTintColor: Colors.transparent,
        elevation: AppElevation.level2,
        shape: RoundedRectangleBorder(borderRadius: AppShape.extraSmallBorder),
        textStyle: text.labelLarge?.copyWith(color: c.onSurface),
      ),
      menuTheme: MenuThemeData(
        style: MenuStyle(
          backgroundColor: WidgetStatePropertyAll(c.surfaceContainer),
          surfaceTintColor: const WidgetStatePropertyAll(Colors.transparent),
          shape: WidgetStatePropertyAll(
            RoundedRectangleBorder(borderRadius: AppShape.extraSmallBorder),
          ),
        ),
      ),
      snackBarTheme: SnackBarThemeData(
        behavior: SnackBarBehavior.floating,
        backgroundColor: c.inverseSurface,
        contentTextStyle: text.bodyMedium?.copyWith(color: c.onInverseSurface),
        actionTextColor: c.inversePrimary,
        closeIconColor: c.onInverseSurface,
        elevation: AppElevation.level3,
        shape: RoundedRectangleBorder(borderRadius: AppShape.extraSmallBorder),
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: c.inverseSurface,
          borderRadius: AppShape.extraSmallBorder,
        ),
        textStyle: text.bodySmall?.copyWith(color: c.onInverseSurface),
        waitDuration: const Duration(milliseconds: 500),
      ),
      focusColor: c.onSurface.withValues(alpha: 0.10),
      hoverColor: c.onSurface.withValues(alpha: 0.08),
      highlightColor: c.onSurface.withValues(alpha: 0.10),
    );
  }
}
