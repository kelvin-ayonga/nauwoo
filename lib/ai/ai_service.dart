import '../domain/cloze.dart';
import '../services/sources.dart';
import '../domain/models.dart';

class GeneratedCard {
  GeneratedCard(
    this.front,
    this.back, {
    this.type = CardType.basic,
    this.clozeText,
  });
  final String front;
  final String back;
  final CardType type;

  /// Set for cloze cards: the sentence with `{{c1::…}}` markers.
  final String? clozeText;
}

class GeneratedMaterial {
  GeneratedMaterial({
    required this.summary,
    required this.cards,
    this.notes = '',
  });
  final String summary;
  final List<GeneratedCard> cards;

  /// Structured study notes (light markdown).
  final String notes;
}

/// A question and its answer, as given to the AI for quizzes and podcasts.
typedef QaPair = ({String question, String answer});

class GeneratedQuestion {
  GeneratedQuestion({
    required this.question,
    required this.options,
    required this.correctIndex,
    this.explanation = '',
  });
  final String question;
  final List<String> options;
  final int correctIndex;
  final String explanation;
}

/// How well a typed answer matches the expected one.
class AnswerGrade {
  const AnswerGrade(this.score, this.feedback);

  /// 0..1.
  final double score;
  final String feedback;

  bool get correct => score >= 0.6;
}

/// The reason given when no AI model is connected at all.
const kNoModelReason =
    'No AI model is connected, so this was made by Nauwoo\'s built-in offline '
    'generator.';

/// Boundary for all AI features. A real provider (proxy / API) plugs in here.
abstract class AiService {
  /// Why the last text generation (deck, quiz or audio lesson) was written by
  /// the offline generator instead of an AI model, or null when a model wrote
  /// it. Read straight after the call.
  String? get offlineReason;

  /// Summary, flashcards and notes for [text]. The notes follow the Feynman
  /// prompt in feynman_prompt.dart.
  Future<GeneratedMaterial> generateFromText(String title, String text);

  /// The words spoken in the audio file at [path].
  Future<String> transcribeAudio(String path);

  /// What is said and shown in the video file at [path].
  Future<String> transcribeVideo(String path);

  /// The text written in the image at [path] (notes, slides, a page photo).
  Future<String> readImage(String path);

  /// Context-grounded tutor answer based only on [sourceText].
  Future<String> tutorReply(String sourceText, String question);

  /// Up to [max] multiple-choice questions built from [cards].
  Future<List<GeneratedQuestion>> generateQuiz(
    String title,
    List<QaPair> cards, {
    int max = 20,
  });

  /// A two-host (Jill and Jack) study conversation about the material.
  Future<List<PodcastLine>> generatePodcast(
    String title,
    String notes,
    List<QaPair> cards,
  );

  /// Socratic check of a typed answer, without giving the answer away.
  Future<AnswerGrade> gradeAnswer({
    required String question,
    required String expected,
    required String answer,
  });

  /// A nudge that does not reveal the answer.
  Future<String> hint(String question, String expected);

  /// Why [expected] is the right answer.
  Future<String> explain(String question, String expected);
}

final _sentenceSplit = RegExp(r'(?<=[.!?])\s+|\n+');

const _stop = {
  'the',
  'a',
  'an',
  'is',
  'are',
  'was',
  'were',
  'what',
  'why',
  'how',
  'who',
  'does',
  'do',
  'did',
  'of',
  'to',
  'in',
  'on',
  'and',
  'or',
  'for',
  'with',
  'about',
  'me',
  'my',
  'it',
  'this',
  'that',
  'explain',
  'tell',
  'simply',
};

Set<String> _keywords(String text) => text
    .toLowerCase()
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.length > 2 && !_stop.contains(w))
    .toSet();

List<String> _sentences(String text) => text
    .split(_sentenceSplit)
    .map((s) => s.replaceAll(RegExp(r'^[#\-\d.\s*]+'), '').trim())
    .where((s) => s.split(' ').length >= 5)
    .toList();

/// Offline stand-in for the AI: deterministic, no model involved.
class MockAiService implements AiService {
  MockAiService({this.delay = const Duration(seconds: 2)});
  final Duration delay;

  @override
  String? get offlineReason => kNoModelReason;

  @override
  Future<GeneratedMaterial> generateFromText(String title, String text) async {
    await Future<void>.delayed(delay);
    final sentences = _sentences(text);
    final cards = <GeneratedCard>[];
    for (final s in sentences.take(20)) {
      final words = s.replaceAll(RegExp(r'[.!?]$'), '').split(' ');
      // Hide the longest word as the cloze target.
      var idx = 0;
      for (var i = 0; i < words.length; i++) {
        if (words[i].length > words[idx].length) idx = i;
      }
      final target = words[idx].replaceAll(RegExp(r'[^\w\-]'), '');
      if (target.length < 4) continue;
      final marked = s.replaceFirst(target, '{{c1::$target}}');
      cards.add(
        GeneratedCard(
          clozeFront(marked, 1),
          target,
          type: CardType.cloze,
          clozeText: marked,
        ),
      );
    }
    final summary = sentences.take(3).join(' ');
    return GeneratedMaterial(
      summary: summary.isEmpty ? text : summary,
      cards: cards,
      notes: _notes(title, sentences),
    );
  }

  /// Offline stand-in for the Feynman notes (see feynman_prompt.dart): the
  /// same five sections, built from the material's own sentences. A real
  /// provider writes the analogies; offline we only reshape what was given.
  String _notes(String title, List<String> sentences) {
    if (sentences.isEmpty) return '';
    String keyTerm(String sentence) {
      final words = sentence
          .replaceAll(RegExp(r'[^\w\s\-]'), '')
          .split(' ')
          .where((w) => w.length > 3)
          .toList();
      if (words.isEmpty) return title;
      words.sort((a, b) => b.length.compareTo(a.length));
      return words.first;
    }

    String bold(String sentence) {
      final t = keyTerm(sentence);
      return t == title ? sentence : sentence.replaceFirst(t, '**$t**');
    }

    final b = StringBuffer('## Core Concept\n');
    b.write('${sentences.take(2).join(' ')}\n');

    b.write('\n## The Feynman Explanation\n');
    b.write('Imagine you are explaining **$title** to a curious 10-year-old. ');
    b.write('Here it is, one small step at a time:\n\n');
    for (final s in sentences.skip(1).take(3)) {
      b.write('- ${bold(s)}\n');
    }
    if (sentences.length == 1) b.write('- ${bold(sentences.first)}\n');

    b.write('\n## Key Takeaways & Rules\n');
    for (final s in sentences.skip(1).take(8)) {
      b.write('- $s\n');
    }
    if (sentences.length == 1) b.write('- ${sentences.first}\n');

    b.write('\n## Why It Matters\n');
    b.write(
      'Knowing **$title** means you can explain it without looking at your '
      'notes, and that is what makes it stick. Use the flashcards to check '
      'yourself, then try teaching it out loud to someone else.\n',
    );

    b.write('\n## Knowledge Check & FAQs\n');
    final faq = sentences.take(3).toList();
    for (final s in faq) {
      final t = keyTerm(s);
      b.write('\n### What should I remember about $t?\n$s\n');
    }
    b.write(
      '\n### What is the most common trap?\n'
      'Memorising the words without being able to say them in your own '
      'words. If you cannot explain it simply, read it again and try once more.\n',
    );
    return b.toString().trimRight();
  }

  // Both need a speech or vision model; there is none offline.
  @override
  Future<String> transcribeAudio(String path) async => throw SourceException(
    'Turning audio into text needs the AI service, which is not connected '
    'yet. You can paste a transcript instead.',
  );

  @override
  Future<String> transcribeVideo(String path) async => throw SourceException(
    'Understanding video needs a model that can watch it, such as Gemini. '
    'Connect one under Settings, AI models. You can paste a transcript instead.',
  );

  @override
  Future<String> readImage(String path) async => throw SourceException(
    'Reading text from pictures needs the AI service, which is not connected '
    'yet. For a diagram, add an image-occlusion card inside a deck.',
  );

  /// Offline stand-in for the RAG tutor: answers only from the source text.
  @override
  Future<String> tutorReply(String sourceText, String question) async {
    await Future<void>.delayed(delay ~/ 3);
    final q = question.toLowerCase();
    final sentences = _sentences(sourceText);

    String blank(String s) {
      final words = s.replaceAll(RegExp(r'[.!?]$'), '').split(' ');
      var idx = 0;
      for (var i = 0; i < words.length; i++) {
        if (words[i].length > words[idx].length) idx = i;
      }
      words[idx] = '_____';
      return words.join(' ');
    }

    if (sentences.isNotEmpty) {
      if (q.contains('test me')) {
        return 'Quick check. Fill in the blank:\n\n${blank(sentences.first)}.\n\n'
            'Tell me your answer and I will check it against your notes.';
      }
      if (q.contains('practice questions')) {
        final qs = sentences.take(3).toList();
        return 'Try these:\n\n${[for (var i = 0; i < qs.length; i++) '${i + 1}. ${blank(qs[i])}.'].join('\n')}';
      }
      if (q.contains('study plan')) {
        return 'A simple plan for this deck:\n\n'
            '1. Read the notes once (10 minutes).\n'
            '2. Review your due flashcards every day.\n'
            '3. Take the quiz after three days.\n'
            '4. Re-test the cards you marked Unfamiliar before your exam.';
      }
      if (q.contains('hardest') || q.contains('summarize')) {
        return 'Focus on these ideas first:\n\n${[for (final s in sentences.take(3)) '- $s'].join('\n')}';
      }
      if (q.contains('simply') || q.contains('explain this')) {
        return 'In simple terms: ${sentences.first}';
      }
    }

    final words = _keywords(question);
    String? best;
    var bestScore = 0;
    for (final sentence in sourceText.split(_sentenceSplit)) {
      final overlap = _keywords(sentence).intersection(words).length;
      if (overlap > bestScore) {
        bestScore = overlap;
        best = sentence.trim();
      }
    }
    if (best == null) {
      return "I couldn't find that in your material. Try asking about something your notes cover.";
    }
    return 'From your notes: $best\n\nIn your own words, why does that matter?';
  }

  @override
  Future<List<GeneratedQuestion>> generateQuiz(
    String title,
    List<QaPair> cards, {
    int max = 20,
  }) async {
    await Future<void>.delayed(delay);
    final usable = cards
        .where(
          (c) => c.question.trim().isNotEmpty && c.answer.trim().isNotEmpty,
        )
        .toList();
    final out = <GeneratedQuestion>[];
    for (var i = 0; i < usable.length && out.length < max; i++) {
      final c = usable[i];
      final distractors = <String>[];
      for (var k = 1; k < usable.length && distractors.length < 3; k++) {
        final other = usable[(i + k) % usable.length].answer.trim();
        if (other.toLowerCase() != c.answer.trim().toLowerCase() &&
            !distractors.contains(other)) {
          distractors.add(other);
        }
      }
      for (final filler in const [
        'None of the above',
        'Not covered in the material',
        'All of the above',
      ]) {
        if (distractors.length >= 3) break;
        distractors.add(filler);
      }
      final options = [...distractors];
      // Rotate where the right answer lands so it is not always first.
      final at = i % (options.length + 1);
      options.insert(at, c.answer.trim());
      out.add(
        GeneratedQuestion(
          question: c.question.contains('[')
              ? 'Which answer completes this? ${c.question}'
              : c.question,
          options: options,
          correctIndex: at,
          explanation: 'Your notes say: ${c.question} → ${c.answer}',
        ),
      );
    }
    return out;
  }

  @override
  Future<List<PodcastLine>> generatePodcast(
    String title,
    String notes,
    List<QaPair> cards,
  ) async {
    await Future<void>.delayed(delay);
    final lead = _sentences(notes).isNotEmpty ? _sentences(notes).first : title;
    final lines = <PodcastLine>[
      PodcastLine(
        'Jill',
        'Jack, I have been studying $title and I want to make sense of it. Where do we start?',
      ),
      PodcastLine('Jack', 'Start with the big picture. $lead'),
    ];
    for (final c in cards.take(6)) {
      lines
        ..add(
          PodcastLine(
            'Jill',
            'Okay, so what should I remember here? ${c.question}',
          ),
        )
        ..add(PodcastLine('Jack', c.answer));
    }
    lines.add(
      PodcastLine(
        'Jill',
        'Got it. I will review the cards on $title again tomorrow to make it stick.',
      ),
    );
    return lines;
  }

  @override
  Future<AnswerGrade> gradeAnswer({
    required String question,
    required String expected,
    required String answer,
  }) async {
    await Future<void>.delayed(delay ~/ 4);
    final want = _keywords(expected);
    final got = _keywords(answer);
    if (want.isEmpty) {
      final same = expected.trim().toLowerCase() == answer.trim().toLowerCase();
      return AnswerGrade(
        same ? 1 : 0,
        same ? 'Correct.' : 'Not quite. Try again in your own words.',
      );
    }
    final hit = want.intersection(got).length;
    final score = hit / want.length;
    if (score >= 0.6) {
      return AnswerGrade(score, 'Great, that covers the key idea.');
    }
    if (score > 0) {
      return AnswerGrade(
        score,
        'Partly there: you have $hit of ${want.length} key ideas. '
        'Think about what is still missing.',
      );
    }
    return AnswerGrade(
      0,
      'Not quite yet. Re-read the question and describe it in your own words.',
    );
  }

  @override
  Future<String> hint(String question, String expected) async {
    final e = expected.trim();
    if (e.isEmpty) return 'Re-read the question carefully.';
    final words = e.split(RegExp(r'\s+')).length;
    return 'The answer starts with "${e[0].toUpperCase()}" and is '
        '$words ${words == 1 ? 'word' : 'words'} long.';
  }

  @override
  Future<String> explain(String question, String expected) async {
    return 'The answer is "${expected.trim()}". Your notes connect it to: '
        '${question.trim()}';
  }
}
