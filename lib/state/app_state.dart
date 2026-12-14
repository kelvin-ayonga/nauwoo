import 'dart:async';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';

import '../ai/ai_service.dart';
import '../data/store.dart';
import '../data/woo.dart';
import '../domain/article.dart';
import '../domain/cloze.dart';
import '../domain/inline_syntax.dart';
import '../domain/stats.dart';
import '../domain/models.dart';
import '../domain/scheduler.dart';
import '../services/dictation.dart';
import '../services/kokoro_podcast_synthesizer.dart';
import '../services/sources.dart';

/// Things taken out by a delete, kept so the delete can be undone.
class Removed {
  Removed({
    this.material,
    this.cards = const [],
    this.podcasts = const [],
    this.folder,
    this.folderDecks = const {},
  });
  final (int, StudyMaterial)? material;
  final List<(int, Flashcard)> cards;
  final List<(int, Podcast)> podcasts;
  final (int, Folder)? folder;

  /// Decks that were in a removed folder.
  final Set<String> folderDecks;
}

class AppState extends ChangeNotifier {
  AppState({
    required this.store,
    required this.ai,
    Scheduler? scheduler,
    DateTime Function()? clock,
    SourceReader? sources,
    Dictation? dictation,
    Future<double?> Function(Uint8List bytes)? imageAspect,
    PodcastAudioSynthesizer? synthesizer,
  }) : synthesizer = synthesizer ?? const UnavailableSynthesizer(),
       scheduler = scheduler ?? AnkiScheduler(),
       sources = sources ?? DeviceSourceReader(),
       // ignore: prefer_initializing_formals
       _dictation = dictation,
       _imageAspect = imageAspect ?? _decodeAspect,
       _clock = clock ?? DateTime.now;

  final Store store;
  final AiService ai;

  /// Makes natural-sounding audio for podcasts, offline. Unavailable until
  /// the voices are installed.
  final PodcastAudioSynthesizer synthesizer;

  /// Podcasts whose voices are being made right now, with progress 0..1.
  final Map<String, double> _synthesizing = {};
  bool isSynthesizing(String podcastId) => _synthesizing.containsKey(podcastId);
  double? synthesisProgress(String podcastId) => _synthesizing[podcastId];

  /// Why the last voice synthesis failed, per podcast; shown quietly.
  final Map<String, String> synthesisErrors = {};

  /// Reads PDFs, web pages and YouTube captions.
  final SourceReader sources;
  Dictation? _dictation;
  final Future<double?> Function(Uint8List bytes) _imageAspect;

  static Future<double?> _decodeAspect(Uint8List bytes) async {
    try {
      final img = await ui.instantiateImageCodec(bytes);
      final f = (await img.getNextFrame()).image;
      return f.height == 0 ? null : f.width / f.height;
    } catch (_) {
      return null;
    }
  }

  /// Live speech-to-text for voice memos (created when first needed).
  Dictation get dictation => _dictation ??= DeviceDictation();
  final Scheduler scheduler;
  final DateTime Function() _clock;

  List<StudyMaterial> materials = [];
  List<Flashcard> cards = [];
  List<Folder> folders = [];

  /// Cards reviewed per day (yyyy-MM-dd); its keys are the days studied.
  final Map<String, int> _reviewCounts = {};
  final Map<String, int> _focusMinutes = {};
  List<QuizResult> quizResults = [];
  List<Podcast> podcasts = [];
  bool socratic = true;
  bool loaded = false;

  /// Tutor conversations per material. Kept in memory only.
  final Map<String, List<ChatMessage>> _chats = {};
  final Set<String> _awaitingTutor = {};

  int _idCounter = 0;

  DateTime get now => _clock();

  Future<void> init() async {
    final s = await store.load();
    materials = [...s.materials];
    cards = [...s.cards];
    folders = [...s.folders];
    // Data saved before per-day counts only knows which days were studied.
    for (final d in s.reviewDays) {
      _reviewCounts[d] = 1;
    }
    _reviewCounts.addAll(s.reviewCounts);
    _focusMinutes.addAll(s.focusMinutes);
    quizResults = [...s.quizResults];
    podcasts = [...s.podcasts];
    socratic = s.socratic;
    loaded = true;
    notifyListeners();
  }

  String _newId() => '${now.microsecondsSinceEpoch}-${_idCounter++}';

  Future<void> _persist() => store.save(
    StoreSnapshot(
      materials: materials,
      cards: cards,
      folders: folders,
      reviewDays: _reviewCounts.keys.toList(),
      reviewCounts: _reviewCounts,
      focusMinutes: _focusMinutes,
      quizResults: quizResults,
      podcasts: podcasts,
      socratic: socratic,
    ),
  );

  List<Flashcard> cardsFor(String materialId) =>
      cards.where((c) => c.materialId == materialId).toList();

  List<Flashcard> dueCards({String? materialId}) {
    final t = now;
    final due = cards
        .where(
          (c) =>
              (materialId == null || c.materialId == materialId) && c.isDue(t),
        )
        .toList();
    due.sort((a, b) => a.due.compareTo(b.due));
    return due;
  }

  /// Most recent review across the material's cards, or null if never studied.
  DateTime? lastStudied(String materialId) {
    DateTime? latest;
    for (final c in cardsFor(materialId)) {
      final t = c.lastReviewed;
      if (t != null && (latest == null || t.isAfter(latest))) latest = t;
    }
    return latest;
  }

  List<ChatMessage> chatFor(String materialId) =>
      List.unmodifiable(_chats[materialId] ?? const []);

  bool tutorBusy(String materialId) => _awaitingTutor.contains(materialId);

  /// Sends [question] to the tutor, grounded in the material's source text.
  Future<void> askTutor(String materialId, String question) async {
    final q = question.trim();
    final m = materialById(materialId);
    if (q.isEmpty || m == null || tutorBusy(materialId)) return;
    final log = _chats.putIfAbsent(materialId, () => []);
    log.add(ChatMessage(q, fromUser: true));
    _awaitingTutor.add(materialId);
    notifyListeners();
    String reply;
    try {
      reply = await ai.tutorReply(_tutorContext(m), q);
    } catch (_) {
      reply = 'Sorry, I could not answer that right now. Please try again.';
    }
    log.add(ChatMessage(reply, fromUser: false));
    _awaitingTutor.remove(materialId);
    notifyListeners();
  }

  // ---- Folders -----------------------------------------------------------

  static const maxFolderNameLength = 60;

  /// Folders in alphabetical order (case-insensitive).
  List<Folder> get sortedFolders =>
      [...folders]
        ..sort((a, b) => a.name.toLowerCase().compareTo(b.name.toLowerCase()));

  Folder? folderById(String id) {
    for (final f in folders) {
      if (f.id == id) return f;
    }
    return null;
  }

  /// True if another folder (not [exceptId]) already uses [name].
  bool folderNameTaken(String name, {String? exceptId}) {
    final n = name.trim().toLowerCase();
    return folders.any((f) => f.id != exceptId && f.name.toLowerCase() == n);
  }

  /// Creates a folder; null if the name is empty, too long or already used.
  Future<Folder?> addFolder(
    String name, {
    String description = '',
    int colorIndex = 0,
    String iconKey = 'folder',
  }) async {
    final n = name.trim();
    if (n.isEmpty || n.length > maxFolderNameLength || folderNameTaken(n)) {
      return null;
    }
    final f = Folder(
      id: _newId(),
      name: n,
      createdAt: now,
      description: description.trim(),
      colorIndex: colorIndex,
      iconKey: iconKey,
    );
    folders.add(f);
    notifyListeners();
    await _persist();
    return f;
  }

  /// Changes a folder's name, description, colour or icon; false if the name
  /// is invalid or used by another folder.
  Future<bool> updateFolder(
    String id, {
    String? name,
    String? description,
    int? colorIndex,
    String? iconKey,
  }) async {
    final f = folderById(id);
    if (f == null) return false;
    if (name != null) {
      final n = name.trim();
      if (n.isEmpty ||
          n.length > maxFolderNameLength ||
          folderNameTaken(n, exceptId: id)) {
        return false;
      }
      f.name = n;
    }
    if (description != null) f.description = description.trim();
    if (colorIndex != null) f.colorIndex = colorIndex;
    if (iconKey != null) f.iconKey = iconKey;
    notifyListeners();
    await _persist();
    return true;
  }

  /// Renames a folder; false if the name is invalid or used by another folder.
  Future<bool> renameFolder(String id, String name) =>
      updateFolder(id, name: name);

  /// Deletes a folder. Its decks are kept and just leave the folder.
  Future<void> deleteFolder(String id) async {
    folders.removeWhere((f) => f.id == id);
    for (final m in materials) {
      m.folderIds.remove(id);
    }
    notifyListeners();
    await _persist();
  }

  /// Decks in [folderId], newest first (same order as the library).
  List<StudyMaterial> decksIn(String folderId) =>
      materials.where((m) => m.folderIds.contains(folderId)).toList();

  List<Folder> foldersOf(String materialId) {
    final m = materialById(materialId);
    if (m == null) return const [];
    return sortedFolders.where((f) => m.folderIds.contains(f.id)).toList();
  }

  /// Sets exactly which folders [materialId] is in. Unknown folder ids are ignored.
  Future<void> setDeckFolders(String materialId, Set<String> folderIds) async {
    final m = materialById(materialId);
    if (m == null) return;
    final valid = folderIds.where((id) => folderById(id) != null);
    m.folderIds
      ..clear()
      ..addAll(valid);
    notifyListeners();
    await _persist();
  }

  /// Sets exactly which decks are in [folderId].
  Future<void> setFolderDecks(String folderId, Set<String> deckIds) async {
    if (folderById(folderId) == null) return;
    for (final m in materials) {
      if (deckIds.contains(m.id)) {
        m.folderIds.add(folderId);
      } else {
        m.folderIds.remove(folderId);
      }
    }
    notifyListeners();
    await _persist();
  }

  // ---- Study data, quizzes, podcasts ---------------------------------------

  DeckStats statsFor(String materialId) => DeckStats.of(cardsFor(materialId));

  /// Cards reviewed per day, keyed yyyy-MM-dd.
  Map<String, int> get reviewCounts => Map.unmodifiable(_reviewCounts);

  /// Minutes of completed focus sessions per day, keyed yyyy-MM-dd.
  Map<String, int> get focusMinutes => Map.unmodifiable(_focusMinutes);

  static String dayKeyOf(DateTime d) => _dayKey(d);

  Future<void> addFocusMinutes(int minutes) async {
    if (minutes <= 0) return;
    _focusMinutes.update(
      _dayKey(now),
      (n) => n + minutes,
      ifAbsent: () => minutes,
    );
    notifyListeners();
    await _persist();
  }

  Future<void> setSocratic(bool on) async {
    socratic = on;
    notifyListeners();
    await _persist();
  }

  Future<void> setExamDate(String materialId, DateTime? date) async {
    final m = materialById(materialId);
    if (m == null) return;
    m.examDate = date == null
        ? null
        : DateTime(date.year, date.month, date.day);
    notifyListeners();
    await _persist();
  }

  Future<void> updateStudySettings(
    String materialId,
    StudySettings settings,
  ) async {
    final m = materialById(materialId);
    if (m == null) return;
    m.settings = settings;
    notifyListeners();
    await _persist();
  }

  Future<void> renameMaterial(String materialId, String title) async {
    final m = materialById(materialId);
    final t = title.trim();
    if (m == null || t.isEmpty) return;
    m.title = t;
    notifyListeners();
    await _persist();
  }

  /// Writes the deck's notes again from its source text (or its cards when
  /// there is none). Returns false when there is nothing to work from.
  Future<bool> regenerateNotes(String materialId) async {
    final m = materialById(materialId);
    if (m == null) return false;
    final text = m.sourceText.trim().isNotEmpty ? m.sourceText : m.notes;
    if (text.trim().isEmpty) return false;
    final g = await ai.generateFromText(m.title, text);
    if (g.notes.isEmpty) return false;
    _markOrigin(m, 'notes');
    m.notes = g.notes;
    notifyListeners();
    await _persist();
    return true;
  }

  Future<void> updateNotes(String materialId, String notes) async {
    final m = materialById(materialId);
    if (m == null) return;
    m.notes = notes.trim();
    // Notes the person has edited are theirs now, not the generator's.
    m.offline.remove('notes');
    notifyListeners();
    await _persist();
  }

  /// Everything the tutor may use to answer about a deck.
  String _tutorContext(StudyMaterial m) => [
    m.sourceText,
    m.notes,
    for (final c in cardsFor(
      m.id,
    ).where((c) => c.type != CardType.imageOcclusion))
      '${c.front} ${c.back}.',
  ].where((t) => t.trim().isNotEmpty).join('\n');

  /// Cards for decks that have none yet, made from the deck's source text.
  /// Returns how many were added (0 if there is nothing to generate from).
  Future<int> generateFlashcards(String materialId) async {
    final m = materialById(materialId);
    if (m == null) return 0;
    final text = m.sourceText.trim().isNotEmpty ? m.sourceText : m.notes;
    if (text.trim().isEmpty) return 0;
    final g = await ai.generateFromText(m.title, text);
    final why = ai.offlineReason;
    final made = _addGenerated(m.id, g.cards);
    final added = made.length;
    if (why != null) m.offlineCardIds.addAll(made.map((c) => c.id));
    if (added > 0) _markOrigin(m, 'cards', why);
    if (m.notes.isEmpty) {
      m.notes = g.notes;
      _markOrigin(m, 'notes', why);
    }
    notifyListeners();
    await _persist();
    return added;
  }

  /// Records whether [what] ('notes', 'cards', 'quiz') was made by an AI
  /// model, from [reason] or, by default, what the AI service just reported.
  void _markOrigin(StudyMaterial m, String what, [String? reason]) {
    final why = reason ?? ai.offlineReason;
    if (why == null) {
      m.offline.remove(what);
    } else {
      m.offline[what] = why;
    }
  }

  /// Runs the AI again for the part of a deck that the offline generator
  /// wrote ('notes', 'cards' or 'quiz'). Returns the reason it is still
  /// offline, or null when an AI model made it this time.
  Future<String?> retryWithAi(String materialId, String what) async {
    final m = materialById(materialId);
    if (m == null) return null;
    switch (what) {
      case 'notes':
        await regenerateNotes(materialId);
      case 'cards':
        final text = m.sourceText.trim().isNotEmpty ? m.sourceText : m.notes;
        if (text.trim().isEmpty) return m.offline['cards'];
        final g = await ai.generateFromText(m.title, text);
        final why = ai.offlineReason;
        // Replace only what the offline generator made; keep the person's cards.
        final old = {...m.offlineCardIds};
        cards.removeWhere((c) => old.contains(c.id));
        m.offlineCardIds.clear();
        final made = _addGenerated(m.id, g.cards);
        if (why != null) m.offlineCardIds.addAll(made.map((c) => c.id));
        _markOrigin(m, 'cards', why);
        if (m.offline.containsKey('notes') && g.notes.isNotEmpty) {
          m.notes = g.notes;
          _markOrigin(m, 'notes', why);
        }
        notifyListeners();
        await _persist();
      case 'quiz':
        await generateQuiz(materialId);
    }
    return m.offline[what];
  }

  /// Rewrites the audio lesson [podcastId] with the AI again. Returns the
  /// reason it is still offline, or null when an AI model wrote it.
  Future<String?> retryPodcast(String podcastId) async {
    await regeneratePodcast(podcastId);
    return podcasts.where((p) => p.id == podcastId).firstOrNull?.offlineReason;
  }

  List<QaPair> _qaPairs(String materialId) => [
    for (final c in cardsFor(
      materialId,
    ).where((c) => c.type != CardType.imageOcclusion))
      (question: c.front, answer: c.back),
  ];

  /// Builds (or rebuilds) the deck's quiz from its flashcards. Returns the
  /// number of questions.
  Future<int> generateQuiz(String materialId) async {
    final m = materialById(materialId);
    if (m == null) return 0;
    final qs = await ai.generateQuiz(m.title, _qaPairs(materialId));
    _markOrigin(m, 'quiz');
    m.quiz
      ..clear()
      ..addAll([
        for (final q in qs)
          QuizQuestion(
            id: _newId(),
            question: q.question,
            options: q.options,
            correctIndex: q.correctIndex,
            explanation: q.explanation,
          ),
      ]);
    notifyListeners();
    await _persist();
    return m.quiz.length;
  }

  /// Saves edits made to [q] (already changed in place).
  Future<void> saveQuizQuestion(QuizQuestion q) async {
    notifyListeners();
    await _persist();
  }

  /// A blank question for the editor; add it with [addQuizQuestion].
  QuizQuestion blankQuestion() => QuizQuestion(
    id: _newId(),
    question: '',
    options: ['', '', '', ''],
    correctIndex: 0,
  );

  Future<void> addQuizQuestion(String materialId, QuizQuestion q) async {
    materialById(materialId)?.quiz.add(q);
    notifyListeners();
    await _persist();
  }

  Future<void> deleteQuizQuestion(String materialId, String questionId) async {
    materialById(materialId)?.quiz.removeWhere((q) => q.id == questionId);
    notifyListeners();
    await _persist();
  }

  Future<QuizResult> recordQuizResult({
    String? materialId,
    required int correct,
    required int total,
    required int seconds,
  }) async {
    final r = QuizResult(
      id: _newId(),
      at: now,
      correct: correct,
      total: total,
      seconds: seconds,
      materialId: materialId,
    );
    quizResults.add(r);
    notifyListeners();
    await _persist();
    return r;
  }

  ({int taken, double average, double best}) get quizStats {
    if (quizResults.isEmpty) return (taken: 0, average: 0, best: 0);
    final scores = quizResults.map((r) => r.score).toList();
    return (
      taken: scores.length,
      average: scores.reduce((a, b) => a + b) / scores.length,
      best: scores.reduce((a, b) => a > b ? a : b),
    );
  }

  Future<AnswerGrade> gradeAnswer(
    String question,
    String expected,
    String answer,
  ) => ai.gradeAnswer(question: question, expected: expected, answer: answer);

  Future<String> hintFor(String question, String expected) =>
      ai.hint(question, expected);

  Future<String> explainAnswer(String question, String expected) =>
      ai.explain(question, expected);

  List<Podcast> podcastsFor(String materialId) =>
      podcasts.where((p) => p.materialId == materialId).toList();

  Future<List<PodcastLine>> _script(StudyMaterial m) =>
      ai.generatePodcast(m.title, m.notes, _qaPairs(m.id));

  /// Writes a new podcast for a deck; null if the deck no longer exists.
  Future<Podcast?> generatePodcast(String materialId) async {
    final m = materialById(materialId);
    if (m == null) return null;
    final p = Podcast(
      id: _newId(),
      materialId: m.id,
      title: '${m.title} Breakdown',
      lines: await _script(m),
      createdAt: now,
      offlineReason: ai.offlineReason,
    );
    podcasts.insert(0, p);
    notifyListeners();
    // The script is saved and shown at once; the voices follow in the
    // background and attach themselves when done.
    await _persist();
    if (synthesizer.isAvailable) unawaited(synthesizePodcastAudio(p.id));
    return p;
  }

  /// Absolute path of the podcast's synthesized audio, or null when it has
  /// none or the file is gone.
  String? podcastAudioPath(Podcast p) {
    final n = p.audioFileName;
    if (n == null) return null;
    final path = store.mediaPath(n);
    return File(path).existsSync() ? path : null;
  }

  /// Makes (or remakes) the voices for [podcastId] and attaches them with the
  /// line timings. Also the "Regenerate audio" action for text-only podcasts.
  Future<void> synthesizePodcastAudio(String podcastId) async {
    final p = podcasts.where((p) => p.id == podcastId).firstOrNull;
    if (p == null || isSynthesizing(podcastId) || !synthesizer.isAvailable) {
      return;
    }
    _synthesizing[podcastId] = 0;
    synthesisErrors.remove(podcastId);
    notifyListeners();
    File? temp;
    try {
      temp = File(
        '${Directory.systemTemp.path}/podcast_${p.id.replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '_')}.wav',
      );
      final audio = await synthesizer.synthesize(
        p.lines,
        outputPath: temp.path,
        onProgress: (v) {
          _synthesizing[podcastId] = v;
          notifyListeners();
        },
      );
      // The podcast may have been deleted or rewritten meanwhile.
      final still = podcasts.where((x) => x.id == podcastId).firstOrNull;
      if (still == null) return;
      final name = await store.saveMedia(audio.wavFilePath);
      final old = still.audioFileName;
      final byLine = {for (final seg in audio.segments) seg.lineIndex: seg};
      still.lines = [
        for (var i = 0; i < still.lines.length; i++)
          byLine[i] == null
              ? still.lines[i]
              : still.lines[i].timed(byLine[i]!.startMs, byLine[i]!.endMs),
      ];
      still.audioFileName = name;
      if (old != null) await store.deleteMedia(old);
      await _persist();
    } on SynthesisException catch (e) {
      synthesisErrors[podcastId] = e.message;
    } catch (e) {
      synthesisErrors[podcastId] = 'The voices could not be made. ($e)';
    } finally {
      _synthesizing.remove(podcastId);
      try {
        // A store that keeps the file where it is (in memory, in tests) must
        // not lose it.
        final kept = p.audioFileName == null
            ? null
            : store.mediaPath(p.audioFileName!);
        if (temp != null && kept != temp.path) await temp.delete();
      } catch (_) {}
      notifyListeners();
    }
  }

  Future<void> regeneratePodcast(String podcastId) async {
    final p = podcasts.where((p) => p.id == podcastId).firstOrNull;
    final m = p == null ? null : materialById(p.materialId);
    if (p == null || m == null) return;
    p.lines = await _script(m);
    p.offlineReason = ai.offlineReason;
    // The old audio belongs to the old script.
    final old = p.audioFileName;
    p.audioFileName = null;
    if (old != null) await store.deleteMedia(old);
    notifyListeners();
    await _persist();
    if (synthesizer.isAvailable) unawaited(synthesizePodcastAudio(p.id));
  }

  Future<void> deletePodcast(String id) async {
    final audio = podcasts.where((p) => p.id == id).firstOrNull?.audioFileName;
    podcasts.removeWhere((p) => p.id == id);
    if (audio != null) await store.deleteMedia(audio);
    notifyListeners();
    await _persist();
  }

  StudyMaterial? materialById(String id) {
    for (final m in materials) {
      if (m.id == id) return m;
    }
    return null;
  }

  /// Creates a material. Cards typed with quick syntax (`front :: back`,
  /// `{{c1::cloze}}`) are created immediately; the rest of the text goes to the
  /// AI in the background (non-blocking).
  Future<StudyMaterial> addTextNote(String title, String text) =>
      addMaterial(MaterialKind.textNote, title, text);

  /// Makes a deck from [text] taken from any source (a note, a PDF, a web
  /// page, captions, a transcript…) and starts generating its notes, cards
  /// and summary. [sourceRef] is the address or file name it came from.
  Future<StudyMaterial> addMaterial(
    MaterialKind kind,
    String title,
    String text, {
    String sourceRef = '',
    ArticleCapture? article,
  }) async {
    final saved = article == null ? null : await _saveArticle(article);
    final m = StudyMaterial(
      id: _newId(),
      title: title.trim().isEmpty ? 'Untitled note' : title.trim(),
      kind: kind,
      createdAt: now,
      status: MaterialStatus.processing,
      sourceText: text,
      sourceRef: sourceRef,
      article: saved,
    );
    materials.insert(0, m);
    final parsed = parseInlineCards(text);
    for (final c in parsed.cards) {
      if (c.isCloze) {
        _addClozeGroup(m.id, c.clozeText!);
      } else {
        cards.add(_basic(m.id, c.front, c.back));
      }
    }
    notifyListeners();
    await _persist();
    _generate(m, parsed.remainder);
    return m;
  }

  /// Saves the pictures of a fetched article into app storage and returns the
  /// article with its image blocks pointing at the local files. Pictures that
  /// did not download keep no file name; the reader shows a placeholder.
  Future<Article> _saveArticle(ArticleCapture capture) async {
    final names = <String, String>{};
    final blocks = <ArticleBlock>[];
    for (final b in capture.article.blocks) {
      if (b.type != BlockType.image) {
        blocks.add(b);
        continue;
      }
      final img = capture.images[b.src];
      if (img == null) {
        blocks.add(b.withImageName(null));
        continue;
      }
      final name = names[b.src] ??= await store.saveMediaBytes(
        img.bytes,
        img.extension,
      );
      blocks.add(b.withImageName(name));
    }
    return capture.article.copyWith(blocks: blocks);
  }

  /// Fetches the article of deck [id] again from its address and replaces the
  /// stored copy. Returns an error message to show, or null on success. The
  /// deck's cards and notes are left alone.
  Future<String?> refreshArticle(String id) async {
    final m = materialById(id);
    final old = m?.article;
    if (m == null || old == null) return 'This deck has no saved article.';
    try {
      final r = await sources.webArticle(old.url);
      final cap = r.article;
      if (cap == null) return 'That page could not be read as an article.';
      final fresh = await _saveArticle(cap);
      m.article = fresh;
      notifyListeners();
      await _persist();
      for (final n in old.imageNames.difference(_articleMediaInUse())) {
        await store.deleteMedia(n);
      }
      return null;
    } on SourceException catch (e) {
      return e.message;
    }
  }

  Set<String> _articleMediaInUse() => {
    for (final m in materials) ...?m.article?.imageNames,
  };

  final _notices = StreamController<String>.broadcast();

  /// Short messages about background work finishing, for the app to show.
  Stream<String> get notices => _notices.stream;

  Future<void> _generate(StudyMaterial m, String text) async {
    var failed = false;
    try {
      if (text.trim().isNotEmpty) {
        final g = await ai.generateFromText(m.title, text);
        final why = ai.offlineReason;
        m.summary = g.summary;
        m.notes = g.notes;
        m.offline.remove('notes');
        m.offline.remove('cards');
        if (why != null) {
          m.offline['notes'] = why;
          m.offline['cards'] = why;
        }
        for (final c in _addGenerated(m.id, g.cards)) {
          if (why != null) m.offlineCardIds.add(c.id);
        }
      }
    } catch (_) {
      failed = true;
      m.summary = 'Could not generate study material. You can still add cards manually.';
    }
    m.status = MaterialStatus.ready;
    notifyListeners();
    await _persist();
    if (_notices.isClosed) return;
    final n = cardsFor(m.id).length;
    _notices.add(
      failed
          ? 'Couldn\'t generate cards for "${m.title}". You can add them by hand.'
          : m.offline.isNotEmpty
          ? '"${m.title}" is ready · $n ${n == 1 ? 'card' : 'cards'}, but not '
                'made by AI. Open the deck to see why and retry.'
          : '"${m.title}" is ready · $n ${n == 1 ? 'card' : 'cards'}',
    );
  }

  @override
  void dispose() {
    _notices.close();
    super.dispose();
  }

  /// Adds generated cards to a deck and returns the cards made.
  List<Flashcard> _addGenerated(String materialId, List<GeneratedCard> list) {
    final made = <Flashcard>[];
    for (final gc in list) {
      if (gc.clozeText != null) {
        made.addAll(_addClozeGroup(materialId, gc.clozeText!));
      } else {
        final c = _basic(materialId, gc.front, gc.back);
        cards.add(c);
        made.add(c);
      }
    }
    return made;
  }

  Flashcard _basic(String materialId, String front, String back) => Flashcard(
    id: _newId(),
    materialId: materialId,
    front: front.trim(),
    back: back.trim(),
  );

  /// Creates one card per distinct cloze number in [text]; returns them.
  List<Flashcard> _addClozeGroup(String materialId, String text) {
    final gid = _newId();
    final made = [
      for (final n in clozeNumbers(text))
        Flashcard(
          id: _newId(),
          materialId: materialId,
          front: clozeFront(text, n),
          back: clozeBack(text, n),
          type: CardType.cloze,
          groupId: gid,
          clozeText: text,
          clozeNum: n,
        ),
    ];
    cards.addAll(made);
    return made;
  }

  /// Question on the card: the mask's own question, or a numbered default.
  static String _occlusionFront(List<OcclusionMask> masks, int i) =>
      masks[i].question.trim().isNotEmpty
      ? masks[i].question.trim()
      : 'What is hidden here? (${i + 1} of ${masks.length})';

  static String _occlusionBack(List<OcclusionMask> masks, int i) =>
      masks[i].answer.trim().isNotEmpty
      ? masks[i].answer.trim()
      : 'Hidden area ${i + 1}';

  /// Cards created together with [card] (including itself).
  List<Flashcard> groupOf(Flashcard card) => card.groupId == null
      ? [card]
      : cards.where((c) => c.groupId == card.groupId).toList();

  String mediaPath(String name) => store.mediaPath(name);

  Future<void> addCard(String materialId, String front, String back) async {
    cards.add(_basic(materialId, front, back));
    notifyListeners();
    await _persist();
  }

  /// Adds cloze cards from [text]; returns how many cards were created
  /// (0 if the text has no valid `{{c1::…}}` gap).
  Future<int> addClozeCards(String materialId, String text) async {
    if (!hasCloze(text)) return 0;
    final made = _addClozeGroup(materialId, text.trim());
    notifyListeners();
    await _persist();
    return made.length;
  }

  /// Adds one image-occlusion card per mask; the image file is copied into app
  /// storage. Returns the number of cards created.
  Future<int> addImageOcclusion(
    String materialId,
    String sourcePath,
    double aspect,
    List<OcclusionMask> masks,
  ) async {
    if (masks.isEmpty) return 0;
    final name = await store.saveMedia(sourcePath);
    final gid = _newId();
    for (var i = 0; i < masks.length; i++) {
      cards.add(
        Flashcard(
          id: _newId(),
          materialId: materialId,
          front: _occlusionFront(masks, i),
          back: _occlusionBack(masks, i),
          type: CardType.imageOcclusion,
          groupId: gid,
          imageName: name,
          imageAspect: aspect,
          masks: List.of(masks),
          maskIndex: i,
        ),
      );
    }
    notifyListeners();
    await _persist();
    return masks.length;
  }

  Future<void> updateBasicCard(
    Flashcard card,
    String front,
    String back,
  ) async {
    card
      ..front = front.trim()
      ..back = back.trim();
    notifyListeners();
    await _persist();
  }

  /// Re-applies [newText] to the cloze set containing [card]. Cards whose
  /// number survives keep their review progress; dropped numbers are deleted
  /// and new numbers get fresh cards. Returns false if [newText] has no gap.
  Future<bool> updateClozeGroup(Flashcard card, String newText) async {
    final text = newText.trim();
    if (!hasCloze(text)) return false;
    final group = groupOf(card);
    final nums = clozeNumbers(text);
    final gid = card.groupId ?? _newId();
    final kept = <int>{};
    for (final c in group) {
      final n = c.clozeNum;
      if (n != null && nums.contains(n)) {
        c
          ..groupId = gid
          ..clozeText = text
          ..front = clozeFront(text, n)
          ..back = clozeBack(text, n);
        kept.add(n);
      } else {
        cards.remove(c);
      }
    }
    for (final n in nums.where((n) => !kept.contains(n))) {
      cards.add(
        Flashcard(
          id: _newId(),
          materialId: card.materialId,
          front: clozeFront(text, n),
          back: clozeBack(text, n),
          type: CardType.cloze,
          groupId: gid,
          clozeText: text,
          clozeNum: n,
        ),
      );
    }
    notifyListeners();
    await _persist();
    return true;
  }

  /// Replaces the masks of the image set containing [card]. Cards for masks
  /// that still exist (by position) keep their progress. False if empty.
  Future<bool> updateOcclusionMasks(
    Flashcard card,
    List<OcclusionMask> masks,
  ) async {
    if (masks.isEmpty) return false;
    final group = groupOf(card)
      ..sort((a, b) => (a.maskIndex ?? 0).compareTo(b.maskIndex ?? 0));
    for (final c in group) {
      final i = c.maskIndex ?? 0;
      if (i >= masks.length) {
        cards.remove(c);
      } else {
        c
          ..masks = List.of(masks)
          ..front = _occlusionFront(masks, i)
          ..back = _occlusionBack(masks, i);
      }
    }
    for (var i = group.length; i < masks.length; i++) {
      cards.add(
        Flashcard(
          id: _newId(),
          materialId: card.materialId,
          front: _occlusionFront(masks, i),
          back: _occlusionBack(masks, i),
          type: CardType.imageOcclusion,
          groupId: card.groupId,
          imageName: card.imageName,
          imageAspect: card.imageAspect,
          masks: List.of(masks),
          maskIndex: i,
        ),
      );
    }
    notifyListeners();
    await _persist();
    return true;
  }

  /// Deletes [card] and every card created with it. Returns how many were removed.
  Future<int> deleteCard(Flashcard card) async {
    final group = groupOf(card);
    cards.removeWhere(group.contains);
    await _dropUnusedMedia(group);
    notifyListeners();
    await _persist();
    return group.length;
  }

  /// Removes [card] and its siblings without deleting image files, so the
  /// delete can be undone with [restore]. Call [purge] once it is final.
  Future<Removed> removeCardGroup(Flashcard card) async {
    final group = groupOf(card);
    final taken = [for (final c in group) (cards.indexOf(c), c)]
      ..sort((a, b) => a.$1.compareTo(b.$1));
    cards.removeWhere(group.contains);
    notifyListeners();
    await _persist();
    return Removed(cards: taken);
  }

  /// Removes a deck, its cards and podcasts; see [removeCardGroup].
  Future<Removed> removeDeck(String id) async {
    final i = materials.indexWhere((m) => m.id == id);
    if (i < 0) return Removed();
    final m = materials[i];
    final taken = [
      for (var k = 0; k < cards.length; k++)
        if (cards[k].materialId == id) (k, cards[k]),
    ];
    final pods = [
      for (var k = 0; k < podcasts.length; k++)
        if (podcasts[k].materialId == id) (k, podcasts[k]),
    ];
    materials.removeAt(i);
    cards.removeWhere((c) => c.materialId == id);
    podcasts.removeWhere((p) => p.materialId == id);
    notifyListeners();
    await _persist();
    return Removed(material: (i, m), cards: taken, podcasts: pods);
  }

  /// Removes a folder (its decks stay); see [removeCardGroup].
  Future<Removed> removeFolder(String id) async {
    final i = folders.indexWhere((f) => f.id == id);
    if (i < 0) return Removed();
    final f = folders[i];
    final decks = {
      for (final m in materials)
        if (m.folderIds.contains(id)) m.id,
    };
    await deleteFolder(id);
    return Removed(folder: (i, f), folderDecks: decks);
  }

  /// Puts back what [removed] took out.
  Future<void> restore(Removed removed) async {
    final m = removed.material;
    if (m != null) materials.insert(m.$1.clamp(0, materials.length), m.$2);
    for (final (i, c) in removed.cards) {
      cards.insert(i.clamp(0, cards.length), c);
    }
    for (final (i, p) in removed.podcasts) {
      podcasts.insert(i.clamp(0, podcasts.length), p);
    }
    final f = removed.folder;
    if (f != null) {
      folders.insert(f.$1.clamp(0, folders.length), f.$2);
      for (final id in removed.folderDecks) {
        materialById(id)?.folderIds.add(f.$2.id);
      }
    }
    notifyListeners();
    await _persist();
  }

  /// Deletes image files only the removed cards used. Call when an undo
  /// window has closed without an undo.
  Future<void> purge(Removed removed) async {
    await _dropUnusedMedia([for (final (_, c) in removed.cards) c]);
    final inUse = _articleMediaInUse();
    for (final n
        in removed.material?.$2.article?.imageNames ?? const <String>{}) {
      if (!inUse.contains(n)) await store.deleteMedia(n);
    }
  }

  Future<void> _dropUnusedMedia(List<Flashcard> removed) async {
    for (final name
        in removed.map((c) => c.imageName).whereType<String>().toSet()) {
      if (!cards.any((c) => c.imageName == name)) await store.deleteMedia(name);
    }
  }

  // ---- Deck files (.woo) -------------------------------------------------------

  /// The bytes of a shareable .woo file for deck [id].
  Future<Uint8List> exportWoo(String id) async {
    final m = materialById(id);
    if (m == null) throw WooException('That deck no longer exists.');
    final mine = cardsFor(id);
    final media = <String, Uint8List>{};
    for (final n in {
      for (final c in mine) ?c.imageName,
      ...?m.article?.imageNames,
    }) {
      final b = await store.readMedia(n);
      if (b != null) media[n] = b;
    }
    for (final pod in podcastsFor(id)) {
      final n = pod.audioFileName;
      if (n == null) continue;
      final b = await store.readMedia(n);
      if (b != null) media[n] = b;
    }
    return encodeWoo(
      deck: m,
      cards: mine,
      podcasts: podcastsFor(id),
      media: media,
      now: now,
    );
  }

  /// A deck already here that came from the same file, if any.
  StudyMaterial? deckFromSameFile(WooDeck d) {
    if (d.originId.isEmpty) return null;
    for (final m in materials) {
      if (m.originId == d.originId) return m;
    }
    return null;
  }

  /// Turns a checked .woo file into a new deck. With [replace], the deck that
  /// came from the same file is removed first. Cards start fresh: no history.
  Future<StudyMaterial> importWoo(WooDeck d, {bool replace = false}) async {
    if (replace) {
      final old = deckFromSameFile(d);
      if (old != null) {
        final gone = await removeDeck(old.id);
        await purge(gone);
      }
    }
    final m = StudyMaterial(
      id: _newId(),
      title: d.title,
      kind: d.kind,
      createdAt: now,
      summary: d.description,
      sourceText: d.sourceText,
      sourceRef: d.sourceRef,
      originId: d.originId,
      notes: d.notes,
      examDate: d.examDate,
      settings: d.settings,
      quiz: [
        for (final q in d.quiz)
          QuizQuestion(
            id: _newId(),
            question: q.question,
            options: q.options,
            correctIndex: q.correctIndex,
            explanation: q.explanation,
          ),
      ],
    );

    final seenGroups = <String>{};
    final stored = <String, String>{};
    final art = d.article;
    if (art != null) {
      final blocks = <ArticleBlock>[];
      for (final b in art.blocks) {
        final bytes = b.type == BlockType.image && b.name != null
            ? d.media[b.name]
            : null;
        if (b.type != BlockType.image) {
          blocks.add(b);
        } else if (bytes == null) {
          blocks.add(b.withImageName(null));
        } else {
          final name = stored[b.name!] ??= await store.saveMediaBytes(
            bytes,
            '.${b.name!.split('.').last.toLowerCase()}',
          );
          blocks.add(b.withImageName(name));
        }
      }
      m.article = art.copyWith(blocks: blocks);
    }
    for (final c in d.cards) {
      switch (c.type) {
        case CardType.basic:
          cards.add(_basic(m.id, c.front, c.back));
        case CardType.cloze:
          final key = c.group ?? c.clozeText!;
          if (seenGroups.add('cloze:$key:${c.clozeText}')) {
            _addClozeGroup(m.id, c.clozeText!);
          }
        case CardType.imageOcclusion:
          final key = 'img:${c.group ?? c.imagePath}';
          if (!seenGroups.add(key)) continue;
          final bytes = d.media[c.imagePath];
          if (bytes == null) continue;
          final name = stored[c.imagePath!] ??= await store.saveMediaBytes(
            bytes,
            '.${c.imagePath!.split('.').last.toLowerCase()}',
          );
          final aspect = c.imageAspect ?? await _imageAspect(bytes) ?? 1.0;
          final gid = _newId();
          for (var i = 0; i < c.masks.length; i++) {
            cards.add(
              Flashcard(
                id: _newId(),
                materialId: m.id,
                front: _occlusionFront(c.masks, i),
                back: _occlusionBack(c.masks, i),
                type: CardType.imageOcclusion,
                groupId: gid,
                imageName: name,
                imageAspect: aspect,
                masks: List.of(c.masks),
                maskIndex: i,
              ),
            );
          }
      }
    }
    for (final p in d.podcasts) {
      // Voices that came in the file play at once, even without Kokoro here.
      final audio = p.audio == null
          ? null
          : await store.saveMediaBytes(p.audio!, '.wav');
      podcasts.add(
        Podcast(
          id: _newId(),
          materialId: m.id,
          title: p.title,
          lines: p.lines,
          createdAt: now,
          audioFileName: audio,
        ),
      );
    }
    materials.insert(0, m);
    notifyListeners();
    await _persist();
    return m;
  }

  Future<void> deleteMaterial(String id) async {
    final removed = cards.where((c) => c.materialId == id).toList();
    final gone = materialById(id)?.article?.imageNames ?? const <String>{};
    materials.removeWhere((m) => m.id == id);
    for (final n in gone.difference(_articleMediaInUse())) {
      await store.deleteMedia(n);
    }
    cards.removeWhere((c) => c.materialId == id);
    podcasts.removeWhere((p) => p.materialId == id);
    await _dropUnusedMedia(removed);
    notifyListeners();
    await _persist();
  }

  Future<void> rate(Flashcard card, Rating rating) async {
    final t = now;
    final deck = materialById(card.materialId);
    scheduler.review(
      card,
      rating,
      t,
      settings: deck?.settings,
      examDate: deck?.examDate,
    );
    card.lastReviewed = t;
    _reviewCounts.update(_dayKey(t), (n) => n + 1, ifAbsent: () => 1);
    notifyListeners();
    await _persist();
  }

  String previewFor(Flashcard card, Rating r) {
    final deck = materialById(card.materialId);
    return scheduler.preview(
      card,
      r,
      now,
      settings: deck?.settings,
      examDate: deck?.examDate,
    );
  }

  static String _dayKey(DateTime d) =>
      '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

  /// Consecutive days with reviews, ending today (or yesterday if not yet studied today).
  int get streak {
    var day = DateTime(now.year, now.month, now.day);
    if (!_reviewCounts.containsKey(_dayKey(day))) {
      day = day.subtract(const Duration(days: 1));
    }
    var n = 0;
    while (_reviewCounts.containsKey(_dayKey(day))) {
      n++;
      day = DateTime(day.year, day.month, day.day - 1);
    }
    return n;
  }
}
