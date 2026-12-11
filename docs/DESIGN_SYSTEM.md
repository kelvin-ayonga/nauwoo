# Nauwoo desktop design system

How the desktop app is laid out, and the rules every screen follows. The code
that implements it is named next to each part.

## 1. Layout

```
┌──────────────────────────────────────────────────────────────────────────┐
│ nauwoo. │ PERSONAL / LIBRARY         ⌕ Search everywhere ⌘K  STREAK / 07  (G) │ Top bar, 64
├────┬─────────────────────────┬───────────────────────────────────────────┤
│ ▤  │ 01 / LIBRARY         ▯  │ 02 / SELECTED DECK      READY TO STUDY  …  │
│Lib │ A place for your        │ Deck title (44, light)        [Open deck ↗]│
│ ▥  │ thinking.               │ one-line summary                           │
│Cards│ [ Search decks…   / ]  │ ┌───────────── cover drawing ────────────┐ │
│ ☑  │ All decks 03  Folders   │ └────────────────────────────────────────┘ │
│Quiz│ ┃ EC  Deck one       →  │ 28 FLASHCARDS │ 14 QUESTIONS │ 03 │ 68% ▬  │
│ ♪  │   28 CARDS / 14 Q TODAY │ ┌ Flashcards │ Take a quiz │ View notes ──┐ │
│Aud │ ─────────────────────── │ │ QUICK RECALL                  01 / 28  │ │
│ ▭  │   BI  Deck two      …   │ │ The next due question…                 │ │
│Fold│                         │ │ [Study flashcards →]    Reveal answer  │ │
│ ▮  │ [+ Create deck from …]  │ └────────────────────────────────────────┘ │
│Ins │ [🎙 Capture a recording]│ [🎧 Listen to this deck] [⏱ Make time…]    │
│ ?  │ LOCAL WORKSPACE · SAVED │ BUILT FROM NOTES      LAST STUDIED / TODAY │
│ ⚙  │                         │                                            │
└────┴─────────────────────────┴───────────────────────────────────────────┘
 rail 80        list pane 36% (360–520, foldable)          detail pane
```

- **Top bar** (`desktop_chrome.dart`, `TopBar`): wordmark, a mono line saying
  where you are, search (opens the command palette), streak, profile.
- **Rail** (`NavRail`): Library, Cards, Quizzes, Audio, Folders, Insights, and
  Help and Settings at the bottom. The active item sits on a tinted square. A
  dot on Cards means cards are due.
- **Library** (`library_page.dart`): list on the left, selected deck on the
  right. ⌘/Ctrl B folds the list so the deck gets the whole width. Below 920
  wide it becomes the plain deck list (also on phones).
- Other pages (Cards, Quizzes, Audio, Insights, Settings) fill the space
  right of the rail; content is centred and capped at 1120.
- **Window controls** are the operating system's own.

## 2. Tokens (`lib/core/tokens.dart`, `theme.dart`, `appearance.dart`)

### Colour
A quiet forest-and-paper palette. Structure comes from hairlines and tint, not
shadows.

| Role | Token | Value |
|---|---|---|
| Text, darkest surfaces | `ink` | #1B3A31 |
| Secondary text | `muted` | #5F7369 |
| Accent (buttons, active tab, progress) | `accent` | #2F5D50 |
| Accent text and outlines | `accentDeep` | #24493F |
| Selected row, active rail item, chips | `tint` | #E2EAE0 |
| Page | `paper` | #F6F7F1 |
| List pane | `panel` | #EEF1E8 |
| Hairlines | `line` | #D7DDD0 |
| Cards, fields | `card` | #FBFCF8 |
| Learned (secondary green) | `mintDeep` | #3E7566 |
| Success / warning / danger / info | `Status.*` | #0C7F58 / #B45309 / #D92D20 / #2563EB |

### Typography
System font for reading (SF Pro, Segoe UI). A monospace face (Menlo, Consolas)
for small markers: counts, dates, key hints, "01 / LIBRARY". Big titles are
light (400–500); labels and buttons are 500–600. Scale: 12, 14, 16, 18, 22, 28,
with 32 and 44 for figures and deck titles.

### Spacing, radii, motion
8pt grid (`Space`). Corners are small: 6 for buttons and fields, 8–10 for
cards, 12 for dialogs. Motion: 150 / 220 / 300 ms, ease-out.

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
| Show or hide sidebar | ⌘ B |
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
- **Dark mode** is a colour filter over the whole app (light surfaces invert,
  hues are kept, photos are restored). It works everywhere, but a real dark
  palette would give exact contrast control. That needs the hard-coded colours
  moved into theme roles first.
- **Skeleton loaders** are used for decks being made and their notes. Other
  lists load instantly from the device.
- **Density** changes the theme's visual density; page gutters do not change.
- Windows and Linux builds are not yet generated (macOS, iOS, Android exist).
