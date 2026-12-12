---
name: Nauwoo
description: A calm, local-first spaced-repetition desk built on Material Design 3. One slate-blue seed generates the light and dark schemes; depth comes from the surface-container tiers.
colors:
  seed: "#3A5F8A"
  success: "#0C7F58"
  warning: "#B45309"
  info: "#2563EB"
typography:
  scale: "The 15 Material 3 roles, defined in lib/theme/app_typography.dart"
  fontFamily: "System (SF Pro / Segoe UI / Roboto)"
rounded:
  none: "0px"
  extra-small: "4px"
  small: "8px"
  medium: "12px"
  large: "16px"
  extra-large: "28px"
  full: "999px"
spacing:
  xs: "4px"
  sm: "8px"
  compact: "12px"
  md: "16px"
  lg: "24px"
  xl: "32px"
  xxl: "48px"
---

# Nauwoo design system

The app follows Google's Material Design 3 (`m3.material.io`), and `CLAUDE.md` holds the rules that enforce it. Source of truth is code, all in `lib/theme/`:

| File | Holds |
|---|---|
| `app_color_scheme.dart` | `kSeedColor`, `AppColorScheme.light/dark` (`ColorScheme.fromSeed`), the `StatusColors` theme extension, and the `context.colors` / `context.text` / `context.status` accessors |
| `app_typography.dart` | `AppTypography.textTheme`: the 15 type roles with exact size, line height, weight and tracking; `roleForSize` |
| `app_tokens.dart` | `AppSpacing`, `AppShape`, `AppElevation`, `AppMotion`, `AppControl`, and `WindowSize` (compact, medium, expanded) |
| `app_theme.dart` | `AppTheme.light/dark`: `useMaterial3: true` and every component theme |

`lib/core/tokens.dart` keeps the short names the screens use (`Space`, `Radii`, `Control`, `Motion`) as aliases of those tokens. `lib/ui/desk.dart` holds the "desk" widgets. When a screen needs something new, add it to the theme first, then document it here.

## Overview

A quiet study desk, not a dashboard. Operate mode: scanability and consistency beat expression. Structure comes from tonal surfaces and 1dp outlines, not shadows.

## Colour

- The light and dark schemes are generated from one seed (`#3A5F8A`). Never write a hex or `Colors.*` in a widget: read `context.colors` (`Theme.of(context).colorScheme`).
- Depth comes from the surface-container tiers: `surface` (page) → `surfaceContainerLow` / `surfaceContainer` (list panes, rail, tab strips) → `surfaceContainerLowest` (raised panels and fields) → `surfaceContainerHigh` (dialogs, menus). `secondaryContainer` is the selected wash. Borders are `outlineVariant`; strong outlines are `outline`.
- Pair every fill with its `on*` role (`onPrimary`, `onSecondaryContainer`, `onSurface`, `onSurfaceVariant`, `onErrorContainer`). `design_system_test.dart` checks WCAG AA contrast for these pairs in both schemes.
- `primary` fills the one main action and marks selection. `error` is for destructive actions and what the person got wrong.
- **Status colours** (`context.status`: success, warning, info, with `on*` and container variants) are the one custom extension, because Material 3 has no role for them. They carry meaning only, never decoration.
- A card not yet learned is neutral (`outline`), never red. New is not failed.
- Dark mode is a real theme (`AppTheme.dark`), switched in Settings or by the system.

## Typography

- System font; nothing is bundled. Use `context.text.<role>` only: display, headline, title, body, label in large, medium, small. No raw `TextStyle(fontSize: ...)`. Use `copyWith` for colour or weight.
- Page headlines are `displaySmall` or `headlineMedium`; section titles `titleMedium`; captions and counts `labelSmall`, upper case, `onSurfaceVariant` (`Eyebrow`).
- Text follows the system and in-app text scale. Never lock `TextScaler.noScaling` or give a text container a rigid height.
- Long text is bounded (`maxLines` plus ellipsis). Counts wrap rather than truncate. Plurals are correct.

## Layout

- **4dp grid** through `Space.*`. Controls are `Control.height` (40), with a 48 × 48dp minimum hit area.
- **Window classes** (`WindowSize.ofContext`): compact under 600dp, medium 600–839dp, expanded 840dp and up. Screen margins are 16dp compact, 24dp medium and expanded (`pageGutter(context)`, `WindowSize.margin`); every top-level page starts at that margin.
- **Navigation by class** (`lib/ui/app_navigation.dart`): compact `NavBar` (a `NavigationBar` with Library, Cards, Quizzes, Focus, Analytics) with Search and Settings in the `AppBar`; medium `NavRail` (a `NavigationRail`); expanded `NavRail` as a 304dp `NavigationDrawer` that also lists My decks and Settings. Medium and expanded add the `TopBar` (an `AppBar`: wordmark, page title, search, streak, profile).
- Master–detail in the Library from 720dp (`kLibrarySplitWidth`): list pane 36% of the width, clamped 360–520. Below that, the plain list. ⌘/Ctrl B folds the list pane.
- Wide list pages share `DeckListScaffold` and `contentPadding(maxWidth: 1400)`. Reading and form pages use `kWideContentMaxWidth` (1120).
- Respect `MediaQuery.viewPadding` on phones and tablets.

## Elevation and depth

Tonal, not shadowed. Use the levels in `AppElevation` (0, 1, 3, 6, 8, 12dp) and `surfaceContainer*` fills. Panels are `Card.outlined`. The floating pieces are the toast, menus and dialogs, which use the theme defaults.

## Shape

Seven levels only (`Radii` aliases `AppShape`): none 0, extra small 4 (text fields, menus, snackbars), small 8 (chips), medium 12 (cards, `Radii.card`), large 16 (extended FABs, drawer indicators), extra large 28 (dialogs, bottom sheets), full (buttons, pills, switches). Do not introduce other radii.

## Components

Use the Material 3 widget; the theme sets its height, shape and colour. Do not restyle them per screen.

| Need | Use |
|---|---|
| Bottom, rail, drawer navigation | `NavBar`, `NavRail` (`app_navigation.dart`) |
| Top bar | `TopBar`, or a plain `AppBar` on compact |
| Page chrome for pushed screens | `DeskFrame` |
| Surface | `Panel` (a `Card.outlined`; `tint: true` for the deeper fill) |
| Page title + actions | `Headline` |
| Caption / marker | `Eyebrow` |
| Button | `DeskButton`: `FilledButton` when `primary` (one per view), `FilledButton.tonal` when `selected`, otherwise `OutlinedButton` |
| Low-emphasis action / link | `TextButton`, `ArrowLink` |
| Filter | `FilterChipButton` (a `FilterChip`); mode switches use `SegmentedButton` |
| Icon action | `IconButton` (and `.filled`, `.filledTonal`, `.outlined`) with a tooltip |
| Dialog / sheet | `AlertDialog`, `showModalBottomSheet`: take the theme defaults (28dp, drag handle, tonal surface). Do not set colours or shapes |
| Feedback | `SnackBar` (floating, `inverseSurface`) and the toast host |
| Loading | `Skeleton` / `SkeletonLines`; buttons that run work show a spinner and disable (`DeskButton.busy`) |
| Delete / remove / reset | **always** `confirmAction(...)` first |
| AI-made content | `AiOriginBanner` whenever content came from the offline fallback |
| Pick an exam date | `showExamDateDialog`, never the stock `showDatePicker` |

Tabs are underline tabs (`PillTabs`, `LibraryTabs`) with a 2dp `primary` underline, `Semantics(button, selected)`, and at least a 48dp hit area. Rows use `secondaryContainer` plus a 3dp `primary` left edge when selected. Hover, focus and press use the Material state layers (8%, 10%, 10%), from `InkWell` or the component. Custom tap targets must be at least 48dp: `touch_target_test.dart` enforces it on the main pages.

Motion uses `AppMotion` (150–500ms, emphasized curves).

## Do's and Don'ts

Do
- Reuse the widgets above before writing a new container.
- Keep one `FilledButton` per view; secondary actions are outlined or tonal.
- Give every list an empty state, a no-match state and a loading state.
- Keep every control reachable by keyboard (arrows, Enter, Space, `/` for search, Esc to clear).

Don't
- Don't write hex colours, `Colors.*`, radii or font sizes in widgets.
- Don't use colour alone for state; pair it with text or an icon.
- Don't add shadows, gradients or nested bordered cards.
- Don't delete anything without `confirmAction`.

## Study first

The app exists to be studied with, so every page is cut back to its one job.

- **Destinations:** Library, Cards, Quizzes, Focus, Analytics (plus My decks and Settings in the drawer, and Settings in the rail). Folders and Audio are tabs of the Library (`LibraryTabs`). Everything stays reachable from the command palette.
- **Deck lists are a headline, a primary action and the decks.** Filters and search appear only once there are more than four decks.
- **Search lives on the Library** and the command palette (the search action in the top bar).
- **Study and quiz screens carry no keyboard-hint footer.** Shortcuts live in the shortcuts reference.
- Right and wrong answers stay a success / error pair with icons.
