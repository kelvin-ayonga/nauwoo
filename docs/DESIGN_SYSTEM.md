# Nauwoo desktop design system

How the desktop app is laid out, and the rules every screen follows. The code
that implements it is named next to each part.

## 1. Layout

The layout follows the Material 3 window classes (`WindowSize` in
`lib/theme/app_tokens.dart`).

```
compact < 600dp            medium 600-839dp           expanded >= 840dp
┌──────────────────┐   ┌────┬─────────────────┐   ┌──────────┬───────────────┐
│ nauwoo.   ⌕  ⚙   │   │ Top bar (AppBar)     │   │ Top bar (AppBar)         │
├──────────────────┤   ├────┬─────────────────┤   ├──────────┬───────────────┤
│                  │   │Rail│                 │   │ Drawer   │               │
│   one pane       │   │    │  page           │   │ 304 wide │  page / list +│
│                  │   │    │                 │   │          │  detail       │
├──────────────────┤   └────┴─────────────────┘   └──────────┴───────────────┘
│ NavigationBar 80 │
└──────────────────┘
 margins 16            margins 24                 margins 24
```

- **Navigation** (`lib/ui/app_navigation.dart`): `NavBar` is a `NavigationBar`
  (Library, Cards, Quizzes, Focus, Analytics) on compact windows, `NavRail` is
  a `NavigationRail` on medium windows and a 304dp `NavigationDrawer` (with My
  decks and Settings) on expanded ones. A badge on Cards means cards are due.
  Folders and Audio are tabs of the Library.
- **Top bar** (`TopBar`, an `AppBar`): wordmark, the page title, search (opens
  the command palette), the streak and the profile menu. On compact windows
  the home shell uses a plain `AppBar` with the wordmark, search and settings.
- **Library** (`library_page.dart`): list on the left, selected deck on the
  right from 720dp. ⌘/Ctrl B folds the list so the deck gets the whole width.
  Below 720 it is the plain deck list (also on phones).
- Other pages fill the space beside the navigation; content is capped at 1120
  (1400 for deck lists). Margins come from `pageGutter(context)`.
- **Window controls** are the operating system's own.

## 2. Tokens (`lib/theme/`, with aliases in `lib/core/tokens.dart`)

### Colour
One seed colour, `#3A5F8A`, generates the whole light and dark scheme through
`ColorScheme.fromSeed`. Widgets read `context.colors` and never write a hex.
Structure comes from tonal surfaces and outlines, not shadows.

| Role | `ColorScheme` role |
|---|---|
| Text | `onSurface`; secondary `onSurfaceVariant` |
| Accent (filled buttons, active tab, progress) | `primary` / `onPrimary` |
| Selected row, active nav item, chips | `secondaryContainer` / `onSecondaryContainer` |
| Page | `surface` |
| List pane, rail, tab strips | `surfaceContainerLow` / `surfaceContainer` |
| Cards, fields | `surfaceContainerLowest` |
| Dialogs, menus | `surfaceContainerHigh` |
| Borders | `outlineVariant` (strong: `outline`) |
| Destructive and wrong | `error` / `errorContainer` |
| Success, warning, info | `context.status.*` (a `ThemeExtension`: #0C7F58, #B45309, #2563EB in light, adjusted in dark) |

Contrast for every text/background pair is tested for AA in both themes
(`test/design_system_test.dart`).

### Typography
System font, nothing bundled. Only the 15 Material 3 roles are used
(`context.text.displayLarge` … `labelSmall`): display 57/45/36, headline
32/28/24, title 22/16/14, body 16/14/12, label 14/12/11, with the spec's line
heights and weights. Small markers (counts, dates, key hints) are `labelSmall`
in capitals. Text follows the system and in-app text scale.

### Spacing, radii, motion
4dp grid (`Space`: 4, 8, 12, 16, 24, 32, 48). Seven corner levels only: 0, 4,
8, 12 (cards), 16, 28 (dialogs and sheets) and full (buttons). Elevation is
tonal (0, 1, 3, 6, 8, 12dp). Motion: 150-500 ms with the emphasized curves.
Every tap target is at least 48dp (`test/touch_target_test.dart`).

### Density and text size
Comfortable or Compact, and 90–140% text size, both in Settings.

## 3. Component states
Every interactive element has: default, hover (cards lift with a shadow),
pressed (ink splash), keyboard focus (orange 2 px ring on fields and cards, a
tint on buttons and rows), and disabled (50% and not tappable). Focus is
always visible. Icon-only buttons carry a tooltip that is also their
accessibility label.

## 4. Screen specs

### A. Library (the home screen)
- Left: "01 / LIBRARY", the headline, search (press `/`), All decks and Folders
  tabs with counts, one row per deck (monogram, title, source and folder,
  counts, last studied), arrow keys to move and Return to open, then Create
  deck from notes and Capture a recording.
- Right: the selected deck. Title, one-line summary, Open deck, a drawn cover,
  four figures (flashcards, questions, podcasts, mastered), a recall panel
  (the next due card with Reveal answer, a quiz tab, a notes tab), and cards to
  listen or to focus. The deck chosen first is one with cards due.
- Status words in mono tell the state: READY TO STUDY, CAUGHT UP, NO CARDS YET,
  MAKING CARDS.
- Empty library: the detail side shows the three-step explainer with **Add
  notes** and **Try a sample deck**.
- Feedback: "'X' is ready · N cards" toast; deletes show Undo for 6 seconds.
- Analytics follows the same hierarchy: one strip of figures, two chart panels,
  a mastery panel beside a lifetime list, then a table of decks.

### B. Data entry / form (Create deck, Study settings)
- Create deck is a sheet that moves through **choose a source → (link or
  record) → review and edit → generate**. The title is first, the large text
  area second, the primary action last and full width.
- Problems are shown inline in a warning box in plain words ("This PDF has no
  text…"), never as a code. Disabled primary actions say why through the
  helper text.
- Study settings is a right-hand drawer: scheduling target, default mode,
  retention slider, steps, multipliers, maximum interval. **Save** stays
  disabled until something changes; **Reset to defaults** is always there.
- Fields: 8 px grid, outlined, orange focus ring, red error border with text.

### C. Settings / preferences (`settings_page.dart`)
- Reached from the sidebar gear, the header avatar, the command palette or
  ⌘/Ctrl ,.
- **Appearance**: Theme (Light / Dark), Density (Comfortable / Compact), Text
  size slider with reset. All apply at once and are remembered.
- **Studying**: Socratic guidance switch.
- **Keyboard shortcuts**: the full map below.
- **About**: where your data lives (on this device).

## 5. Keyboard map
`⌘` on macOS, `Ctrl` on Windows and Linux. Also shown in Settings and by ⌘ /.

| Anywhere | |
|---|---|
| Search and commands | ⌘ K |
| New deck | ⌘ N |
| New folder | Shift ⌘ N |
| Find a deck | ⌘ F |
| Fold the Library list pane | ⌘ B |
| Settings | ⌘ , |
| Keyboard shortcuts | ⌘ / |
| Dashboard, Flashcards, Focus timer, Folders | ⌘ 1, 2, 3, 4 |

| Studying | |
|---|---|
| Show or hide the answer | Space |
| Rate Unfamiliar / Learning / Familiar / Mastered | 1 2 3 4 |
| Previous / next card | ← → |
| Leave | Esc |

| Quiz | |
|---|---|
| Choose an option | A B C D or 1 2 3 4 |
| Previous / next question | ← → |
| Leave | Esc |

Tab and Shift Tab move through controls in reading order; Enter and Space
activate the focused control; Esc closes dialogs, drawers and the palette.

## 6. Known gaps
- **Dark mode** is a real Material 3 dark scheme from the same seed; the
  status colours have dark variants.
- **Skeleton loaders** are used for decks being made and their notes. Other
  lists load instantly from the device.
- **Density** changes the theme's visual density but never drops a control
  under 48dp; page margins do not change.
- Windows and Linux builds are not yet generated (macOS, iOS, Android exist).
