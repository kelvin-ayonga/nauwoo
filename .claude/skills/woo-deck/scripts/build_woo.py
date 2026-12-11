#!/usr/bin/env python3
"""Validate a deck spec (JSON) and write it as a Nauwoo .woo file.

Usage: build_woo.py spec.json out.woo

The checks mirror what the app's importer (lib/data/woo.dart) enforces, so a
file that passes here opens in the app without cards being skipped.
"""
import json
import re
import sys
import zipfile
from datetime import datetime, timezone

SCHEMA_VERSION = 2
MAX_TEXT = 20000
MAX_CARDS = 10000
CLOZE = re.compile(r"\{\{c(\d+)::(.+?)(?:::(.+?))?\}\}", re.S)
SOURCE_TYPES = {"text", "web_url", "youtube_url", "pdf", "audio", "video"}


def text(v):
    return v.strip() if isinstance(v, str) and v.strip() else None


def build(spec):
    errors = []
    title = text(spec.get("title"))
    if not title:
        errors.append("title is required")

    cards, notes_n = [], 0
    for i, c in enumerate(spec.get("flashcards") or [], 1):
        where = f"flashcards[{i}]"
        if text(c.get("cloze")):
            t = c["cloze"].strip()
            if not CLOZE.search(t):
                errors.append(f"{where}: cloze needs a {{{{c1::answer}}}} gap")
            elif len(t) > MAX_TEXT:
                errors.append(f"{where}: cloze text is over {MAX_TEXT} characters")
            else:
                cards.append({"type": "cloze", "cloze": {"text": t}})
        else:
            f, b = text(c.get("front")), text(c.get("back"))
            if not f or not b:
                errors.append(f"{where}: needs both front and back (or cloze)")
            elif len(f) > MAX_TEXT or len(b) > MAX_TEXT:
                errors.append(f"{where}: text is over {MAX_TEXT} characters")
            else:
                cards.append({"type": "basic", "front": f, "back": b})
    if len(cards) > MAX_CARDS:
        errors.append(f"too many cards ({len(cards)} > {MAX_CARDS})")
    for n, c in enumerate(cards, 1):
        c["id"] = f"card_{n:03d}"

    quiz = []
    for i, q in enumerate(spec.get("quiz") or [], 1):
        where = f"quiz[{i}]"
        opts = [text(o) for o in (q.get("options") or [])]
        idx = q.get("correct_index")
        if not text(q.get("question")):
            errors.append(f"{where}: question is empty")
        elif not (2 <= len(opts) <= 6) or None in opts:
            errors.append(f"{where}: needs 2 to 6 non-empty options")
        elif not isinstance(idx, int) or isinstance(idx, bool) or not 0 <= idx < len(opts):
            errors.append(f"{where}: correct_index must point at an option (0-based)")
        else:
            quiz.append(
                {
                    "id": f"q_{len(quiz) + 1:02d}",
                    "question": q["question"].strip(),
                    "options": opts,
                    "correct_index": idx,
                    "explanation": text(q.get("explanation")) or "",
                }
            )

    pods = []
    for i, p in enumerate(spec.get("podcasts") or [], 1):
        lines = [
            {"speaker": text(l.get("speaker")), "text": text(l.get("text"))}
            for l in (p.get("lines") or [])
        ]
        lines = [l for l in lines if l["speaker"] and l["text"]]
        if not lines:
            errors.append(f"podcasts[{i}]: needs lines with speaker and text")
            continue
        pods.append({"title": text(p.get("title")) or "Podcast", "lines": lines})

    notes = text(spec.get("notes"))
    source_text = text(spec.get("source_text"))
    if not (cards or quiz or notes or pods):
        errors.append("nothing to import: add cards, notes, a quiz or a podcast")

    src = spec.get("source") or {}
    stype = src.get("type", "text")
    if stype not in SOURCE_TYPES:
        errors.append(f"source.type must be one of {sorted(SOURCE_TYPES)}")
    if stype in ("web_url", "youtube_url") and not str(src.get("url", "")).startswith(
        ("http://", "https://")
    ):
        errors.append("source.url must be an http(s) link for web_url / youtube_url")

    exam = spec.get("exam_date")
    if exam is not None:
        try:
            datetime.strptime(exam, "%Y-%m-%d")
        except (TypeError, ValueError):
            errors.append("exam_date must look like 2026-12-31")

    if errors:
        raise SystemExit("Spec problems:\n- " + "\n- ".join(errors))

    now = datetime.now(timezone.utc).strftime("%Y-%m-%dT%H:%M:%SZ")
    files = {}
    if notes:
        files["content/notes.md"] = notes
    if source_text:
        files["content/source_text.md"] = source_text
    if quiz:
        files["content/quizzes.json"] = json.dumps({"questions": quiz}, indent=2)
    pod_entries = []
    for n, p in enumerate(pods, 1):
        path = f"content/podcasts/pod_{n:02d}.json"
        files[path] = json.dumps({"title": p["title"], "lines": p["lines"]}, indent=2)
        pod_entries.append(
            {"id": f"pod_{n:02d}", "title": p["title"], "script": path, "audio": None}
        )

    source = {"id": "src_01", "type": stype, "title": text(src.get("title")) or title}
    if src.get("url"):
        source["url"] = src["url"]

    deck = {
        "schema_version": SCHEMA_VERSION,
        "app_version": "1.0.0",
        "title": title,
        "description": text(spec.get("description")) or "",
        "created_at": now,
        "exported_at": now,
        "exam_date": exam,
        "notes": "content/notes.md" if notes else None,
        "quiz": "content/quizzes.json" if quiz else None,
        "source_text": "content/source_text.md" if source_text else None,
        "original_sources": [source],
        "podcasts": pod_entries,
        "flashcards": cards,
    }
    return deck, files


def main():
    if len(sys.argv) != 3:
        raise SystemExit(__doc__)
    spec_path, out = sys.argv[1:]
    with open(spec_path, encoding="utf-8") as f:
        deck, files = build(json.load(f))
    with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
        z.writestr("deck.json", json.dumps(deck, indent=2, ensure_ascii=False))
        for path, body in files.items():
            z.writestr(path, body)
    with zipfile.ZipFile(out) as z:  # read it back, as the app will
        assert z.testzip() is None
        names = z.namelist()
    print(
        f"Wrote {out}: {len(deck['flashcards'])} cards, "
        f"{len(json.loads(files['content/quizzes.json'])['questions']) if 'content/quizzes.json' in files else 0} quiz questions, "
        f"{len(deck['podcasts'])} podcasts ({len(names)} files)"
    )


if __name__ == "__main__":
    main()
