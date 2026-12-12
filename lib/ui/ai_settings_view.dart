import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../ai/llm_client.dart';
import '../ai/llm_settings.dart';
import '../ai/prompts.dart';
import '../core/theme.dart';
import '../core/tokens.dart';
import '../state/app_state.dart';
import 'common.dart';
import 'desk.dart';
import '../theme/app_color_scheme.dart';

/// Text inside the AI settings fields: body size, not the larger default.
TextStyle? _fieldStyle(BuildContext context) => context.text.bodyMedium;

/// Compact decoration for fields that sit in aligned rows.
InputDecoration _dense({String? label, String? hint, Widget? suffix}) =>
    InputDecoration(
      labelText: label,
      hintText: hint,
      suffixIcon: suffix,
      isDense: true,
      constraints: const BoxConstraints(minHeight: Control.height),
    );

/// A bordered block used by the AI settings.
class _Block extends StatelessWidget {
  const _Block({required this.child, this.highlight = false});
  final Widget child;

  /// Draws the border in the accent colour, e.g. for a connected provider.
  final bool highlight;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.all(Space.md),
    decoration: BoxDecoration(
      color: context.colors.surfaceContainerLowest,
      border: Border.all(
        color: highlight
            ? context.colors.primary
            : context.colors.outlineVariant,
      ),
      borderRadius: BorderRadius.circular(Radii.card),
    ),
    child: child,
  );
}

Widget _title(BuildContext context, String t, String sub) => Column(
  crossAxisAlignment: CrossAxisAlignment.start,
  children: [
    Text(t, style: context.text.titleMedium!),
    const SizedBox(height: Space.xs),
    Text(sub, style: TextStyle(color: context.colors.onSurfaceVariant)),
  ],
);

/// Connect model providers and choose which one does each job.
class AiModelsView extends StatelessWidget {
  const AiModelsView({super.key});

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiSettings>();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(
                context,
                'Providers',
                'Connect the models that will process what you upload. Keys '
                    'stay on this device and are never part of a backup or a '
                    '.woo file.',
              ),
              if (ai.lastError != null) ...[
                const SizedBox(height: Space.md),
                _Block(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.error_outline,
                        size: 18,
                        color: context.colors.primary,
                      ),
                      const SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          'Last model call failed, so Nauwoo used the offline '
                          'fallback. ${ai.lastError}',
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: Space.md),
              _ProviderGrid(
                children: [
                  for (final p in LlmProvider.values)
                    _ProviderCard(key: ValueKey(p), provider: p),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SoftCard(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(
                context,
                'Model routing',
                'Pick which model handles each kind of file. Mix providers '
                    'freely, for example Gemini for video and Claude for decks.',
              ),
              const SizedBox(height: Space.md),
              if (ai.connected.isEmpty)
                _Block(
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline,
                        size: 18,
                        color: context.colors.primary,
                      ),
                      SizedBox(width: Space.sm),
                      Expanded(
                        child: Text(
                          'Connect a provider above to choose models. Until '
                          'then Nauwoo uses its built-in offline generator.',
                        ),
                      ),
                    ],
                  ),
                )
              else
                const _RouteHeader(),
              for (final t in AiTask.values) ...[
                _RouteRow(key: ValueKey(t), task: t),
                if (t != AiTask.values.last)
                  Divider(height: 1, color: context.colors.outlineVariant),
              ],
            ],
          ),
        ),
      ],
    );
  }
}

/// Providers in two columns on a wide page, one on a narrow one.
class _ProviderGrid extends StatelessWidget {
  const _ProviderGrid({required this.children});
  final List<Widget> children;

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < 760) {
        return Column(
          children: [
            for (var i = 0; i < children.length; i++) ...[
              if (i > 0) const SizedBox(height: Space.md),
              children[i],
            ],
          ],
        );
      }
      return Column(
        children: [
          for (var i = 0; i < children.length; i += 2) ...[
            if (i > 0) const SizedBox(height: Space.md),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(child: children[i]),
                const SizedBox(width: Space.md),
                Expanded(
                  child: i + 1 < children.length
                      ? children[i + 1]
                      : const SizedBox.shrink(),
                ),
              ],
            ),
          ],
        ],
      );
    },
  );
}

/// Column captions above the routing rows (wide layout only).
class _RouteHeader extends StatelessWidget {
  const _RouteHeader();

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      if (box.maxWidth < _routeWide) return const SizedBox.shrink();
      final style = context.text.labelSmall!.copyWith(
        color: context.colors.onSurfaceVariant,
      );
      return Padding(
        padding: const EdgeInsets.only(bottom: Space.sm),
        child: Row(
          children: [
            Expanded(flex: 5, child: Text('JOB', style: style)),
            const SizedBox(width: Space.md),
            Expanded(flex: 3, child: Text('PROVIDER', style: style)),
            const SizedBox(width: Space.md),
            Expanded(flex: 4, child: Text('MODEL', style: style)),
          ],
        ),
      );
    },
  );
}

/// Width from which a routing row lays out as columns.
const _routeWide = 720.0;

/// A small round mark for a provider: its initial, or a server for custom.
class _ProviderMark extends StatelessWidget {
  const _ProviderMark(this.provider, {required this.connected});
  final LlmProvider provider;
  final bool connected;

  @override
  Widget build(BuildContext context) => Container(
    width: 40,
    height: 40,
    alignment: Alignment.center,
    decoration: BoxDecoration(
      color: connected
          ? context.colors.secondaryContainer
          : context.colors.secondaryContainer,
      borderRadius: BorderRadius.circular(Radii.md),
    ),
    child: provider == LlmProvider.custom
        ? Icon(Icons.dns_outlined, size: 20, color: context.colors.primary)
        : Text(
            provider.label.characters.first,
            style: context.text.titleMedium!.copyWith(
              color: context.colors.primary,
            ),
          ),
  );
}

class _ProviderCard extends StatefulWidget {
  const _ProviderCard({super.key, required this.provider});
  final LlmProvider provider;

  @override
  State<_ProviderCard> createState() => _ProviderCardState();
}

class _ProviderCardState extends State<_ProviderCard> {
  late final TextEditingController _key;
  late final TextEditingController _url;
  bool _show = false;
  bool _testing = false;
  String? _result;
  bool _ok = false;

  LlmProvider get p => widget.provider;

  @override
  void initState() {
    super.initState();
    final c = context.read<AiSettings>().config(p);
    _key = TextEditingController(text: c?.apiKey ?? '');
    _url = TextEditingController(text: c?.baseUrl ?? '');
  }

  @override
  void dispose() {
    _key.dispose();
    _url.dispose();
    super.dispose();
  }

  void _connect() {
    context.read<AiSettings>().connect(
      p,
      apiKey: _key.text,
      baseUrl: _url.text,
    );
    setState(() => _result = null);
  }

  Future<void> _test() async {
    final ai = context.read<AiSettings>();
    _connect();
    final client = LlmClient(ai);
    setState(() {
      _testing = true;
      _result = null;
    });
    try {
      final names = await client.listModels(p);
      ai.setModels(p, names);
      // Then try the model chosen for this provider, if there is one.
      final chosen = AiTask.values
          .map(ai.route)
          .whereType<TaskRoute>()
          .where((r) => r.provider == p && r.model.isNotEmpty)
          .firstOrNull;
      if (chosen != null) {
        try {
          await client.test(chosen);
        } on LlmException catch (e) {
          if (!mounted) return;
          setState(() {
            _ok = false;
            _result =
                'The key works and ${names.length} models are available, but '
                '${chosen.model} failed: ${e.message}';
          });
          return;
        }
      }
      if (!mounted) return;
      setState(() {
        _ok = true;
        _result = chosen == null
            ? 'Connected. ${names.length} models available.'
            : 'Connected. ${chosen.model} replied.';
      });
    } on LlmException catch (e) {
      if (!mounted) return;
      setState(() {
        _ok = false;
        _result = e.message;
      });
    } finally {
      if (mounted) setState(() => _testing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiSettings>();
    final connected = ai.isConnected(p);
    final needsKey = !p.keyOptional;
    final canSave = needsKey
        ? _key.text.trim().isNotEmpty
        : (_key.text.trim().isNotEmpty || _url.text.trim().isNotEmpty);
    return _Block(
      highlight: connected,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              _ProviderMark(p, connected: connected),
              const SizedBox(width: Space.compact),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      p.label,
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                    Text(
                      p.blurb,
                      style: context.text.bodySmall!.copyWith(
                        color: context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: Space.compact,
                  vertical: Space.xs,
                ),
                decoration: BoxDecoration(
                  color: connected
                      ? context.colors.secondaryContainer
                      : Colors.transparent,
                  border: Border.all(
                    color: connected
                        ? context.colors.primary
                        : context.colors.outlineVariant,
                  ),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 6,
                      height: 6,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: connected
                            ? context.colors.primary
                            : context.colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(width: Space.sm - 2),
                    Text(
                      connected ? 'CONNECTED' : 'NOT CONNECTED',
                      style: context.text.labelSmall!.copyWith(
                        color: connected
                            ? context.colors.primary
                            : context.colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: Space.md),
          TextField(
            key: ValueKey('key-${p.name}'),
            controller: _key,
            style: _fieldStyle(context),
            obscureText: !_show,
            enableSuggestions: false,
            autocorrect: false,
            onChanged: (_) => setState(() {}),
            decoration: InputDecoration(
              labelText: needsKey ? 'API key' : 'API key (optional)',
              suffixIcon: IconButton(
                tooltip: _show ? 'Hide key' : 'Show key',
                icon: Icon(
                  _show
                      ? Icons.visibility_off_outlined
                      : Icons.visibility_outlined,
                ),
                onPressed: () => setState(() => _show = !_show),
              ),
            ),
          ),
          if (p == LlmProvider.custom || connected) ...[
            const SizedBox(height: Space.sm),
            TextField(
              key: ValueKey('url-${p.name}'),
              controller: _url,
              style: _fieldStyle(context),
              autocorrect: false,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Server address',
                hintText: p.defaultBaseUrl,
              ),
            ),
          ],
          const SizedBox(height: Space.md),
          Wrap(
            spacing: Space.sm,
            runSpacing: Space.sm,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              DeskButton(
                label: connected ? 'Update' : 'Connect',
                primary: true,
                onPressed: canSave ? _connect : null,
              ),
              DeskButton(
                label: 'Test connection',
                icon: Icons.bolt_outlined,
                busy: _testing,
                onPressed: canSave ? _test : null,
              ),
              if (connected)
                DeskButton(
                  label: 'Disconnect',
                  onPressed: () async {
                    final ok = await confirmAction(
                      context,
                      title: 'Disconnect ${p.label}?',
                      message:
                          'The saved key will be removed from this device and '
                          'any tasks routed to ${p.label} will stop using it.',
                      confirmLabel: 'Disconnect',
                    );
                    if (!ok) return;
                    ai.disconnect(p);
                    _key.clear();
                    _url.clear();
                    if (mounted) setState(() => _result = null);
                  },
                ),
            ],
          ),
          if (_result != null) ...[
            const SizedBox(height: Space.compact),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(Space.compact),
              decoration: BoxDecoration(
                color: _ok
                    ? context.colors.secondaryContainer
                    : context.colors.error.withValues(alpha: 0.08),
                borderRadius: BorderRadius.circular(Radii.md),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _ok ? Icons.check_circle_outline : Icons.error_outline,
                    size: 16,
                    color: _ok ? context.colors.primary : context.colors.error,
                  ),
                  const SizedBox(width: Space.sm),
                  Expanded(
                    child: Text(
                      _result!,
                      style: context.text.bodyMedium!.copyWith(
                        color: _ok
                            ? context.colors.primary
                            : context.colors.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _RouteRow extends StatefulWidget {
  const _RouteRow({super.key, required this.task});
  final AiTask task;

  @override
  State<_RouteRow> createState() => _RouteRowState();
}

class _RouteRowState extends State<_RouteRow> {
  late final TextEditingController _model;

  @override
  void initState() {
    super.initState();
    _model = TextEditingController(
      text: context.read<AiSettings>().route(widget.task)?.model ?? '',
    );
  }

  @override
  void dispose() {
    _model.dispose();
    super.dispose();
  }

  bool _typing = false;

  /// Models to offer for [p]: what it listed when last checked, else
  /// common ones.
  List<String> _pool(AiSettings ai, LlmProvider p) {
    final listed = ai.modelsFor(p);
    return listed.isEmpty ? p.suggestedModels : listed;
  }

  static const _other = '\u0000other';

  /// A dropdown of the provider's models, or a text field when there is no
  /// list to choose from or the person wants a name that is not on it.
  Widget _modelPicker(AiSettings ai, TaskRoute route, {required bool wide}) {
    final t = widget.task;
    final pool = _pool(ai, route.provider);
    if (_typing || pool.isEmpty) {
      return TextField(
        key: ValueKey('model-${t.name}'),
        controller: _model,
        autocorrect: false,
        decoration: InputDecoration(
          labelText: wide ? null : 'Model',
          hintText: 'Model name',
          suffixIcon: pool.isEmpty
              ? null
              : IconButton(
                  tooltip: 'Choose from the list',
                  icon: const Icon(Icons.list),
                  onPressed: () => setState(() => _typing = false),
                ),
        ),
        onChanged: (v) => ai.setRoute(t, route.provider, v),
      );
    }
    final current = route.model;
    return DropdownButtonFormField<String>(
      key: ValueKey('model-${t.name}-$current-${pool.length}'),
      initialValue: current.isEmpty ? null : current,
      isExpanded: true,
      style: _fieldStyle(context),
      decoration: _dense(label: wide ? null : 'Model', hint: 'Choose a model'),
      items: [
        for (final m in pool)
          DropdownMenuItem(
            value: m,
            child: Text(m, overflow: TextOverflow.ellipsis),
          ),
        if (current.isNotEmpty && !pool.contains(current))
          DropdownMenuItem(
            value: current,
            child: Text(
              '$current (not listed)',
              overflow: TextOverflow.ellipsis,
            ),
          ),
        const DropdownMenuItem(
          value: _other,
          child: Text('Other… (type a name)'),
        ),
      ],
      onChanged: (v) {
        if (v == _other) {
          setState(() => _typing = true);
          return;
        }
        if (v == null) return;
        _model.text = v;
        ai.setRoute(t, route.provider, v);
      },
    );
  }

  /// Hints under the pickers: a model the provider does not list, or how to
  /// load the list.
  List<Widget> _modelHelp(AiSettings ai, TaskRoute route) {
    final listed = ai.modelsFor(route.provider);
    final style = context.text.bodySmall!.copyWith(
      color: Theme.of(context).colorScheme.error,
    );
    return [
      if (listed.isNotEmpty &&
          route.model.isNotEmpty &&
          !listed.contains(route.model))
        Padding(
          padding: const EdgeInsets.only(top: Space.sm),
          child: Text(
            '${route.provider.label} does not list "${route.model}" for this '
            'key. It may be retired or misspelt. Choose another model.',
            style: style,
          ),
        ),
      if (listed.isEmpty && route.provider.suggestedModels.isNotEmpty)
        Padding(
          padding: EdgeInsets.only(top: Space.sm),
          child: Text(
            'Press Test connection on the provider to load its current '
            'models.',
            style: context.text.bodySmall!.copyWith(
              color: context.colors.onSurfaceVariant,
            ),
          ),
        ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiSettings>();
    final t = widget.task;
    final route = ai.route(t);
    final options = [
      for (final p in ai.connected)
        if (p.tasks.contains(t)) p,
    ];
    final info = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(t.label, style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(height: 4),
        Text(
          t.blurb,
          style: context.text.bodySmall!.copyWith(
            color: context.colors.onSurfaceVariant,
          ),
        ),
      ],
    );
    final none = Text(
      ai.connected.isEmpty
          ? 'No provider connected.'
          : 'None of your connected providers handle this. '
                '${[for (final p in LlmProvider.values)
                  if (p.tasks.contains(t)) p.label].join(', ')} can.',
      style: context.text.bodySmall!.copyWith(
        color: context.colors.onSurfaceVariant,
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final wide = box.maxWidth >= _routeWide;
        Widget providerField() => DropdownButtonFormField<LlmProvider?>(
          key: ValueKey('route-${t.name}-${route?.provider.name}'),
          initialValue: route?.provider,
          isExpanded: true,
          style: _fieldStyle(context),
          decoration: _dense(
            label: wide ? null : 'Provider',
            hint: 'Offline generator',
          ),
          items: [
            const DropdownMenuItem(value: null, child: Text('Not set')),
            for (final p in options)
              DropdownMenuItem(value: p, child: Text(p.label)),
          ],
          onChanged: (p) {
            final model = p == null
                ? ''
                : (p == route?.provider
                      ? _model.text
                      : (_pool(ai, p).isEmpty ? '' : _pool(ai, p).first));
            _typing = false;
            _model.text = model;
            ai.setRoute(t, p, model);
          },
        );
        final help = route == null ? <Widget>[] : _modelHelp(ai, route);
        final body = wide
            ? Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(flex: 5, child: info),
                  const SizedBox(width: Space.md),
                  if (options.isEmpty)
                    Expanded(flex: 7, child: none)
                  else ...[
                    Expanded(flex: 3, child: providerField()),
                    const SizedBox(width: Space.md),
                    Expanded(
                      flex: 4,
                      child: route == null
                          ? Text(
                              'Uses the offline generator',
                              style: context.text.bodySmall!.copyWith(
                                color: context.colors.onSurfaceVariant,
                              ),
                            )
                          : _modelPicker(ai, route, wide: true),
                    ),
                  ],
                ],
              )
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  info,
                  const SizedBox(height: Space.compact),
                  if (options.isEmpty)
                    none
                  else ...[
                    providerField(),
                    if (route != null) ...[
                      const SizedBox(height: Space.sm),
                      _modelPicker(ai, route, wide: false),
                    ],
                  ],
                ],
              );
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: Space.md),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [body, ...help],
          ),
        );
      },
    );
  }
}

/// See, edit and preview the prompts sent to the model.
class PromptsView extends StatefulWidget {
  const PromptsView({super.key});

  @override
  State<PromptsView> createState() => _PromptsViewState();
}

class _PromptsViewState extends State<PromptsView> {
  PromptKind _kind = PromptKind.notes;
  String? _deckId;
  late final TextEditingController _text;

  @override
  void initState() {
    super.initState();
    _text = TextEditingController(
      text: context.read<AiSettings>().prompt(_kind),
    )..addListener(() => setState(() {}));
  }

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _pick(PromptKind k) {
    // Keep what was typed for the prompt being left.
    context.read<AiSettings>().setPrompt(_kind, _text.text);
    setState(() => _kind = k);
    _text.text = context.read<AiSettings>().prompt(k);
  }

  void _insert(String name) {
    final sel = _text.selection;
    final at = sel.isValid ? sel.start : _text.text.length;
    final end = sel.isValid ? sel.end : at;
    final ins = '{{$name}}';
    _text.value = TextEditingValue(
      text: _text.text.replaceRange(at, end, ins),
      selection: TextSelection.collapsed(offset: at + ins.length),
    );
  }

  static String _clip(String s, int max) => s.length <= max
      ? s
      : '${s.substring(0, max)}\n[… ${s.length - max} more characters sent in full]';

  Map<String, String> _vars(AppState s) {
    final decks = s.materials;
    final m = decks.isEmpty
        ? null
        : decks.firstWhere((d) => d.id == _deckId, orElse: () => decks.first);
    if (m == null) {
      return {
        'title': 'Photosynthesis',
        'material':
            'Photosynthesis is how plants turn light, water and carbon dioxide '
            'into sugar and oxygen.',
        'notes': '## Core Concept\nPlants make their own food from light.',
        'cards': 'Q: What do plants make from light?\nA: Sugar and oxygen',
        'count': '20',
        'question': 'What is the main idea?',
      };
    }
    final source = m.sourceText.trim().isNotEmpty ? m.sourceText : m.notes;
    final cards = [
      for (final c in s.cardsFor(m.id).take(12)) 'Q: ${c.front}\nA: ${c.back}',
    ].join('\n\n');
    return {
      'title': m.title,
      'material': _clip(source, 1500),
      'notes': _clip(m.notes, 1500),
      'cards': cards,
      'count': '20',
      'question': 'What is the main idea?',
    };
  }

  @override
  Widget build(BuildContext context) {
    final ai = context.watch<AiSettings>();
    final s = context.watch<AppState>();
    final saved = ai.prompt(_kind);
    final dirty = _text.text != saved;
    final edited = ai.isEdited(_kind);
    final preview = fillTemplate(_text.text, _vars(s));
    final unknown = RegExp(r'\{\{(\w+)\}\}')
        .allMatches(_text.text)
        .map((m) => m[1]!)
        .where((n) => !_kind.variables.contains(n))
        .toSet();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SoftCard(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(
                context,
                'Prompts',
                'The exact instructions Nauwoo sends to the model. Edit them '
                    'to change the tone, depth or format of what it makes.',
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                children: [
                  for (final k in PromptKind.values)
                    FilterChipButton(
                      label: ai.isEdited(k) ? '${k.label} ·' : k.label,
                      selected: k == _kind,
                      onTap: () => _pick(k),
                    ),
                ],
              ),
              const SizedBox(height: Space.md),
              Text(
                _kind.blurb,
                style: TextStyle(color: context.colors.onSurfaceVariant),
              ),
              const SizedBox(height: Space.sm),
              Wrap(
                spacing: Space.sm,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'INSERT',
                    style: context.text.labelSmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  for (final v in _kind.variables)
                    ActionChip(
                      label: Text('{{$v}}', style: context.text.labelMedium!),
                      onPressed: () => _insert(v),
                    ),
                ],
              ),
              const SizedBox(height: Space.sm),
              TextField(
                key: ValueKey('prompt-${_kind.name}'),
                controller: _text,
                minLines: 10,
                maxLines: 22,
                style: context.text.labelMedium!,
                decoration: InputDecoration(
                  alignLabelWithHint: true,
                  helperText: unknown.isEmpty
                      ? null
                      : 'Unknown placeholder: ${unknown.map((u) => '{{$u}}').join(', ')}. It will be sent as written.',
                ),
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.sm,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  DeskButton(
                    label: 'Save prompt',
                    primary: true,
                    onPressed: dirty
                        ? () => ai.setPrompt(_kind, _text.text)
                        : null,
                  ),
                  DeskButton(
                    label: 'Reset to default',
                    icon: Icons.restart_alt,
                    onPressed: edited || _text.text != _kind.defaultTemplate
                        ? () async {
                            final ok = await confirmAction(
                              context,
                              title: 'Reset this prompt?',
                              message:
                                  'Your edits to the ${_kind.label} prompt '
                                  'will be replaced with the default.',
                              confirmLabel: 'Reset',
                            );
                            if (!ok) return;
                            ai.resetPrompt(_kind);
                            _text.text = _kind.defaultTemplate;
                          }
                        : null,
                  ),
                  if (dirty)
                    Text(
                      'Unsaved changes',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.primary,
                      ),
                    )
                  else if (edited)
                    Text(
                      'EDITED',
                      style: context.text.labelSmall!.copyWith(
                        color: context.colors.primary,
                      ),
                    ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: Space.md),
        SoftCard(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _title(
                context,
                'Preview',
                'This is the full text sent to the model, with your deck '
                    'filled in. It updates as you type.',
              ),
              const SizedBox(height: Space.md),
              Wrap(
                spacing: Space.md,
                runSpacing: Space.sm,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (s.materials.isNotEmpty)
                    SizedBox(
                      width: 300,
                      child: DropdownButtonFormField<String>(
                        key: const ValueKey('preview-deck'),
                        initialValue: s.materials.any((d) => d.id == _deckId)
                            ? _deckId
                            : s.materials.first.id,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Fill in from deck',
                        ),
                        items: [
                          for (final d in s.materials)
                            DropdownMenuItem(
                              value: d.id,
                              child: Text(
                                d.title,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: (v) => setState(() => _deckId = v),
                      ),
                    )
                  else
                    Text(
                      'No decks yet, so this uses a sample.',
                      style: TextStyle(color: context.colors.onSurfaceVariant),
                    ),
                  Text(
                    '${preview.length} characters · about ${(preview.length / 4).ceil()} tokens',
                    style: context.text.labelSmall!.copyWith(
                      color: context.colors.onSurfaceVariant,
                    ),
                  ),
                  DeskButton(
                    label: 'Copy',
                    icon: Icons.copy_outlined,
                    onPressed: () {
                      Clipboard.setData(ClipboardData(text: preview));
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Prompt copied')),
                      );
                    },
                  ),
                ],
              ),
              const SizedBox(height: Space.md),
              Container(
                key: const ValueKey('prompt-preview'),
                width: double.infinity,
                padding: const EdgeInsets.all(Space.md),
                constraints: const BoxConstraints(maxHeight: 420),
                decoration: BoxDecoration(
                  color: context.colors.surfaceContainer,
                  border: Border.all(color: context.colors.outlineVariant),
                  borderRadius: BorderRadius.circular(Radii.md),
                ),
                child: SingleChildScrollView(
                  child: SelectableText(
                    preview,
                    style: context.text.labelMedium!.copyWith(
                      color: context.colors.onSurface,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
