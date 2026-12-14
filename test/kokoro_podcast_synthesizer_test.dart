import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/kokoro_bundle_installer.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/services/kokoro_podcast_synthesizer.dart';

const _rate = 24000;

/// A voice that says each sentence as [perSentence] samples of 0.5.
SentenceVoice _voice(int perSentence, [List<(String, int)>? log]) =>
    (sentence, sid) {
      log?.add((sentence, sid));
      return Float32List.fromList(List.filled(perSentence, 0.5));
    };

void main() {
  group('sentence splitting', () {
    test('splits after . ! ? and keeps the punctuation', () {
      expect(splitSentences('Hello there. Is it? Yes! Good.'), [
        'Hello there.',
        'Is it?',
        'Yes!',
        'Good.',
      ]);
    });

    test('keeps numbers, initials and abbreviations together', () {
      expect(splitSentences('It shows up in 2.7 seconds. Done.'), [
        'It shows up in 2.7 seconds.',
        'Done.',
      ]);
      expect(splitSentences('Ask Dr. Lee, e.g. now. Okay.'), [
        'Ask Dr. Lee, e.g. now.',
        'Okay.',
      ]);
    });

    test(
      'a pause mark stays inside the sentence; text without an end is kept',
      () {
        expect(splitSentences('Hmm... let me think. Right'), [
          'Hmm...',
          'let me think.',
          'Right',
        ]);
        expect(splitSentences('  '), isEmpty);
        expect(splitSentences('One line only'), ['One line only']);
      },
    );

    test('voice text turns dashes into comma pauses', () {
      expect(forVoice('Right — exactly…'), 'Right, exactly...');
    });
  });

  group('timing math', () {
    test(
      'turn pause is 280 ms and sentence pause 110 ms of zeros at 24 kHz',
      () {
        expect(turnPauseMs, 280);
        expect(sentencePauseMs, 110);
        expect(silenceSamples(280, _rate), 6720);
        expect(silenceSamples(110, _rate), 2640);
        expect(samplesToMs(24000, _rate), 1000);
      },
    );

    test('lines and sentences are joined with silence; timings are exact', () {
      // Each sentence is exactly 1 second.
      final lines = [
        const PodcastLine('Jill', 'One. Two.'), // 2 sentences
        const PodcastLine('Jack', 'Three.'),
      ];
      final r = assemblePodcast(lines, _voice(_rate), _rate);
      // 1s + 110ms + 1s | 280ms | 1s
      final expected = _rate + 2640 + _rate + 6720 + _rate;
      expect(r.pcm.length, expected);
      expect(r.segments[0].lineIndex, 0);
      expect(r.segments[0].startMs, 0);
      expect(r.segments[0].endMs, 2110);
      expect(r.segments[1].startMs, 2110 + 280);
      expect(r.segments[1].endMs, 2110 + 280 + 1000);
      // The silence really is zeros, the speech is not.
      expect(r.pcm[_rate + 10], 0);
      expect(r.pcm[0], isNot(0));
      expect(r.pcm[2110 * _rate ~/ 1000 + 5], 0);
    });

    test('the second line starts exactly after the pause', () {
      final r = assemblePodcast(
        [const PodcastLine('Jill', 'A.'), const PodcastLine('Jack', 'B.')],
        _voice(_rate ~/ 2),
        _rate,
      );
      expect(r.segments[0].endMs, 500);
      expect(r.segments[1].startMs, 780);
      expect(r.segments[1].endMs, 1280);
    });

    test(
      'Jill and Jack get their own speaker ids, and every sentence is voiced',
      () {
        final log = <(String, int)>[];
        assemblePodcast(
          [
            const PodcastLine('Jill', 'Hi. There.'),
            const PodcastLine('Jack', 'Hello — friend.'),
          ],
          _voice(10, log),
          _rate,
        );
        expect(log, [
          ('Hi.', jillSpeakerId),
          ('There.', jillSpeakerId),
          ('Hello, friend.', jackSpeakerId),
        ]);
        expect(jillSpeakerId, isNot(jackSpeakerId));
      },
    );

    test('empty lines are skipped but keep their original index', () {
      final r = assemblePodcast(
        [
          const PodcastLine('Jill', 'A.'),
          const PodcastLine('Jack', '   '),
          const PodcastLine('Jill', 'B.'),
        ],
        _voice(100),
        _rate,
      );
      expect(r.segments.map((s) => s.lineIndex), [0, 2]);
    });

    test('progress reports 0..1', () {
      final p = <double>[];
      assemblePodcast(
        [const PodcastLine('Jill', 'A.'), const PodcastLine('Jack', 'B.')],
        _voice(10),
        _rate,
        onProgress: p.add,
      );
      expect(p, [0.5, 1.0]);
    });
  });

  group('WAV encoding', () {
    test('a 16-bit mono RIFF/WAVE header and little-endian samples', () {
      final pcm = Int16List.fromList([0, 1, -1, 32767, -32768]);
      final w = encodeWav16Mono(pcm, _rate);
      final d = ByteData.sublistView(w);
      String tag(int o) => String.fromCharCodes(w.sublist(o, o + 4));
      expect(tag(0), 'RIFF');
      expect(tag(8), 'WAVE');
      expect(tag(12), 'fmt ');
      expect(tag(36), 'data');
      expect(d.getUint32(4, Endian.little), w.length - 8);
      expect(d.getUint32(16, Endian.little), 16);
      expect(d.getUint16(20, Endian.little), 1); // PCM
      expect(d.getUint16(22, Endian.little), 1); // mono
      expect(d.getUint32(24, Endian.little), _rate);
      expect(d.getUint32(28, Endian.little), _rate * 2);
      expect(d.getUint16(32, Endian.little), 2);
      expect(d.getUint16(34, Endian.little), 16);
      expect(d.getUint32(40, Endian.little), pcm.length * 2);
      expect(w.length, 44 + pcm.length * 2);
      expect(d.getInt16(44 + 3 * 2, Endian.little), 32767);
      expect(d.getInt16(44 + 4 * 2, Endian.little), -32768);
    });

    test('float samples are clamped into 16 bits', () {
      final r = assemblePodcast(
        [const PodcastLine('Jill', 'A.')],
        (s, sid) => Float32List.fromList([2.0, -2.0, 0.0]),
        _rate,
      );
      expect(r.pcm, [32767, -32768, 0]);
    });
  });

  test('without voices the Kokoro synthesizer says so', () {
    final s = KokoroPodcastSynthesizer(() => null);
    expect(s.isAvailable, isFalse);
    expect(
      s.synthesize(const [], outputPath: '/tmp/x.wav'),
      throwsA(isA<SynthesisException>()),
    );
  });
}
