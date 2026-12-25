import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../qibla_style.dart';

/// Shows how to move the phone: a small phone walks along a lying figure of
/// eight and leaves a fading trace.
class CalibrationPainter extends CustomPainter {
  const CalibrationPainter({required this.style, required this.turns});

  final QiblaStyle style;

  /// Loops since the start; null draws the shape alone, for reduced motion.
  final double? turns;

  static const size = Size(248, 132);
  static const _reach = 104.0, _trace = .42, _steps = 56;

  static Offset _at(double t) {
    final a = t * 2 * math.pi, d = 1 + math.pow(math.sin(a), 2);
    return Offset(
      math.cos(a) / d * _reach,
      math.sin(a) * math.cos(a) / d * _reach * 1.15,
    );
  }

  static final _path = () {
    final path = Path();
    for (var i = 0; i < 120; i++) {
      final p = _at(i / 120);
      i == 0 ? path.moveTo(p.dx, p.dy) : path.lineTo(p.dx, p.dy);
    }
    return path..close();
  }();

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(size.width / 2, size.height / 2);
    final pen = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 3
      ..color = style.onSky.withValues(alpha: .20);
    canvas.drawPath(_path, pen);
    final head = turns ?? .125;
    if (turns != null) {
      pen
        ..strokeWidth = 4
        ..strokeCap = StrokeCap.butt;
      for (var i = 0; i < _steps; i++) {
        final t = head - _trace * (1 - i / _steps);
        if (t < 0) continue;
        // Each piece reaches a little into the next, so no seams show.
        final next = t + _trace / _steps;
        pen.color = style.onSky.withValues(
          alpha: math.pow((i + 1) / _steps, 1.5).toDouble(),
        );
        canvas.drawLine(_at(t), _at(next), pen);
      }
    }
    canvas.save();
    final p = _at(head);
    canvas.translate(p.dx, p.dy);
    canvas.rotate(math.sin(head * 4 * math.pi) * .5);
    final frame = RRect.fromRectAndRadius(
      Rect.fromCenter(center: Offset.zero, width: 24, height: 44),
      const Radius.circular(6),
    );
    canvas.drawRRect(frame, Paint()..color = style.onSky);
    canvas.drawRRect(
      frame.deflate(2.5),
      Paint()..color = style.dark ? const Color(0xFF0B3A2C) : style.disc[2],
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(CalibrationPainter old) =>
      old.turns != turns || old.style != style;
}
