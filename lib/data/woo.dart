import 'dart:convert';
import 'dart:typed_data';

import 'package:archive/archive.dart';

import '../domain/article.dart';
import '../domain/cloze.dart';
import '../domain/models.dart';

/// The newest deck-file format this app can read and the one it writes.
const wooSchemaVersion = 2;

/// Limits that keep a hostile or broken file from filling memory or disk.
const wooMaxFileBytes = 200 * 1024 * 1024;
const wooMaxEntries = 5000;
const wooMaxEntryBytes = 100 * 1024 * 1024;
const wooMaxTotalBytes = 500 * 1024 * 1024;
const wooMaxCards = 10000;
const wooMaxText = 20000;

/// Something is wrong with a .woo file; [message] is safe to show as it is.
class WooException implements Exception {
  WooException(this.message);
  final String message;
  @override
  String toString() => message;
}

const _imageTypes = {'png', 'jpg', 'jpeg', 'gif', 'webp', 'bmp'};

String _ext(String path) {
  final dot = path.lastIndexOf('.');
  return dot < 0 || dot < path.lastIndexOf('/')
      ? ''
      : path.substring(dot + 1).toLowerCase();
}

/// A path inside the archive that stays inside it: no "..", no leading slash,
/// no backslashes or drive letters.
bool isSafeWooPath(String p) {
  if (p.isEmpty || p.startsWith('/') || p.contains('\\')) return false;
  if (RegExp(r'^[A-Za-z]:').hasMatch(p) || p.contains('\u0000')) return false;
  return !p.split('/').any((s) => s == '..');
}

// ---- Reading ------------------------------------------------------------------

/// One flashcard as read from a file, not yet turned into an app card.
class WooCard {
  WooCard({
    required this.type,
    this.front = '',
    this.back = '',
    this.clozeText,
    this.group,
    this.imagePath,
    this.imageAspect,
    this.masks = const [],
    this.maskIndex = 0,
  });
  final CardType type;
  final String front;
  final String back;
  final String? clozeText;
  final String? group;
  final String? imagePath;
  final double? imageAspect;
  final List<OcclusionMask> masks;
  final int maskIndex;
}

class WooPodcast {
  WooPodcast(this.title, this.lines, {this.audio});
  final String title;
  final List<PodcastLine> lines;

  /// The synthesized voices (a WAV), if the file carried them. The lines then
  /// hold their startMs/endMs.
  final Uint8List? audio;
}

/// Everything a .woo file holds, checked and ready to import.
class WooDeck {
  WooDeck({
    required this.title,
    this.originId = '',
    this.description = '',
    this.notes = '',
    this.sourceText = '',
    this.sourceRef = '',
    this.article,
    this.kind = MaterialKind.textNote,
    this.examDate,
    this.settings,
    this.exportedAt,
    this.cards = const [],
    this.quiz = const [],
    this.podcasts = const [],
    this.media = const {},
    this.warnings = const [],
    this.fileBytes = 0,
    this.hasAudio = false,
    this.hasSourceFiles = false,
  });
  final String title;
  final String originId;
  final String description;
  final String notes;
  final String sourceText;
  final String sourceRef;

  /// The saved web article. Its image blocks name pictures by their path in
  /// the file (see [media]).
  final Article? article;
  final MaterialKind kind;
  final DateTime? examDate;
  final StudySettings? settings;
  final DateTime? exportedAt;
  final List<WooCard> cards;
  final List<QuizQuestion> quiz;
  final List<WooPodcast> podcasts;

  /// Picture bytes by their path in the file.
  final Map<String, Uint8List> media;

  /// Things that were left out, in plain words.
  final List<String> warnings;
  final int fileBytes;
  final bool hasAudio;
  final bool hasSourceFiles;

  int get cardCount => cards.length;
}

String? _str(Object? v) => v is String && v.trim().isNotEmpty ? v.trim() : null;

String _cap(String? t, int max) =>
    t == null ? '' : (t.length > max ? t.substring(0, max) : t);

double? _num(Object? v) => v is num ? v.toDouble() : null;

/// Opens a .woo file. Strict about safety, forgiving about content: only a
/// title (or the file name) and some content are needed.
WooDeck decodeWoo(Uint8List bytes, {String fallbackTitle = 'Imported deck'}) {
  if (bytes.length > wooMaxFileBytes) {
    throw WooException('This file is too large to import.');
  }
  final Archive archive;
  try {
    archive = ZipDecoder().decodeBytes(bytes);
  } catch (_) {
    throw WooException('This is not a Nauwoo deck file.');
  }
  final files = <String, ArchiveFile>{};
  var total = 0;
  var entries = 0;
  for (final f in archive.files) {
    if (!f.isFile) continue;
    if (++entries > wooMaxEntries) {
      throw WooException('This file has too many parts to import safely.');
    }
    final name = f.name.replaceAll('\\', '/');
    if (!isSafeWooPath(name)) {
      throw WooException('This file is not safe to open (it uses a bad path).');
    }
    if (f.size > wooMaxEntryBytes) {
      throw WooException('A file inside is too large to import.');
    }
    total += f.size;
    if (total > wooMaxTotalBytes) {
      throw WooException('This file is too large to import.');
    }
    files[name] = f;
  }

  // Folders zipped on a Mac put everything under one top folder.
  var prefix = '';
  if (!files.containsKey('deck.json')) {
    final hit = files.keys.where((k) => k.endsWith('/deck.json')).toList();
    if (hit.length == 1 &&
        hit.single.indexOf('/') == hit.single.lastIndexOf('/')) {
      prefix = hit.single.substring(0, hit.single.length - 'deck.json'.length);
    } else {
      throw WooException('This is not a Nauwoo deck: deck.json is missing.');
    }
  }
  final lower = {for (final e in files.entries) e.key.toLowerCase(): e.value};
  ArchiveFile? find(String path) => lower['$prefix$path'.toLowerCase()];
  String? text(String path) {
    final f = find(path);
    if (f == null) return null;
    try {
      return utf8.decode(f.content as List<int>, allowMalformed: true);
    } catch (_) {
      return null;
    }
  }

  Object? json(String path) {
    final t = text(path);
    if (t == null) return null;
    try {
      return jsonDecode(t);
    } catch (_) {
      return null;
    }
  }

  final Object? rootJson;
  try {
    rootJson = jsonDecode(text('deck.json') ?? '');
  } catch (_) {
    throw WooException('deck.json could not be read. It is not valid JSON.');
  }
  if (rootJson is! Map<String, dynamic>) {
    throw WooException('deck.json could not be read. It is not valid JSON.');
  }
  final root = rootJson;
  final version = root['schema_version'];
  if (version is int && version > wooSchemaVersion) {
    throw WooException(
      'This deck was made by a newer version of Nauwoo. Update the app to open it.',
    );
  }

  final warnings = <String>[];
  final media = <String, Uint8List>{};

  Uint8List? mediaAt(String path) {
    if (!isSafeWooPath(path) || !_imageTypes.contains(_ext(path))) return null;
    final f = find(path);
    if (f == null) return null;
    return media[path] ??= Uint8List.fromList(f.content as List<int>);
  }

  // Cards.
  final rawCards = root['flashcards'];
  final cards = <WooCard>[];
  var skipped = 0, skippedPictures = 0;
  if (rawCards is List) {
    if (rawCards.length > wooMaxCards) {
      throw WooException('This deck has too many cards to import.');
    }
    for (final raw in rawCards) {
      if (raw is! Map) {
        skipped++;
        continue;
      }
      final type = (_str(raw['type']) ?? 'basic').toLowerCase().replaceAll(
        '-',
        '_',
      );
      final group = _str(raw['group']);
      if (type == 'cloze') {
        final c = raw['cloze'];
        final t =
            (c is Map ? _str(c['text']) : null) ??
            _str(raw['cloze_text']) ??
            _str(raw['text']);
        if (t == null || t.length > wooMaxText || !hasCloze(t)) {
          skipped++;
          continue;
        }
        cards.add(WooCard(type: CardType.cloze, clozeText: t, group: group));
      } else if (type == 'image_occlusion') {
        final path = _str(raw['image']);
        final img = path == null ? null : mediaAt(path);
        final rawMasks = raw['masks'];
        final masks = <OcclusionMask>[];
        if (rawMasks is List) {
          for (final m in rawMasks) {
            if (m is! Map) continue;
            final l = _num(m['left']), t = _num(m['top']);
            final r = _num(m['right']), b = _num(m['bottom']);
            if (l == null || t == null || r == null || b == null) continue;
            final ml = l.clamp(0.0, 1.0), mt = t.clamp(0.0, 1.0);
            final mr = r.clamp(0.0, 1.0), mb = b.clamp(0.0, 1.0);
            if (mr - ml < 0.01 || mb - mt < 0.01) continue;
            masks.add(
              OcclusionMask(
                ml,
                mt,
                mr,
                mb,
                question: _cap(_str(m['question']), 500),
                answer: _cap(_str(m['answer']), 500),
              ),
            );
          }
        }
        if (img == null || masks.isEmpty) {
          skipped++;
          continue;
        }
        final idx = raw['mask_index'];
        cards.add(
          WooCard(
            type: CardType.imageOcclusion,
            group: group,
            imagePath: path,
            imageAspect: _num(raw['image_aspect']),
            masks: masks,
            maskIndex: idx is int ? idx.clamp(0, masks.length - 1) : 0,
          ),
        );
      } else {
        final front = _str(raw['front']);
        final back = _str(raw['back']);
        if (front == null ||
            back == null ||
            front.length > wooMaxText ||
            back.length > wooMaxText) {
          skipped++;
          continue;
        }
        final m = raw['media'];
        if (m is List && m.isNotEmpty) skippedPictures++;
        cards.add(WooCard(type: CardType.basic, front: front, back: back));
      }
    }
  }
  if (skipped > 0) {
    warnings.add(
      '$skipped ${skipped == 1 ? 'card was' : 'cards were'} skipped because ${skipped == 1 ? 'it was' : 'they were'} incomplete.',
    );
  }
  if (skippedPictures > 0) {
    warnings.add(
      'Pictures on $skippedPictures flashcards are not shown yet; the cards were kept.',
    );
  }

  // Notes and original text: a file path, or text written straight in.
  String readText(Object? ref, String defaultPath, int max) {
    final s = ref is String ? ref : null;
    String? t;
    if (s != null && isSafeWooPath(s) && find(s) != null) {
      t = text(s);
    } else if (s != null &&
        (s.contains('\n') || s.contains(' ')) &&
        !s.contains('/')) {
      t = s;
    } else if (s == null) {
      t = text(defaultPath);
    }
    t = (t ?? '').trim();
    if (t.length > max) {
      warnings.add('Some text was too long and was cut.');
      t = t.substring(0, max);
    }
    return t;
  }

  final notes = readText(root['notes'], 'content/notes.md', 500000);
  final sourceText = readText(
    root['source_text'],
    'content/source_text.md',
    1000000,
  );

  // Quiz.
  Object? quizRoot = root['quiz'];
  if (quizRoot is String) quizRoot = json(quizRoot);
  quizRoot ??= json('content/quizzes.json');
  final rawQs = quizRoot is Map ? quizRoot['questions'] : quizRoot;
  final quiz = <QuizQuestion>[];
  var badQs = 0;
  if (rawQs is List) {
    for (final q in rawQs.take(500)) {
      if (q is! Map) {
        badQs++;
        continue;
      }
      final question = _str(q['question']);
      final opts = q['options'];
      final idx = q['correct_index'];
      if (question == null || opts is! List || idx is! int) {
        badQs++;
        continue;
      }
      final options = [
        for (final o in opts.take(6))
          if (_str(o) != null) _str(o)!,
      ];
      if (options.length < 2 ||
          idx < 0 ||
          idx >= options.length ||
          options.length != opts.take(6).length) {
        badQs++;
        continue;
      }
      quiz.add(
        QuizQuestion(
          id: 'q${quiz.length}',
          question: question,
          options: options,
          correctIndex: idx,
          explanation: _str(q['explanation']) ?? '',
        ),
      );
    }
  }
  if (badQs > 0) {
    warnings.add(
      '$badQs quiz ${badQs == 1 ? 'question was' : 'questions were'} skipped because ${badQs == 1 ? 'it was' : 'they were'} incomplete.',
    );
  }

  // Podcasts: the script is kept; audio is not played yet.
  final podcasts = <WooPodcast>[];
  var hasAudio = false;
  final rawPods = root['podcasts'];
  if (rawPods is List) {
    for (final p in rawPods.take(20)) {
      if (p is! Map) continue;
      Object? script = p['script'];
      if (script is String) script = json(script);
      script ??= p['lines'] != null ? {'lines': p['lines']} : null;
      final rawLines = script is Map ? script['lines'] : null;
      final lines = <PodcastLine>[];
      if (rawLines is List) {
        for (final l in rawLines.take(500)) {
          if (l is! Map) continue;
          final who = _str(l['speaker']);
          final said = _str(l['text']);
          if (who != null && said != null) {
            lines.add(
              PodcastLine(
                who,
                said,
                startMs: (l['startMs'] as num?)?.toInt(),
                endMs: (l['endMs'] as num?)?.toInt(),
              ),
            );
          }
        }
      }
      final audioPath = _str(p['audio']);
      Uint8List? audio;
      if (audioPath != null && isSafeWooPath(audioPath)) {
        final f = find(audioPath);
        if (f != null) {
          final b = Uint8List.fromList(f.content as List<int>);
          // Only a WAV with timings for every line can drive the player.
          final isWav =
              b.length > 44 &&
              String.fromCharCodes(b.sublist(0, 4)) == 'RIFF' &&
              String.fromCharCodes(b.sublist(8, 12)) == 'WAVE';
          final timed = lines.every(
            (l) => l.startMs != null && l.endMs != null,
          );
          if (isWav && timed) {
            audio = b;
          } else {
            hasAudio = true;
          }
        }
      } else if (audioPath != null) {
        hasAudio = true;
      }
      if (lines.isNotEmpty) {
        podcasts.add(
          WooPodcast(
            _str(p['title']) ??
                (script is Map ? _str(script['title']) : null) ??
                'Podcast',
            lines,
            audio: audio,
          ),
        );
      }
    }
  }
  if (hasAudio) {
    warnings.add(
      'Some podcast audio in this deck is in a format Nauwoo cannot play. The scripts were kept.',
    );
  }

  // The saved web article, if the file has one: blocks plus their pictures.
  Article? article;
  final rawArticle = root['article'];
  if (rawArticle is String && isSafeWooPath(rawArticle)) {
    final a = Article.fromJson(json(rawArticle));
    if (a != null && isWebUrl(a.url) && a.blocks.isNotEmpty) {
      final blocks = <ArticleBlock>[];
      for (final b in a.blocks.take(2000)) {
        if (b.type != BlockType.image) {
          blocks.add(b);
          continue;
        }
        final n = b.name;
        blocks.add(b.withImageName(n != null && mediaAt(n) != null ? n : null));
      }
      article = a.copyWith(blocks: blocks);
    }
  }

  // Where it came from.
  var kind = MaterialKind.textNote;
  var sourceRef = '';
  var hasSourceFiles = false;
  final rawSources = root['original_sources'];
  if (rawSources is List) {
    for (final s in rawSources.take(50)) {
      if (s is! Map) continue;
      final t = (_str(s['type']) ?? '').toLowerCase();
      if (_str(s['path']) != null) hasSourceFiles = true;
      if (sourceRef.isNotEmpty) continue;
      final url = _str(s['url']);
      final title = _str(s['title']);
      if (t == 'youtube_url' || t == 'youtube') {
        kind = MaterialKind.youtube;
        sourceRef = url ?? title ?? '';
      } else if (t == 'web_url' || t == 'web' || t == 'url') {
        kind = MaterialKind.webArticle;
        sourceRef = url ?? title ?? '';
      } else if (t == 'pdf') {
        kind = MaterialKind.pdf;
        sourceRef = title ?? '';
      } else if (t == 'audio') {
        kind = MaterialKind.audioFile;
        sourceRef = title ?? '';
      } else if (t == 'video') {
        kind = MaterialKind.videoFile;
        sourceRef = title ?? '';
      }
    }
  }
  if (hasSourceFiles) {
    warnings.add('The original source files are not imported; the text is.');
  }

  if (cards.isEmpty &&
      quiz.isEmpty &&
      notes.isEmpty &&
      podcasts.isEmpty &&
      article == null) {
    throw WooException(
      'There is nothing to import in this deck: no cards, notes, quiz or podcast.',
    );
  }

  StudySettings? settings;
  final ss = root['study_settings'];
  if (ss is Map) {
    final d = StudySettings();
    int minutes(Object? v, int dflt) =>
        v is num ? v.round().clamp(1, 1440) : dflt;
    double within(Object? v, double lo, double hi, double dflt) =>
        v is num ? v.toDouble().clamp(lo, hi) : dflt;
    settings = StudySettings(
      target: ss['target'] == 'exam'
          ? ScheduleTarget.exam
          : ScheduleTarget.continuous,
      mode: ss['default_mode'] == 'all' ? StudyMode.all : StudyMode.due,
      desiredRetention: within(
        ss['desired_retention'],
        0.7,
        0.99,
        d.desiredRetention,
      ),
      learningMinutes: minutes(ss['learning_minutes'], d.learningMinutes),
      relearnMinutes: minutes(ss['relearn_minutes'], d.relearnMinutes),
      hardMultiplier: within(
        ss['learning_multiplier'],
        1.0,
        1.5,
        d.hardMultiplier,
      ),
      easyBonus: within(ss['mastered_bonus'], 1.0, 2.0, d.easyBonus),
      maxIntervalDays: _days(ss['max_interval_days'], d.maxIntervalDays),
    );
  }

  DateTime? date(Object? v) => v is String ? DateTime.tryParse(v) : null;
  final exam = date(root['exam_date']);

  return WooDeck(
    title: _cap(_str(root['title']) ?? fallbackTitle, 200),
    originId: _str(root['id']) ?? '',
    description: _str(root['description']) ?? '',
    notes: notes,
    sourceText: sourceText,
    sourceRef: sourceRef,
    article: article,
    kind: kind,
    examDate: exam == null ? null : DateTime(exam.year, exam.month, exam.day),
    settings: settings,
    exportedAt: date(root['exported_at']),
    cards: cards,
    quiz: quiz,
    podcasts: podcasts,
    media: media,
    warnings: warnings,
    fileBytes: bytes.length,
    hasAudio: hasAudio,
    hasSourceFiles: hasSourceFiles,
  );
}

int _days(Object? x, int dflt) => x is num ? x.round().clamp(1, 3650) : dflt;

// ---- Writing ------------------------------------------------------------------

String _iso(DateTime d) => '${d.toUtc().toIso8601String().split('.').first}Z';

/// Builds the .woo bytes for [deck]. [media] holds the picture files its image
/// cards use, by their stored name.
Uint8List encodeWoo({
  required StudyMaterial deck,
  required List<Flashcard> cards,
  required List<Podcast> podcasts,
  required Map<String, Uint8List> media,
  required DateTime now,
  String appVersion = '1.0.0',
}) {
  final entries = <ArchiveFile>[];
  void add(String path, List<int> data) =>
      entries.add(ArchiveFile(path, data.length, data));
  void addText(String path, String t) => add(path, utf8.encode(t));
  String pretty(Object o) => const JsonEncoder.withIndent('  ').convert(o);

  // Picture files, named img_001.png and so on.
  final mediaPaths = <String, String>{};
  for (final c in cards) {
    final n = c.imageName;
    if (n != null && !mediaPaths.containsKey(n) && media.containsKey(n)) {
      final e = _ext(n);
      final ext = _imageTypes.contains(e) ? e : 'png';
      mediaPaths[n] =
          'assets/media/img_${(mediaPaths.length + 1).toString().padLeft(3, '0')}.$ext';
      add(mediaPaths[n]!, media[n]!);
    }
  }

  // The saved article: its pictures too, and a copy of the blocks that names
  // them by their path in the file instead of the app's own file names.
  final art = deck.article;
  if (art != null) {
    final blocks = <ArticleBlock>[];
    final paths = <String, String>{};
    for (final b in art.blocks) {
      final n = b.name;
      if (b.type != BlockType.image || n == null || !media.containsKey(n)) {
        blocks.add(b.type == BlockType.image ? b.withImageName(null) : b);
        continue;
      }
      final e = _ext(n);
      final ext = _imageTypes.contains(e) ? e : 'png';
      final path = paths[n] ??= () {
        final p =
            'assets/media/article_${(paths.length + 1).toString().padLeft(3, '0')}.$ext';
        add(p, media[n]!);
        return p;
      }();
      blocks.add(b.withImageName(path));
    }
    addText(
      'content/article.json',
      pretty(art.copyWith(blocks: blocks).toJson()),
    );
  }

  final groups = <String, String>{};
  String groupName(String? g) =>
      g == null ? '' : groups.putIfAbsent(g, () => 'grp_${groups.length + 1}');

  final flash = <Map<String, Object?>>[];
  for (var i = 0; i < cards.length; i++) {
    final c = cards[i];
    final id = 'card_${(i + 1).toString().padLeft(3, '0')}';
    if (c.type == CardType.cloze && c.clozeText != null && c.clozeNum != null) {
      flash.add({
        'id': id,
        'type': 'cloze',
        'group': groupName(c.groupId),
        'cloze': {'text': c.clozeText, 'number': c.clozeNum},
      });
    } else if (c.type == CardType.imageOcclusion &&
        c.imageName != null &&
        mediaPaths.containsKey(c.imageName)) {
      flash.add({
        'id': id,
        'type': 'image_occlusion',
        'group': groupName(c.groupId),
        'image': mediaPaths[c.imageName],
        'image_aspect': c.imageAspect,
        'mask_index': c.maskIndex ?? 0,
        'masks': [
          for (final m in c.masks)
            {
              'left': m.left,
              'top': m.top,
              'right': m.right,
              'bottom': m.bottom,
              'question': m.question,
              'answer': m.answer,
            },
        ],
      });
    } else {
      flash.add({'id': id, 'type': 'basic', 'front': c.front, 'back': c.back});
    }
  }

  final pods = <Map<String, Object?>>[];
  for (var i = 0; i < podcasts.length; i++) {
    final p = podcasts[i];
    final id = 'pod_${(i + 1).toString().padLeft(2, '0')}';
    final path = 'content/podcasts/$id.json';
    // The synthesized voices travel with the deck, so the podcast plays at
    // once on a device without the voice pack.
    final wav = p.audioFileName == null ? null : media[p.audioFileName!];
    final audioPath = wav == null ? null : 'assets/podcast_$id.wav';
    if (wav != null) add(audioPath!, wav);
    addText(
      path,
      pretty({
        'title': p.title,
        'lines': [
          for (final l in p.lines)
            {
              'speaker': l.speaker,
              'text': l.text,
              if (wav != null && l.startMs != null) 'startMs': l.startMs,
              if (wav != null && l.endMs != null) 'endMs': l.endMs,
            },
        ],
      }),
    );
    pods.add({
      'id': id,
      'title': p.title,
      'script': path,
      'audio': audioPath,
      'duration_seconds': p.seconds,
    });
  }

  if (deck.notes.trim().isNotEmpty) addText('content/notes.md', deck.notes);
  if (deck.quiz.isNotEmpty) {
    addText(
      'content/quizzes.json',
      pretty({
        'questions': [
          for (var i = 0; i < deck.quiz.length; i++)
            {
              'id': 'q_${(i + 1).toString().padLeft(2, '0')}',
              'question': deck.quiz[i].question,
              'options': deck.quiz[i].options,
              'correct_index': deck.quiz[i].correctIndex,
              'explanation': deck.quiz[i].explanation,
            },
        ],
      }),
    );
  }
  if (deck.sourceText.trim().isNotEmpty) {
    addText('content/source_text.md', deck.sourceText);
  }

  final ref = deck.sourceRef;
  final isUrl = ref.startsWith('http://') || ref.startsWith('https://');
  final source = <String, Object?>{
    'id': 'src_01',
    'type': switch (deck.kind) {
      MaterialKind.youtube => 'youtube_url',
      MaterialKind.webArticle => 'web_url',
      MaterialKind.pdf => 'pdf',
      MaterialKind.audioFile || MaterialKind.voiceMemo => 'audio',
      MaterialKind.videoFile => 'video',
      _ => 'text',
    },
    'title': isUrl || ref.isEmpty ? deck.title : ref,
    if (isUrl) 'url': ref,
  };

  final s = deck.settings;
  final manifest = <String, Object?>{
    'schema_version': wooSchemaVersion,
    'app_version': appVersion,
    'id': deck.originId.isNotEmpty ? deck.originId : 'deck_${deck.id}',
    'title': deck.title,
    'description': deck.summary,
    'created_at': _iso(deck.createdAt),
    'exported_at': _iso(now),
    'exam_date': deck.examDate == null
        ? null
        : '${deck.examDate!.year.toString().padLeft(4, '0')}-'
              '${deck.examDate!.month.toString().padLeft(2, '0')}-'
              '${deck.examDate!.day.toString().padLeft(2, '0')}',
    'study_settings': {
      'target': s.target.name == 'exam' ? 'exam' : 'continuous',
      'default_mode': s.mode.name,
      'desired_retention': s.desiredRetention,
      'learning_minutes': s.learningMinutes,
      'relearn_minutes': s.relearnMinutes,
      'learning_multiplier': s.hardMultiplier,
      'mastered_bonus': s.easyBonus,
      'max_interval_days': s.maxIntervalDays,
    },
    'notes': deck.notes.trim().isEmpty ? null : 'content/notes.md',
    'quiz': deck.quiz.isEmpty ? null : 'content/quizzes.json',
    'article': art == null ? null : 'content/article.json',
    'source_text': deck.sourceText.trim().isEmpty
        ? null
        : 'content/source_text.md',
    'original_sources': [source],
    'podcasts': pods,
    'flashcards': flash,
  };

  // deck.json goes first so a reader finds it at once.
  final json = utf8.encode(pretty(manifest));
  final archive = Archive()
    ..addFile(ArchiveFile('deck.json', json.length, json));
  for (final f in entries) {
    archive.addFile(f);
  }
  return Uint8List.fromList(ZipEncoder().encode(archive));
}
