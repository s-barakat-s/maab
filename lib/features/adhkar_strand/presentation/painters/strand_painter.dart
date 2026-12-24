import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../../tasbeeh/domain/misbaha_geometry.dart';
import '../../../tasbeeh/presentation/painters/misbaha_assets.dart';
import '../../domain/strand_motion.dart';
import '../controllers/wird_controller.dart';

/// Paints the reading strand, the wird strand on top and the final misbaha.
class StrandPainter extends CustomPainter {
  StrandPainter({
    required this.c,
    required this.assets,
    required this.dark,
    required this.ink,
    required this.dx,
    required this.dy,
  }) : super(repaint: c);

  final WirdController c;
  final MisbahaAssets assets;
  final bool dark;
  final Color ink;
  final double dx;

  /// Vertical shift of the reading strand on tall screens.
  final double dy;

  Color get _string => dark
      ? const Color.fromRGBO(217, 182, 107, 1)
      : const Color.fromRGBO(150, 112, 44, 1);

  Color _glow(double x) => Color.lerp(
    Color(c.previousStyle.glow),
    Color(c.style.glow),
    c.blendAt(x),
  )!;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(dx, 0);
    final end = c.ending;
    if (end != null) return _ending(canvas, end);
    _wirdStrand(canvas);

    canvas.save();
    canvas.translate(0, dy);
    canvas.drawCircle(
      Offset(Strand.centerX, c.apex + Strand.radius),
      Strand.radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7
        ..color = _string.withAlpha(217),
    );
    canvas.restore();

    final s = c.sprites();
    // The flying bead leaves the shifted area for the top of the screen.
    double shift(double y) =>
        dy *
        Misbaha.clamp01((y - Strand.topY) / (Strand.apexBeads - Strand.topY));
    for (final l in s.lights) {
      _spot(
        canvas,
        l.x,
        l.y + shift(l.y),
        l.r * 1.7,
        _glow(l.x),
        l.opacity,
        BlendMode.srcOver,
      );
      if (dark) {
        _spot(
          canvas,
          l.x,
          l.y + shift(l.y),
          l.r * .7,
          const Color(0xFFFFFFFF),
          l.opacity * .7,
          BlendMode.srcOver,
        );
      }
    }
    for (final b in s.beads) {
      _shadow(canvas, b.x, b.y + shift(b.y), b.r, b.opacity * b.shadow);
    }
    for (final b in s.beads) {
      _bead(canvas, b.x, b.y + shift(b.y), b.r, b.opacity);
      if (b.glow > .02) _shine(canvas, b.x, b.y + shift(b.y), b.r, b.glow);
    }
  }

  void _wirdStrand(Canvas canvas) {
    final slots = c.wird.slots;
    final done = c.done;
    final right = Strand.slotX(0, slots), left = Strand.slotX(slots - 1, slots);
    canvas.drawLine(
      Offset(left - 6, Strand.topY),
      Offset(right + 6, Strand.topY),
      Paint()
        ..strokeWidth = 1
        ..color = _string.withAlpha(120),
    );
    for (var i = 0; i < slots; i++) {
      final x = Strand.slotX(i, slots);
      if (i < done) {
        final pop = i == done - 1 ? c.landing : 0.0;
        if (pop > 0) {
          _spot(
            canvas,
            x,
            Strand.topY,
            22 * pop + 6,
            _glow(x),
            .8 * (1 - pop),
            BlendMode.srcOver,
          );
        }
        _bead(
          canvas,
          x,
          Strand.topY,
          Strand.slotRadius * (1 + .7 * math.sin(math.pi * pop)),
          1,
        );
      } else {
        final now = i == c.step.slot;
        canvas.drawCircle(
          Offset(x, Strand.topY),
          now ? 3.4 : 2.4,
          Paint()
            ..color = Color.alphaBlend(
              ink.withAlpha(now ? 230 : 95),
              dark ? const Color(0xFF0A2620) : const Color(0xFFE6EEE0),
            ),
        );
      }
    }
  }

  void _ending(Canvas canvas, double t) {
    final slots = c.wird.slots;
    final b = WirdEnding.bend(t);
    final flat =
        math.max(
          40.0,
          Strand.slotX(0, slots) - Strand.slotX(slots - 1, slots),
        ) +
        12;
    final fade = 1 - Misbaha.easeInOut(0, .6, t);
    if (fade > 0) {
      canvas.drawCircle(
        Offset(Strand.centerX, c.apex + dy + Strand.radius),
        Strand.radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.7
          ..color = _string.withAlpha((217 * fade).round()),
      );
    }
    canvas.translate(0, dy * b);
    final path = Path();
    for (var i = 0; i <= 72; i++) {
      final q = WirdEnding.point(i / 72 - .5, b, flat);
      i == 0 ? path.moveTo(q.x, q.y) : path.lineTo(q.x, q.y);
    }
    canvas.drawPath(
      path,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = _string.withAlpha(Misbaha.lerp(120, 217, b).round()),
    );
    final r = Misbaha.logLerp(
      Strand.slotRadius,
      WirdEnding.beadRadius(slots),
      b,
    );
    final at = [
      for (var i = 0; i < slots; i++)
        WirdEnding.point(WirdEnding.u(i, slots, b, flat), b, flat),
    ];
    for (final q in at) {
      _shadow(canvas, q.x, q.y, r, b);
    }
    for (final q in at) {
      _bead(canvas, q.x, q.y, r, 1);
    }
    final wave = WirdEnding.sweep(t);
    if (wave != null) {
      for (final q in at) {
        final e = (math.pi - q.tangent.abs() - wave) / .42;
        final a = math.exp(-e * e) * WirdEnding.sweepStrength(t);
        if (a > .02) _shine(canvas, q.x, q.y, r, a);
      }
    }
    final im = WirdEnding.imam(t);
    if (im > 0) {
      final u = math.max(12.0, WirdEnding.beadRadius(slots));
      final rect = Rect.fromLTWH(-2.5 * u, -u, 5 * u, 11 * u);
      canvas.save();
      canvas.translate(
        Strand.centerX,
        WirdEnding.circleTop + 2 * WirdEnding.circleRadius - 16 * (1 - im),
      );
      canvas.rotate(WirdEnding.hang(t));
      _draw(
        canvas,
        assets.imamShadow,
        rect.translate(0, .4 * u),
        Paint()
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(
            dark
                ? Color.fromRGBO(0, 0, 0, .55 * im)
                : Color.fromRGBO(60, 45, 10, .30 * im),
            BlendMode.srcIn,
          ),
      );
      _draw(canvas, assets.imams[c.style]!, rect, _faded(im));
      canvas.restore();
    }
  }

  // --- primitives --------------------------------------------------------------
  void _bead(Canvas canvas, double x, double y, double r, double opacity) {
    final k = c.blendAt(x);
    // The bead dips a little while its material changes.
    final q = r * 1.03 * (1 - .14 * math.sin(math.pi * k));
    final rect = Rect.fromLTRB(x - q, y - q, x + q, y + q);
    if (k < 1) {
      _draw(canvas, assets.beads[c.previousStyle]!, rect, _faded(opacity));
    }
    if (k > 0) _draw(canvas, assets.beads[c.style]!, rect, _faded(opacity * k));
  }

  void _shadow(Canvas canvas, double x, double y, double r, double a) {
    final glow = _glow(x);
    if (dark) {
      _spot(canvas, x, y + r * .55, r * 1.4, const Color(0xFF000000), .55 * a);
      _spot(canvas, x, y + r * 1.15, r * 1.15, glow, .20 * a);
    } else {
      _spot(canvas, x, y + r * .62, r * 1.35, const Color(0xFF142E24), .26 * a);
      _spot(canvas, x, y + r * 1.25, r * 1.05, glow, .34 * a);
    }
  }

  void _shine(Canvas canvas, double x, double y, double r, double a) => dark
      ? _spot(canvas, x, y, r * 1.7, _glow(x), .85 * a, BlendMode.plus)
      : _spot(canvas, x, y, r * 1.05, const Color(0xFFFFFFFF), .55 * a);

  void _spot(
    Canvas canvas,
    double x,
    double y,
    double radius,
    Color color,
    double opacity, [
    BlendMode blend = BlendMode.srcOver,
  ]) {
    if (opacity <= .004) return;
    _draw(
      canvas,
      assets.softLight,
      Rect.fromLTRB(x - radius, y - radius, x + radius, y + radius),
      Paint()
        ..filterQuality = FilterQuality.low
        ..blendMode = blend
        ..colorFilter = ColorFilter.mode(
          color.withAlpha((opacity.clamp(0, 1) * 255).round()),
          BlendMode.srcIn,
        ),
    );
  }

  static Paint _faded(double opacity) => Paint()
    ..filterQuality = FilterQuality.medium
    ..color = Color.fromRGBO(0, 0, 0, Misbaha.clamp01(opacity));

  static void _draw(Canvas canvas, ui.Image image, Rect to, Paint paint) =>
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        to,
        paint,
      );

  @override
  bool shouldRepaint(StrandPainter old) => true;
}
