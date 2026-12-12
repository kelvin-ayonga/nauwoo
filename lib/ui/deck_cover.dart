import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../core/tokens.dart';

/// A calm drawn cover for a deck: soft contour lines in the app's slate blues, always
/// the same for the same [seed] so a deck keeps its look.
class DeckCover extends StatelessWidget {
  const DeckCover({super.key, required this.seed, this.height = 150, this.tag});
  final String seed;
  final double height;

  /// Small label over the bottom-left corner, e.g. "PDF / Ecology".
  final String? tag;

  @override
  Widget build(BuildContext context) => ExcludeSemantics(
    child: ClipRRect(
      borderRadius: BorderRadius.circular(Radii.sm),
      child: SizedBox(
        height: height,
        width: double.infinity,
        child: Stack(
          fit: StackFit.expand,
          children: [
            CustomPaint(painter: _ContourPainter(seed.hashCode)),
            if (tag != null)
              Positioned(
                left: 12,
                bottom: 12,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: Space.compact,
                    vertical: Space.xs,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xF2FAFBFC),
                    borderRadius: BorderRadius.circular(Radii.xs),
                  ),
                  child: Text(
                    tag!,
                    style: mono(size: 11, color: const Color(0xFF2D4B70)),
                  ),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ContourPainter extends CustomPainter {
  _ContourPainter(this.seed);
  final int seed;

  @override
  void paint(Canvas canvas, Size size) {
    final rnd = math.Random(seed);
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFF4F719C),
    );
    // Broad patches of lighter and darker ground.
    for (var i = 0; i < 7; i++) {
      final c = Offset(
        rnd.nextDouble() * size.width,
        rnd.nextDouble() * size.height,
      );
      canvas.drawOval(
        Rect.fromCenter(
          center: c,
          width: size.width * (0.25 + rnd.nextDouble() * 0.4),
          height: size.height * (0.6 + rnd.nextDouble() * 0.8),
        ),
        Paint()
          ..color =
              (i.isEven ? const Color(0xFF6A8DB5) : const Color(0xFF3A5F8A))
                  .withValues(alpha: 0.45)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 28),
      );
    }
    // Winding lines, like channels seen from above.
    for (var i = 0; i < 16; i++) {
      final y0 = rnd.nextDouble() * size.height;
      final path = Path()..moveTo(-10, y0);
      var x = -10.0;
      var y = y0;
      while (x < size.width + 10) {
        final dx = 40 + rnd.nextDouble() * 60;
        final dy = (rnd.nextDouble() - 0.5) * size.height * 0.7;
        path.cubicTo(
          x + dx * 0.4,
          y + dy,
          x + dx * 0.7,
          y - dy * 0.6,
          x + dx,
          y + dy * 0.3,
        );
        x += dx;
        y = (y + dy * 0.3).clamp(-20.0, size.height + 20);
      }
      canvas.drawPath(
        path,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 0.8 + rnd.nextDouble() * 2.2
          ..strokeCap = StrokeCap.round
          ..color =
              (rnd.nextBool()
                      ? const Color(0xFFC6D9EE)
                      : const Color(0xFF9DB6D3))
                  .withValues(alpha: 0.35 + rnd.nextDouble() * 0.4),
      );
    }
  }

  @override
  bool shouldRepaint(_ContourPainter old) => old.seed != seed;
}
