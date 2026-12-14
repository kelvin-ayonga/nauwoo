import 'dart:typed_data';

/// The shape a reply must take. The built-in model is held to it by a
/// grammar generated from the JSON schema, so it cannot answer in a form
/// the parsers in `llm_ai_service.dart` would reject. Cloud providers ignore
/// it and are parsed leniently as before.
enum LlmFormat {
  /// Free text (notes, tutor, transcripts).
  text,

  /// `[{"front","back"} | {"cloze"}]`, cloze using `{{c1::answer}}`.
  cards,

  /// `[{"question","options","correctIndex","explanation"}]`.
  quiz,

  /// `[{"speaker": "Jill" | "Jack", "text"}]`.
  podcast;

  /// Most tokens the structured reply may need, so a long article in the
  /// prompt cannot starve it of room in the context window.
  int get maxTokens => switch (this) {
    text => 4096,
    cards => 2560,
    quiz => 3072,
    podcast => 3584,
  };

  /// JSON schema for the grammar; null for free text. Counts follow the
  /// default prompts in prompts.dart (8 to 20 cards, four options, 12 to 24
  /// podcast lines).
  Map<String, Object?>? get schema => switch (this) {
    text => null,
    cards => {
      'type': 'array',
      'minItems': 8,
      'maxItems': 20,
      'items': {
        'oneOf': [
          {
            'type': 'object',
            'properties': {
              'front': {'type': 'string', 'minLength': 1, 'maxLength': 400},
              'back': {'type': 'string', 'minLength': 1, 'maxLength': 600},
            },
            'required': ['front', 'back'],
            'additionalProperties': false,
          },
          {
            'type': 'object',
            'properties': {
              // llama.cpp's grammar converter rejects regex `pattern` here, so
              // the {{c1::…}} marker is enforced by the prompt and by the
              // parser, which skips any cloze without it.
              'cloze': {'type': 'string', 'minLength': 1, 'maxLength': 500},
            },
            'required': ['cloze'],
            'additionalProperties': false,
          },
        ],
      },
    },
    quiz => {
      'type': 'array',
      'minItems': 1,
      'maxItems': 20,
      'items': {
        'type': 'object',
        'properties': {
          'question': {'type': 'string', 'minLength': 1, 'maxLength': 400},
          'options': {
            'type': 'array',
            'items': {'type': 'string', 'minLength': 1, 'maxLength': 300},
            'minItems': 4,
            'maxItems': 4,
          },
          'correctIndex': {'type': 'integer', 'minimum': 0, 'maximum': 3},
          'explanation': {'type': 'string', 'maxLength': 400},
        },
        'required': ['question', 'options', 'correctIndex', 'explanation'],
        'additionalProperties': false,
      },
    },
    podcast => {
      'type': 'array',
      'minItems': 12,
      'maxItems': 24,
      'items': {
        'type': 'object',
        'properties': {
          'speaker': {
            'enum': ['Jill', 'Jack'],
          },
          'text': {'type': 'string', 'minLength': 1, 'maxLength': 600},
        },
        'required': ['speaker', 'text'],
        'additionalProperties': false,
      },
    },
  };
}

/// An image or audio clip handed to the model with the prompt.
class LocalMedia {
  const LocalMedia(this.kind, this.bytes, this.mime);
  final String kind; // 'image' | 'audio'
  final Uint8List bytes;
  final String mime;

  Map<String, Object?> toMap() => {'k': kind, 'b': bytes, 'm': mime};
  factory LocalMedia.fromMap(Map m) =>
      LocalMedia(m['k'] as String, m['b'] as Uint8List, m['m'] as String);
}

class LocalRequest {
  const LocalRequest(
    this.prompt, {
    this.maxTokens = 4096,
    this.jsonSchema,
    this.media = const [],
  });
  final String prompt;
  final int maxTokens;
  final Map<String, Object?>? jsonSchema;
  final List<LocalMedia> media;

  Map<String, Object?> toMap() => {
    'p': prompt,
    't': maxTokens,
    's': jsonSchema,
    'm': [for (final x in media) x.toMap()],
  };
  factory LocalRequest.fromMap(Map m) => LocalRequest(
    m['p'] as String,
    maxTokens: m['t'] as int,
    jsonSchema: (m['s'] as Map?)?.cast<String, Object?>(),
    media: [for (final x in m['m'] as List) LocalMedia.fromMap(x as Map)],
  );
}

/// What actually runs the model. All calls are asynchronous; the real one
/// keeps llama.cpp on a separate isolate so the UI never waits on it.
abstract class LocalInferenceEngine {
  bool get isLoaded;
  Future<void> load(String weightsPath, String projectorPath);
  Future<String> generate(LocalRequest request);

  /// Frees the context and its KV cache but keeps the weights mapped, so
  /// the next call is quick. Used when an iPhone or Android app goes to the
  /// background.
  Future<void> releaseContext();

  /// Frees everything.
  Future<void> unload();
}

/// The llama.cpp side, which lives inside the worker isolate. One instance
/// per isolate; created by a top-level [LocalBackendFactory].
abstract class LocalBackend {
  Future<void> load(String weightsPath, String projectorPath);
  Future<String> generate(LocalRequest request);
  Future<void> releaseContext();
  Future<void> dispose();
}

/// Must be a top-level or static function so it can cross to the isolate.
typedef LocalBackendFactory = LocalBackend Function();
