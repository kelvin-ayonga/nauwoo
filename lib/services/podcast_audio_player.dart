import 'dart:async';

import 'package:just_audio/just_audio.dart';

import '../domain/models.dart';

/// Plays a podcast's synthesized WAV. A thin seam over `just_audio` so tests
/// and screens never need the real audio engine.
abstract class PodcastAudioPlayer {
  /// Opens the WAV at [path]; returns its length.
  Future<Duration?> load(String path);

  /// Starts or resumes. Returns at once; playback is reported through
  /// [positionStream] and [completedStream].
  void play();
  Future<void> pause();
  Future<void> seek(Duration position);

  Stream<Duration> get positionStream;

  /// Emits once each time playback reaches the end.
  Stream<void> get completedStream;
  Future<void> dispose();
}

/// The index of the line playing at [positionMs]: the last line that has
/// started by then, found by binary search over the lines' startMs. Before the
/// first line it is 0; lines without timings are not searched (returns -1 if
/// the first line has none).
int lineAtPosition(List<PodcastLine> lines, int positionMs) {
  if (lines.isEmpty || lines.first.startMs == null) return -1;
  var lo = 0, hi = lines.length - 1, best = 0;
  while (lo <= hi) {
    final mid = (lo + hi) >> 1;
    final start = lines[mid].startMs ?? 1 << 62;
    if (start <= positionMs) {
      best = mid;
      lo = mid + 1;
    } else {
      hi = mid - 1;
    }
  }
  return best;
}

/// [PodcastAudioPlayer] on `just_audio`. Never autoplays: nothing sounds
/// until [play] is called.
class JustAudioPodcastPlayer implements PodcastAudioPlayer {
  final AudioPlayer _p = AudioPlayer();

  @override
  Future<Duration?> load(String path) => _p.setFilePath(path);

  @override
  void play() => unawaited(_p.play());

  @override
  Future<void> pause() => _p.pause();

  @override
  Future<void> seek(Duration position) => _p.seek(position);

  @override
  Stream<Duration> get positionStream => _p.createPositionStream(
    minPeriod: const Duration(milliseconds: 100),
    maxPeriod: const Duration(milliseconds: 100),
  );

  @override
  Stream<void> get completedStream => _p.processingStateStream
      .where((s) => s == ProcessingState.completed)
      .map((_) {});

  @override
  Future<void> dispose() => _p.dispose();
}
