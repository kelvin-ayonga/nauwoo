import 'dart:async';

import 'package:flutter/material.dart';

import '../core/tokens.dart';

import 'package:provider/provider.dart';

import '../state/app_state.dart';
import '../theme/app_color_scheme.dart';

/// Pomodoro timer: alternating focus and break intervals.
class FocusScreen extends StatefulWidget {
  const FocusScreen({super.key});
  @override
  State<FocusScreen> createState() => _FocusScreenState();
}

class _FocusScreenState extends State<FocusScreen> {
  int _focusMin = 25;
  int _breakMin = 5;
  bool _onBreak = false;
  bool _running = false;
  int _completed = 0;
  late int _remaining = _focusMin * 60;
  Timer? _timer;

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int get _phaseSeconds => (_onBreak ? _breakMin : _focusMin) * 60;

  void _toggle() {
    if (_running) {
      _timer?.cancel();
      setState(() => _running = false);
    } else {
      setState(() => _running = true);
      _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
    }
  }

  void _tick() {
    if (_remaining > 1) {
      setState(() => _remaining--);
      return;
    }
    setState(() {
      if (!_onBreak) {
        _completed++;
        context.read<AppState>().addFocusMinutes(_focusMin);
      }
      _onBreak = !_onBreak;
      _remaining = _phaseSeconds;
    });
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _onBreak = false;
      _remaining = _focusMin * 60;
    });
  }

  void _adjust({int focus = 0, int brk = 0}) {
    if (_running) return;
    setState(() {
      _focusMin = (_focusMin + focus).clamp(5, 90);
      _breakMin = (_breakMin + brk).clamp(1, 30);
      _remaining = _phaseSeconds;
    });
  }

  @override
  Widget build(BuildContext context) {
    final wide = MediaQuery.sizeOf(context).width >= 500;
    final mm = (_remaining ~/ 60).toString().padLeft(2, '0');
    final ss = (_remaining % 60).toString().padLeft(2, '0');
    final progress = 1 - _remaining / _phaseSeconds;
    final color = _onBreak ? context.colors.primary : context.colors.secondary;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(Space.lg),
        child: Column(
          children: [
            Text(_onBreak ? 'Break' : 'Focus', style: context.text.titleLarge!),
            const SizedBox(height: Space.lg),
            SizedBox(
              width: wide ? 340 : 240,
              height: wide ? 340 : 240,
              child: Stack(
                alignment: Alignment.center,
                children: [
                  SizedBox.expand(
                    child: CircularProgressIndicator(
                      value: progress,
                      strokeWidth: 10,
                      color: color,
                      backgroundColor: context.colors.secondaryContainer
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  Text(
                    '$mm:$ss',
                    style: wide
                        ? context.text.displayLarge
                        : context.text.displayMedium,
                  ),
                ],
              ),
            ),
            const SizedBox(height: Space.lg),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconButton.filledTonal(
                  tooltip: 'Reset timer',
                  onPressed: _reset,
                  icon: const Icon(Icons.restart_alt),
                ),
                const SizedBox(width: Space.md),
                SizedBox(
                  width: 140,
                  child: FilledButton.icon(
                    onPressed: _toggle,
                    icon: Icon(_running ? Icons.pause : Icons.play_arrow),
                    label: Text(_running ? 'Pause' : 'Start'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: Space.lg),
            Text(
              'Sessions completed today: $_completed',
              style: context.text.bodyMedium!.copyWith(
                color: context.colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: Space.md),
            _Stepper(
              'Focus',
              _focusMin,
              () => _adjust(focus: -5),
              () => _adjust(focus: 5),
            ),
            _Stepper(
              'Break',
              _breakMin,
              () => _adjust(brk: -1),
              () => _adjust(brk: 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _Stepper extends StatelessWidget {
  const _Stepper(this.label, this.value, this.dec, this.inc);
  final String label;
  final int value;
  final VoidCallback dec, inc;
  @override
  Widget build(BuildContext context) => Row(
    mainAxisAlignment: MainAxisAlignment.center,
    children: [
      SizedBox(width: 64, child: Text(label, style: context.text.labelLarge)),
      IconButton(
        tooltip: 'Decrease $label',
        onPressed: dec,
        icon: const Icon(Icons.remove_circle_outline),
      ),
      SizedBox(
        width: 56,
        child: Text(
          '$value min',
          textAlign: TextAlign.center,
          style: context.text.bodyLarge,
        ),
      ),
      IconButton(
        tooltip: 'Increase $label',
        onPressed: inc,
        icon: const Icon(Icons.add_circle_outline),
      ),
    ],
  );
}
