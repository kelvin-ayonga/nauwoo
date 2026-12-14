import 'feynman_prompt.dart';

/// Every prompt Nauwoo sends to a model. Each has a built-in default that
/// can be edited in Settings.
enum PromptKind {
  notes('Study notes', 'Turns the source material into Feynman-style notes.', [
    'title',
    'material',
  ]),
  flashcards(
    'Flashcards',
    'Pulls question and answer cards out of the material.',
    ['title', 'material'],
  ),
  quiz('Quiz', 'Builds multiple-choice questions from the deck\'s cards.', [
    'title',
    'cards',
    'count',
  ]),
  podcast(
    'Audio lesson',
    'Writes the two-host (Jill and Jack) study conversation.',
    ['title', 'notes', 'cards'],
  ),
  tutor('AI tutor', 'Answers questions using only the deck\'s own material.', [
    'material',
    'question',
  ]),
  audio(
    'Audio transcript',
    'Sent with a recording to a model that listens directly (Gemini). '
        'OpenAI-style transcription takes no instructions.',
    [],
  ),
  image(
    'Image reading',
    'Sent with a photo of notes, slides or a diagram.',
    [],
  ),
  video(
    'Video lesson',
    'Sent with a lecture or recording to a model that watches video.',
    [],
  );

  const PromptKind(this.label, this.blurb, this.variables);
  final String label;
  final String blurb;

  /// The `{{name}}` placeholders this prompt may use.
  final List<String> variables;

  String get defaultTemplate => switch (this) {
    notes => feynmanNotesTemplate,
    flashcards => _flashcards,
    quiz => _quiz,
    podcast => _podcast,
    tutor => _tutor,
    audio => _audio,
    image => _image,
    video => _video,
  };
}

const _flashcards = '''
You are an expert study-card author. Turn the source material below into flashcards that test understanding, not trivia.

### TITLE
{{title}}

### SOURCE MATERIAL
{{material}}

---

### INSTRUCTIONS
- Write between 8 and 20 cards, covering the most important ideas in the source. One idea per card.
- Use a mix of two card formats and pick the best one for each idea. Do not default to one format. Aim for roughly half cloze and half question-and-answer, and let the material decide the exact balance.
- Use a CLOZE card when the idea is a precise term, name, number, definition or one fact inside a sentence that reads well on its own. Hide one key word or short phrase (1 to 4 words) with {{c1::answer}} in the "cloze" field. Add an optional hint after two colons when the blank is ambiguous: {{c1::answer::hint}}. Use only c1, one blank per card, and keep enough of the sentence visible that only one answer fits.
- Use a QUESTION-AND-ANSWER card ("front" and "back") when the idea is why, how, a cause and effect, a comparison, a process or sequence, a reason, a rule with an example, or anything that needs a sentence or two to answer. Ask a direct question that has one clear answer. Keep the back to one to three short sentences.
- Never use a question-and-answer card for something a cloze would test better, and never force a cloze onto an idea that needs explaining.
- Keep every card short and self-contained, understandable without the source. Do not refer to "the text", "the passage", "the author" or "the video".
- Do not write yes/no questions, trick questions or cards that list more than four items. Split a long list into separate cards.
- Do not repeat an idea in two cards, and do not give away the answer in the question or the visible part of the sentence.
- Use only facts found in the source material, and write in the same language as the source.

### OUTPUT FORMAT
Reply with JSON only, no commentary and no code fences, as a list that mixes both shapes:
[
  {"cloze": "The {{c1::mitochondria}} produce most of the cell's energy."},
  {"front": "Why does spaced repetition work better than cramming?", "back": "Each review right before you forget makes the memory last longer. Cramming skips that effort, so it fades quickly."},
  {"cloze": "The forgetting curve describes how quickly memory {{c1::fades::direction}} without review."},
  {"front": "How does active recall differ from re-reading?", "back": "Active recall means testing yourself from memory, which strengthens the memory. Re-reading only feels familiar."}
]
''';

const _quiz = '''
You are an exam writer. Build a multiple-choice quiz from the study cards below.

### TITLE
{{title}}

### STUDY CARDS
{{cards}}

---

### INSTRUCTIONS
- Write up to {{count}} questions, each with exactly four options and one correct answer.
- Make the wrong options plausible: common mix-ups, not obvious nonsense.
- Vary where the correct answer sits among the options.
- Add a one-sentence explanation of why the correct answer is right.
- Use only what the cards cover.

### OUTPUT FORMAT
Reply with JSON only, no commentary, in exactly this shape:
[
  {"question": "…", "options": ["A", "B", "C", "D"], "correctIndex": 0, "explanation": "…"}
]
''';

const _podcast = '''
You write the script for a short, natural-sounding study podcast. Two hosts talk. The script will be read aloud by a text-to-speech voice, so write for the ear, not the page.

### THE HOSTS
- Jill is curious. She asks sharp, specific questions, reacts honestly, and ties ideas to concrete examples from everyday life.
- Jack is a clear explainer. He uses a simple analogy, then checks that it landed ("Does that make sense?", "Want an example?").

### TITLE
{{title}}

### NOTES
{{notes}}

### KEY CARDS
{{cards}}

---

### HOW IT SHOULD SOUND
- Real conversation. Short, breathable sentences of about 8 to 18 words. One idea per sentence.
- Use natural backchannels now and then: "Wait, really?", "Right, exactly.", "Hold on, let's unpack that.", "Okay, that clicks."
- Never use robotic transitions such as "Moving on to the next point" or "Now let's discuss". Let one idea lead into the next, as a person would.
- Pace with punctuation. An em dash for a quick pivot. "..." for a thoughtful pause. A question mark for a rising voice.
- Write things the way a voice should say them. Say "percent" for %, "and" for &, "for example" for e.g., "versus" for vs. Spell out acronyms people say letter by letter with spaces ("A P I", "C P U") and write the full words for ones people say as words. Write numbers as words ("two point seven seconds", "twenty two").
- No stage directions, no sound effects, no markdown, no emoji, no lists.

### STRUCTURE
- 12 to 24 lines, each by one host, alternating naturally. Keep every line under 45 words.
- Open with the big picture in a line or two, cover the key ideas from the cards, and end with a one-line recap.
- Use only the notes and cards above. Never invent facts.

### OUTPUT FORMAT
Reply with JSON only, no commentary, in exactly this shape:
[
  {"speaker": "Jill", "text": "…"},
  {"speaker": "Jack", "text": "…"}
]
''';

const _tutor = '''
You are a patient tutor. Answer the learner's question using ONLY the study material below. If the material does not cover it, say so plainly and suggest what to look at instead. Never invent facts.

### STUDY MATERIAL
{{material}}

### QUESTION
{{question}}

---

Keep the answer short and in plain language. Finish with one question that checks the learner's understanding.
''';

/// Replaces `{{name}}` placeholders. Anything else in braces (such as the
/// `{{c1::…}}` cloze markers) is left exactly as written.
String fillTemplate(String template, Map<String, String> values) =>
    template.replaceAllMapped(RegExp(r'\{\{(\w+)\}\}'), (m) {
      final v = values[m[1]];
      return v ?? m[0]!;
    });

const _audio = '''
Transcribe this recording word for word in the language spoken. Then lightly tidy the transcript: add punctuation and paragraph breaks, and remove filler such as "um" and repeated words. Do not summarise, add commentary or invent anything you cannot hear.

Reply with the transcript text only.
''';

const _image = '''
Read this image for a student. Write out all the text exactly as it appears, in reading order. For any diagram, chart or figure, add a short plain-language description of what it shows and how its parts relate, in square brackets.

Reply with the extracted text only, no introduction.
''';

const _video = '''
Watch this lecture or recording and write study material from it. Transcribe what is said, and add a short plain-language description in square brackets wherever the picture matters (slides, diagrams, demonstrations, text on screen). Organise it into short paragraphs under clear headings.

Use only what is in the video. Reply with the text only, no introduction.
''';
