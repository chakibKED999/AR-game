import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'models.dart';
import 'ui.dart';

/// Les étoiles viennent des centres des détections, même si les clichés sont distincts.
class StarMap extends StatelessWidget {
  const StarMap(
    this.round, {
    super.key,
    this.animate = false,
    this.height = 112,
  });
  final RoundState round;
  final bool animate;
  final double height;
  @override
  Widget build(BuildContext context) => Semantics(
    label: '${round.constellation} • ${round.stars.length} étoiles',
    child: SizedBox(
      height: height,
      width: double.infinity,
      child: TweenAnimationBuilder<double>(
        duration: animate ? const Duration(milliseconds: 1050) : Duration.zero,
        curve: Curves.easeOutCubic,
        tween: Tween(begin: animate ? 0.0 : 1.0, end: 1),
        builder: (context, value, _) =>
            CustomPaint(painter: Constellation(round.stars, value)),
      ),
    ),
  );
}

class Constellation extends CustomPainter {
  const Constellation(this.stars, this.progress, {this.color = gold});
  final Color color;
  final List<StarPosition> stars;
  final double progress;

  /// Deux objets centrés sur deux photos peuvent tomber au même endroit.
  /// On écarte les étoiles trop proches pour qu’elles restent lisibles.
  List<Offset> layout(Size size) {
    final nodes = <Offset>[];
    final sorted = stars.toList()..sort((a, b) => a.x.compareTo(b.x));
    final gap = size.height * (size.height < 50 ? .31 : .39);
    for (final item in sorted) {
      final desired = Offset(
        size.width * (.09 + item.x * .82),
        size.height * (.17 + item.y * .66),
      );
      var p = desired;
      var best = double.infinity;
      if (nodes.any((other) => (other - p).distance < gap)) {
        for (var row = 0; row <= 6; row++) {
          for (var col = 0; col <= 12; col++) {
            final trial = Offset(
              size.width * (.1 + col / 15),
              size.height * (.2 + row * .1),
            );
            final distance = (trial - desired).distance;
            if (distance < best &&
                nodes.every((e) => (e - trial).distance >= gap)) {
              best = distance;
              p = trial;
            }
          }
        }
      }
      nodes.add(p);
    }
    return nodes;
  }

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(72);
    final dust = Paint();
    for (var i = 0; i < 42; i++) {
      final p = Offset(
        random.nextDouble() * size.width,
        random.nextDouble() * size.height,
      );
      canvas.drawCircle(
        p,
        random.nextDouble() * size.height * .012,
        dust..color = lilac.withValues(alpha: random.nextDouble() * .65),
      );
    }
    final nodes = layout(size);
    final scale = size.height / 115;
    for (var i = 0; i < nodes.length; i++) {
      final p = nodes[i];
      final grow = (progress * nodes.length - i).clamp(0.0, 1.0);
      if (i > 0) {
        canvas.drawLine(
          nodes[i - 1],
          Offset.lerp(nodes[i - 1], p, grow)!,
          Paint()
            ..color = color
            ..strokeWidth = math.max(1, 1.8 * scale),
        );
      }
      canvas.drawCircle(
        p,
        22 * scale * grow,
        Paint()
          ..color = color.withValues(alpha: .48)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 15 * scale),
      );
      final star = Path();
      for (var j = 0; j < 8; j++) {
        final radius = (j.isEven ? 18 : 5.5) * scale * grow;
        final v = p + Offset.fromDirection(math.pi * j / 4, radius);
        if (j == 0) {
          star.moveTo(v.dx, v.dy);
        } else {
          star.lineTo(v.dx, v.dy);
        }
      }
      canvas.drawPath(star..close(), Paint()..color = color);
      canvas.drawCircle(p, 3.5 * scale * grow, Paint()..color = snow);
    }
  }

  @override
  bool shouldRepaint(Constellation oldDelegate) =>
      stars != oldDelegate.stars ||
      progress != oldDelegate.progress ||
      color != oldDelegate.color;
}
