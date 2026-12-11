import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/ai_service.dart';
import 'package:nauwoo/data/store.dart';
import 'package:nauwoo/domain/models.dart';
import 'package:nauwoo/state/app_state.dart';
import 'package:nauwoo/ui/material_detail_screen.dart';
import 'package:provider/provider.dart';

DateTime _clock = DateTime(2026, 5, 10, 12);

Future<(AppState, String)> _state(WidgetTester tester) async {
  final s = AppState(
    store: MemoryStore(),
    ai: MockAiService(delay: Duration.zero),
    clock: () => _clock,
  );
  final id = (await tester.runAsync(() async {
    await s.init();
    final m = await s.addTextNote('Plants', '');
    await Future<void>.delayed(const Duration(milliseconds: 30));
    await s.addCard(m.id, 'What absorbs light?', 'Chlorophyll');
    await s.addCard(m.id, 'What is released?', 'Oxygen');
    await s.addFolder('Biology');
    await s.updateNotes(m.id, '## Basics\n- Light matters');
    return m.id;
  }))!;
  return (s, id);
}

Future<void> _pump(
  WidgetTester tester,
  AppState s,
  String id, {
  Size size = const Size(1200, 1600),
}) async {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ChangeNotifierProvider.value(
      value: s,
      child: MaterialApp(
        home: Scaffold(body: MaterialDetailScreen(materialId: id)),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Future<void> _menu(WidgetTester tester, String item) async {
  await tester.tap(find.byTooltip('Deck options'));
  await tester.pumpAndSettle();
  await tester.tap(find.text(item));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'study settings survive a save and load, and old data gets defaults',
    () {
      final m = StudyMaterial(
        id: 'a',
        title: 'T',
        kind: MaterialKind.textNote,
        createdAt: DateTime(2026),
        settings: StudySettings(
          target: ScheduleTarget.exam,
          mode: StudyMode.all,
          desiredRetention: 0.85,
          learningMinutes: 3,
          maxIntervalDays: 90,
        ),
      );
      final back = StudyMaterial.fromJson(m.toJson()).settings;
      expect(back.target, ScheduleTarget.exam);
      expect(back.mode, StudyMode.all);
      expect(back.desiredRetention, 0.85);
      expect(back.learningMinutes, 3);
      expect(back.maxIntervalDays, 90);
      final old = m.toJson()..remove('settings');
      expect(StudyMaterial.fromJson(old).settings.maxIntervalDays, 365);
    },
  );

  group('menu', () {
    testWidgets(
      'lists share, study settings, rename, export, move and delete',
      (tester) async {
        final (s, id) = await _state(tester);
        await _pump(tester, s, id);
        await tester.tap(find.byTooltip('Deck options'));
        await tester.pumpAndSettle();
        for (final t in [
          'Share',
          'Study settings',
          'Rename',
          'Export',
          'Move',
          'Delete',
        ]) {
          expect(find.text(t), findsOneWidget, reason: t);
        }
      },
    );

    testWidgets('Rename changes the title; an empty name is ignored', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await _menu(tester, 'Rename');
      await tester.enterText(find.byType(TextField), '   ');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(find.text('Rename deck'), findsOneWidget, reason: 'stays open');
      await tester.enterText(find.byType(TextField), 'Botany');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.title, 'Botany');
      expect(find.text('Botany'), findsOneWidget);
    });

    testWidgets('Move puts the deck in one folder, or back to Unsorted', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await _menu(tester, 'Move');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Biology').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move'));
      await tester.pumpAndSettle();
      expect(s.foldersOf(id).map((f) => f.name), ['Biology']);

      await _menu(tester, 'Move');
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Unsorted').last);
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Move'));
      await tester.pumpAndSettle();
      expect(s.foldersOf(id), isEmpty);
    });

    testWidgets('Share copies a short summary', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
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
      await _menu(tester, 'Share');
      expect(copied, contains('Plants'));
      expect(copied, contains('2 flashcards'));
      expect(find.text('Deck summary copied to clipboard.'), findsOneWidget);
    });
  });

  group('export', () {
    testWidgets('study guide copy honours the checkboxes', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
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
      await _menu(tester, 'Export');
      expect(find.text('Export deck'), findsOneWidget);
      await tester.tap(
        find.descendant(
          of: find.byType(AlertDialog),
          matching: find.text('Notes'),
        ),
      );
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Copy study guide'));
      await tester.pumpAndSettle();
      expect(copied, contains('# Plants'));
      expect(copied, contains('What absorbs light?'));
      expect(copied, isNot(contains('## Notes')), reason: 'notes unticked');
    });

    testWidgets('Anki copy writes one tab-separated line per card', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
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
      await _menu(tester, 'Export');
      await tester.tap(find.text('Anki (text)'));
      await tester.pump();
      await tester.tap(find.widgetWithText(FilledButton, 'Copy for Anki'));
      await tester.pumpAndSettle();
      expect(copied!.split('\n'), [
        'What absorbs light?\tChlorophyll',
        'What is released?\tOxygen',
      ]);
    });
  });

  group('study settings', () {
    testWidgets('changes are saved with the exam date', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id);
      await _menu(tester, 'Study settings');
      expect(find.text('Study settings'), findsOneWidget);
      final save = find.widgetWithText(FilledButton, 'Save settings');
      expect(
        tester.widget<FilledButton>(save).onPressed,
        isNull,
        reason: 'nothing changed',
      );

      await tester.tap(find.text('Exam date'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<FilledButton>(save).onPressed,
        isNull,
        reason: 'needs a date',
      );
      await tester.tap(find.text('Choose a date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('2 weeks'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Set date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('All cards'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField).at(0), '3');
      await tester.pump();
      await tester.tap(save);
      await tester.pumpAndSettle();
      final m = s.materialById(id)!;
      expect(m.settings.target, ScheduleTarget.exam);
      expect(m.settings.mode, StudyMode.all);
      expect(m.settings.learningMinutes, 3);
      expect(m.examDate, DateTime(2026, 5, 24));
    });

    testWidgets('cancel changes nothing; reset restores the defaults', (
      tester,
    ) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(
        () => s.updateStudySettings(id, StudySettings(maxIntervalDays: 30)),
      );
      await _pump(tester, s, id);
      await _menu(tester, 'Study settings');
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.settings.maxIntervalDays, 30);

      await _menu(tester, 'Study settings');
      await tester.tap(find.text('Reset to defaults'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save settings'));
      await tester.pumpAndSettle();
      expect(s.materialById(id)!.settings.maxIntervalDays, 365);
    });

    testWidgets('the card scheduler uses the deck settings', (tester) async {
      final (s, id) = await _state(tester);
      await tester.runAsync(() async {
        await s.updateStudySettings(id, StudySettings(learningMinutes: 3));
        await s.rate(s.cardsFor(id).first, Rating.unfamiliar);
      });
      final c = s.cardsFor(id).first;
      expect(c.due.difference(_clock), const Duration(minutes: 3));
    });

    testWidgets('works on a phone-sized screen', (tester) async {
      final (s, id) = await _state(tester);
      await _pump(tester, s, id, size: const Size(390, 844));
      await _menu(tester, 'Study settings');
      expect(tester.takeException(), isNull);
      expect(find.text('Save settings'), findsOneWidget);
    });
  });
}
