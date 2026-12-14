import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import '../domain/cloze.dart';
import '../domain/models.dart';
import '../services/pickers.dart';
import '../services/sources.dart';
import 'ai_service.dart';
import 'llm_client.dart';
import 'llm_settings.dart';
import 'local_inference.dart';
import 'prompts.dart';

/// Sends deck generation, quizzes, podcasts and the tutor to the model chosen
/// in Settings. With no model chosen, or when a call fails, it falls back to
/// the offline [fallback] so the app keeps working; the failure is kept in
/// [AiSettings.lastError] for Settings to show.
///
/// Audio, images and video go to the model chosen for each in Settings. With
/// none chosen they explain how to connect one; a failed call is reported as a
/// [SourceException] so the person can paste the text instead.
class LlmAiService implements AiService {
  LlmAiService(
    this.settings,
    this.fallback, {
    LlmClient? client,
    this.pendingReason,
  }) : _client = client ?? LlmClient(settings);

  /// Why no model is answering yet, when one is on its way (for example
  /// "Downloading built-in AI model (42%)…"). Null when nothing is pending.
  final String? Function()? pendingReason;
  final AiSettings settings;
  final AiService fallback;
  final LlmClient _client;

  static String _where(TaskRoute r) => '${r.provider.label} (${r.model})';

  TaskRoute? get _route => settings.route(AiTask.text);

  String? _offline;

  @override
  String? get offlineReason => _offline;

  /// Runs [call] on the chosen model; null means "use the fallback".
  Future<T?> _try<T>(
    Future<T> Function(TaskRoute route) call, {
    bool track = true,
  }) async {
    final route = _route;
    if (track) _offline = null;
    if (route == null) {
      if (track) _offline = pendingReason?.call() ?? kNoModelReason;
      return null;
    }
    try {
      final out = await call(route);
      settings.reportError(null);
      return out;
    } on LlmException catch (e) {
      final why = '${_where(route)}: ${e.message}';
      if (track) _offline = why;
      settings.reportError('$why Used the offline generator instead.');
    } catch (e) {
      final why =
          '${_where(route)}: the reply was not in the format Nauwoo '
          'expected, so it could not be used. ($e)';
      if (track) _offline = why;
      settings.reportError('$why Used the offline generator instead.');
    }
    return null;
  }

  String _prompt(PromptKind k, Map<String, String> vars) =>
      fillTemplate(settings.prompt(k), vars);

  @override
  Future<GeneratedMaterial> generateFromText(String title, String text) async {
    final vars = {'title': title, 'material': text};
    final out = await _try((route) async {
      final notes = await _client.complete(
        route,
        _prompt(PromptKind.notes, vars),
      );
      final cardsJson = await _client.complete(
        route,
        _prompt(PromptKind.flashcards, vars),
        format: LlmFormat.cards,
      );
      return (notes.trim(), _parseCards(cardsJson));
    });
    if (out == null) return fallback.generateFromText(title, text);
    final (notes, cards) = out;
    return GeneratedMaterial(
      summary: _firstParagraph(notes, text),
      cards: cards,
      notes: notes,
    );
  }

  @override
  Future<String> tutorReply(String sourceText, String question) async {
    final out = await _try(
      (route) => _client.complete(
        route,
        _prompt(PromptKind.tutor, {
          'material': sourceText,
          'question': question,
        }),
        maxTokens: 1024,
      ),
      track: false,
    );
    return out?.trim() ?? fallback.tutorReply(sourceText, question);
  }

  @override
  Future<List<GeneratedQuestion>> generateQuiz(
    String title,
    List<QaPair> cards, {
    int max = 20,
  }) async {
    final out = await _try((route) async {
      final raw = await _client.complete(
        route,
        _prompt(PromptKind.quiz, {
          'title': title,
          'cards': _cardList(cards),
          'count': '$max',
        }),
        format: LlmFormat.quiz,
      );
      return _parseQuiz(raw).take(max).toList();
    });
    if (out != null && out.isEmpty) {
      _offline = '${_where(_route!)}: the model returned no usable questions.';
      settings.reportError('$_offline Used the offline generator instead.');
    }
    if (out == null || out.isEmpty) {
      return fallback.generateQuiz(title, cards, max: max);
    }
    return out;
  }

  @override
  Future<List<PodcastLine>> generatePodcast(
    String title,
    String notes,
    List<QaPair> cards,
  ) async {
    final out = await _try((route) async {
      final raw = await _client.complete(
        route,
        _prompt(PromptKind.podcast, {
          'title': title,
          'notes': notes,
          'cards': _cardList(cards.take(12).toList()),
        }),
        format: LlmFormat.podcast,
      );
      return _parsePodcast(raw);
    });
    if (out != null && out.isEmpty) {
      _offline = '${_where(_route!)}: the model returned no usable script.';
      settings.reportError('$_offline Used the offline generator instead.');
    }
    if (out == null || out.isEmpty) {
      return fallback.generatePodcast(title, notes, cards);
    }
    return out;
  }

  /// Sends the file at [path] to the model chosen for [task]. With none
  /// chosen, [offline] explains what to do instead. A failed call is a
  /// [SourceException] so the create sheet can show it and offer to paste.
  Future<String> _media(
    AiTask task,
    String path,
    PromptKind kind,
    Future<String> Function() offline,
    Future<String> Function(TaskRoute, Uint8List, String, String) send,
  ) async {
    final route = settings.route(task);
    if (route == null) return offline();
    try {
      final name = path.split(RegExp(r'[\\/]')).last;
      final out = await send(
        route,
        await readFileBytes(path),
        name,
        settings.prompt(kind),
      );
      settings.reportError(null);
      return out.trim();
    } on LlmException catch (e) {
      final msg = '${_where(route)}: ${e.message}';
      settings.reportError(msg);
      throw SourceException(msg);
    } on FileSystemException {
      throw SourceException('Nauwoo could not open that file.');
    }
  }

  @override
  Future<String> transcribeAudio(String path) => _media(
    AiTask.audio,
    path,
    PromptKind.audio,
    () => fallback.transcribeAudio(path),
    _client.transcribe,
  );

  @override
  Future<String> readImage(String path) => _media(
    AiTask.vision,
    path,
    PromptKind.image,
    () => fallback.readImage(path),
    (r, b, n, p) => _client.look(r, b, n, p),
  );

  @override
  Future<String> transcribeVideo(String path) => _media(
    AiTask.video,
    path,
    PromptKind.video,
    () => fallback.transcribeVideo(path),
    (r, b, n, p) => _client.look(r, b, n, p, video: true),
  );

  @override
  Future<AnswerGrade> gradeAnswer({
    required String question,
    required String expected,
    required String answer,
  }) => fallback.gradeAnswer(
    question: question,
    expected: expected,
    answer: answer,
  );

  @override
  Future<String> hint(String question, String expected) =>
      fallback.hint(question, expected);

  @override
  Future<String> explain(String question, String expected) =>
      fallback.explain(question, expected);
}

String _cardList(List<QaPair> cards) =>
    [for (final c in cards) 'Q: ${c.question}\nA: ${c.answer}'].join('\n\n');

String _firstParagraph(String notes, String fallbackText) {
  for (final block in notes.split(RegExp(r'\n\s*\n'))) {
    final t = block.trim();
    if (t.isNotEmpty && !t.startsWith('#')) return t;
  }
  return fallbackText;
}

/// The JSON array in a model reply, which may be wrapped in a code fence or
/// have a sentence before it.
List<dynamic> _jsonList(String raw) {
  final start = raw.indexOf('[');
  final end = raw.lastIndexOf(']');
  var body = '';
  Object? v;
  if (start >= 0 && end > start) {
    body = raw.substring(start, end + 1);
  }
  if (start >= 0) {
    try {
      v = jsonDecode(body.isEmpty ? '!' : body);
    } on FormatException {
      // A reply cut off at the token limit: keep the items that are whole,
      // closing the list after the last object that parses.
      var at = raw.length;
      for (var i = 0; i < 60 && v == null; i++) {
        at = raw.lastIndexOf('}', at - 1);
        if (at <= start) break;
        try {
          v = jsonDecode('${raw.substring(start, at + 1)}]');
        } on FormatException {
          v = null;
        }
      }
    }
  }
  if (v == null) {
    final t = raw.replaceAll(RegExp(r'\s+'), ' ').trim();
    throw FormatException(
      'no usable JSON list in: "${t.length > 120 ? '${t.substring(0, 120)}…' : t}"',
    );
  }

  if (v is! List) throw const FormatException('not a list');
  return v;
}

List<GeneratedCard> _parseCards(String raw) {
  final out = <GeneratedCard>[];
  for (final e in _jsonList(raw)) {
    if (e is! Map) continue;
    final cloze = (e['cloze'] as String?)?.trim() ?? '';
    if (cloze.isNotEmpty && cloze.contains('{{c')) {
      final target = RegExp(r'\{\{c1::(.*?)(::.*?)?\}\}').firstMatch(cloze)?[1];
      out.add(
        GeneratedCard(
          clozeFront(cloze, 1),
          target ?? '',
          type: CardType.cloze,
          clozeText: cloze,
        ),
      );
      continue;
    }
    final front = (e['front'] as String?)?.trim() ?? '';
    final back = (e['back'] as String?)?.trim() ?? '';
    if (front.isNotEmpty && back.isNotEmpty) {
      out.add(GeneratedCard(front, back));
    }
  }
  if (out.isEmpty) throw const FormatException('no cards');
  return out;
}

List<GeneratedQuestion> _parseQuiz(String raw) {
  final out = <GeneratedQuestion>[];
  for (final e in _jsonList(raw)) {
    if (e is! Map) continue;
    final q = (e['question'] as String?)?.trim() ?? '';
    final options = [
      for (final o in (e['options'] as List? ?? const [])) '$o'.trim(),
    ];
    final i = e['correctIndex'];
    if (q.isEmpty ||
        options.length < 2 ||
        i is! int ||
        i < 0 ||
        i >= options.length) {
      continue;
    }
    out.add(
      GeneratedQuestion(
        question: q,
        options: options,
        correctIndex: i,
        explanation: (e['explanation'] as String?)?.trim() ?? '',
      ),
    );
  }
  return out;
}

List<PodcastLine> _parsePodcast(String raw) {
  final out = <PodcastLine>[];
  for (final e in _jsonList(raw)) {
    if (e is! Map) continue;
    final text = (e['text'] as String?)?.trim() ?? '';
    if (text.isEmpty) continue;
    final who = (e['speaker'] as String?)?.trim().toLowerCase();
    out.add(PodcastLine(who == 'jack' ? 'Jack' : 'Jill', text));
  }
  return out;
}
