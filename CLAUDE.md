# Role & Objective

You are a Senior Flutter UI/UX Engineer and Material Design 3 (M3) Specialist. Your task is to audit and refactor this Dart/Flutter codebase so that **every screen, theme token, spacing rule, typography style, interaction state, and UI component strictly complies with the official Google Material Design 3 specifications** (`m3.material.io`).

Do not approximate M3 styling or leave hybrid Material 2 / custom ad-hoc styles in place.

---

# Phase 1: Codebase Audit (Execute Before Editing)

Before modifying any files, scan the repository and produce a concise **M3 Migration & Compliance Audit**:

1. **Theme & Tokens:** Inspect `ThemeData`, `ColorScheme`, `TextTheme`, and any custom theme extensions or hardcoded `Color(0x...)` / `Colors.*` / `TextStyle(...)` values.
2. **Legacy M2 Widgets:** Identify all Material 2 widgets and deprecated properties (e.g., `BottomNavigationBar`, `RaisedButton`/`FlatButton`, `ButtonBar`, `Drawer` without `NavigationDrawer`, `TabBar` with M2 indicator styling, `Card` relying on drop shadows instead of tonal elevation, `Scaffold.backgroundColor` overrides).
3. **Layout, Spacing & Shapes:** Flag hardcoded margins, padding, border radii, icon sizes, and touch targets that violate the M3 4dp baseline grid, 7-level shape scale, or 48×48dp minimum touch target rule.
4. **Adaptive Layouts:** Check how screens handle Compact (`< 600dp`), Medium (`600–839dp`), and Expanded (`≥ 840dp`) window width classes.

Wait for my confirmation (or proceed immediately if I instructed you to execute end-to-end) before applying Phase 2.

---

# Phase 2: Strict Material Design 3 Rules & Specifications

Apply the following non-negotiable standards across the entire app:

## 1. Color System & Tonal Surfaces

- Enforce `useMaterial3: true` in both `lightTheme` and `darkTheme`.
- Generate schemes via `ColorScheme.fromSeed(...)` (or a complete, valid M3 tonal palette) and **never** use hardcoded `Color(...)` or `Colors.*` inside widgets. All colors must resolve from `Theme.of(context).colorScheme`.
- Use the M3 **Surface Container hierarchy** (`surface`, `surfaceContainerLowest`, `surfaceContainerLow`, `surfaceContainer`, `surfaceContainerHigh`, `surfaceContainerHighest`) to establish depth and hierarchy rather than drop shadows or manual opacity overlays.
- Pair every background/container role strictly with its matching `on*` role (`onSurface`, `onSurfaceVariant`, `onPrimaryContainer`, `onSecondaryContainer`, `onTertiaryContainer`).
- Ensure all text and interactive icons meet WCAG AA contrast ratios (`4.5:1` for normal text, `3:1` for large text and UI components).

## 2. Typography Scale (15 M3 Roles)

- Eliminate raw `TextStyle(fontSize: ...)` definitions across screens.
- Map all text exclusively to `Theme.of(context).textTheme` using the 15 official M3 roles:
  - `displayLarge` (57sp / 64sp line-height), `displayMedium` (45sp / 52sp), `displaySmall` (36sp / 44sp)
  - `headlineLarge` (32sp / 40sp), `headlineMedium` (28sp / 36sp), `headlineSmall` (24sp / 32sp)
  - `titleLarge` (22sp / 28sp), `titleMedium` (16sp / 24sp, w500), `titleSmall` (14sp / 20sp, w500)
  - `bodyLarge` (16sp / 24sp), `bodyMedium` (14sp / 20sp), `bodySmall` (12sp / 16sp)
  - `labelLarge` (14sp / 20sp, w500), `labelMedium` (12sp / 16sp, w500), `labelSmall` (11sp / 16sp, w500)
- Respect ambient `MediaQuery.textScalerOf(context)`—never lock `TextScaler.noScaling` or clip text containers with rigid heights that break at 1.3x–2.0x accessibility font scaling.

## 3. Spacing, Grid & Window Size Classes

- **4dp Baseline Grid:** All padding, gaps, and margins must be multiples of `4.0` (`4, 8, 12, 16, 20, 24, 32, 40, 48`). Define reusable spacing constants (`AppSpacing`) instead of magic numbers.
- **Screen Margins & Panes:**
  - Compact (`< 600dp`): `16dp` horizontal screen margins, single-pane layout.
  - Medium (`600–839dp`): `24dp` horizontal screen margins, `24dp` pane spacing.
  - Expanded (`≥ 840dp`): `24dp` horizontal screen margins, canonical two-pane (List-Detail or Supporting Pane) layout where appropriate.
- **Touch Targets:** Every interactive control (`IconButton`, `Checkbox`, `Switch`, chips, list items, custom tap targets) must have a minimum `48dp × 48dp` interactive hit area (`MaterialTapTargetSize.padded`) with at least `8dp` separation between adjacent interactive targets.

## 4. Shape Scale & Elevation

- Restrict all `BorderRadius` values to the official 7-level M3 shape scale:
  - `none`: `0dp`
  - `extraSmall`: `4dp` (text fields, menus, snackbars, tooltips)
  - `small`: `8dp` (chips, rich tooltips)
  - `medium`: `12dp` (cards, small dialogs)
  - `large`: `16dp` (extended FABs, navigation drawer indicators, side sheets)
  - `extraLarge`: `28dp` (dialogs, bottom sheets, large containers)
  - `full`: `StadiumBorder()` / `999dp` (buttons, badges, search bars, pills, switches)
- **Elevation:** Use M3 tonal elevation levels (`0dp`, `1dp`, `3dp`, `6dp`, `8dp`, `12dp`). Avoid heavy M2 drop shadows; use `surfaceTintColor` / `surfaceContainer*` tokens and `1dp` `outlineVariant` borders for outlined variants.

## 5. Mandatory M3 Component Upgrades

Replace legacy widgets and custom approximations with official Flutter M3 widgets configured to spec:

- **Navigation:**
  - Replace `BottomNavigationBar` with `NavigationBar` (`height: 80`, pill indicator `64×32dp` with `StadiumBorder`, outlined unselected icons / filled selected icons, `labelBehavior` per M3 rules).
  - Use `NavigationRail` on Medium screens (`600–839dp`) and `NavigationDrawer` (with `NavigationDrawerDestination` and `28dp` active pill indicator) on Expanded screens (`≥ 840dp`).
- **App Bars:** Use `AppBar` or `SliverAppBar` (`medium` / `large` collapsing variants where appropriate) with `scrolledUnderElevation` tonal shift instead of static drop shadows.
- **Buttons:** Match action hierarchy strictly:
  - High emphasis (1 per view): `FilledButton` (`40dp` height, `StadiumBorder`, `24dp` horizontal padding, `18dp` icon with `8dp` gap).
  - Medium emphasis: `FilledButton.tonal` or `ElevatedButton`.
  - Secondary / alternative actions: `OutlinedButton` (`1dp` `outline` border).
  - Low emphasis: `TextButton` (`12dp` horizontal padding).
  - Icon actions: `IconButton`, `IconButton.filled`, `IconButton.filledTonal`, `IconButton.outlined` (`40dp` visual container inside `48×48dp` touch target).
  - Primary screen action: `FloatingActionButton` (`56×56dp`, `16dp` radius), `FloatingActionButton.small` (`40×40dp`, `12dp` radius), `FloatingActionButton.large` (`96×96dp`, `28dp` radius), or `FloatingActionButton.extended` (`56dp` height, `16dp` radius).
- **Cards:** Use `Card` (Elevated), `Card.filled` (`surfaceContainerHighest`), or `Card.outlined` (`surface` + `1dp` `outlineVariant`) with `12dp` corner radius and `16dp` internal padding.
- **Text Inputs:** Use `TextField` / `TextFormField` with M3 Filled (`surfaceContainerHighest`, top `4dp` radius, `1dp`/`2dp` bottom active indicator) or Outlined (`4dp` radius, `1dp`/`2dp` border) styling, proper `labelText`, `supportingText`, `errorText`, and `24dp` leading/trailing icons.
- **Selection & Lists:**
  - Replace custom rows with `ListTile` (`56dp` 1-line, `72dp` 2-line, `88dp` 3-line heights, `16dp` horizontal padding).
  - Use M3 `Switch` (with thumb icon states when appropriate), `Checkbox`, `Radio`, `Slider`, `SegmentedButton`, and M3 Chip variants (`AssistChip`, `FilterChip`, `InputChip`, `SuggestionChip`).
- **Dialogs, Sheets & Feedback:**
  - `AlertDialog` (`28dp` radius, `surfaceContainerHigh`, `24dp` padding, right-aligned `TextButton` actions).
  - `showModalBottomSheet` (`showDragHandle: true`, `28dp` top corners, `surfaceContainerLow`).
  - `SnackBar` (`SnackBarBehavior.floating`, `4dp` radius, `inverseSurface` fill, `inverseOnSurface` text, `inversePrimary` action).
  - `CircularProgressIndicator` / `LinearProgressIndicator` (using M3 track/indicator styling).
- **State Layers & Motion:**
  - Ensure all interactive ink ripples/hover/focus/pressed states use M3 state layer opacities (`8%` hover, `10%` focus/pressed, `12%` dragged) via `InkWell` / `Material` rather than raw `GestureDetector` containers with no visual feedback.
  - Use M3 emphasized easing curves (`Curves.easeInOutCubicEmphasized` / `EmphasizedDecelerate`) and standard M3 durations (`150ms–500ms`) for transitions.

---

# Phase 3: Implementation & Verification Workflow

1. **Centralize the Design System First:** Create/refactor `lib/theme/` (`app_theme.dart`, `app_color_scheme.dart`, `app_typography.dart`, `app_tokens.dart`) so all themes, component themes (`navigationBarTheme`, `filledButtonTheme`, `inputDecorationTheme`, `cardTheme`, `dialogTheme`, `bottomSheetTheme`, `snackBarTheme`, `chipTheme`), and spacing/shape tokens live in one source of truth.
2. **Refactor Screen by Screen:** Update shared widgets first, then migrate each screen to consume the centralized theme and M3 components.
3. **Final Verification:**
   - Run `flutter analyze` and fix every warning or deprecation.
   - Verify both **Light Mode** and **Dark Mode** contrast and tonal separation.
   - Output a summary table mapping every modified file to the M3 specifications applied and note any custom widgets that required bespoke M3 token alignment.
