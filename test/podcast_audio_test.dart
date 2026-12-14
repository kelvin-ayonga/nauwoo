import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/data/woo.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/services/kokoro_podcast_synthesizer.dart';
import 'package:nauwoo/services/podcast_audio_player.dart';
import 'package:nauwoo/services/speech.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/podcast_player.dart';
import 'package:provider/provider.dart';

/// Makes a real WAV with a known timing for every line, no native code.
class FakeSynth implements PodcastAudioSynthesizer {
  FakeSynth({this.available = true, this.fail = false});
  bool available;
  bool fail;
  int calls = 0;
  Completer<void>? gate;
  @override
  bool get isAvailable => available;
  @override
  Future<GeneratedPodcastAudio> synthesize(
    List<PodcastLine> lines, {
    required String outputPath,
    void Function(double progress)? onProgress,
  }) async {
    calls++;
    if (gate != null) await gate!.future;
    if (fail) throw SynthesisException('no voices today');
    final r = assemblePodcast(
      lines,
      (s, sid) => Float32List.fromList(List.filled(24000, 0.1)),
      24000,
    );
    File(outputPath).writeAsBytesSync(encodeWav16Mono(r.pcm, 24000));
    return GeneratedPodcastAudio(
      wavFilePath: outputPath,
      totalDurationMs: samplesToMs(r.pcm.length, 24000),
      segments: r.segments,
    );
  }
}

class FakeAudio implements PodcastAudioPlayer {
  final pos = StreamController<Duration>.broadcast();
  final done = StreamController<void>.broadcast();
  String? loaded;
  int plays = 0, pauses = 0;
  final seeks = <Duration>[];
  bool disposed = false;
  @override
  Future<Duration?> load(String path) async {
    loaded = path;
    return const Duration(seconds: 9);
  }

  @override
  void play() => plays++;
  @override
  Future<void> pause() async => pauses++;
  @override
  Future<void> seek(Duration p) async => seeks.add(p);
  @override
  Stream<Duration> get positionStream => pos.stream;
  @override
  Stream<void> get completedStream => done.stream;
  @override
  Future<void> dispose() async => disposed = true;
}

class FakeSpeech implements SpeechService {
  final spoken = <String>[];
  @override
  Future<void> speak(String text, {required String speaker}) {
    spoken.add(text);
    return Completer<void>().future;
  }

  @override
  Future<void> stop() async {}
  @override
  void dispose() {}
}

/// A store whose media files are real, so audio can be found on disk.
class DiskMediaStore extends MemoryStore {
  DiskMediaStore(this.dir);
  final Directory dir;
  int _n = 0;
  @override
  Future<String> saveMedia(String sourcePath) async {
    final name = 'podcast_${_n++}.wav';
    File(sourcePath).copySync('${dir.path}/$name');
    return name;
  }

  @override
  Future<Uint8List?> readMedia(String name) async {
    final f = File('${dir.path}/$name');
    return f.existsSync() ? f.readAsBytes() : null;
  }

  @override
  Future<String> saveMediaBytes(Uint8List bytes, String extension) async {
    final name = 'in_${_n++}$extension';
    File('${dir.path}/$name').writeAsBytesSync(bytes);
    return name;
  }

  @override
  String mediaPath(String name) => '${dir.path}/$name';
  @override
  Future<void> deleteMedia(String name) async {
    final f = File('${dir.path}/$name');
    if (f.existsSync()) f.deleteSync();
  }
}

Future<(AppState, Directory)> _state(FakeSynth synth) async {
  final dir = await Directory.systemTemp.createTemp('podaudio');
  final s = AppState(
    store: DiskMediaStore(dir),
    ai: MockAiService(delay: Duration.zero),
    synthesizer: synth,
  );
  await s.init();
  final m = await s.addTextNote('Deck', '');
  await s.addCard(m.id, 'Q?', 'A');
  return (s, dir);
}

Future<void> _settle(AppState s, String id) async {
  for (var i = 0; i < 200 && s.isSynthesizing(id); i++) {
    await Future<void>.delayed(const Duration(milliseconds: 10));
  }
}

void main() {
  group('lineAtPosition (binary search)', () {
    final lines = [
      const PodcastLine('Jill', 'a', startMs: 0, endMs: 1000),
      const PodcastLine('Jack', 'b', startMs: 1280, endMs: 2000),
      const PodcastLine('Jill', 'c', startMs: 2280, endMs: 4000),
      const PodcastLine('Jack', 'd', startMs: 4280, endMs: 5000),
    ];
    test('finds the line playing, including gaps and the ends', () {
      expect(lineAtPosition(lines, 0), 0);
      expect(lineAtPosition(lines, 999), 0);
      expect(lineAtPosition(lines, 1100), 0); // in the pause: still line 0
      expect(lineAtPosition(lines, 1280), 1);
      expect(lineAtPosition(lines, 3000), 2);
      expect(lineAtPosition(lines, 99999), 3);
    });
    test('no timings or no lines gives -1', () {
      expect(lineAtPosition(const [], 5), -1);
      expect(lineAtPosition([const PodcastLine('Jill', 'a')], 5), -1);
    });
  });

  group('AppState synthesis workflow', () {
    test('script is saved first, voices attach after, with timings', () async {
      final synth = FakeSynth()..gate = Completer<void>();
      final (s, dir) = await _state(synth);
      final p = (await s.generatePodcast(s.materials.first.id))!;
      // Text is there at once; audio is still being made.
      expect(p.lines, isNotEmpty);
      expect(p.audioFileName, isNull);
      expect(s.isSynthesizing(p.id), isTrue);
      synth.gate!.complete();
      await _settle(s, p.id);
      expect(p.audioFileName, isNotNull);
      expect(s.podcastAudioPath(p), isNotNull);
      expect(
        p.lines.every((l) => l.startMs != null && l.endMs != null),
        isTrue,
      );
      expect(p.lines.first.startMs, 0);
      expect(p.lines[1].startMs, p.lines[0].endMs! + 280);
      expect(s.synthesisErrors, isEmpty);
      await dir.delete(recursive: true);
    });

    test(
      'no voices installed: text only, then Regenerate audio works',
      () async {
        final synth = FakeSynth(available: false);
        final (s, dir) = await _state(synth);
        final p = (await s.generatePodcast(s.materials.first.id))!;
        await _settle(s, p.id);
        expect(synth.calls, 0);
        expect(p.audioFileName, isNull);
        synth.available = true;
        await s.synthesizePodcastAudio(p.id);
        expect(p.audioFileName, isNotNull);
        await dir.delete(recursive: true);
      },
    );

    test('a failure keeps the script and reports quietly', () async {
      final (s, dir) = await _state(FakeSynth(fail: true));
      final p = (await s.generatePodcast(s.materials.first.id))!;
      await _settle(s, p.id);
      expect(p.lines, isNotEmpty);
      expect(p.audioFileName, isNull);
      expect(s.synthesisErrors[p.id], 'no voices today');
      await dir.delete(recursive: true);
    });

    test(
      'regenerating the script drops the old audio; delete removes it',
      () async {
        final (s, dir) = await _state(FakeSynth());
        final p = (await s.generatePodcast(s.materials.first.id))!;
        await _settle(s, p.id);
        final first = p.audioFileName!;
        expect(File('${dir.path}/$first').existsSync(), isTrue);
        await s.regeneratePodcast(p.id);
        await _settle(s, p.id);
        expect(File('${dir.path}/$first').existsSync(), isFalse);
        final second = p.audioFileName!;
        await s.deletePodcast(p.id);
        expect(File('${dir.path}/$second').existsSync(), isFalse);
        await dir.delete(recursive: true);
      },
    );

    test('startMs/endMs and audioFileName survive save and load', () async {
      final (s, dir) = await _state(FakeSynth());
      final p = (await s.generatePodcast(s.materials.first.id))!;
      await _settle(s, p.id);
      final again = Podcast.fromJson(p.toJson());
      expect(again.audioFileName, p.audioFileName);
      expect(again.lines.last.endMs, p.lines.last.endMs);
      // Old data without timings still loads.
      final old = Podcast.fromJson({
        'id': 'x',
        'materialId': 'm',
        'title': 't',
        'lines': [
          {'speaker': 'Jill', 'text': 'hi'},
        ],
        'createdAt': DateTime(2026).millisecondsSinceEpoch,
      });
      expect(old.audioFileName, isNull);
      expect(old.lines.single.startMs, isNull);
      await dir.delete(recursive: true);
    });
  });

  group('.woo carries the audio', () {
    test('WAV and timings round trip into a fresh install', () async {
      final (a, dirA) = await _state(FakeSynth());
      final p = (await a.generatePodcast(a.materials.first.id))!;
      await _settle(a, p.id);
      final wav = File(a.podcastAudioPath(p)!).readAsBytesSync();
      final bytes = await a.exportWoo(a.materials.first.id);

      final dirB = await Directory.systemTemp.createTemp('podaudioB');
      final b = AppState(
        store: DiskMediaStore(dirB),
        ai: MockAiService(delay: Duration.zero),
      );
      await b.init();
      final d = decodeWoo(bytes);
      expect(d.warnings.where((w) => w.contains('podcast')), isEmpty);
      expect(d.podcasts.single.audio, wav);
      final m = await b.importWoo(d);
      final q = b.podcastsFor(m.id).single;
      expect(q.audioFileName, isNotNull);
      expect(File(b.podcastAudioPath(q)!).readAsBytesSync(), wav);
      expect(q.lines.map((l) => l.startMs), p.lines.map((l) => l.startMs));
      expect(q.lines.map((l) => l.endMs), p.lines.map((l) => l.endMs));
      await dirA.delete(recursive: true);
      await dirB.delete(recursive: true);
    });

    test('a text-only podcast exports with no audio entry', () async {
      final (a, dir) = await _state(FakeSynth(available: false));
      final p = (await a.generatePodcast(a.materials.first.id))!;
      final d = decodeWoo(await a.exportWoo(a.materials.first.id));
      expect(d.podcasts.single.audio, isNull);
      expect(d.podcasts.single.lines.first.startMs, isNull);
      expect(p.audioFileName, isNull);
      await dir.delete(recursive: true);
    });
  });

  group('player', () {
    Future<void> pump(
      WidgetTester tester,
      AppState s,
      String id,
      FakeAudio audio,
      FakeSpeech speech,
    ) async {
      tester.view.physicalSize = const Size(1200, 900);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: Scaffold(
              body: PodcastPlayer(
                podcastId: id,
                speech: speech,
                audioPlayer: () => audio,
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
    }

    testWidgets('audio: never autoplays; play, highlight, tap-to-seek', (
      tester,
    ) async {
      final (s, dir) = (await tester.runAsync(() => _state(FakeSynth())))!;
      final p = (await tester.runAsync(
        () => s.generatePodcast(s.materials.first.id),
      ))!;
      await tester.runAsync(() => _settle(s, p.id));
      final audio = FakeAudio();
      final speech = FakeSpeech();
      await pump(tester, s, p.id, audio, speech);
      expect(audio.plays, 0);
      expect(speech.spoken, isEmpty);

      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump();
      expect(audio.loaded, s.podcastAudioPath(p));
      expect(audio.plays, 1);
      expect(speech.spoken, isEmpty); // device voice stays silent

      // Position inside the second line moves the highlight there.
      audio.pos.add(Duration(milliseconds: p.lines[1].startMs! + 50));
      await tester.pump();
      await tester.pump();
      final highlighted = tester
          .widgetList<Container>(find.byType(Container))
          .where(
            (c) =>
                c.decoration is BoxDecoration &&
                (c.decoration as BoxDecoration).color ==
                    Theme.of(tester.element(find.byType(PodcastPlayer)))
                        .colorScheme
                        .secondaryContainer,
          );
      expect(highlighted, isNotEmpty);

      // Tapping a line seeks to its start.
      await tester.tap(find.text(p.lines.last.text).first);
      await tester.pump();
      expect(audio.seeks.last.inMilliseconds, p.lines.last.startMs);

      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      expect(audio.pauses, 1);
      await tester.pumpWidget(const SizedBox());
      expect(audio.disposed, isTrue);
      await tester.runAsync(() => dir.delete(recursive: true));
    });

    testWidgets(
      'no audio: falls back to the device voice and offers a banner',
      (tester) async {
        final (s, dir) = (await tester.runAsync(
          () => _state(FakeSynth(available: false)),
        ))!;
        final p = (await tester.runAsync(
          () => s.generatePodcast(s.materials.first.id),
        ))!;
        final audio = FakeAudio();
        final speech = FakeSpeech();
        await pump(tester, s, p.id, audio, speech);
        expect(audio.loaded, isNull);
        expect(speech.spoken, isNotEmpty);
        await tester.pumpWidget(const SizedBox());
        await tester.runAsync(() => dir.delete(recursive: true));
      },
    );
  });
}
