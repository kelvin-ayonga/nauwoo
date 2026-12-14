import 'package:flutter/foundation.dart';

import '../data/prefs.dart';
import '../ui/toast.dart';
import 'prompts.dart';

/// A model company Nauwoo can talk to.
enum LlmProvider {
  anthropic(
    'Anthropic',
    'Claude models',
    'https://api.anthropic.com',
    ['claude-sonnet-5-5', 'claude-haiku-5-5', 'claude-opus-5-5'],
    {AiTask.text, AiTask.vision},
  ),
  openai(
    'OpenAI',
    'GPT models and Whisper',
    'https://api.openai.com/v1',
    ['gpt-4o-mini', 'gpt-4o', 'whisper-1'],
    {AiTask.text, AiTask.vision, AiTask.audio},
  ),
  gemini(
    'Google Gemini',
    'Reads audio and video directly',
    'https://generativelanguage.googleapis.com',
    ['gemini-3.8-flash'],
    {AiTask.text, AiTask.vision, AiTask.audio, AiTask.video},
  ),
  custom(
    'Custom endpoint',
    'Ollama, LM Studio or any OpenAI-compatible server',
    'http://localhost:11434/v1',
    [],
    {AiTask.text, AiTask.vision, AiTask.audio},
  ),
  builtInLocal(
    'Built-in Local AI',
    'Gemma running on this device. No account, works offline',
    '',
    [],
    {AiTask.text, AiTask.vision, AiTask.audio, AiTask.video},
  );

  const LlmProvider(
    this.label,
    this.blurb,
    this.defaultBaseUrl,
    this.suggestedModels,
    this.tasks,
  );
  final String label;
  final String blurb;
  final String defaultBaseUrl;

  /// Starting points only; any model name can be typed.
  final List<String> suggestedModels;
  final Set<AiTask> tasks;

  /// Local servers usually need no key.
  bool get keyOptional => this == custom;

  /// Runs on this device through the model Nauwoo downloaded itself.
  bool get isLocal => this == builtInLocal;
}

/// A job Nauwoo hands to a model. Each can use a different provider.
enum AiTask {
  text(
    'Decks and text',
    'Notes, flashcards, quizzes, audio lessons and the tutor.',
  ),
  audio('Audio transcription', 'Turns voice memos and audio files into text.'),
  vision('Images', 'Reads text and diagrams from photos of notes and slides.'),
  video('Video', 'Understands lecture videos and recordings.');

  const AiTask(this.label, this.blurb);
  final String label;
  final String blurb;
}

class ProviderConfig {
  const ProviderConfig({this.apiKey = '', this.baseUrl = ''});
  final String apiKey;

  /// Empty means the provider's default address.
  final String baseUrl;

  Map<String, dynamic> toJson() => {'key': apiKey, 'url': baseUrl};
  factory ProviderConfig.fromJson(Map<String, dynamic> j) => ProviderConfig(
    apiKey: (j['key'] as String?) ?? '',
    baseUrl: (j['url'] as String?) ?? '',
  );
}

class TaskRoute {
  const TaskRoute(this.provider, this.model);
  final LlmProvider provider;
  final String model;
}

/// Which providers are connected, which model does which job, and the prompt
/// templates. Saved on this device only: it is never part of a backup or a
/// shared `.woo` file.
class AiSettings extends ChangeNotifier {
  AiSettings(this._prefs) {
    _load();
  }
  final Prefs _prefs;

  final Map<LlmProvider, ProviderConfig> _providers = {};
  final Map<AiTask, TaskRoute> _routes = {};
  final Map<PromptKind, String> _prompts = {};

  /// Where error notices appear on screen.
  ToastPosition toastPosition = ToastPosition.bottomRight;
  bool _toastChosen = false;

  void setToastPosition(ToastPosition p) {
    toastPosition = p;
    _toastChosen = true;
    _save();
  }

  /// The last thing that went wrong with a model call, for Settings to show.
  String? lastError;

  /// Counts failed calls, so the same message failing twice is shown twice.
  int errorSerial = 0;

  final Map<LlmProvider, List<String>> _models = {};

  /// Model names a provider listed the last time it was checked; empty
  /// until then.
  List<String> modelsFor(LlmProvider p) => _models[p] ?? const [];

  void setModels(LlmProvider p, List<String> names) {
    _models[p] = names;
    notifyListeners();
  }

  void _load() {
    final raw = _prefs['ai'];
    if (raw is! Map) return;
    final p = raw['providers'];
    if (p is Map) {
      for (final e in p.entries) {
        final provider = LlmProvider.values.asNameMap()[e.key];
        if (provider != null && e.value is Map) {
          _providers[provider] = ProviderConfig.fromJson(
            Map<String, dynamic>.from(e.value as Map),
          );
        }
      }
    }
    final r = raw['routes'];
    if (r is Map) {
      for (final e in r.entries) {
        final task = AiTask.values.asNameMap()[e.key];
        final v = e.value;
        if (task == null || v is! Map) continue;
        final provider = LlmProvider.values.asNameMap()[v['provider']];
        if (provider != null) {
          _routes[task] = TaskRoute(provider, (v['model'] as String?) ?? '');
        }
      }
    }
    // Only a position the person picked is kept; otherwise the default applies.
    if (raw['toastChosen'] == true) {
      _toastChosen = true;
      toastPosition =
          ToastPosition.values.asNameMap()[raw['toast']] ?? toastPosition;
    }
    final t = raw['prompts'];
    if (t is Map) {
      for (final e in t.entries) {
        final kind = PromptKind.values.asNameMap()[e.key];
        if (kind != null && e.value is String) _prompts[kind] = e.value;
      }
    }
  }

  void _save() {
    _prefs['ai'] = {
      'providers': {
        for (final e in _providers.entries) e.key.name: e.value.toJson(),
      },
      'routes': {
        for (final e in _routes.entries)
          e.key.name: {
            'provider': e.value.provider.name,
            'model': e.value.model,
          },
      },
      'prompts': {for (final e in _prompts.entries) e.key.name: e.value},
      if (_toastChosen) ...{'toast': toastPosition.name, 'toastChosen': true},
    };
    notifyListeners();
  }

  // Providers

  ProviderConfig? config(LlmProvider p) => _providers[p];

  bool isConnected(LlmProvider p) {
    final c = _providers[p];
    if (c == null) return false;
    if (p.isLocal) return true;
    return c.apiKey.trim().isNotEmpty ||
        (p.keyOptional && c.baseUrl.trim().isNotEmpty);
  }

  List<LlmProvider> get connected => [
    for (final p in LlmProvider.values)
      if (isConnected(p)) p,
  ];

  String baseUrl(LlmProvider p) {
    final u = _providers[p]?.baseUrl.trim() ?? '';
    return (u.isEmpty ? p.defaultBaseUrl : u).replaceAll(RegExp(r'/+$'), '');
  }

  void connect(LlmProvider p, {required String apiKey, String baseUrl = ''}) {
    _providers[p] = ProviderConfig(
      apiKey: apiKey.trim(),
      baseUrl: baseUrl.trim(),
    );
    // The first connected provider takes over the text job by default.
    if (!_routes.containsKey(AiTask.text) && isConnected(p)) {
      _routes[AiTask.text] = TaskRoute(
        p,
        p.suggestedModels.isEmpty ? '' : p.suggestedModels.first,
      );
    }
    lastError = null;
    _save();
  }

  /// Routes every job to the downloaded on-device model [modelId]. Called by
  /// the model manager once the files are installed and verified.
  void useBuiltInLocal(String modelId) {
    _providers[LlmProvider.builtInLocal] = const ProviderConfig();
    for (final t in AiTask.values) {
      _routes[t] = TaskRoute(LlmProvider.builtInLocal, modelId);
    }
    lastError = null;
    _save();
  }

  void disconnect(LlmProvider p) {
    _providers.remove(p);
    _routes.removeWhere((_, r) => r.provider == p);
    _save();
  }

  // Routing

  /// The model chosen for [task], or null when none is set or its provider
  /// has since been disconnected.
  TaskRoute? route(AiTask task) {
    final r = _routes[task];
    return r != null && isConnected(r.provider) ? r : null;
  }

  void setRoute(AiTask task, LlmProvider? provider, String model) {
    if (provider == null) {
      _routes.remove(task);
    } else {
      _routes[task] = TaskRoute(provider, model.trim());
    }
    _save();
  }

  // Prompts

  String prompt(PromptKind k) => _prompts[k] ?? k.defaultTemplate;
  bool isEdited(PromptKind k) => _prompts.containsKey(k);

  void setPrompt(PromptKind k, String text) {
    if (text.trim().isEmpty || text == k.defaultTemplate) {
      _prompts.remove(k);
    } else {
      _prompts[k] = text;
    }
    _save();
  }

  void resetPrompt(PromptKind k) {
    _prompts.remove(k);
    _save();
  }

  void reportError(String? message) {
    if (message != null) errorSerial++;
    if (lastError == message && message == null) return;
    lastError = message;
    notifyListeners();
  }
}
