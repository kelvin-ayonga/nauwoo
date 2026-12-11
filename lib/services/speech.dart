import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

/// Reads text aloud, one line at a time.
abstract class SpeechService {
  /// Speaks [text] in the voice for [speaker] and completes when it has been
  /// spoken, or sooner if [stop] is called.
  Future<void> speak(String text, {required String speaker});

  /// Cuts off whatever is being spoken.
  Future<void> stop();

  void dispose();
}

/// How long [words] words take to say at normal speed.
Duration spokenDuration(String text, {double wordsPerSecond = 2.6}) {
  final words = text.trim().isEmpty
      ? 0
      : text.trim().split(RegExp(r'\s+')).length;
  return Duration(milliseconds: (words / wordsPerSecond * 1000).round());
}

/// No sound: waits as long as the line would take to say. Used when the
/// device has no voice, and in tests (with [speedUp]).
class SilentSpeech implements SpeechService {
  SilentSpeech({this.speedUp = 1});

  /// Plays this many times faster than real time.
  final double speedUp;
  Completer<void>? _current;
  Timer? _timer;

  @override
  Future<void> speak(String text, {required String speaker}) {
    final old = _current;
    if (old != null && !old.isCompleted) old.complete();
    final c = _current = Completer<void>();
    _timer?.cancel();
    _timer = Timer(
      Duration(
        microseconds: (spokenDuration(text).inMicroseconds / speedUp).round(),
      ),
      () {
        if (!c.isCompleted) c.complete();
      },
    );
    return c.future;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    final c = _current;
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  void dispose() => _timer?.cancel();
}

/// The device's own text-to-speech engine, with a different pitch per host.
/// Falls back to silence if the engine is missing or fails.
class DeviceSpeech implements SpeechService {
  DeviceSpeech() : _fallback = SilentSpeech();

  final SilentSpeech _fallback;
  FlutterTts? _tts;
  bool _failed = false;

  Future<FlutterTts?> _engine() async {
    if (_failed) return null;
    if (_tts != null) return _tts;
    try {
      final tts = FlutterTts();
      await tts.awaitSpeakCompletion(true);
      await tts.setSpeechRate(0.5);
      _tts = tts;
    } catch (e) {
      debugPrint('Speech unavailable, playing silently: $e');
      _failed = true;
    }
    return _tts;
  }

  @override
  Future<void> speak(String text, {required String speaker}) async {
    final tts = await _engine();
    if (tts == null) return _fallback.speak(text, speaker: speaker);
    try {
      await tts.setPitch(speaker == 'Jill' ? 1.2 : 0.85);
      await tts.speak(text);
    } catch (e) {
      debugPrint('Speech failed, playing silently: $e');
      _failed = true;
      await _fallback.speak(text, speaker: speaker);
    }
  }

  @override
  Future<void> stop() async {
    await _fallback.stop();
    try {
      await _tts?.stop();
    } catch (_) {}
  }

  @override
  void dispose() {
    _fallback.dispose();
    _tts?.stop();
  }
}
