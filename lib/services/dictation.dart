import 'package:speech_to_text/speech_to_text.dart';

/// Turns what you say into text, live. Used for voice memos.
abstract class Dictation {
  /// Starts listening. [onText] gets the whole transcript so far each time it
  /// changes. Returns a reason when listening could not start, else null.
  Future<String?> start(void Function(String text) onText);

  Future<void> stop();
}

/// The device's own speech recognition (microphone permission needed).
class DeviceDictation implements Dictation {
  final SpeechToText _speech = SpeechToText();
  String _done = '';
  String _partial = '';
  bool _wanted = false;
  void Function(String)? _onText;

  String get _all => [_done, _partial].where((s) => s.isNotEmpty).join(' ');

  @override
  Future<String?> start(void Function(String text) onText) async {
    _onText = onText;
    _done = '';
    _partial = '';
    final ok = await _speech.initialize(
      onStatus: (status) {
        // The recogniser stops by itself after a pause; carry on while the
        // person has not pressed stop.
        if (status == 'done' && _wanted) _listen();
      },
      onError: (_) {},
    );
    if (!ok) {
      return 'Speech recognition is not available. Allow microphone and '
          'speech access for Nauwoo in System Settings, then try again.';
    }
    _wanted = true;
    await _listen();
    return null;
  }

  Future<void> _listen() async {
    if (_speech.isListening) return;
    await _speech.listen(
      onResult: (r) {
        if (r.finalResult) {
          _done = [
            _done,
            r.recognizedWords,
          ].where((s) => s.isNotEmpty).join(' ');
          _partial = '';
        } else {
          _partial = r.recognizedWords;
        }
        _onText?.call(_all);
      },
      listenOptions: SpeechListenOptions(
        partialResults: true,
        listenFor: const Duration(minutes: 10),
        pauseFor: const Duration(seconds: 8),
      ),
    );
  }

  @override
  Future<void> stop() async {
    _wanted = false;
    await _speech.stop();
    if (_partial.isNotEmpty) {
      _done = _all;
      _partial = '';
      _onText?.call(_done);
    }
  }
}
