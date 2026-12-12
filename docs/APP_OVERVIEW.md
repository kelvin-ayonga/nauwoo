# Nauwoo: application overview

Nauwoo is a calm, local-first study app. You bring material (notes, PDFs,
web articles, YouTube videos, audio, video, photos) and it turns each piece
into a **deck**: flashcards, study notes, a quiz, and optional two-host
podcast lessons. A spaced-repetition scheduler then decides what to review
and when.

- **Platforms:** Flutter. macOS first, also iPad and iPhone; Android and the
  desktop layouts exist in the same codebase. Bundle id `io.pixeledge.nauwoo`.
- **Data:** stays on the device in one JSON file. No account, no server.
- **AI:** optional. With no model connected, a built-in offline generator
  still makes decks. With one connected, the app says which parts were
  written by a model and which by the offline generator.
- **Size:** about 27,000 lines of Dart in `lib/`, 29 test files in `test/`.

---

## 1. Product concepts

| Concept | What it is |
|---|---|
| **Deck** (`StudyMaterial`) | The unit of study. Has a title, summary, notes, flashcards, quiz, podcasts, an optional exam date and its own study settings. |
| **Source kind** (`MaterialKind`) | Where a deck came from: text note, PDF, image, YouTube, voice memo, audio file, video file, web article. |
| **Flashcard** | One of three types: *basic* (front/back), *cloze* (`{{c1::hidden}}` text) and *image occlusion* (masks over a picture). |
| **Folder** | A named group of decks (colour and icon). A deck can be in several folders. |
| **Quiz** | Multiple-choice questions on a deck, each with an explanation. Attempts are recorded as results. |
| **Podcast** | A two-host (Jill and Jack) spoken script about a deck, read aloud by the device voice. |
| **Rating / level** | After each card you rate it *Unfamiliar, Learning, Familiar, Mastered*. A card's level (same four names) drives the deck's mastery percentage. |
| **`.woo` file** | A portable single-deck export (a renamed ZIP). Content only, never study progress. See `docs/WOO_FORMAT.md`. |

---

## 2. Features

### 2.1 Library
The home screen. On wide windows (920 px and up) it is a **list and detail**
layout with three tabs that share one frame:

- **All decks:** searchable list; selecting a deck shows its details on the
  right: title, summary, a one-line count (flashcards, questions, podcasts,
  due), and that deck's analytics. The single button is **Open deck**. The
  "⋯" menu has Open, Share, Study settings, Rename, Export, Move and Delete.
- **Folders:** list of folders; the detail pane shows the folder's decks.
- **Audio:** list of podcasts; the detail pane is the player itself
  (header card with controls, full-width transcript). It never autoplays.

On narrow windows the same content becomes a single-column dashboard. The
dashboard also carries a "today" banner: what is due now and one button to
start it.

### 2.2 Creating decks
"Create deck from notes" (also `⌘N`) offers every source:

- typed or pasted text
- PDF (text extracted on-device)
- web article (fetched and cleaned)
- YouTube link (transcript fetched)
- image or photo of notes (read by a vision model)
- voice memo (dictated with the device's speech recognition)
- audio and video files (transcribed by a model)
- drag-and-drop of images onto the desktop window
- import of a `.woo` file

The text goes to the AI service, which returns a summary, flashcards and
study notes written to a Feynman-style prompt. Decks appear immediately in a
"making cards" state and fill in when generation finishes.

### 2.3 The deck page
Opened from the Library or My Decks. Tabs: **Notes, Flashcards, Quiz, Tutor,
Podcast, Analytics**.

- **Notes:** markdown-lite notes, editable, can be regenerated.
- **Flashcards:** list, add, edit, delete; cloze and image-occlusion editors
  (draw masks on a picture); regenerate cards.
- **Quiz:** generate, add, edit and delete questions; take the quiz.
- **Tutor:** chat grounded only in the deck's source text, with starter
  questions. A *Socratic* setting makes guidance hint-first instead of
  giving the answer away.
- **Podcast:** generate, play, regenerate, delete.
- **Analytics:** see 2.7.

### 2.4 Studying flashcards
A full-screen study session over due cards (or all cards, per the deck's
study mode). Show the answer with Space, rate 1 to 4, move with the arrow
keys, leave with Esc. Each button previews the next interval ("10m", "3d").
Cloze cards hide one group at a time; image-occlusion cards hide one mask.

### 2.5 Quizzes
Multiple choice with keyboard answers (A–D or 1–4). Hints, explanations and
answer grading can come from the AI. Attempts record score and time and feed
the quiz trend.

### 2.6 Podcasts
The AI (or offline generator) writes a Jill and Jack conversation from the
deck's notes and cards. It is spoken by the device text-to-speech voice
(`flutter_tts`), with a transcript that follows the spoken line, skip back
and forward, progress, and regenerate. A banner states whether a model or the
offline generator wrote it, with a retry-with-AI action.

### 2.7 Analytics
Per deck (and across all decks on the Analytics page): exam readiness,
plan consistency, flashcard accuracy, quiz accuracy, study activity per day,
quiz trend, where cards stand by level, weak areas (most-missed cards) or
"where to begin" for a deck not yet reviewed, estimated study time, card
coverage and predicted retention. Ranges: 7 days, 30 days, all time.

### 2.8 Other pages
- **Cards** (Flashcards page): cross-deck study entry.
- **Quizzes:** cross-deck quiz entry.
- **Focus timer:** Pomodoro-style alternating focus and break intervals;
  completed minutes are logged per day.
- **My Decks:** table-style list of every deck.
- **Settings:** appearance (light/dark, comfortable/compact, text scale),
  sample deck, AI models, shortcuts.
- **AI settings:** see section 5.

### 2.9 Scheduling
`AnkiScheduler` (SM-2 family) behind a `Scheduler` interface so FSRS could be
swapped in. Per-deck `StudySettings`:

- target: *continuous* or *exam* (with an exam date, the last review lands the
  day before it and nothing is scheduled past it)
- default mode: due only, or all cards
- desired retention (0.9 default), learning and relearn minutes (10),
  "Learning" multiplier (1.2), "Mastered" bonus (1.3), maximum interval
  (365 days)

### 2.10 Desktop affordances
- Command palette (`⌘K`): jump to a page, deck or folder, or start an action.
- Native macOS menu bar; shortcuts for other platforms.
  `⌘N` new deck, `⇧⌘N` new folder, `⌘F` find, `⌘O` import, `⌘B` fold the Library list,
  `⌘,` settings, `⌘/` shortcut reference, `⌘1`–`⌘4` go to a page.
- Right-click context menus, toasts with **Undo** for deletes.
- Dark mode is a real Material 3 dark theme generated from the same seed.
- Every delete or remove asks for confirmation (`confirmAction`) and can be
  undone from the toast, backed by `Removed` snapshots.

---

## 3. Architecture

Layered, with one shared state object and injectable boundaries for tests.

```
lib/
├─ main.dart              app entry, wires prefs, store, AI, speech, sources
├─ main_demo.dart         demo entry point (kept deliberately)
├─ core/                  theme, tokens, layout helpers, dark mode, appearance
├─ domain/                pure Dart: models, scheduler, stats, cloze, export
├─ data/                  Store (JSON file), Prefs, .woo reader/writer
├─ ai/                    AiService, LLM client, prompts, settings, routing
├─ services/              sources (PDF, web, YouTube), speech, dictation, pickers
├─ state/app_state.dart   AppState: the single ChangeNotifier
└─ ui/                    screens, dialogs, shared widgets
```

### 3.1 State
`AppState` (Provider `ChangeNotifier`, ~1,170 lines) owns materials, cards,
folders, quiz results, podcasts, review days and counts, focus minutes and
the Socratic flag. All writes go through it, then it saves. Pages read it with
`context.watch<AppState>()`.

### 3.2 Persistence
- **`FileStore`:** one portable JSON file, `nauwoo_data.json`, in the app
  documents directory, plus a `media/` folder for pictures. Behind the
  abstract `Store`, so tests use an in-memory or temp-file store.
- **`FilePrefs`:** a separate `nauwoo_prefs.json` for per-device UI state (last
  page, sidebar). It never travels with a backup, and errors are ignored.
- **AI settings:** held in `AiSettings` (section 5).

### 3.3 Dependency injection
`NauwooApp` accepts optional `store`, `ai`, `speech`, `prefs`, `aiSettings`,
`sources` and `dictation`. Production passes none and gets the real ones;
tests pass fakes. This is why most behaviour is testable without a device.

### 3.4 Navigation
`HomeShell` keeps a stack of seven pages: Library (also Folders and
Podcasts), Flashcards, Focus, Quizzes, Analytics, My Decks, Settings.
`NavItem` names the destinations; navigation adapts to the window class (see 3.5). Deck pages, study sessions, quizzes and editors are
pushed routes on top.

### 3.5 Responsive layout
- Window classes (`WindowSize`): compact under 600dp gets a bottom
  `NavigationBar`, medium (600-839dp) a `NavigationRail`, expanded (840dp and
  up) a `NavigationDrawer`. Margins are 16dp compact and 24dp otherwise.
- `kLibrarySplitWidth = 720`: list and detail; below it the Library is the
  plain list.
- Content widths in `core/layout.dart` (640 reading width, 1,120 for card
  grids); gutters from `pageGutter`.

### 3.6 Domain model notes
Pure Dart in `domain/`, no Flutter imports: `Flashcard` (type, schedule
fields `due`, `ease`, `intervalDays`, `reps`, `lapses`, `misses`, state),
`StudyMaterial`, `QuizQuestion`, `QuizResult`, `Podcast` and `PodcastLine`,
`Folder`, `StudySettings`. `stats.dart` derives deck statistics (mastery,
retention) from card levels.

---

## 4. Design system

Documented in `DESIGN.md` and `docs/DESIGN_SYSTEM.md`. In short:

- **Standard:** Material Design 3, enforced by `CLAUDE.md`. The theme lives in
  `lib/theme/` (`app_color_scheme`, `app_typography`, `app_tokens`,
  `app_theme`).
- **Colour:** one slate-blue seed, `#3A5F8A`, generates the light and dark
  schemes (`ColorScheme.fromSeed`). Widgets read `context.colors`; success,
  warning and info come from the `StatusColors` extension.
- **Type:** the system font mapped to the 15 Material 3 roles
  (`context.text`); no raw font sizes.
- **Surfaces:** tonal surface-container tiers and 1dp outlines; shapes from the
  7-level scale (cards 12, dialogs 28, buttons full); 4dp spacing grid; 48dp
  minimum tap targets.
- **Tokens:** `AppSpacing`, `AppShape`, `AppElevation`, `AppMotion`,
  `AppControl`, `WindowSize` in `lib/theme/app_tokens.dart` (aliased as `Space`,
  `Radii`, `Control` in `core/tokens.dart`); shared widgets (`Panel`,
  `Headline`, `Eyebrow`, `DeskButton`, `StatStrip`) in `ui/desk.dart` and
  `ui/common.dart`.
- **Principle:** each screen has one clear primary action; secondary actions
  live in menus.

---

## 5. AI layer

`AiService` is the single boundary for every AI feature:

| Method | Used for |
|---|---|
| `generateFromText` | summary, flashcards, notes for a new deck |
| `generateQuiz` | multiple-choice questions from cards |
| `generatePodcast` | the Jill and Jack script |
| `tutorReply` | answers grounded in the deck's source text |
| `gradeAnswer`, `hint`, `explain` | Socratic help in study and quizzes |
| `transcribeAudio`, `transcribeVideo`, `readImage` | turning media into text |

Implementations:

- **Built-in offline generator** (`ai_service.dart`): rule-based sentence and
  keyword extraction. Always available, no network.
- **`LlmAiService`** (`llm_ai_service.dart`) over **`llm_client.dart`**: calls
  real providers.

**Providers** (`llm_settings.dart`): Anthropic, OpenAI, Google Gemini, and a
custom OpenAI-compatible endpoint (for example Ollama or LM Studio, where a
key is optional). Each provider declares which tasks it supports.

**Tasks** can be routed to different providers: *Decks and text*, *Audio
transcription*, *Images*, *Video*. Prompts are editable in settings
(`prompts.dart`, `feynman_prompt.dart`). When generation falls back to the
offline generator, `offlineReason` says why and the UI shows an origin banner
with "Connect an AI model", "Why?" and "Retry with AI".

---

## 6. File format

`.woo` is a ZIP with `deck.json` plus `content/` (notes, quizzes, source text,
podcast scripts and optional audio) and `assets/` (pictures). It carries
content only. Importing offers to replace an existing copy of the same deck.
Full specification: `docs/WOO_FORMAT.md`. A sample is in `docs/sample.woo`.

---

## 7. Dependencies

`provider` (state), `path_provider` (storage paths), `image_picker`,
`file_picker`, `desktop_drop` (inputs), `flutter_tts` and `speech_to_text`
(voice), `http`, `html`, `youtube_explode_dart`, `syncfusion_flutter_pdf`
(source readers), `archive` (the `.woo` ZIP). Dev: `flutter_test`,
`flutter_lints`.

---

## 8. Quality

- `flutter analyze` is clean; the suite has about 466 widget and unit tests
  across 29 files (scheduler, cloze, `.woo`, AI models, library, folders,
  podcasts, study and quiz screens, tablet and desktop layouts, stress).
- Tests drive the real widgets with fake store, AI, speech and sources.
- Not covered by tests: real device audio playback, the real AI providers,
  and the macOS menu bar.

## 9. Build and run

```bash
flutter pub get
flutter run -d macos          # or an iPad/iPhone simulator id
flutter analyze
flutter test
```

## 10. Known limits and ideas

- Podcasts are spoken by the device voice; generated audio files in a `.woo`
  are kept but not played yet.
- Scheduling is SM-2 family; the `Scheduler` interface leaves room for FSRS.
- Data is local only; there is no sync across devices. `.woo` export is the
  way to move a deck.
- `lib/main_demo.dart` is a demo entry kept on purpose.
