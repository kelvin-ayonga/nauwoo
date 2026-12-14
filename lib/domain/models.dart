import 'article.dart';

enum CardType { basic, cloze, imageOcclusion }

enum CardState { fresh, learning, review }

enum MaterialStatus { processing, ready }

enum MaterialKind {
  textNote,
  pdf,
  image,
  youtube,
  voiceMemo,
  audioFile,
  videoFile,
  webArticle;

  /// Group used by the "All sources" filter.
  String get source => switch (this) {
    pdf => 'PDF',
    image => 'Image',
    voiceMemo || audioFile => 'Audio',
    videoFile => 'Video',
    textNote || youtube || webArticle => 'Text',
  };
}

/// A hidden rectangle on an image, in coordinates relative to the image (0..1),
/// with an optional custom question shown on the card and an optional answer
/// shown after reveal.
class OcclusionMask {
  const OcclusionMask(
    this.left,
    this.top,
    this.right,
    this.bottom, {
    this.question = '',
    this.answer = '',
  });
  final double left, top, right, bottom;
  final String question;
  final String answer;

  double get width => right - left;
  double get height => bottom - top;

  OcclusionMask copyWith({String? question, String? answer}) => OcclusionMask(
    left,
    top,
    right,
    bottom,
    question: question ?? this.question,
    answer: answer ?? this.answer,
  );

  /// `[l, t, r, b]`, with `question` and `answer` appended only when set, so
  /// data saved before questions existed still loads.
  List<dynamic> toJson() => [
    left,
    top,
    right,
    bottom,
    if (question.isNotEmpty || answer.isNotEmpty) ...[question, answer],
  ];

  factory OcclusionMask.fromJson(List<dynamic> j) => OcclusionMask(
    (j[0] as num).toDouble(),
    (j[1] as num).toDouble(),
    (j[2] as num).toDouble(),
    (j[3] as num).toDouble(),
    question: j.length > 4 ? j[4] as String : '',
    answer: j.length > 5 ? j[5] as String : '',
  );

  @override
  bool operator ==(Object other) =>
      other is OcclusionMask &&
      other.left == left &&
      other.top == top &&
      other.right == right &&
      other.bottom == bottom &&
      other.question == question &&
      other.answer == answer;

  @override
  int get hashCode => Object.hash(left, top, right, bottom, question, answer);
}

class Flashcard {
  Flashcard({
    required this.id,
    required this.materialId,
    required this.front,
    required this.back,
    this.type = CardType.basic,
    this.state = CardState.fresh,
    this.ease = 2.5,
    this.intervalDays = 0,
    this.reps = 0,
    this.lapses = 0,
    this.misses = 0,
    this.lastReviewed,
    this.groupId,
    this.clozeText,
    this.clozeNum,
    this.imageName,
    this.imageAspect,
    this.masks = const [],
    this.maskIndex,
    DateTime? due,
  }) : due = due ?? DateTime.fromMillisecondsSinceEpoch(0);

  final String id;
  final String materialId;

  /// Plain-text front/back. Always filled so lists and search work for every type.
  String front;
  String back;
  CardType type;
  CardState state;
  double ease;
  double intervalDays;
  int reps;
  int lapses;

  /// Times this card was rated Unfamiliar; with [reps] gives retention.
  int misses;
  DateTime due;
  DateTime? lastReviewed;

  /// Cards created together (all cloze numbers of one text, all masks of one
  /// image) share a group so they can be edited or deleted as a set.
  String? groupId;

  /// Cloze: the full source text with `{{c1::answer}}` markers, and which
  /// number this card tests. Null for legacy cards.
  String? clozeText;
  int? clozeNum;

  /// Image occlusion: stored file name, width/height ratio, every mask on the
  /// image, and the index of the one this card tests.
  String? imageName;
  double? imageAspect;
  List<OcclusionMask> masks;
  int? maskIndex;

  bool isDue(DateTime now) => !due.isAfter(now);

  /// Unfamiliar: new, or just missed. Learning: under 2 days. Familiar: 2-6
  /// days. Mastered: a week or more between reviews.
  CardLevel get level {
    if (state != CardState.review) return CardLevel.unfamiliar;
    if (intervalDays >= 7) return CardLevel.mastered;
    if (intervalDays >= 2) return CardLevel.familiar;
    return CardLevel.learning;
  }

  bool get mastered => level == CardLevel.mastered;

  Map<String, dynamic> toJson() => {
    'id': id,
    'materialId': materialId,
    'front': front,
    'back': back,
    'type': type.name,
    'state': state.name,
    'ease': ease,
    'intervalDays': intervalDays,
    'reps': reps,
    'lapses': lapses,
    'misses': misses,
    'due': due.millisecondsSinceEpoch,
    'lastReviewed': lastReviewed?.millisecondsSinceEpoch,
    'groupId': groupId,
    'clozeText': clozeText,
    'clozeNum': clozeNum,
    'imageName': imageName,
    'imageAspect': imageAspect,
    'masks': masks.map((m) => m.toJson()).toList(),
    'maskIndex': maskIndex,
  };

  factory Flashcard.fromJson(Map<String, dynamic> j) => Flashcard(
    id: j['id'] as String,
    materialId: j['materialId'] as String,
    front: j['front'] as String,
    back: j['back'] as String,
    type: CardType.values.byName(j['type'] as String),
    state: CardState.values.byName(j['state'] as String),
    ease: (j['ease'] as num).toDouble(),
    intervalDays: (j['intervalDays'] as num).toDouble(),
    reps: j['reps'] as int,
    lapses: j['lapses'] as int,
    misses: j['misses'] as int? ?? 0,
    due: DateTime.fromMillisecondsSinceEpoch(j['due'] as int),
    lastReviewed: j['lastReviewed'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['lastReviewed'] as int),
    groupId: j['groupId'] as String?,
    clozeText: j['clozeText'] as String?,
    clozeNum: j['clozeNum'] as int?,
    imageName: j['imageName'] as String?,
    imageAspect: (j['imageAspect'] as num?)?.toDouble(),
    masks: ((j['masks'] as List?) ?? const [])
        .map((m) => OcclusionMask.fromJson(m as List<dynamic>))
        .toList(),
    maskIndex: j['maskIndex'] as int?,
  );
}

/// One multiple-choice quiz question.
class QuizQuestion {
  QuizQuestion({
    required this.id,
    required this.question,
    required this.options,
    required this.correctIndex,
    this.explanation = '',
  });

  final String id;
  String question;
  List<String> options;
  int correctIndex;
  String explanation;

  Map<String, dynamic> toJson() => {
    'id': id,
    'question': question,
    'options': options,
    'correctIndex': correctIndex,
    'explanation': explanation,
  };

  factory QuizQuestion.fromJson(Map<String, dynamic> j) => QuizQuestion(
    id: j['id'] as String,
    question: j['question'] as String,
    options: (j['options'] as List).cast<String>(),
    correctIndex: j['correctIndex'] as int,
    explanation: j['explanation'] as String? ?? '',
  );
}

/// A finished quiz attempt.
class QuizResult {
  QuizResult({
    required this.id,
    required this.at,
    required this.correct,
    required this.total,
    required this.seconds,
    this.materialId,
  });

  final String id;
  final DateTime at;
  final int correct;
  final int total;
  final int seconds;

  /// Null when the quiz spanned several decks (e.g. a whole folder).
  final String? materialId;

  double get score => total == 0 ? 0 : correct / total;

  Map<String, dynamic> toJson() => {
    'id': id,
    'at': at.millisecondsSinceEpoch,
    'correct': correct,
    'total': total,
    'seconds': seconds,
    'materialId': materialId,
  };

  factory QuizResult.fromJson(Map<String, dynamic> j) => QuizResult(
    id: j['id'] as String,
    at: DateTime.fromMillisecondsSinceEpoch(j['at'] as int),
    correct: j['correct'] as int,
    total: j['total'] as int,
    seconds: j['seconds'] as int,
    materialId: j['materialId'] as String?,
  );
}

class PodcastLine {
  const PodcastLine(this.speaker, this.text, {this.startMs, this.endMs});
  final String speaker;
  final String text;

  /// Where this line starts and ends in the podcast's synthesized audio, in
  /// milliseconds. Null until audio has been made (or for older podcasts).
  final int? startMs;
  final int? endMs;

  PodcastLine timed(int start, int end) =>
      PodcastLine(speaker, text, startMs: start, endMs: end);

  Map<String, dynamic> toJson() => {
    'speaker': speaker,
    'text': text,
    if (startMs != null) 'startMs': startMs,
    if (endMs != null) 'endMs': endMs,
  };
  factory PodcastLine.fromJson(Map<String, dynamic> j) => PodcastLine(
    j['speaker'] as String,
    j['text'] as String,
    startMs: (j['startMs'] as num?)?.toInt(),
    endMs: (j['endMs'] as num?)?.toInt(),
  );
}

/// A generated two-host study podcast.
class Podcast {
  Podcast({
    required this.id,
    required this.materialId,
    required this.title,
    required this.lines,
    required this.createdAt,
    this.offlineReason,
    this.audioFileName,
  });

  final String id;
  final String materialId;
  String title;

  /// The synthesized voices, a WAV in the media folder; null when the
  /// podcast is text only and plays through the device voice.
  String? audioFileName;

  /// Why this was written by the offline generator instead of an AI model;
  /// null when a model wrote it.
  String? offlineReason;
  List<PodcastLine> lines;
  final DateTime createdAt;

  /// Rough spoken length, about 2.6 words a second.
  int get seconds {
    final words = lines.fold<int>(
      0,
      (n, l) => n + l.text.split(RegExp(r'\s+')).length,
    );
    return (words / 2.6).ceil();
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'materialId': materialId,
    'title': title,
    'lines': lines.map((l) => l.toJson()).toList(),
    'createdAt': createdAt.millisecondsSinceEpoch,
    'offlineReason': offlineReason,
    if (audioFileName != null) 'audioFileName': audioFileName,
  };

  factory Podcast.fromJson(Map<String, dynamic> j) => Podcast(
    id: j['id'] as String,
    materialId: j['materialId'] as String,
    title: j['title'] as String,
    lines: (j['lines'] as List)
        .map((l) => PodcastLine.fromJson(l as Map<String, dynamic>))
        .toList(),
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
    offlineReason: j['offlineReason'] as String?,
    audioFileName: j['audioFileName'] as String?,
  );
}

/// A named group of decks. A deck can belong to several folders.
class Folder {
  Folder({
    required this.id,
    required this.name,
    required this.createdAt,
    this.description = '',
    this.colorIndex = 0,
    this.iconKey = 'folder',
  });

  final String id;
  String name;
  final DateTime createdAt;
  String description;

  /// Index into the app's folder colour palette.
  int colorIndex;

  /// Key into the app's folder icon set.
  String iconKey;

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'description': description,
    'colorIndex': colorIndex,
    'iconKey': iconKey,
  };

  factory Folder.fromJson(Map<String, dynamic> j) => Folder(
    id: j['id'] as String,
    name: j['name'] as String,
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
    description: j['description'] as String? ?? '',
    colorIndex: j['colorIndex'] as int? ?? 0,
    iconKey: j['iconKey'] as String? ?? 'folder',
  );
}

/// What the scheduler aims for on a deck.
enum ScheduleTarget { continuous, exam }

/// Which cards Flashcards opens with.
enum StudyMode { due, all }

/// Per-deck tuning of the spaced-repetition scheduler.
class StudySettings {
  StudySettings({
    this.target = ScheduleTarget.continuous,
    this.mode = StudyMode.due,
    this.desiredRetention = 0.9,
    this.learningMinutes = 10,
    this.relearnMinutes = 10,
    this.hardMultiplier = 1.2,
    this.easyBonus = 1.3,
    this.maxIntervalDays = 365,
  });

  ScheduleTarget target;
  StudyMode mode;

  /// Chance of recalling a card when it comes due. Higher = shorter intervals.
  double desiredRetention;

  /// Minutes until an Unfamiliar new card comes back.
  int learningMinutes;

  /// Minutes until a lapsed review card comes back.
  int relearnMinutes;

  /// Interval growth when a review card is rated Learning (Hard).
  double hardMultiplier;

  /// Extra growth when a review card is rated Mastered (Easy).
  double easyBonus;

  /// Longest wait the scheduler will ever give a card.
  int maxIntervalDays;

  StudySettings copy() => StudySettings.fromJson(toJson());

  Map<String, dynamic> toJson() => {
    'target': target.name,
    'mode': mode.name,
    'retention': desiredRetention,
    'learning': learningMinutes,
    'relearn': relearnMinutes,
    'hard': hardMultiplier,
    'easy': easyBonus,
    'max': maxIntervalDays,
  };

  factory StudySettings.fromJson(Map<String, dynamic> j) => StudySettings(
    target:
        ScheduleTarget.values.asNameMap()[j['target']] ??
        ScheduleTarget.continuous,
    mode: StudyMode.values.asNameMap()[j['mode']] ?? StudyMode.due,
    desiredRetention: (j['retention'] as num?)?.toDouble() ?? 0.9,
    learningMinutes: (j['learning'] as num?)?.toInt() ?? 10,
    relearnMinutes: (j['relearn'] as num?)?.toInt() ?? 10,
    hardMultiplier: (j['hard'] as num?)?.toDouble() ?? 1.2,
    easyBonus: (j['easy'] as num?)?.toDouble() ?? 1.3,
    maxIntervalDays: (j['max'] as num?)?.toInt() ?? 365,
  );
}

class StudyMaterial {
  StudyMaterial({
    required this.id,
    required this.title,
    required this.kind,
    required this.createdAt,
    this.status = MaterialStatus.ready,
    this.summary = '',
    this.sourceText = '',
    this.sourceRef = '',
    this.originId = '',
    this.notes = '',
    this.examDate,
    this.article,
    Map<String, String>? offline,
    Set<String>? offlineCardIds,
    StudySettings? settings,
    Set<String>? folderIds,
    List<QuizQuestion>? quiz,
  }) : folderIds = folderIds ?? {},
       settings = settings ?? StudySettings(),
       offline = offline ?? {},
       offlineCardIds = offlineCardIds ?? {},
       quiz = quiz ?? [];

  final String id;
  String title;
  final MaterialKind kind;
  final DateTime createdAt;
  MaterialStatus status;
  String summary;
  String sourceText;

  /// Where the material came from: a web address or a file name.
  String sourceRef;

  /// The id this deck had in the .woo file it was imported from, so
  /// importing the same file again can be noticed.
  String originId;

  /// Structured study notes (light markdown: ## headings, - bullets).
  String notes;

  /// For a web article deck: the formatted local copy, readable offline. Its
  /// pictures are media files named in the article's image blocks.
  Article? article;

  /// Date of the exam this deck is for, if any.
  DateTime? examDate;

  /// Scheduler tuning for this deck.
  StudySettings settings;

  /// Generated multiple-choice questions.
  final List<QuizQuestion> quiz;

  /// Folders this deck is in (empty = not in any folder).
  final Set<String> folderIds;

  /// Parts of the deck ('notes', 'cards', 'quiz') that were made by the
  /// offline generator, not an AI model, each with the reason why.
  final Map<String, String> offline;

  /// The cards the offline generator made, so a retry can replace just those.
  final Set<String> offlineCardIds;

  Map<String, dynamic> toJson() => {
    'id': id,
    'title': title,
    'kind': kind.name,
    'createdAt': createdAt.millisecondsSinceEpoch,
    'status': status.name,
    'summary': summary,
    'sourceText': sourceText,
    'sourceRef': sourceRef,
    'originId': originId,
    'folderIds': folderIds.toList(),
    'notes': notes,
    if (article != null) 'article': article!.toJson(),
    'examDate': examDate?.millisecondsSinceEpoch,
    'settings': settings.toJson(),
    'quiz': quiz.map((q) => q.toJson()).toList(),
    'offline': offline,
    'offlineCardIds': offlineCardIds.toList(),
  };

  factory StudyMaterial.fromJson(Map<String, dynamic> j) => StudyMaterial(
    id: j['id'] as String,
    title: j['title'] as String,
    kind: MaterialKind.values.byName(j['kind'] as String),
    createdAt: DateTime.fromMillisecondsSinceEpoch(j['createdAt'] as int),
    // A job interrupted by an app restart can't resume; treat as ready.
    status: MaterialStatus.ready,
    summary: j['summary'] as String? ?? '',
    sourceText: j['sourceText'] as String? ?? '',
    sourceRef: j['sourceRef'] as String? ?? '',
    originId: j['originId'] as String? ?? '',
    folderIds: ((j['folderIds'] as List?) ?? const []).cast<String>().toSet(),
    notes: j['notes'] as String? ?? '',
    article: Article.fromJson(j['article']),
    examDate: j['examDate'] == null
        ? null
        : DateTime.fromMillisecondsSinceEpoch(j['examDate'] as int),
    settings: j['settings'] == null
        ? null
        : StudySettings.fromJson(j['settings'] as Map<String, dynamic>),
    quiz: ((j['quiz'] as List?) ?? const [])
        .map((q) => QuizQuestion.fromJson(q as Map<String, dynamic>))
        .toList(),
    offline: ((j['offline'] as Map?) ?? const {}).map(
      (k, v) => MapEntry('$k', '$v'),
    ),
    offlineCardIds: ((j['offlineCardIds'] as List?) ?? const [])
        .cast<String>()
        .toSet(),
  );
}

/// How well a card was remembered. Maps onto Anki's Again / Hard / Good / Easy.
enum Rating {
  unfamiliar,
  learning,
  familiar,
  mastered;

  String get label => switch (this) {
    unfamiliar => 'Unfamiliar',
    learning => 'Learning',
    familiar => 'Familiar',
    mastered => 'Mastered',
  };
}

/// Where a card currently stands, derived from its schedule.
enum CardLevel {
  unfamiliar,
  learning,
  familiar,
  mastered;

  String get label => switch (this) {
    unfamiliar => 'Unfamiliar',
    learning => 'Learning',
    familiar => 'Familiar',
    mastered => 'Mastered',
  };

  /// Weight used for a deck's mastery percentage.
  double get weight => switch (this) {
    unfamiliar => 0,
    learning => 1 / 3,
    familiar => 2 / 3,
    mastered => 1,
  };
}

class ChatMessage {
  ChatMessage(this.text, {required this.fromUser});
  final String text;
  final bool fromUser;
}
