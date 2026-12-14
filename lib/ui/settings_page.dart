import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../core/appearance.dart';
import '../core/dark_mode.dart';
import '../core/tokens.dart';
import '../data/prefs.dart';
import '../state/app_state.dart';
import '../ai/prompts.dart';
import 'ai_settings_view.dart';
import 'list_detail.dart';
import 'common.dart';
import '../ai/llm_settings.dart';
import 'desk.dart' show DeskButton, FilterChipButton;
import 'toast.dart';
import 'shortcuts_reference.dart';
import '../theme/app_color_scheme.dart';

/// Preferences for this device: how the app looks, how studying behaves, and
/// the keyboard shortcuts.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.prefs, this.section});
  final Prefs prefs;

  /// Which section to show, when the navigation picks it (0 General, 1 AI
  /// models, 2 Prompts). Null: the page shows its own tabs.
  final int? section;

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
  _SettingsTab _own = _SettingsTab.general;
  _SettingsTab get _tab => widget.section == null
      ? _own
      : _SettingsTab.values[widget.section!.clamp(0, 2)];
  Prefs get prefs => widget.prefs;

  Widget _row(String label, String? hint, Widget control) => Padding(
    padding: const EdgeInsets.symmetric(vertical: Space.sm),
    child: SizedBox(
      width: double.infinity,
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
                Text(label, style: context.text.titleSmall),
                if (hint != null)
                  Text(
                    hint,
                    style: context.text.bodySmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          control,
        ],
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final s = context.watch<AppState>();
    final ai = context.watch<AiSettings?>();
    final items = switch (_tab) {
      _SettingsTab.general => _general(s, ai),
      _SettingsTab.models => _models(ai),
      _SettingsTab.prompts => _prompts(ai),
    };
    // Like the Library: the panes start at the top, the title and the tabs
    // sit at the head of the list pane.
    return Padding(
      padding: const EdgeInsets.fromLTRB(
        Gutter.page,
        Space.sm,
        Gutter.page,
        Space.lg,
      ),
      child: ListDetail(
        key: ValueKey(_tab),
        header: Padding(
          padding: const EdgeInsets.fromLTRB(Space.lg, Space.lg, Space.lg, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (widget.section != null)
                Text(
                  'SETTINGS',
                  style: context.text.labelSmall!.copyWith(
                    color: context.colors.onSurfaceVariant,
                  ),
                ),
              Text(
                widget.section == null ? 'Settings' : _tab.label,
                style: context.text.headlineMedium,
              ),
              if (widget.section == null) ...[
                const SizedBox(height: Space.md),
                PillTabs(
                  scrollable: false,
                  labels: [for (final t in _SettingsTab.values) t.label],
                  selected: _SettingsTab.values.indexOf(_tab),
                  onSelected: (i) =>
                      setState(() => _own = _SettingsTab.values[i]),
                ),
              ],
            ],
          ),
        ),
        items: items,
      ),
    );
  }

  List<ListDetailItem> _models(AiSettings? ai) => ai == null
      ? const []
      : [
          for (final p in LlmProvider.values)
            ListDetailItem(
              id: p.name,
              title: p.label,
              subtitle: p.blurb,
              icon: switch (p) {
                LlmProvider.custom => Icons.dns_outlined,
                LlmProvider.builtInLocal => Icons.memory,
                _ => Icons.smart_toy_outlined,
              },
              trailing: ai.isConnected(p)
                  ? Icon(Icons.check_circle, color: context.colors.primary)
                  : null,
              builder: (_) => ProviderDetail(provider: p),
            ),
          const ListDetailItem(
            id: 'routing',
            title: 'Model routing',
            subtitle: 'Which model handles each kind of file',
            detailSubtitle:
                'Pick which model handles each kind of file. Mix providers '
                'freely, for example Gemini for video and Claude for decks.',
            icon: Icons.alt_route,
            builder: _routing,
          ),
        ];

  static Widget _routing(BuildContext context) => const RoutingDetail();

  List<ListDetailItem> _prompts(AiSettings? ai) => ai == null
      ? const []
      : [
          for (final k in PromptKind.values)
            ListDetailItem(
              id: k.name,
              title: k.label,
              subtitle: k.blurb,
              icon: Icons.description_outlined,
              trailing: ai.isEdited(k)
                  ? Text('Edited', style: context.text.labelSmall)
                  : null,
              builder: (_) => PromptDetail(kind: k),
            ),
        ];

  List<ListDetailItem> _general(AppState s, AiSettings? ai) => [
    ListDetailItem(
      id: 'appearance',
      title: 'Appearance',
      subtitle: 'Theme, density and text size',
      icon: Icons.palette_outlined,
      builder: (_) => _appearance(),
    ),
    if (ai != null)
      ListDetailItem(
        id: 'notices',
        title: 'Error notices',
        subtitle: 'Where AI errors appear',
        detailSubtitle:
            'When an AI request fails, a small notice appears. Choose where.',
        icon: Icons.notifications_none,
        builder: (_) => _notices(ai),
      ),
    ListDetailItem(
      id: 'studying',
      title: 'Studying',
      subtitle: 'Socratic guidance',
      icon: Icons.school_outlined,
      builder: (_) => _studying(),
    ),
    // A phone has no keyboard to learn shortcuts for.
    if (MediaQuery.sizeOf(context).width >= 600)
      const ListDetailItem(
        id: 'shortcuts',
        title: 'Keyboard shortcuts',
        subtitle: 'Every shortcut, in one place',
        icon: Icons.keyboard_outlined,
        builder: _shortcuts,
      ),
    ListDetailItem(
      id: 'about',
      title: 'About',
      subtitle: 'Your data',
      icon: Icons.info_outline,
      builder: (_) => _row(
        'Your data',
        'Decks, cards and history are stored on this device only.',
        const SizedBox(),
      ),
    ),
  ];

  static Widget _shortcuts(BuildContext context) => const ShortcutList();

  Widget _studying() => Consumer<AppState>(
    builder: (context, s, _) => _row(
      'Socratic guidance',
      'Asks for your answer before showing the back of a card, and in quizzes lets you try again.',
      Switch(value: s.socratic, onChanged: s.setSocratic),
    ),
  );

  Widget _notices(AiSettings ai) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    children: [
      ListenableBuilder(
        listenable: ai,
        builder: (context, _) => Wrap(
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
      ),
      const SizedBox(height: Space.md),
      DeskButton(
        label: 'Show a sample',
        icon: Icons.notifications_none,
        onPressed: () => context.read<ToastController>().show(
          'Sample notice',
          'This is where AI errors will appear.',
          stay: const Duration(seconds: 5),
        ),
      ),
    ],
  );

  Widget _appearance() => Column(
    children: [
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
                width: Space.xxl,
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
    ],
  );
}
