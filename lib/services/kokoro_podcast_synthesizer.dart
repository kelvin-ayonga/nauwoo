import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:sherpa_onnx/sherpa_onnx.dart' as sherpa;

import '../ai/kokoro_bundle_installer.dart';
import '../domain/models.dart';

/// Where one line of the script sits in the synthesized audio.
class PodcastSegment {
  const PodcastSegment(this.lineIndex, this.startMs, this.endMs);
  final int lineIndex;
  final int startMs;
  final int endMs;

  @override
  String toString() => 'PodcastSegment($lineIndex, $startMs..$endMs)';
}

class GeneratedPodcastAudio {
  const GeneratedPodcastAudio({
    required this.wavFilePath,
    required this.totalDurationMs,
    required this.segments,
  });
  final String wavFilePath;
  final int totalDurationMs;
  final List<PodcastSegment> segments;
}

class SynthesisException implements Exception {
  SynthesisException(this.message);
  final String message;
  @override
  String toString() => message;
}

/// Turns a podcast script into one audio file with exact line timings.
abstract class PodcastAudioSynthesizer {
  /// Whether the voices are installed and a podcast can be synthesized now.
  bool get isAvailable;

  /// Writes a 16-bit mono WAV of [lines] to [outputPath]. [onProgress] gets
  /// 0..1 as lines are finished.
  Future<GeneratedPodcastAudio> synthesize(
    List<PodcastLine> lines, {
    required String outputPath,
    void Function(double progress)? onProgress,
  });
}

/// Silence between two speakers' turns, and between sentences in one turn.
const int turnPauseMs = 280;
const int sentencePauseMs = 110;

/// One sentence's audio from a voice: [sid] picks the speaker.
typedef SentenceVoice = Float32List Function(String sentence, int sid);

/// Speaker id for a host: Jill is the woman, anyone else the man.
int speakerIdFor(String speaker) =>
    speaker.trim().toLowerCase() == 'jill' ? jillSpeakerId : jackSpeakerId;

/// Splits [text] after sentence-ending . ! ? (and …) so each piece is short
/// enough for the voice to breathe naturally. Abbreviation-safe enough for
/// study text: it does not split inside a number like 2.7 or after a single
/// capital letter such as "e.g.".
List<String> splitSentences(String text) {
  final t = text.replaceAll(RegExp(r'\s+'), ' ').trim();
  if (t.isEmpty) return const [];
  final out = <String>[];
  final buf = StringBuffer();
  for (var i = 0; i < t.length; i++) {
    final c = t[i];
    buf.write(c);
    if (c == '.' || c == '!' || c == '?' || c == '…') {
      // Swallow closing quotes/brackets and repeated marks ("?!", "...").
      while (i + 1 < t.length && '.!?…"\')]”’'.contains(t[i + 1])) {
        buf.write(t[++i]);
      }
      final atEnd = i + 1 >= t.length;
      final next = atEnd ? ' ' : t[i + 1];
      if (!atEnd && next != ' ') continue; // 2.7, a.m.x
      final soFar = buf.toString();
      final lastWord = soFar.trimRight().split(' ').last;
      final isInitial = RegExp(r'^[A-Za-z]\.$').hasMatch(lastWord);
      final isAbbrev = const {
        'e.g.',
        'i.e.',
        'vs.',
        'etc.',
        'Mr.',
        'Mrs.',
        'Dr.',
        'St.',
      }.contains(lastWord);
      if (!atEnd && (isInitial || isAbbrev)) continue;
      final s = soFar.trim();
      if (s.isNotEmpty) out.add(s);
      buf.clear();
    }
  }
  final rest = buf.toString().trim();
  if (rest.isNotEmpty) out.add(rest);
  return out;
}

/// Text as the voice should receive it. The lexicon has no entry for dashes,
/// so an em dash (a quick pivot) becomes a comma pause; "…" becomes "...".
String forVoice(String s) => s
    .replaceAll(RegExp(r'\s*[—–]\s*'), ', ')
    .replaceAll('…', '...')
    .replaceAll(RegExp(r'\s+'), ' ')
    .trim();

/// Samples of silence for [ms] at [rate] Hz.
int silenceSamples(int ms, int rate) => (rate * ms / 1000).round();

/// Milliseconds of [samples] at [rate] Hz.
int samplesToMs(int samples, int rate) => (samples * 1000 / rate).round();

/// Voices every line with [voice], joins the sentences and turns with
/// silence, and records exactly where each line starts and ends.
({Int16List pcm, List<PodcastSegment> segments}) assemblePodcast(
  List<PodcastLine> lines,
  SentenceVoice voice,
  int sampleRate, {
  void Function(double progress)? onProgress,
}) {
  final chunks = <Int16List>[];
  final segments = <PodcastSegment>[];
  var total = 0; // samples so far

  void add(Int16List c) {
    chunks.add(c);
    total += c.length;
  }

  for (var i = 0; i < lines.length; i++) {
    final sentences = splitSentences(lines[i].text);
    if (sentences.isEmpty) continue;
    if (segments.isNotEmpty) {
      add(Int16List(silenceSamples(turnPauseMs, sampleRate)));
    }
    final startSamples = total;
    final sid = speakerIdFor(lines[i].speaker);
    for (var k = 0; k < sentences.length; k++) {
      if (k > 0) add(Int16List(silenceSamples(sentencePauseMs, sampleRate)));
      add(_toPcm16(voice(forVoice(sentences[k]), sid)));
    }
    segments.add(
      PodcastSegment(
        i,
        samplesToMs(startSamples, sampleRate),
        samplesToMs(total, sampleRate),
      ),
    );
    onProgress?.call((i + 1) / lines.length);
  }
  final pcm = Int16List(total);
  var at = 0;
  for (final c in chunks) {
    pcm.setRange(at, at + c.length, c);
    at += c.length;
  }
  return (pcm: pcm, segments: segments);
}

Int16List _toPcm16(Float32List f) {
  final out = Int16List(f.length);
  for (var i = 0; i < f.length; i++) {
    final v = (f[i] * 32767).round();
    out[i] = v > 32767 ? 32767 : (v < -32768 ? -32768 : v);
  }
  return out;
}

/// A RIFF/WAVE file: 16-bit PCM, mono, at [sampleRate].
Uint8List encodeWav16Mono(Int16List pcm, int sampleRate) {
  final dataLen = pcm.length * 2;
  final b = ByteData(44 + dataLen);
  void tag(int o, String s) {
    for (var i = 0; i < 4; i++) {
      b.setUint8(o + i, s.codeUnitAt(i));
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, 36 + dataLen, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little); // PCM chunk size
  b.setUint16(20, 1, Endian.little); // PCM
  b.setUint16(22, 1, Endian.little); // mono
  b.setUint32(24, sampleRate, Endian.little);
  b.setUint32(28, sampleRate * 2, Endian.little); // byte rate
  b.setUint16(32, 2, Endian.little); // block align
  b.setUint16(34, 16, Endian.little); // bits per sample
  tag(36, 'data');
  b.setUint32(40, dataLen, Endian.little);
  for (var i = 0; i < pcm.length; i++) {
    b.setInt16(44 + i * 2, pcm[i], Endian.little);
  }
  return b.buffer.asUint8List();
}

/// Synthesizes with Kokoro-82M through sherpa-onnx, offline, in a
/// background isolate.
class KokoroPodcastSynthesizer implements PodcastAudioSynthesizer {
  KokoroPodcastSynthesizer(this._paths, {this.speed = 1.0});

  /// The installed voice pack; null while it is not installed.
  final KokoroModelPaths? Function() _paths;
  final double speed;

  @override
  bool get isAvailable => _paths() != null;

  @override
  Future<GeneratedPodcastAudio> synthesize(
    List<PodcastLine> lines, {
    required String outputPath,
    void Function(double progress)? onProgress,
  }) async {
    final paths = _paths();
    if (paths == null) {
      throw SynthesisException('The natural voices are not installed.');
    }
    final job = _Job(
      model: paths.model,
      voices: paths.voices,
      tokens: paths.tokens,
      lexicon: paths.lexicon,
      speed: speed,
      outputPath: outputPath,
      speakers: [for (final l in lines) l.speaker],
      texts: [for (final l in lines) l.text],
    );
    try {
      final r = await Isolate.run(() => _synthesizeInIsolate(job));
      return GeneratedPodcastAudio(
        wavFilePath: outputPath,
        totalDurationMs: r.$1,
        segments: [for (final s in r.$2) PodcastSegment(s[0], s[1], s[2])],
      );
    } on RemoteError catch (e) {
      throw SynthesisException('The voices could not be made. ($e)');
    }
  }
}

class _Job {
  _Job({
    required this.model,
    required this.voices,
    required this.tokens,
    required this.lexicon,
    required this.speed,
    required this.outputPath,
    required this.speakers,
    required this.texts,
  });
  final String model, voices, tokens, lexicon, outputPath;
  final double speed;
  final List<String> speakers, texts;
}

(int, List<List<int>>) _synthesizeInIsolate(_Job j) {
  // Each isolate has its own native bindings.
  sherpa.initBindings();
  final tts = sherpa.OfflineTts(
    sherpa.OfflineTtsConfig(
      model: sherpa.OfflineTtsModelConfig(
        kokoro: sherpa.OfflineTtsKokoroModelConfig(
          model: j.model,
          voices: j.voices,
          tokens: j.tokens,
          lexicon: j.lexicon,
        ),
        numThreads: 2,
      ),
      maxNumSentences: 1,
    ),
  );
  try {
    if (tts.numSpeakers <= jackSpeakerId) {
      throw SynthesisException(
        'This voice pack has ${tts.numSpeakers} voices; Nauwoo needs at least '
        '${jackSpeakerId + 1}.',
      );
    }
    final rate = tts.sampleRate;
    final lines = [
      for (var i = 0; i < j.texts.length; i++)
        PodcastLine(j.speakers[i], j.texts[i]),
    ];
    final r = assemblePodcast(lines, (sentence, sid) {
      final a = tts.generate(text: sentence, sid: sid, speed: j.speed);
      if (a.samples.isEmpty) {
        throw SynthesisException('The voice made no sound for: "$sentence"');
      }
      return a.samples;
    }, rate);
    File(j.outputPath)
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(encodeWav16Mono(r.pcm, rate));
    return (
      samplesToMs(r.pcm.length, rate),
      [
        for (final s in r.segments) [s.lineIndex, s.startMs, s.endMs],
      ],
    );
  } finally {
    tts.free();
  }
}

/// No voices: used where natural voices are off, and as a base for tests.
class UnavailableSynthesizer implements PodcastAudioSynthesizer {
  const UnavailableSynthesizer();
  @override
  bool get isAvailable => false;
  @override
  Future<GeneratedPodcastAudio> synthesize(
    List<PodcastLine> lines, {
    required String outputPath,
    void Function(double progress)? onProgress,
  }) => throw SynthesisException('The natural voices are not installed.');
}
