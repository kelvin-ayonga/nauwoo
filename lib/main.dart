import 'dart:io';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import 'ai/ai_service.dart';
import 'ai/llm_ai_service.dart';
import 'ai/isolate_local_engine.dart';
import 'ai/llama_backend.dart';
import 'ai/llm_client.dart';
import 'ai/llm_settings.dart';
import 'ai/local_inference.dart';
import 'ai/local_llm_client.dart';
import 'ai/local_model_manager.dart';
import 'core/appearance.dart';
import 'core/dark_mode.dart';
import 'theme/app_theme.dart';
import 'core/theme.dart';
import 'data/prefs.dart';
import 'data/store.dart';
import 'services/dictation.dart';
import 'services/kokoro_podcast_synthesizer.dart';
import 'services/sources.dart';
import 'services/speech.dart';
import 'state/app_state.dart';
import 'ui/app_commands.dart';
import 'ui/home_shell.dart';
import 'ui/toast.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final prefs = FilePrefs();
  await prefs.load();
  runApp(NauwooApp(prefs: prefs));
}

class NauwooApp extends StatefulWidget {
  const NauwooApp({
    super.key,
    this.store,
    this.ai,
    this.speech,
    this.prefs,
    this.aiSettings,
    this.sources,
    this.dictation,
    this.localModels,
    this.localEngine,
    this.synthesizer,
  });

  /// Makes the podcast voices; offline Kokoro through sherpa-onnx when not
  /// given.
  final PodcastAudioSynthesizer? synthesizer;

  /// Downloads and stores the built-in AI model; a real one when not given.
  final LocalModelManager? localModels;

  /// Runs the built-in model; a worker isolate with llama.cpp when not given.
  final LocalInferenceEngine? localEngine;

  /// Replace the real PDF / web / YouTube readers and the microphone (tests).
  final SourceReader? sources;
  final Dictation? dictation;

  /// Remembered UI state; in memory only when not given (tests).
  final Prefs? prefs;

  /// Connected models, routing and prompts; in memory when not given.
  final AiSettings? aiSettings;
  final Store? store;
  final AiService? ai;

  /// Replaces the device voice for podcasts (tests).
  final SpeechService? speech;

  @override
  State<NauwooApp> createState() => _NauwooAppState();
}

class _NauwooAppState extends State<NauwooApp> {
  final _commands = AppCommands();
  late final Prefs _prefs = widget.prefs ?? MemoryPrefs();
  late final AiSettings _aiSettings = widget.aiSettings ?? AiSettings(_prefs);
  final _toast = ToastController();
  int _shownErrors = 0;
  late final LocalModelManager _local =
      widget.localModels ?? LocalModelManager(settings: _aiSettings);
  late final LocalLlmClient _localClient = LocalLlmClient(
    _local,
    widget.localEngine ?? IsolateLocalEngine(createLocalBackend),
  );
  late final AiService _ai =
      widget.ai ??
      LlmAiService(
        _aiSettings,
        MockAiService(),
        client: LlmClient(_aiSettings, local: _localClient),
        pendingReason: () => _local.pendingReason,
      );
  AppLifecycleListener? _lifecycle;

  @override
  void initState() {
    super.initState();
    bindAppearance(_prefs);
    _aiSettings.addListener(_showModelError);
    // Phones and tablets give the model's memory back when the app leaves
    // the screen; the system would otherwise end it.
    if (Platform.isIOS || Platform.isAndroid) {
      _lifecycle = AppLifecycleListener(
        onHide: () => _localClient.releaseContext(),
      );
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final v = PlatformDispatcher.instance.views.firstOrNull;
      final tablet =
          v != null &&
          (Platform.isIOS || Platform.isAndroid) &&
          v.physicalSize.shortestSide / v.devicePixelRatio >= 600;
      _local.init(isTablet: tablet);
    });
  }

  @override
  void dispose() {
    _aiSettings.removeListener(_showModelError);
    _lifecycle?.dispose();
    _localClient.unloadModel();
    _toast.dispose();
    super.dispose();
  }

  /// Every failed model call is shown at once, wherever it happened, with
  /// who failed and why.
  void _showModelError() {
    final msg = _aiSettings.lastError;
    if (msg == null || _aiSettings.errorSerial == _shownErrors) return;
    _shownErrors = _aiSettings.errorSerial;
    _toast.show('AI request failed', msg);
  }

  @override
  Widget build(BuildContext context) => MultiProvider(
    providers: [
      ChangeNotifierProvider.value(value: _aiSettings),
      ChangeNotifierProvider.value(value: _local),
      ChangeNotifierProvider.value(value: _toast),
      ChangeNotifierProvider(
        create: (_) => AppState(
          store: widget.store ?? FileStore(),
          ai: _ai,
          sources: widget.sources,
          dictation: widget.dictation,
          synthesizer:
              widget.synthesizer ??
              KokoroPodcastSynthesizer(() => _local.kokoroPaths),
        )..init(),
      ),
    ],
    child: AppMenuBar(
      commands: _commands,
      // Density changes the theme; the text size changes every font.
      child: ValueListenableBuilder<bool>(
        valueListenable: compactDensity,
        builder: (context, compact, _) => ValueListenableBuilder<bool>(
          valueListenable: darkMode,
          builder: (context, dark, _) => MaterialApp(
            title: 'Nauwoo',
            debugShowCheckedModeBanner: false,
            theme: AppTheme.light(compact: compact),
            darkTheme: AppTheme.dark(compact: compact),
            themeMode: dark ? ThemeMode.dark : ThemeMode.light,
            builder: (context, child) => ValueListenableBuilder<double>(
              valueListenable: textScale,
              builder: (context, scale, _) {
                final mq = MediaQuery.of(context);
                return MediaQuery(
                  data: mq.copyWith(
                    textScaler: TextScaler.linear(
                      mq.textScaler.scale(1) * scale,
                    ),
                  ),
                  child: AppShortcuts(
                    commands: _commands,
                    child: PaperBackground(
                      child: ToastHost(
                        controller: _toast,
                        position: context.watch<AiSettings>().toastPosition,
                        child: Theme(
                          data: Theme.of(context).copyWith(
                            snackBarTheme: Theme.of(context).snackBarTheme
                                .copyWith(
                                  width: mq.size.width < 640
                                      ? null
                                      : ToastHost.widthFor(mq.size.width),
                                ),
                          ),
                          child: child!,
                        ),
                      ),
                    ),
                  ),
                );
              },
            ),
            home: HomeShell(
              commands: _commands,
              speech: widget.speech,
              prefs: _prefs,
            ),
          ),
        ),
      ),
    ),
  );
}
