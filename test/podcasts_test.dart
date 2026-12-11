import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/services/speech.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:nauwoo/ui/podcast_player.dart';
import 'package:nauwoo/ui/podcasts_page.dart';
import 'package:provider/provider.dart';

/// A voice the test controls: each line waits until the test finishes it.
class FakeSpeech implements SpeechService {
  final spoken = <(String speaker, String text)>[];
  int stops = 0;
  bool disposed = false;
  Completer<void>? _line;

  @override
  Future<void> speak(String text, {required String speaker}) {
    spoken.add((speaker, text));
    _line = Completer<void>();
    return _line!.future;
  }

  /// The current line has been said.
  void finishLine() {
    final c = _line;
    if (c != null && !c.isCompleted) c.complete();
  }

  @override
  Future<void> stop() async {
    stops++;
    finishLine();
  }

  @override
  void dispose() => disposed = true;
}

Future<AppState> _state(WidgetTester tester, {int decks = 1}) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
  );
  await tester.runAsync(() async {
    await s.init();
    for (var d = 1; d <= decks; d++) {
      final m = await s.addTextNote('Deck $d', '');
      await Future<void>.delayed(const Duration(milliseconds: 20));
      await s.addCard(m.id, 'Question $d?', 'Answer $d');
      await s.addCard(m.id, 'Another $d?', 'More $d');
    }
  });
  return s;
}

Future<Podcast> _podcast(
  WidgetTester tester,
  AppState s, [
  int deck = 0,
]) async =>
    (await tester.runAsync(() => s.generatePodcast(s.materials[deck].id)))!;

Future<void> _pumpPage(
  WidgetTester tester,
  AppState s, {
  FakeSpeech? speech,
  Size size = const Size(1200, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Scaffold(body: PodcastsPage(speech: speech)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _pumpPlayer(
  WidgetTester tester,
  AppState s,
  String id,
  FakeSpeech speech, {
  Size size = const Size(1200, 900),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Scaffold(
          body: PodcastPlayer(podcastId: id, speech: speech),
        ),
      ),
    ),
  );
  await tester.pump(); // autoplay starts after the first frame
  await tester.pump();
}

String _elapsed(WidgetTester tester) =>
    tester.widget<Text>(find.byKey(const ValueKey('podcast-elapsed'))).data!;

void main() {
  group('podcasts page', () {
    testWidgets('empty state invites you to make one', (tester) async {
      final s = await _state(tester);
      await _pumpPage(tester, s);
      expect(find.text('No podcasts yet'), findsOneWidget);
      expect(find.text('New podcast'), findsOneWidget);
    });

    testWidgets('lists podcasts with deck, age and length, newest first', (
      tester,
    ) async {
      final s = await _state(tester, decks: 2);
      // Decks are listed newest first, so the second made is "Deck 1".
      await _podcast(tester, s, 1);
      await _podcast(tester, s, 0);
      await _pumpPage(tester, s);
      expect(find.text('No podcasts yet'), findsNothing);
      // The first episode is selected, so its title is also in the card.
      expect(find.text('Deck 2 Breakdown'), findsNWidgets(2));
      expect(find.text('Deck 1 Breakdown'), findsOneWidget);
      expect(find.text('From Deck 1 · just now'), findsOneWidget);
      expect(
        tester.getTopLeft(find.text('Deck 2 Breakdown').first).dy,
        lessThan(tester.getTopLeft(find.text('Deck 1 Breakdown')).dy),
      );
      expect(find.text(clockOf(s.podcasts.first)), findsWidgets);
    });

    testWidgets('lays out the mockup: copy, selected card and hints', (
      tester,
    ) async {
      final s = await _state(tester, decks: 2);
      await _podcast(tester, s, 1);
      await _podcast(tester, s, 0);
      await _pumpPage(tester, s);
      expect(find.text('Another way into your ideas.'), findsOneWidget);
      expect(find.text('PODCASTS / ALL EPISODES'), findsOneWidget);
      expect(find.text('All episodes · 2'), findsOneWidget);
      expect(find.text('All decks'), findsOneWidget);
      expect(find.text('YOUR AUDIO STUDY LIBRARY'), findsOneWidget);
      expect(find.text('NAUWOO / AUDIO STUDY'), findsOneWidget);
      expect(find.text('JILL + JACK'), findsOneWidget);
      expect(find.text('SELECTED / READY TO LISTEN'), findsOneWidget);
      expect(find.text('Open deck & transcript ↗'), findsOneWidget);
      expect(find.text('2 EPISODES / 2 SOURCE DECKS'), findsOneWidget);
      expect(
        find.text('SPACE / PLAY OR PAUSE SELECTED EPISODE'),
        findsOneWidget,
      );
    });

    testWidgets('tapping a row selects it; the card follows', (tester) async {
      final s = await _state(tester, decks: 2);
      await _podcast(tester, s, 1);
      await _podcast(tester, s, 0);
      await _pumpPage(tester, s);
      String cardTitle() => tester
          .widget<Text>(
            find.descendant(
              of: find.byKey(const ValueKey('episode-card')),
              matching: find.textContaining('Breakdown'),
            ),
          )
          .data!;
      expect(cardTitle(), 'Deck 2 Breakdown');
      await tester.tap(find.text('Deck 1 Breakdown'));
      await tester.pumpAndSettle();
      expect(cardTitle(), 'Deck 1 Breakdown');
      expect(find.byType(PodcastPlayer), findsNothing, reason: 'select only');
    });

    testWidgets('search and the deck filter narrow the list', (tester) async {
      final s = await _state(tester, decks: 2);
      await _podcast(tester, s, 1);
      await _podcast(tester, s, 0);
      await _pumpPage(tester, s);
      await tester.enterText(find.byType(TextField), 'Deck 1');
      await tester.pumpAndSettle();
      expect(find.text('Deck 2 Breakdown'), findsNothing);
      expect(find.text('Deck 1 Breakdown'), findsWidgets);
      await tester.enterText(find.byType(TextField), 'zzz');
      await tester.pumpAndSettle();
      expect(find.textContaining('No episodes match'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '');
      await tester.tap(find.text('All decks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deck 2').last);
      await tester.pumpAndSettle();
      expect(find.text('Deck 1 Breakdown'), findsNothing);
      expect(find.text('Deck 2 Breakdown'), findsWidgets);
    });

    testWidgets('an offline episode says it was not made by AI', (
      tester,
    ) async {
      final s = await _state(tester);
      await _podcast(tester, s);
      await _pumpPage(tester, s);
      expect(find.text('NOT GENERATED BY AI'), findsOneWidget);
      expect(find.textContaining('AI-generated audio'), findsNothing);
      s.podcasts.first.offlineReason = null;
      s.notifyListeners();
      await tester.pumpAndSettle();
      expect(find.textContaining('AI-generated audio'), findsOneWidget);
    });

    testWidgets('narrow windows stack the card above the list', (tester) async {
      final s = await _state(tester);
      await _podcast(tester, s);
      await _pumpPage(tester, s, size: const Size(500, 900));
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.byKey(const ValueKey('episode-card'))).dy,
        lessThan(tester.getTopLeft(find.text('YOUR AUDIO STUDY LIBRARY')).dy),
      );
    });

    testWidgets('New podcast: pick a deck, generate, and it starts playing', (
      tester,
    ) async {
      final s = await _state(tester, decks: 2);
      final speech = FakeSpeech();
      await _pumpPage(tester, s, speech: speech);
      await tester.tap(find.text('New podcast'));
      await tester.pumpAndSettle();
      expect(find.text('Generate a podcast'), findsOneWidget);
      expect(
        tester
            .widget<FilledButton>(find.widgetWithText(FilledButton, 'Generate'))
            .onPressed,
        isNull,
      );

      await tester.tap(find.byKey(const ValueKey('podcast-deck')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Deck 2').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Generate'));
      await tester.pumpAndSettle();

      expect(s.podcasts.single.title, 'Deck 2 Breakdown');
      expect(
        find.text('AI Study Podcast'),
        findsOneWidget,
        reason: 'the player opened',
      );
      expect(speech.spoken.first.$1, 'Jill');
    });

    testWidgets('cancelling the dialog makes nothing', (tester) async {
      final s = await _state(tester);
      await _pumpPage(tester, s);
      await tester.tap(find.text('New podcast'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.podcasts, isEmpty);
    });

    testWidgets('with no decks it says to create one first', (tester) async {
      final s = await _state(tester, decks: 0);
      await _pumpPage(tester, s);
      await tester.tap(find.text('New podcast'));
      await tester.pumpAndSettle();
      expect(find.text('Create a deck first.'), findsOneWidget);
    });

    testWidgets('a deck with nothing in it is refused with a message', (
      tester,
    ) async {
      final s = await _state(tester, decks: 0);
      await tester.runAsync(() async {
        await s.addTextNote('Blank', '');
        await Future<void>.delayed(const Duration(milliseconds: 20));
      });
      await _pumpPage(tester, s);
      await tester.tap(find.text('New podcast'));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('podcast-deck')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Blank').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Generate'));
      await tester.pumpAndSettle();
      expect(
        find.text('Add notes or flashcards to this deck first.'),
        findsOneWidget,
      );
      expect(s.podcasts, isEmpty);
    });

    testWidgets(
      'row menu: delete removes it, copy puts the transcript on the clipboard',
      (tester) async {
        final s = await _state(tester);
        final p = await _podcast(tester, s);
        String? copied;
        tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
          SystemChannels.platform,
          (call) async {
            if (call.method == 'Clipboard.setData') {
              copied = (call.arguments as Map)['text'] as String;
            }
            return null;
          },
        );
        addTearDown(
          () => tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
            SystemChannels.platform,
            null,
          ),
        );
        await _pumpPage(tester, s);

        await tester.tap(find.byTooltip('Podcast options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Copy transcript'));
        await tester.pumpAndSettle();
        expect(copied, startsWith('Jill: '));
        expect(copied!.split('\n').length, p.lines.length);
        expect(
          find.text('Transcript copied to the clipboard.'),
          findsOneWidget,
        );

        await tester.tap(find.byTooltip('Podcast options'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('Delete'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.descendant(
            of: find.byType(AlertDialog),
            matching: find.text('Delete'),
          ),
        );
        await tester.pumpAndSettle();
        await tester.pumpAndSettle();
        expect(s.podcasts, isEmpty);
        expect(find.text('No podcasts yet'), findsOneWidget);
      },
    );

    testWidgets('row menu: Open deck shows the deck', (tester) async {
      final s = await _state(tester);
      await _podcast(tester, s);
      await _pumpPage(tester, s);
      await tester.tap(find.byTooltip('Podcast options'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Open deck'));
      await tester.pumpAndSettle();
      expect(find.byType(MaterialDetailScreen), findsOneWidget);
    });

    testWidgets('a podcast whose deck was deleted says so', (tester) async {
      final s = await _state(tester);
      await _podcast(tester, s);
      s.materials.clear();
      await _pumpPage(tester, s);
      expect(find.textContaining('deleted deck'), findsOneWidget);
      await tester.tap(find.byTooltip('Podcast options'));
      await tester.pumpAndSettle();
      expect(find.text('Open deck'), findsNothing);
    });
  });

  group('player', () {
    testWidgets(
      'shows the title, source, both hosts and starts playing the first line',
      (tester) async {
        final s = await _state(tester);
        final p = await _podcast(tester, s);
        final speech = FakeSpeech();
        await _pumpPlayer(tester, s, p.id, speech);
        expect(find.text('Deck 1 Breakdown'), findsOneWidget);
        expect(find.text('From Deck 1'), findsOneWidget);
        expect(find.text('TRANSCRIPT'), findsOneWidget);
        expect(find.text('Jill'), findsWidgets);
        expect(find.text('Jack'), findsWidgets);
        expect(speech.spoken.single, ('Jill', p.lines.first.text));
        expect(find.byTooltip('Pause'), findsOneWidget);
        expect(_elapsed(tester), '0:00');
      },
    );

    testWidgets('lines advance as each one finishes, alternating voices', (
      tester,
    ) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      speech.finishLine();
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.length, 2);
      expect(speech.spoken[1], ('Jack', p.lines[1].text));
      speech.finishLine();
      await tester.pump();
      await tester.pump();
      expect(speech.spoken[2].$1, 'Jill');
    });

    testWidgets('pause stops the voice; play carries on from the same line', (
      tester,
    ) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      speech.finishLine();
      await tester.pump();
      await tester.pump();
      await tester.tap(find.byTooltip('Pause'));
      await tester.pump();
      await tester.pump();
      expect(find.byTooltip('Play'), findsOneWidget);
      expect(speech.stops, greaterThan(0));
      final spokenBefore = speech.spoken.length;
      await tester.pump(const Duration(seconds: 2));
      expect(
        speech.spoken.length,
        spokenBefore,
        reason: 'nothing more is said while paused',
      );

      await tester.tap(find.byTooltip('Play'));
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.last, (
        'Jack',
        p.lines[1].text,
      ), reason: 'replays the line that was interrupted');
    });

    testWidgets('next and previous line jump and keep the play state', (
      tester,
    ) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      await tester.tap(find.byTooltip('Next line'));
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.last, ('Jack', p.lines[1].text));
      expect(find.byTooltip('Pause'), findsOneWidget, reason: 'still playing');
      await tester.tap(find.byTooltip('Previous line'));
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.last, ('Jill', p.lines[0].text));
      await tester.tap(find.byTooltip('Previous line'));
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.last, (
        'Jill',
        p.lines[0].text,
      ), reason: 'cannot go before the first line');
    });

    testWidgets('tapping a transcript line plays from there', (tester) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      await tester.tap(find.text(p.lines[3].text));
      await tester.pump();
      await tester.pump();
      expect(speech.spoken.last, (p.lines[3].speaker, p.lines[3].text));
    });

    testWidgets(
      'finishing the last line ends playback with a full progress bar',
      (tester) async {
        final s = await _state(tester);
        final p = await _podcast(tester, s);
        final speech = FakeSpeech();
        await _pumpPlayer(tester, s, p.id, speech);
        for (var i = 0; i < p.lines.length; i++) {
          speech.finishLine();
          await tester.pump();
          await tester.pump();
        }
        expect(find.byTooltip('Play'), findsOneWidget);
        expect(
          tester
              .widget<LinearProgressIndicator>(
                find.byKey(const ValueKey('podcast-progress')),
              )
              .value,
          1,
        );
        final lines = speech.spoken.length;
        await tester.tap(find.byTooltip('Play'));
        await tester.pump();
        await tester.pump();
        expect(speech.spoken.length, lines + 1);
        expect(speech.spoken.last, (
          'Jill',
          p.lines.first.text,
        ), reason: 'play after the end starts over');
      },
    );

    testWidgets('regenerate writes a fresh script and starts again', (
      tester,
    ) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      await tester.runAsync(
        () => s.addCard(s.materials.first.id, 'Brand new?', 'Yes!'),
      );
      await tester.tap(find.text('Regenerate'));
      await tester.pump();
      // The mock's zero delay is a fake-clock timer, so move the clock.
      await tester.pump(const Duration(milliseconds: 50));
      await tester.pump(const Duration(milliseconds: 50));
      expect(p.lines.any((l) => l.text.contains('Brand new?')), isTrue);
      expect(speech.spoken.last, ('Jill', p.lines.first.text));
    });

    testWidgets('closing stops the voice', (tester) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      await tester.pumpWidget(const SizedBox());
      expect(speech.stops, greaterThan(0));
    });

    testWidgets('a podcast deleted while open shows a message', (tester) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      final speech = FakeSpeech();
      await _pumpPlayer(tester, s, p.id, speech);
      await tester.runAsync(() => s.deletePodcast(p.id));
      await tester.pump();
      expect(find.text('This podcast no longer exists.'), findsOneWidget);
    });

    testWidgets('on a phone the player sits above the transcript', (
      tester,
    ) async {
      final s = await _state(tester);
      final p = await _podcast(tester, s);
      await _pumpPlayer(
        tester,
        s,
        p.id,
        FakeSpeech(),
        size: const Size(390, 844),
      );
      expect(tester.takeException(), isNull);
      expect(
        tester.getTopLeft(find.text('Deck 1 Breakdown')).dy,
        lessThan(tester.getTopLeft(find.text('TRANSCRIPT')).dy),
      );
    });
  });

  group('deck page podcast tab', () {
    testWidgets('generate podcast for this deck, then it is listed', (
      tester,
    ) async {
      final s = await _state(tester);
      tester.view.physicalSize = const Size(1200, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ChangeNotifierProvider.value(
          value: s,
          child: MaterialApp(
            home: MaterialDetailScreen(
              materialId: s.materials.first.id,
              initialTab: DeckTab.podcast,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('No podcasts for this deck yet'), findsOneWidget);
      await tester.runAsync(() => s.generatePodcast(s.materials.first.id));
      await tester.pump();
      expect(find.text('Deck 1 Breakdown'), findsOneWidget);
      expect(find.text('No podcasts for this deck yet'), findsNothing);
    });
  });
}

String clockOf(Podcast p) =>
    '${p.seconds ~/ 60}:${(p.seconds % 60).toString().padLeft(2, '0')}';
