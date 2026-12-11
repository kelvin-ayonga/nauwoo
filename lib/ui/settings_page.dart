import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/appearance.dart';
import '../core/dark_mode.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../data/prefs.dart';
import '../state/app_state.dart';
import 'ai_settings_view.dart';
import 'common.dart';
import '../ai/llm_settings.dart';
import 'desk.dart' show DeskButton, FilterChipButton;
import 'toast.dart';
import 'shortcuts_reference.dart';

/// Preferences for this device: how the app looks, how studying behaves, and
/// the keyboard shortcuts.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.prefs});
  final Prefs prefs;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

enum _SettingsTab {
  general('General'),
  models('AI models'),
  prompts('Prompts');

  const _SettingsTab(this.label);
  final String label;
}

class _SettingsPageState extends State<SettingsPage> {
  _SettingsTab _tab = _SettingsTab.general;
  Prefs get prefs => widget.prefs;

  Widget _section(String title, String? sub, List<Widget> rows) => SoftCard(
    padding: const EdgeInsets.all(Space.lg),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: const TextStyle(
            fontSize: Type.section,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (sub != null)
          Padding(
            padding: const EdgeInsets.only(top: Space.xs),
            child: Text(sub, style: const TextStyle(color: NauwooColors.muted)),
          ),
        const SizedBox(height: Space.md),
        ...rows,
      ],
    ),
  );

  Widget _row(String label, String? hint, Widget control) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.sm),
    child: Wrap(
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      spacing: Space.md,
      runSpacing: Space.sm,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 420),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: const TextStyle(fontWeight: FontWeight.w600)),
              if (hint != null)
                Text(
                  hint,
                  style: const TextStyle(
                    color: NauwooColors.muted,
                    fontSize: Type.caption,
                  ),
                ),
            ],
          ),
        ),
        control,
      ],
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    return PageBody(
      children: [
        const PageHeader(
          title: 'Settings',
          subtitle: 'Preferences for this device.',
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            for (final t in _SettingsTab.values)
              FilterChipButton(
                label: t.label,
                selected: t == _tab,
                onTap: () => setState(() => _tab = t),
              ),
          ],
        ),
        const SizedBox(height: Space.md),
        if (_tab == _SettingsTab.models) const AiModelsView(),
        if (_tab == _SettingsTab.prompts) const PromptsView(),
        if (_tab == _SettingsTab.general) ..._general(s),
      ],
    );
  }

  List<Widget> _general(AppState s) {
    return [
      _section('Appearance', 'How Nauwoo looks. Changes apply at once.', [
        _row(
          'Theme',
          null,
          ValueListenableBuilder<bool>(
            valueListenable: darkMode,
            builder: (context, dark, _) => SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(
                  value: false,
                  icon: Icon(Icons.light_mode_outlined, size: 18),
                  label: Text('Light'),
                ),
                ButtonSegment(
                  value: true,
                  icon: Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text('Dark'),
                ),
              ],
              selected: {dark},
              onSelectionChanged: (v) => setDark(prefs, v.first),
            ),
          ),
        ),
        const Divider(height: 1),
        _row(
          'Density',
          'Compact fits more on screen; comfortable gives room to breathe.',
          ValueListenableBuilder<bool>(
            valueListenable: compactDensity,
            builder: (context, compact, _) => SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: false, label: Text('Comfortable')),
                ButtonSegment(value: true, label: Text('Compact')),
              ],
              selected: {compact},
              onSelectionChanged: (v) => setCompact(prefs, v.first),
            ),
          ),
        ),
        const Divider(height: 1),
        _row(
          'Text size',
          'Scales every font in the app.',
          ValueListenableBuilder<double>(
            valueListenable: textScale,
            builder: (context, scale, _) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: 200,
                  child: Slider(
                    key: const ValueKey('text-size'),
                    value: scale,
                    min: minTextScale,
                    max: maxTextScale,
                    divisions: 10,
                    label: '${(scale * 100).round()}%',
                    onChanged: (v) => setTextScale(prefs, v),
                  ),
                ),
                SizedBox(
                  width: 48,
                  child: Text(
                    '${(scale * 100).round()}%',
                    textAlign: TextAlign.end,
                  ),
                ),
                IconButton(
                  tooltip: 'Reset text size',
                  onPressed: scale == 1 ? null : () => setTextScale(prefs, 1),
                  icon: const Icon(Icons.restart_alt),
                ),
              ],
            ),
          ),
        ),
      ]),
      const SizedBox(height: Space.md),
      if (context.watch<AiSettings?>() case final ai?) ...[
        _section(
          'Error notices',
          'When an AI request fails, a small notice appears. Choose where.',
          [
            Wrap(
              spacing: Space.sm,
              runSpacing: Space.sm,
              children: [
                for (final p in ToastPosition.values)
                  FilterChipButton(
                    label: p.label,
                    selected: p == ai.toastPosition,
                    onTap: () => ai.setToastPosition(p),
                  ),
              ],
            ),
            const SizedBox(height: Space.md),
            Align(
              alignment: Alignment.centerLeft,
              child: DeskButton(
                label: 'Show a sample',
                icon: Icons.notifications_none,
                onPressed: () => context.read<ToastController>().show(
                  'Sample notice',
                  'This is where AI errors will appear.',
                  stay: const Duration(seconds: 5),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: Space.md),
      ],
      _section('Studying', null, [
        _row(
          'Socratic guidance',
          'Asks for your answer before showing the back of a card, and in quizzes lets you try again.',
          Switch(
            value: s.socratic,
            activeThumbColor: NauwooColors.accent,
            onChanged: s.setSocratic,
          ),
        ),
      ]),
      const SizedBox(height: Space.md),
      _section('Keyboard shortcuts', null, const [ShortcutList()]),
      const SizedBox(height: Space.md),
      _section('About', null, [
        _row(
          'Your data',
          'Decks, cards and history are stored on this device only.',
          const SizedBox(),
        ),
      ]),
    ];
  }
}
