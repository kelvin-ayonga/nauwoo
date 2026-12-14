import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../ai/kokoro_bundle_installer.dart';
import '../ai/llama_backend.dart';
import '../ai/local_model_catalog.dart';
import '../ai/local_model_manager.dart';
import '../core/tokens.dart';
import '../theme/app_color_scheme.dart';
import 'common.dart';
import 'desk.dart';

/// Download, progress and removal of the built-in on-device AI. One primary
/// action at a time: Download, then Pause, then (when done) nothing but a
/// quiet Delete. The size is chosen for this device; other sizes are under
/// "Advanced".
class BuiltInAiCard extends StatefulWidget {
  const BuiltInAiCard({super.key, this.engineAvailable = kLocalEngineBundled});

  /// False while the build has no llama.cpp binding: download stays off.
  final bool engineAvailable;

  @override
  State<BuiltInAiCard> createState() => _BuiltInAiCardState();
}

class _BuiltInAiCardState extends State<BuiltInAiCard> {
  LocalModel? _picked;

  Future<void> _delete(LocalModelManager m) async {
    final ok = await confirmAction(
      context,
      title: 'Delete the built-in AI?',
      message:
          'This removes ${m.model?.name ?? 'the model'} from this device and '
          'frees ${formatBytes(m.model?.totalBytes ?? 0)}. You can download it '
          'again later. Nauwoo goes back to its offline generator until you '
          'connect another model.',
    );
    if (ok && mounted) await m.delete();
  }

  @override
  Widget build(BuildContext context) {
    final m = context.watch<LocalModelManager>();
    final text = context.text;
    final colors = context.colors;
    final target = _picked ?? m.model ?? m.recommended;
    final s = m.state;

    Widget quiet(String t) => Text(
      t,
      style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
    );

    final body = switch (s) {
      NotInstalled() || CheckingStorage() => [
        quiet(
          'Runs on this device, works offline, and keeps your notes and '
          'recordings private. Recommended for this device: '
          '${target.name} (${target.tier.label}), a '
          '${formatBytes(target.totalBytes)} download.',
        ),
        if (!widget.engineAvailable) ...[
          const SizedBox(height: Space.sm),
          quiet(
            'This build of Nauwoo does not include the on-device engine yet, '
            'so the download is turned off.',
          ),
        ],
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: DeskButton(
            label: 'Download Built-in AI',
            icon: Icons.download_outlined,
            primary: true,
            busy: s is CheckingStorage,
            onPressed: widget.engineAvailable && s is! CheckingStorage
                ? () => m.download(target)
                : null,
          ),
        ),
        const SizedBox(height: Space.sm),
        _Advanced(
          device: m.capability,
          selected: target,
          onPick: (v) => setState(() => _picked = v),
        ),
      ],
      Downloading(:final progress, :final bytesReceived, :final totalBytes) => [
        quiet(
          m.model == null
              ? ''
              : '${m.model!.name} (${m.model!.tier.label}) · '
                    '${s.paused ? 'Paused' : 'Downloading'}',
        ),
        const SizedBox(height: Space.sm),
        LinearProgressIndicator(
          value: progress,
          semanticsLabel: 'Built-in AI download',
        ),
        const SizedBox(height: Space.sm),
        Text(
          '${(progress * 100).floor()}% · ${formatBytes(bytesReceived)} of '
          '${formatBytes(totalBytes)}',
          style: text.labelLarge,
        ),
        const SizedBox(height: Space.md),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          children: [
            DeskButton(
              label: s.paused ? 'Resume' : 'Pause',
              icon: s.paused ? Icons.play_arrow : Icons.pause,
              primary: true,
              onPressed: s.paused ? m.resume : m.pause,
            ),
            DeskButton(label: 'Cancel', onPressed: m.cancel),
          ],
        ),
      ],
      Verifying() => [
        quiet('Checking the downloaded files…'),
        const SizedBox(height: Space.sm),
        const LinearProgressIndicator(semanticsLabel: 'Checking files'),
      ],
      Ready() => [
        quiet(
          '${m.model?.name ?? 'Gemma'} is installed '
          '(${formatBytes(m.model?.totalBytes ?? 0)}). Decks, quizzes, '
          'audio lessons, images and the tutor use it.',
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => _delete(m),
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete from this device'),
            style: TextButton.styleFrom(foregroundColor: colors.error),
          ),
        ),
      ],
      LocalModelError(:final message) => [
        Text(message, style: text.bodyMedium!.copyWith(color: colors.error)),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: DeskButton(
            label: 'Try again',
            icon: Icons.refresh,
            primary: true,
            onPressed: () => m.download(target),
          ),
        ),
      ],
    };

    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.memory, color: colors.primary),
                const SizedBox(width: Space.sm),
                Expanded(child: Text('Built-in AI', style: text.titleMedium)),
                if (s is Ready)
                  Chip(
                    avatar: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: colors.primary,
                    ),
                    label: const Text('Ready'),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            ...body,
          ],
        ),
      ),
    );
  }
}

/// "Advanced: choose model size": other tiers, with why one is a poor fit.
class _Advanced extends StatelessWidget {
  const _Advanced({
    required this.device,
    required this.selected,
    required this.onPick,
  });
  final DeviceCapability device;
  final LocalModel selected;
  final ValueChanged<LocalModel> onPick;

  @override
  Widget build(BuildContext context) => Theme(
    data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
    child: ExpansionTile(
      tilePadding: EdgeInsets.zero,
      title: Text(
        'Advanced: choose model size',
        style: context.text.labelLarge,
      ),
      children: [
        RadioGroup<LocalModel>(
          groupValue: selected,
          onChanged: (v) => v == null ? null : onPick(v),
          child: Column(
            children: [
              for (final m in kLocalModels)
                RadioListTile<LocalModel>(
                  value: m,
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    '${m.tier.label} · ${m.name} · '
                    '${formatBytes(m.totalBytes)}',
                  ),
                  subtitle: Text(device.whyNotAdvisable(m) ?? m.blurb),
                ),
            ],
          ),
        ),
      ],
    ),
  );
}

/// Offline Kokoro voices for podcasts: install on their own (for people who
/// already have the Gemma model), see progress, remove.
class NaturalVoicesCard extends StatelessWidget {
  const NaturalVoicesCard({super.key});

  @override
  Widget build(BuildContext context) {
    final m = context.watch<LocalModelManager>();
    final text = context.text;
    final colors = context.colors;
    final s = m.voiceState;
    Widget quiet(String t) => Text(
      t,
      style: text.bodyMedium!.copyWith(color: colors.onSurfaceVariant),
    );
    final size = formatBytes(kKokoroBundle.totalBytes);
    final body = switch (s) {
      NotInstalled() => [
        quiet(
          'Podcasts sound like a real conversation, with two natural voices '
          'made on this device. $size, works offline.',
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: DeskButton(
            label: 'Install Natural Voices',
            icon: Icons.record_voice_over_outlined,
            primary: !m.isReady,
            onPressed: m.installNaturalVoicesOnly,
          ),
        ),
      ],
      CheckingStorage() || Verifying() => [
        quiet(m.voicePendingReason ?? 'Setting up natural voices…'),
        const SizedBox(height: Space.sm),
        const LinearProgressIndicator(semanticsLabel: 'Setting up voices'),
      ],
      Downloading(:final progress, :final bytesReceived, :final totalBytes) => [
        quiet('Downloading natural voices'),
        const SizedBox(height: Space.sm),
        LinearProgressIndicator(
          value: progress,
          semanticsLabel: 'Natural voices download',
        ),
        const SizedBox(height: Space.sm),
        Text(
          '${(progress * 100).floor()}% · ${formatBytes(bytesReceived)} of '
          '${formatBytes(totalBytes)}',
          style: text.labelLarge,
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: DeskButton(label: 'Cancel', onPressed: m.cancelNaturalVoices),
        ),
      ],
      Ready() => [
        quiet(
          'Installed. New podcasts are voiced by Jill and Jack on this '
          'device.',
        ),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () async {
              final ok = await confirmAction(
                context,
                title: 'Delete the natural voices?',
                message:
                    'This frees $size. Podcasts that already have audio keep '
                    'it. New ones use the device voice until you install '
                    'the voices again.',
              );
              if (ok) await m.deleteNaturalVoices();
            },
            icon: const Icon(Icons.delete_outline),
            label: const Text('Delete from this device'),
            style: TextButton.styleFrom(foregroundColor: colors.error),
          ),
        ),
      ],
      LocalModelError(:final message) => [
        Text(message, style: text.bodyMedium!.copyWith(color: colors.error)),
        const SizedBox(height: Space.md),
        Align(
          alignment: Alignment.centerLeft,
          child: DeskButton(
            label: 'Try again',
            icon: Icons.refresh,
            primary: true,
            onPressed: m.installNaturalVoicesOnly,
          ),
        ),
      ],
    };
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Icon(Icons.record_voice_over_outlined, color: colors.primary),
                const SizedBox(width: Space.sm),
                Expanded(
                  child: Text('Natural voices', style: text.titleMedium),
                ),
                if (s is Ready)
                  Chip(
                    avatar: Icon(
                      Icons.check_circle,
                      size: 18,
                      color: colors.primary,
                    ),
                    label: const Text('Ready'),
                  ),
              ],
            ),
            const SizedBox(height: Space.sm),
            ...body,
          ],
        ),
      ),
    );
  }
}
