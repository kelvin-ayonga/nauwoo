---
name: Nauwoo
description: A calm, local-first spaced-repetition desk. Cool slate-blue palette for low-glare, sustained study, mono captions, hairline panels.
colors:
  ink: "#1E2A3A"
  muted: "#5A6778"
  accent: "#3A5F8A"
  accent-deep: "#2D4B70"
  tint: "#E3EAF2"
  paper: "#F4F6F8"
  panel: "#EBEFF4"
  line: "#D5DCE5"
  card: "#FAFBFC"
  mint: "#D3E0EE"
  mint-deep: "#4A74A3"
  unseen: "#7D8A9B"
  success: "#0C7F58"
  warning: "#B45309"
  danger: "#D92D20"
  info: "#2563EB"
typography:
  display:
    fontFamily: "System (SF Pro / Segoe UI / Roboto)"
    fontSize: "28px"
    fontWeight: 600
  page-headline:
    fontFamily: "System"
    fontSize: "34px"
    fontWeight: 400
    lineHeight: 1.15
  title:
    fontFamily: "System"
    fontSize: "22px"
    fontWeight: 600
  section:
    fontFamily: "System"
    fontSize: "18px"
    fontWeight: 700
  body-large:
    fontFamily: "System"
    fontSize: "16px"
  body:
    fontFamily: "System"
    fontSize: "14px"
  caption:
    fontFamily: "System"
    fontSize: "12px"
  mono-label:
    fontFamily: "Menlo, Consolas, DejaVu Sans Mono, monospace"
    fontSize: "11px"
    letterSpacing: "0.6px"
rounded:
  sm: "6px"
  md: "8px"
  card: "10px"
  lg: "12px"
spacing:
  xs: "4px"
  sm: "8px"
  md: "16px"
  lg: "24px"
  xl: "32px"
  xxl: "48px"
components:
  button-primary:
    backgroundColor: "{colors.accent}"
    textColor: "#FFFFFF"
    rounded: "{rounded.md}"
    height: "40px"
  button-secondary:
    backgroundColor: "{colors.card}"
    textColor: "{colors.ink}"
    rounded: "{rounded.md}"
    height: "40px"
  panel:
    backgroundColor: "{colors.card}"
    rounded: "{rounded.card}"
    padding: "24px"
  list-row-selected:
    backgroundColor: "{colors.tint}"
    textColor: "{colors.ink}"
---

# Nauwoo design system

Source of truth is code: `lib/core/theme.dart` (colours, theme), `lib/core/tokens.dart` (space, radii, type, motion, status, breakpoints) and `lib/ui/desk.dart` (the "desk" widgets). This file describes how to use them. When a screen needs something new, add it there first, then document it here.

## Overview

A quiet study desk, not a dashboard. Cool paper surfaces, one slate-blue accent, hairline borders, no shadows. Information is organised like a printed worksheet: small mono captions label things, large light headlines name them. Operate mode: scanability and consistency beat expression.

## Colors

- **Ink** is all body text and headlines. **Muted** is secondary text and mono captions (5.0:1 on panel, 5.6:1 on card).
- **Accent** fills primary buttons and marks selection (3px left edge on selected rows, 2px underline on active tabs). **Accent-deep** is accent as text or outline.
- Surfaces step up in depth: **paper** (page) → **panel** (list panes, rail, tab strips) → **card** (raised: panels, fields). **Tint** is the selected-row wash. **Line** is every border.
- **Unseen** is a card not yet learned (neutral). New is not failed: never show new cards in danger red. Red is only for what the person rated or got wrong.
- **Status colours** carry meaning only (success, warning, danger, info), never decoration. Danger is the only colour for destructive actions.
- Never write a hex in a widget. Use `NauwooColors.*` / `Status.*`.

## Typography

- System font; nothing is bundled. Sizes come from `Type.*`; headlines are light (w300–w400) and big, titles semibold.
- **Mono label** (`mono()`): counts, dates, key hints, section markers. Always uppercase, muted. Use `Eyebrow` for these.
- Long text (titles, deck names) is always bounded: `maxLines` plus ellipsis. Counts and stats wrap rather than truncate.
- Plurals are correct: "1 card", "2 cards" (use `_count`-style helpers, never "1 CARDS").

## Layout

- 8pt grid via `Space.*`. Page gutters: `Gutter.page` (48) on detail panes, `Gutter.pane` (28) in the list pane. Every top-level page (Cards, Quizzes, Audio, Insights, Settings) starts content at `pageGutter(context)` (48 on wide screens, 20 on phones), so the left edge never shifts between destinations. Controls: buttons, chips, dropdowns and search fields are all `Control.height` (40); only the one main action on a card or page uses `Control.tall` (48). Radii come only from `Radii.*` (xs 4, sm 6, md 8 for buttons, fields and chips, card 10, lg 12, xl 16 for dialogs, sheet 24); spacing only from `Space.*` (xs 4, sm 8, compact 12, md 16, lg 24, xl 32, xxl 48). Borders and dividers use `NauwooColors.line`, never an ad-hoc black alpha. Raw `FilledButton`, `OutlinedButton` and `TextButton` pick up the same height, radius and colours from the theme, so they match `DeskButton`. Pages open with an eyebrow, then a sentence headline; tabs are underline tabs (`PillTabs`), chips are filters. Switches use the global `switchTheme` (dark track, white thumb). The rail has no placeholder controls: nothing ships that only says "coming soon".
- Master–detail at ≥ 920px (`kLibrarySplitWidth`): list pane 36% of width, clamped 360–520. Below that, the plain list.
- Wide list pages (Cards, Quizzes, Podcasts) share `DeckListScaffold` and `contentPadding(maxWidth: 1400)`. Reading and form pages use `kWideContentMaxWidth` (1120).
- Sidebar becomes a drawer below `Breakpoints.sidebar` (800). Tablet and phone: respect `MediaQuery.viewPadding` (the desktop `TopBar` adds the status-bar inset).
- Headline actions are right-aligned to the container edge (`Headline`).

## Elevation & Depth

Flat. Depth comes from surface colour (paper → panel → card) and a 1px `line` border. No box-shadows. The one floating element is the toast (dark ink, bottom-right) and menus/dialogs, which use the platform default.

## Shapes

`Radii.sm` 6 for chips and small tiles, `Radii.md` 8 for buttons, `Radii.card` 10 for panels, `Radii.lg` 12 for menus. Dialogs use 16. Do not introduce other radii.

## Components

| Need | Use |
|---|---|
| Page chrome | `DeskFrame` (top bar, rail, optional footer) |
| Surface | `Panel` (`tint: true` for the deeper panel colour) |
| Page title + actions | `Headline` |
| Caption / marker | `Eyebrow` |
| Button | `DeskButton` (`primary` for the one main action per area) |
| Filter toggle | `FilterChipButton` |
| Link-style action | `ArrowLink` |
| Keyboard hints strip | `HintBar` |
| Deck list pages | `DeckListScaffold`, `DeckListPanel`, `DeckRow`, `RailCard`, `DeckSearch`, `ToolbarChip` (`deck_list_parts.dart`) |
| Loading | `Skeleton` / `SkeletonLines`; buttons that run work show a spinner and disable (`DeskButton.busy`) |
| Delete / remove / reset | **always** `confirmAction(...)` first; danger-styled confirm button |
| AI-made content | `AiOriginBanner` whenever content came from the offline fallback; one calm line by default ("Why?" opens the detail), open by default only when an error can be fixed |
| Pick an exam date | `showExamDateDialog` (nothing preselected, no past days, quick chips, Clear date asks first); never the stock `showDatePicker` |

Tabs: label + 2px accent underline when active, `Semantics(button, selected)`, at least 40px tall hit area.
Rows: 3px accent left edge + tint when selected; hover/focus use the theme focus tint; keyboard selection scrolls into view.

## Do's and Don'ts

Do
- Reuse the widgets above before writing a new container.
- Keep one primary button per area; secondary actions are outlined.
- Give every list an empty state, a no-match state and a loading state.
- Keep every control reachable by keyboard (arrows, Enter, Space, `/` for search, Esc to clear).

Don't
- Don't hard-code colours, radii or font sizes outside the token files.
- Don't use colour alone to convey state; pair with text or an icon.
- Don't add shadows, gradients or nested bordered cards.
- Don't delete anything without `confirmAction`.

## Known drift

None open. Resolved: panel-like surfaces in the Library use `Radii.card`; gutters are `Gutter.pane` (28) and `Gutter.page` (48); the "01 /" / "02 /" numbering is retired (eyebrows are plain words, counters like "CARD 01 / 03" stay because they are real counts); snackbars use the toast width on wide screens; the "Ctrl K" hint shows only on desktop platforms.


## Study first

The app exists to be studied with, so every page is cut back to its one job.

- **The rail has three destinations**: Library, Cards, Quizzes (plus Settings). Folders and Audio are tabs of the Library (`LibraryTabs`); progress opens from the streak counter in the top bar. Everything stays reachable from the command palette.
- **Deck lists are a headline, a primary action and the decks.** No stat bands, side notes or footers. Filters and search appear only once there are more than four decks (or episodes).
- **Search lives on the Library.** The top bar offers it nowhere else.
- **Study and quiz screens carry no keyboard-hint footer.** Shortcuts live in the shortcuts reference.
- **Colour**: blue is calm and does not compete with the green and red of right and wrong answers, which stay a success/danger pair with icons. The topographic deck cover art keeps its green on purpose.
