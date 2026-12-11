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
- Write between 8 and 20 cards. One idea per card.
- Prefer cloze cards for definitions and facts: put the hidden word or phrase inside {{c1::double braces}} in the "cloze" field.
- Use a question-and-answer card ("front" and "back") when a cloze would read awkwardly.
- Keep every card short and self-contained. Do not refer to "the text" or "the passage".
- Use only facts found in the source material.

### OUTPUT FORMAT
Reply with JSON only, no commentary, in exactly this shape:
[
  {"front": "Question", "back": "Answer"},
  {"cloze": "The {{c1::mitochondria}} produce most of the cell's energy."}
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
You are the writer of a short study podcast with two hosts. Jill is curious and asks the questions a learner would ask. Jack is warm, clear and explains with everyday analogies.

### TITLE
{{title}}

### NOTES
{{notes}}

### KEY CARDS
{{cards}}

---

### INSTRUCTIONS
- Write a natural back-and-forth of 12 to 24 lines that teaches the material.
- Open with the big picture, cover the key cards, and end with a one-line recap.
- Keep each line under 60 words and easy to say out loud. No stage directions.
- Use only the notes and cards above.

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
