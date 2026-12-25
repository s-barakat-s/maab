import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../qibla_style.dart';

/// The Kaaba from the front, mirror-symmetric, inside its small circle.
///
/// Pure shapes, so it stays sharp at any size and adds nothing to the app.
class KaabaDiscPainter extends CustomPainter {
  const KaabaDiscPainter(this.style);

  final QiblaStyle style;

  static const _marble = [Color(0xFFCFC8B6), Color(0xFFFFFDF5)];
  static const _gold = [Color(0xFFA87A2C), Color(0xFFF3D793)];
  static const _door = [Color(0xFFB98836), Color(0xFFF6DC9C)];
  static const _engraving = Color(0xFF5B3E12);

  @override
  void paint(Canvas canvas, Size size) {
    final r = size.shortestSide / 2;
    final circle = Rect.fromCircle(center: size.center(Offset.zero), radius: r);
    canvas.drawOval(
      circle,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: style.disc,
          stops: const [0, .62, 1],
        ).createShader(circle),
    );
    canvas.save();
    canvas.translate(circle.center.dx, circle.center.dy - r * .5885);
    // From here on the Kaaba is 100 wide and 108 high, with x = 0 in the middle.
    canvas.scale(r * 1.1 / 100);
    canvas.drawOval(
      Rect.fromCenter(center: const Offset(0, 109), width: 112, height: 9),
      Paint()
        ..color = style.kaabaShadow
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 3),
    );
    _paintKaaba(canvas);
    canvas.restore();
    canvas.drawCircle(
      circle.center,
      r - .6,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = style.dark ? 1.3 : 1.6
        ..color = style.discRim,
    );
  }

  /// Dark, light, dark across [rect], so both halves always match.
  static Paint _mirrored(Rect rect, List<Color> colors) => Paint()
    ..shader = LinearGradient(
      colors: [colors[0], colors[1], colors[0]],
    ).createShader(rect);

  void _paintKaaba(Canvas canvas) {
    const base = Rect.fromLTWH(-54, 103, 108, 5);
    canvas.drawRRect(
      RRect.fromRectAndRadius(base, const Radius.circular(1)),
      _mirrored(base, _marble),
    );

    const body = Rect.fromLTRB(-50, 0, 50, 103);
    final shape = RRect.fromRectAndCorners(
      body,
      topLeft: const Radius.circular(2.4),
      topRight: const Radius.circular(2.4),
    );
    canvas.save();
    canvas.clipRRect(shape);
    canvas.drawRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [Color(0xFF2B2A26), Color(0xFF191916), Color(0xFF0B0B0A)],
          stops: [0, .3, 1],
        ).createShader(body),
    );
    canvas.drawRect(
      body,
      Paint()
        ..shader = const LinearGradient(
          colors: [
            Color(0x80000000),
            Color(0x00000000),
            Color(0x12FFFFFF),
            Color(0x00000000),
            Color(0x80000000),
          ],
          stops: [0, .22, .5, .78, 1],
        ).createShader(body),
    );
    // The folds of the kiswah.
    final fold = Paint()
      ..strokeWidth = .7
      ..color = const Color(0x0BFFFFFF);
    for (var x = 2.5; x < 50; x += 5) {
      canvas.drawLine(Offset(x, 0), Offset(x, 103), fold);
      canvas.drawLine(Offset(-x, 0), Offset(-x, 103), fold);
    }
    canvas.drawRect(
      const Rect.fromLTWH(-50, 0, 100, 1.5),
      Paint()..color = const Color(0x29FFFFFF),
    );
    _paintBelt(canvas);
    _paintDoor(canvas);
    canvas.restore();
  }

  void _paintBelt(Canvas canvas) {
    const belt = Rect.fromLTWH(-50, 23, 100, 12.5);
    final gold = _mirrored(belt, _gold);
    final line = Paint()..color = _engraving;
    canvas.drawRect(belt, gold);
    canvas.drawRect(const Rect.fromLTWH(-50, 25, 100, .8), line);
    canvas.drawRect(const Rect.fromLTWH(-50, 32.7, 100, .8), line);
    final stones = Path();
    for (var i = -4; i <= 4; i++) {
      stones.addPolygon([
        Offset(i * 11.4, 26.7),
        Offset(i * 11.4 + 4, 29.25),
        Offset(i * 11.4, 31.8),
        Offset(i * 11.4 - 4, 29.25),
      ], true);
    }
    canvas.drawPath(stones, line);
    canvas.drawRect(const Rect.fromLTWH(-50, 37.6, 100, .9), gold);
  }

  void _paintDoor(Canvas canvas) {
    RRect box(double l, double t, double w, double h, double r) =>
        RRect.fromRectAndRadius(Rect.fromLTWH(l, t, w, h), Radius.circular(r));
    final door = box(-15, 44, 30, 45, 1.2);
    canvas.drawRRect(door, _mirrored(door.outerRect, _door));
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = _engraving;
    canvas.drawRRect(box(-12, 47, 24, 39, .6), line);
    final arch = Path()
      ..moveTo(-9, 63)
      ..lineTo(-9, 57)
      ..quadraticBezierTo(-8, 51.5, 0, 49.8)
      ..quadraticBezierTo(8, 51.5, 9, 57)
      ..lineTo(9, 63)
      ..close();
    canvas.drawPath(arch, Paint()..color = _engraving.withValues(alpha: .22));
    canvas.drawPath(arch, line);
    canvas.drawLine(const Offset(0, 66), const Offset(0, 86), line);
    canvas.drawRRect(box(-9, 68, 6.8, 15.5, .6), line);
    canvas.drawRRect(box(2.2, 68, 6.8, 15.5, .6), line);
  }

  @override
  bool shouldRepaint(KaabaDiscPainter old) => old.style != style;
}

/// Two quiet rings that leave the Kaaba once, on arrival. They stay above the
/// horizon.
class ArrivalRipplePainter extends CustomPainter {
  const ArrivalRipplePainter({
    required this.seconds,
    required this.color,
    required this.radius,
  });

  final double seconds, radius;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    for (final delay in const [.15, .37]) {
      final t = (seconds - delay) / 1.35;
      if (t <= 0 || t >= 1) continue;
      canvas.drawArc(
        Rect.fromCircle(
          center: size.center(Offset.zero),
          radius: radius + 74 * t,
        ),
        math.pi * 1.02,
        math.pi * .96,
        false,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6
          ..color = color.withValues(alpha: .7 * math.pow(1 - t, 1.6)),
      );
    }
  }

  @override
  bool shouldRepaint(ArrivalRipplePainter old) =>
      old.seconds != seconds || old.color != color || old.radius != radius;
}
