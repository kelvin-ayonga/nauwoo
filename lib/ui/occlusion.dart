import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/tokens.dart';

import '../core/dark_mode.dart';
import '../domain/models.dart';
import '../theme/app_color_scheme.dart';

/// Smallest mask (as a fraction of the image) worth keeping; filters taps.
const double kMinMaskSize = 0.02;

/// Turns a drag from [a] to [b] inside a box of [size] into a normalized mask,
/// clamped to the image. Returns null if it is too small to be intentional.
OcclusionMask? maskFromDrag(Offset a, Offset b, Size size) {
  if (size.isEmpty) return null;
  double nx(double v) => (v / size.width).clamp(0.0, 1.0);
  double ny(double v) => (v / size.height).clamp(0.0, 1.0);
  final l = math.min(nx(a.dx), nx(b.dx));
  final r = math.max(nx(a.dx), nx(b.dx));
  final t = math.min(ny(a.dy), ny(b.dy));
  final bt = math.max(ny(a.dy), ny(b.dy));
  if (r - l < kMinMaskSize || bt - t < kMinMaskSize) return null;
  return OcclusionMask(l, t, r, bt);
}

Rect _rect(OcclusionMask m, Size s) => Rect.fromLTRB(
  m.left * s.width,
  m.top * s.height,
  m.right * s.width,
  m.bottom * s.height,
);

Widget _image(BuildContext context, String path) => UndoDark(
  child: Image.file(
    File(path),
    fit: BoxFit.fill,
    errorBuilder: (_, _, _) => Container(
      color: context.colors.secondaryContainer.withValues(alpha: 0.4),
      alignment: Alignment.center,
      child: Icon(
        Icons.broken_image_outlined,
        color: context.colors.onSurfaceVariant,
      ),
    ),
  ),
);

/// Review-time view: every mask hides its area ("hide all, guess one"); the
/// card's own mask is highlighted and uncovered once [revealed].
class OcclusionView extends StatelessWidget {
  const OcclusionView({
    super.key,
    required this.imagePath,
    required this.aspect,
    required this.masks,
    required this.target,
    required this.revealed,
  });
  final String imagePath;
  final double aspect;
  final List<OcclusionMask> masks;
  final int target;
  final bool revealed;

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.lg),
    child: AspectRatio(
      aspectRatio: aspect,
      child: LayoutBuilder(
        builder: (_, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          return Stack(
            children: [
              Positioned.fill(child: _image(context, imagePath)),
              for (var i = 0; i < masks.length; i++)
                if (!(revealed && i == target))
                  Positioned.fromRect(
                    rect: _rect(masks[i], size),
                    child: Container(
                      decoration: BoxDecoration(
                        color: i == target
                            ? context.colors.primary
                            : context.colors.inverseSurface,
                        border: i == target
                            ? Border.all(
                                color: context.colors.onPrimary,
                                width: 3,
                              )
                            : null,
                        borderRadius: BorderRadius.circular(Radii.xs),
                      ),
                      alignment: Alignment.center,
                      child: i == target
                          ? FittedBox(
                              child: Padding(
                                padding: EdgeInsets.all(Space.xs),
                                child: Text(
                                  '?',
                                  style: TextStyle(
                                    color: context.colors.onPrimary,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            )
                          : null,
                    ),
                  )
                else
                  Positioned.fromRect(
                    rect: _rect(masks[i], size),
                    child: Container(
                      decoration: BoxDecoration(
                        border: Border.all(
                          color: context.status.success,
                          width: 3,
                        ),
                        borderRadius: BorderRadius.circular(Radii.xs),
                      ),
                    ),
                  ),
            ],
          );
        },
      ),
    ),
  );
}

/// Editor canvas: drag on the image to draw a mask, tap a mask to edit it.
class OcclusionCanvas extends StatefulWidget {
  const OcclusionCanvas({
    super.key,
    required this.imagePath,
    required this.aspect,
    required this.masks,
    required this.onChanged,
    required this.onTapMask,
  });
  final String imagePath;
  final double aspect;
  final List<OcclusionMask> masks;
  final ValueChanged<List<OcclusionMask>> onChanged;

  /// Called with the index of the topmost mask under a tap.
  final ValueChanged<int> onTapMask;

  @override
  State<OcclusionCanvas> createState() => _OcclusionCanvasState();
}

class _OcclusionCanvasState extends State<OcclusionCanvas> {
  Offset? _start;
  Offset? _current;

  void _tap(Offset p, Size size) {
    // Topmost (last drawn) mask under the finger.
    for (var i = widget.masks.length - 1; i >= 0; i--) {
      if (_rect(widget.masks[i], size).contains(p)) {
        widget.onTapMask(i);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) => ClipRRect(
    borderRadius: BorderRadius.circular(Radii.lg),
    child: AspectRatio(
      aspectRatio: widget.aspect,
      child: LayoutBuilder(
        builder: (_, c) {
          final size = Size(c.maxWidth, c.maxHeight);
          return MouseRegion(
            cursor: SystemMouseCursors.precise,
            child: GestureDetector(
              key: const ValueKey('occlusion-canvas'),
              behavior: HitTestBehavior.opaque,
              dragStartBehavior: DragStartBehavior.down,
              onTapUp: (d) => _tap(d.localPosition, size),
              onPanStart: (d) => setState(() {
                _start = d.localPosition;
                _current = d.localPosition;
              }),
              onPanUpdate: (d) => setState(() => _current = d.localPosition),
              onPanEnd: (_) {
                final m = _start == null || _current == null
                    ? null
                    : maskFromDrag(_start!, _current!, size);
                setState(() {
                  _start = null;
                  _current = null;
                });
                if (m != null) widget.onChanged([...widget.masks, m]);
              },
              child: Stack(
                children: [
                  Positioned.fill(child: _image(context, widget.imagePath)),
                  for (var i = 0; i < widget.masks.length; i++)
                    Positioned.fromRect(
                      rect: _rect(widget.masks[i], size),
                      child: Container(
                        decoration: BoxDecoration(
                          color: context.colors.primary.withValues(alpha: 0.75),
                          border: Border.all(
                            color: context.colors.onPrimary,
                            width: 2,
                          ),
                          borderRadius: BorderRadius.circular(Radii.xs),
                        ),
                        alignment: Alignment.center,
                        child: Text(
                          '${i + 1}',
                          style: TextStyle(
                            color: context.colors.onPrimary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  if (_start != null && _current != null)
                    Positioned.fromRect(
                      rect: Rect.fromPoints(_start!, _current!),
                      child: Container(
                        decoration: BoxDecoration(
                          color: context.colors.secondary.withValues(
                            alpha: 0.4,
                          ),
                          border: Border.all(
                            color: context.colors.secondary,
                            width: 2,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          );
        },
      ),
    ),
  );
}
