import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:nauwoo/ai/local_model_catalog.dart';
import 'package:nauwoo/ai/local_model_manager.dart';
import 'package:nauwoo/theme/app_theme.dart';
import 'package:nauwoo/ui/built_in_ai_card.dart';
import 'package:provider/provider.dart';

import 'support/local_fakes.dart';

Future<void> _pump(
  WidgetTester t,
  FakeLocalModelManager m, {
  bool engine = true,
}) => t.pumpWidget(
  ChangeNotifierProvider<LocalModelManager>.value(
    value: m,
    child: MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(
        body: SingleChildScrollView(
          child: BuiltInAiCard(engineAvailable: engine),
        ),
      ),
    ),
  ),
);

void main() {
  testWidgets('not installed: one primary action names the chosen size', (
    t,
  ) async {
    final m = FakeLocalModelManager();
    await _pump(t, m);
    expect(find.text('Download Built-in AI'), findsOneWidget);
    expect(find.textContaining('Gemma 4 E2B (Compact)'), findsOneWidget);
    await t.tap(find.text('Download Built-in AI'));
    expect(m.downloads, 1);
  });

  testWidgets('without the engine the download is off and says so', (t) async {
    await _pump(t, FakeLocalModelManager(), engine: false);
    expect(
      find.textContaining('does not include the on-device engine'),
      findsOneWidget,
    );
    final btn = t.widget<FilledButton>(
      find
          .ancestor(
            of: find.text('Download Built-in AI'),
            matching: find.byType(FilledButton),
          )
          .first,
    );
    expect(btn.onPressed, isNull);
  });

  testWidgets('advanced lists every size and explains a poor fit', (t) async {
    await _pump(t, FakeLocalModelManager());
    await t.tap(find.text('Advanced: choose model size'));
    await t.pumpAndSettle();
    for (final model in kLocalModels) {
      expect(find.textContaining(model.name), findsWidgets);
    }
    expect(find.textContaining('Compact · Gemma 4 E2B'), findsOneWidget);
  });

  testWidgets('downloading shows Material progress with pause and cancel', (
    t,
  ) async {
    final m = FakeLocalModelManager(
      const Downloading(
        bytesReceived: 1024 * 1024 * 512,
        totalBytes: 1024 * 1024 * 1024,
        currentFile: 'w',
      ),
    );
    await _pump(t, m);
    final bar = t.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.5);
    expect(find.textContaining('50%'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
  });

  testWidgets('paused offers Resume', (t) async {
    await _pump(
      t,
      FakeLocalModelManager(
        const Downloading(
          bytesReceived: 1,
          totalBytes: 2,
          currentFile: 'w',
          paused: true,
        ),
      ),
    );
    expect(find.text('Resume'), findsOneWidget);
  });

  testWidgets('ready: delete asks first', (t) async {
    final m = FakeLocalModelManager(const Ready());
    await _pump(t, m);
    expect(find.text('Ready'), findsOneWidget);
    await t.tap(find.text('Delete from this device'));
    await t.pumpAndSettle();
    expect(find.text('Delete the built-in AI?'), findsOneWidget);
    await t.tap(find.text('Cancel'));
    await t.pumpAndSettle();
    expect(m.state, isA<Ready>());
  });

  testWidgets('error shows the message and a retry', (t) async {
    final m = FakeLocalModelManager(const LocalModelError('Not enough space.'));
    await _pump(t, m);
    expect(find.text('Not enough space.'), findsOneWidget);
    await t.tap(find.text('Try again'));
    expect(m.downloads, 1);
  });
}
