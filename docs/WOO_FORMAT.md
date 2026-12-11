# The .woo deck file

A `.woo` file is a ZIP archive (renamed) that holds one deck: cards, notes,
quiz, podcast scripts and pictures. It carries content only, never anyone's
study progress.

```
my-deck.woo
├─ deck.json                      required: details, settings, flashcards, and where the rest is
├─ content/
│  ├─ notes.md                    study notes (markdown)
│  ├─ quizzes.json                quiz questions
│  ├─ source_text.md              the text the deck was made from
│  └─ podcasts/
│     ├─ pod_01.json              the script (who says what)
│     └─ pod_01.mp3               real audio, when it exists (optional; kept, not played yet)
└─ assets/
   ├─ media/img_001.png           pictures used by image-occlusion cards
   └─ sources/…                   original files (not imported)
```

## deck.json

```json
{
  "schema_version": 2,
  "app_version": "1.0.0",
  "id": "deck_9f8a7b6c",
  "title": "Neuroscience 101: Action Potentials",
  "description": "How neurons fire, and why.",
  "created_at": "2026-10-26T09:48:00Z",
  "exported_at": "2026-10-26T10:02:00Z",
  "exam_date": "2026-11-03",
  "study_settings": {
    "target": "exam", "default_mode": "due", "desired_retention": 0.9,
    "learning_minutes": 10, "relearn_minutes": 10,
    "learning_multiplier": 1.2, "mastered_bonus": 1.3, "max_interval_days": 365
  },
  "notes": "content/notes.md",
  "quiz": "content/quizzes.json",
  "source_text": "content/source_text.md",
  "original_sources": [
    { "id": "src_01", "type": "youtube_url", "title": "CrashCourse Biology", "url": "https://…" }
  ],
  "podcasts": [
    { "id": "pod_01", "title": "…", "script": "content/podcasts/pod_01.json", "audio": null, "duration_seconds": 420 }
  ],
  "flashcards": [
    { "id": "card_001", "type": "basic", "front": "…", "back": "…" },
    { "id": "card_002", "type": "cloze", "group": "grp_1",
      "cloze": { "text": "The {{c1::axon hillock}} sums inputs and {{c2::triggers}} the spike.", "number": 1 } },
    { "id": "card_003", "type": "image_occlusion", "group": "grp_2",
      "image": "assets/media/img_001.png", "image_aspect": 1.5, "mask_index": 0,
      "masks": [ { "left": 0.1, "top": 0.2, "right": 0.35, "bottom": 0.4, "question": "…", "answer": "…" } ] }
  ]
}
```

- `source types`: `youtube_url`, `web_url`, `pdf`, `audio`, `text`.
- Mask numbers are fractions of the picture, 0 to 1.
- Cloze cards from one sentence share a `group`; write one entry per gap number.

## What the importer accepts

The smallest valid file:

```json
{ "title": "Capitals", "flashcards": [ { "front": "France?", "back": "Paris" } ] }
```

- A missing `type` is basic. Missing description, notes, quiz, podcasts and
  settings fall back to defaults. Unknown fields are ignored. A missing title
  uses the file name. There must be some content (cards, notes, quiz or a
  podcast).
- Cards missing a front or back, cloze text without a gap, and image cards
  without their picture are skipped and counted in the preview.
- Pictures on basic cards (`media`) are not shown yet; the cards are kept.
- A file zipped inside a single top folder still opens.
- Settings are pulled into their allowed ranges.

## Refused

Not a ZIP, no `deck.json`, invalid JSON, `schema_version` newer than 2, a path
that leaves the folder (`..`, a leading `/`, backslashes, drive letters), more
than 5,000 files, more than 10,000 cards, a file over 100 MB inside, 500 MB
unpacked, or 200 MB packed.

## Import behaviour

- Always a new deck with new ids; cards start fresh, with no study history.
- The file's `id` is remembered. Importing the same file again asks whether to
  **replace** the earlier import (its progress is lost) or **keep both**.
- Import: Library "Create deck from notes" sheet → Deck file, ⌘/Ctrl O, the
  command palette, dropping the file on the window, or double-clicking it in
  Finder (macOS).
- Export: deck menu → Export → Deck file.
