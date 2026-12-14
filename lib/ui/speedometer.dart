import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Analog speedometer, 0 to [maxKmh] over a 270 degree sweep, with a smoothly
/// animated needle and a big digital readout in the middle.
class Speedometer extends StatelessWidget {
  const Speedometer({super.key, required this.speedKmh, this.maxKmh = 180});

  final double speedKmh;
  final double maxKmh;

  @override
  Widget build(BuildContext context) {
    final fraction = (speedKmh / maxKmh).clamp(0.0, 1.0);
    return Semantics(
      label: 'Speed ${speedKmh.round()} kilometres per hour',
      child: AspectRatio(
        aspectRatio: 1,
        child: TweenAnimationBuilder<double>(
          tween: Tween(end: fraction),
          duration: const Duration(milliseconds: 350),
          curve: Curves.easeOut,
          builder: (context, f, _) => CustomPaint(
            painter: _GaugePainter(
              fraction: f,
              maxKmh: maxKmh,
              ink: Theme.of(context).colorScheme.onSurface,
              track: Theme.of(
                context,
              ).colorScheme.onSurface.withValues(alpha: 0.15),
            ),
            // The readout sits in the open gap below the hub so the needle
            // and hub never cross the digits.
            child: Align(
              alignment: const Alignment(0, 0.62),
              child: SizedBox(
                width: 180,
                height: 140,
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        speedKmh.round().toString(),
                        style: const TextStyle(
                          fontSize: 96,
                          fontWeight: FontWeight.w900,
                          height: 1,
                        ),
                      ),
                      const Text('km/h', style: TextStyle(fontSize: 24)),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _GaugePainter extends CustomPainter {
  _GaugePainter({
    required this.fraction,
    required this.maxKmh,
    required this.ink,
    required this.track,
  });

  final double fraction, maxKmh;
  final Color ink, track;

  static const start = 3 * math.pi / 4; // 135 degrees, bottom left
  static const sweep = 3 * math.pi / 2; // 270 degrees

  Color _zone(double f) => Color.lerp(Colors.green, Colors.red, f)!;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.shortestSide / 2 - 14;
    final rect = Rect.fromCircle(center: c, radius: r);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 18
      ..strokeCap = StrokeCap.round;

    canvas.drawArc(rect, start, sweep, false, stroke..color = track);
    // Coloured progress arc, green to red.
    const steps = 60;
    for (var i = 0; i < steps; i++) {
      final a = i / steps;
      if (a >= fraction) break;
      final b = math.min((i + 1) / steps, fraction);
      canvas.drawArc(
        rect,
        start + sweep * a,
        sweep * (b - a) + 0.005,
        false,
        stroke
          ..strokeCap = StrokeCap.butt
          ..color = _zone(a),
      );
    }

    // Ticks and labels every 20 km/h.
    final tick = Paint()
      ..color = ink
      ..strokeWidth = 3;
    for (var v = 0; v <= maxKmh; v += 20) {
      final ang = start + sweep * v / maxKmh;
      final dir = Offset(math.cos(ang), math.sin(ang));
      canvas.drawLine(c + dir * (r - 22), c + dir * (r - 36), tick);
      final tp = TextPainter(
        text: TextSpan(
          text: '$v',
          style: TextStyle(
            color: ink,
            fontSize: 16,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      tp.paint(
        canvas,
        c + dir * (r - 56) - Offset(tp.width / 2, tp.height / 2),
      );
    }

    // Needle.
    final ang = start + sweep * fraction;
    final dir = Offset(math.cos(ang), math.sin(ang));
    canvas.drawLine(
      c,
      c + dir * (r - 92), // stops inside the tick labels
      Paint()
        ..color = Colors.deepOrange
        ..strokeWidth = 7
        ..strokeCap = StrokeCap.round,
    );
    canvas.drawCircle(c, 12, Paint()..color = Colors.deepOrange);
    canvas.drawCircle(c, 5, Paint()..color = ink);
  }

  @override
  bool shouldRepaint(_GaugePainter o) =>
      o.fraction != fraction || o.ink != ink || o.maxKmh != maxKmh;
}
