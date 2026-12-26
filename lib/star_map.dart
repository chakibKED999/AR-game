import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'models.dart';
import 'ui.dart';

/// Renders the Elden Ring Mobile Solar Eclipse sigil & scanned room anchor nodes.
class StarMap extends StatelessWidget {
  const StarMap(
    this.round, {
    super.key,
    this.animate = false,
    this.height = 116,
  });
  final RoundState round;
  final bool animate;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${round.constellation} • Stage ${round.phase}',
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        duration: animate ? const Duration(milliseconds: 900) : Duration.zero,
        curve: Curves.easeOutCubic,
        tween: Tween(begin: animate ? 0.0 : 1.0, end: 1),
        builder: (context, value, _) => CustomPaint(
          painter: EclipseSigilPainter(
            round.stars,
            round.phase,
            round.won,
            value,
          ),
        ),
      ),
    ),
  );
}

class EclipseSigilPainter extends CustomPainter {
  const EclipseSigilPainter(this.stars, this.phase, this.won, this.progress);
  final List<StarPosition> stars;
  final int phase;
  final bool won;
  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width * .5, size.height * .5);
    final radius = math.min(size.width, size.height) * .36 * progress;
    final haloColor = won ? brightGold : (phase >= 3 ? ember : gold);

    canvas.drawCircle(
      center,
      radius * 1.15,
      Paint()
        ..color = haloColor.withValues(alpha: .32)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 18),
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = obsidian
        ..style = PaintingStyle.fill,
    );
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..color = haloColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.4,
    );
    canvas.drawCircle(
      center,
      radius * 1.32,
      Paint()
        ..color = border
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.2,
    );

    final nodes = [
      for (final s in stars)
        Offset(
          size.width * (.12 + s.x * .76),
          size.height * (.15 + s.y * .70),
        ),
    ];
    for (var i = 0; i < nodes.length; i++) {
      final p = nodes[i];
      if (i > 0) {
        canvas.drawLine(
          nodes[i - 1],
          p,
          Paint()
            ..color = arcane.withValues(alpha: .55)
            ..strokeWidth = 1.4,
        );
      }
      canvas.drawCircle(p, 5 * progress, Paint()..color = arcane);
      canvas.drawCircle(p, 2.2 * progress, Paint()..color = snow);
    }
  }

  @override
  bool shouldRepaint(EclipseSigilPainter oldDelegate) =>
      stars != oldDelegate.stars ||
      phase != oldDelegate.phase ||
      won != oldDelegate.won ||
      progress != oldDelegate.progress;
}
