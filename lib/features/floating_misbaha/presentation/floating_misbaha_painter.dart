import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../tasbeeh/domain/bead_style.dart';
import '../../tasbeeh/domain/misbaha_geometry.dart';
import '../../tasbeeh/presentation/painters/misbaha_assets.dart';
import '../../tasbeeh/presentation/widgets/tasbeeh_theme.dart';
import '../domain/floating_motion.dart';
import 'floating_misbaha_controller.dart';

/// Draws the bead, its ring and the small misbaha. The dhikr line and the
/// buttons are widgets above it.
class FloatingMisbahaPainter extends CustomPainter {
  FloatingMisbahaPainter({
    required this.c,
    required this.assets,
    required this.style,
    required this.dark,
    required this.center,
    required this.handleOpacity,
  }) : theme = TasbeehTheme.of(dark: dark),
       super(repaint: c);

  final FloatingMisbahaController c;
  final MisbahaAssets assets;
  final BeadStyle style;
  final bool dark;
  final TasbeehTheme theme;
  final Offset Function() center;
  final double handleOpacity;

  static const _ink = Color(0xFF142E24), _black = Color(0xFF000000);

  @override
  void paint(Canvas canvas, Size size) {
    final wake = c.wake, open = c.open, o = center();
    final squeeze = 1 - .06 * c.press * (1 - open);
    canvas.save();
    canvas.translate(o.dx, o.dy);
    canvas.scale(squeeze);

    final plate = Misbaha.lerp(FloatingMotion.plate, FloatingMotion.disc, open);
    final shown = Misbaha.clamp01(wake * 1.6 - .3);
    final small = 1 - Misbaha.easeInOut(0, .45, open);

    // Shadow and plate. The shadow ends inside the window, which would cut it.
    final body = Misbaha.lerp(FloatingMotion.restBead, plate, wake);
    _spot(
      canvas,
      0,
      body * .10,
      body * Misbaha.lerp(1.22, 1.14, open),
      dark ? _black : _ink,
      (dark ? .85 : .55) * (.5 + .5 * wake),
    );
    if (shown > 0) {
      final r = Misbaha.lerp(FloatingMotion.restBead, plate, wake);
      canvas.drawCircle(
        Offset.zero,
        r,
        Paint()
          ..color = (dark ? const Color(0xFF0A1E19) : const Color(0xFFFFFEFA))
              .withValues(alpha: shown),
      );
      canvas.drawCircle(
        Offset.zero,
        r - .5,
        Paint()
          ..style = PaintingStyle.stroke
          ..color = (dark ? const Color(0xFFFFFFFF) : const Color(0xFF12342A))
              .withValues(alpha: (dark ? .12 : .08) * shown),
      );
    }

    if (small > 0) _ringAndBead(canvas, wake, small, shown);
    if (open > .02) _misbaha(canvas, open);
    _number(canvas, wake, open);
    canvas.restore();
  }

  // --- one bead -----------------------------------------------------------
  void _ringAndBead(Canvas canvas, double wake, double alpha, double shown) {
    final a = alpha * shown;
    if (a > 0) {
      final light = c.light;
      if (light != null) {
        final k = math.sin(light * math.pi);
        _spot(
          canvas,
          0,
          0,
          40 + 40 * light,
          Color(style.glow),
          .75 * k * alpha,
        );
      }
      final line = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = FloatingMotion.ringWidth
        ..strokeCap = StrokeCap.round
        ..color = theme.text.withValues(alpha: .12 * a);
      canvas.drawCircle(Offset.zero, FloatingMotion.ringRadius, line);
      final share = c.ring;
      if (share > .002) {
        line.color = Color(style.glow).withValues(alpha: a);
        canvas.drawArc(
          Rect.fromCircle(
            center: Offset.zero,
            radius: FloatingMotion.ringRadius,
          ),
          -math.pi / 2,
          2 * math.pi * math.min(1, share),
          false,
          line,
        );
      }
    }

    // The strand slides past a round window, one bead per tap. The window is
    // dark in both themes, so the white number stays readable.
    final r = Misbaha.lerp(FloatingMotion.restBead, FloatingMotion.bead, wake);
    final op = alpha * Misbaha.lerp(handleOpacity, 1, wake);
    final f = c.slide - c.slide.floorToDouble();
    if (f < .001 || f > .999) {
      _bead(canvas, 0, 0, r, op);
      return;
    }
    canvas.save();
    canvas.clipPath(
      Path()..addOval(Rect.fromCircle(center: Offset.zero, radius: r)),
    );
    canvas.drawCircle(
      Offset.zero,
      r,
      Paint()..color = const Color(0xFF08201A).withValues(alpha: op),
    );
    canvas.drawLine(
      Offset(0, -r),
      Offset(0, r),
      Paint()
        ..strokeWidth = 1.6
        ..color = const Color(0xFFD9B66B).withValues(alpha: op),
    );
    final step = r * FloatingMotion.porthole;
    _bead(canvas, 0, -f * step, r, op);
    _bead(canvas, 0, (1 - f) * step, r, op);
    canvas.restore();
  }

  // --- the whole misbaha ----------------------------------------------------
  void _misbaha(Canvas canvas, double open) {
    final beads = c.beads;
    final show = Misbaha.easeInOut(.05, .50, open);
    final spread = Misbaha.easeOut(.08, 1, open);
    final radius = FloatingMotion.strandRadius * Misbaha.lerp(.35, 1, spread);
    final r = FloatingMotion.strandBead(beads) * Misbaha.lerp(.45, 1, spread);
    final glow = Color(style.glow);

    _spot(canvas, 0, 0, 82, glow, (dark ? .20 : .13) * show);
    canvas.drawCircle(
      Offset.zero,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.3
        ..color = _string.withValues(alpha: .9 * show),
    );

    final at = <(double, double, double)>[];
    for (var i = 1; i <= beads; i++) {
      final a = FloatingMotion.angle(i, c.progress, beads) * spread;
      at.add((radius * math.sin(a), -radius * math.cos(a), a));
    }
    for (final (x, y, _) in at) {
      _spot(
        canvas,
        x,
        y + r * .6,
        r * 1.4,
        dark ? _black : _ink,
        (dark ? .5 : .24) * show,
      );
      _spot(canvas, x, y + r * 1.2, r * 1.1, glow, (dark ? .20 : .32) * show);
    }
    for (final (x, y, _) in at) {
      _bead(canvas, x, y, r, show);
    }

    // A finished round: light leaves the top and meets at the bottom.
    final light = c.light;
    if (light != null) {
      final head = light * (math.pi + 1);
      for (final (x, y, a) in at) {
        var d = a.abs() % (2 * math.pi);
        d = math.min(d, 2 * math.pi - d);
        final e = (d - head + .5) / .45;
        final k = math.exp(-e * e) * show;
        if (k < .02) continue;
        if (dark) {
          _spot(canvas, x, y, r * 2, glow, .9 * k, BlendMode.plus);
        } else {
          _spot(canvas, x, y, r * 1.2, const Color(0xFFFFFFFF), .7 * k);
        }
      }
    }
  }

  // --- number ---------------------------------------------------------------
  void _number(Canvas canvas, double wake, double open) {
    final alpha = Misbaha.clamp01(wake * 2 - 1);
    if (alpha <= 0) return;
    final grow = Misbaha.easeInOut(0, .8, open);
    final digits = '${c.count}';
    final fit = digits.length > 3 ? .72 : (digits.length > 2 ? .84 : 1.0);
    final size = Misbaha.lerp(20, 52, grow) * fit;
    final color = Color.lerp(
      const Color(0xFFFFFFFF),
      theme.text,
      Misbaha.easeInOut(.1, .5, open),
    )!;
    final text = TextPainter(
      text: TextSpan(
        text: digits,
        style: theme
            .number(
              size,
              weight: grow > .5 ? FontWeight.w500 : FontWeight.w600,
              color: color.withValues(alpha: alpha),
            )
            .copyWith(
              shadows: open < .5
                  ? [
                      Shadow(
                        color: Color.fromRGBO(
                          0,
                          20,
                          14,
                          .7 * alpha * (1 - 2 * open),
                        ),
                        blurRadius: 5,
                        offset: const Offset(0, 1),
                      ),
                    ]
                  : null,
            ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    canvas.save();
    canvas.translate(0, Misbaha.lerp(5, -24, grow));
    canvas.scale(1 + .10 * math.sin(c.pulse * math.pi) * (1 - .5 * open));
    text.paint(canvas, Offset(-text.width / 2, -text.height / 2));
    canvas.restore();
    text.dispose();
  }

  // --- helpers ------------------------------------------------------------
  Color get _string => dark ? const Color(0xFFD9B66B) : const Color(0xFF96702C);

  void _bead(Canvas canvas, double x, double y, double r, double opacity) {
    if (opacity <= .004) return;
    final q = r * 1.03; // bead_*.png has a 3 % margin
    _draw(
      canvas,
      assets.beads[style]!,
      Rect.fromLTRB(x - q, y - q, x + q, y + q),
      Paint()
        ..filterQuality = FilterQuality.medium
        ..color = Color.fromRGBO(0, 0, 0, Misbaha.clamp01(opacity)),
    );
  }

  void _spot(
    Canvas canvas,
    double x,
    double y,
    double r,
    Color color,
    double opacity, [
    BlendMode blend = BlendMode.srcOver,
  ]) {
    if (opacity <= .004) return;
    _draw(
      canvas,
      assets.softLight,
      Rect.fromLTRB(x - r, y - r, x + r, y + r),
      Paint()
        ..filterQuality = FilterQuality.low
        ..blendMode = blend
        ..colorFilter = ColorFilter.mode(
          color.withValues(alpha: Misbaha.clamp01(opacity)),
          BlendMode.srcIn,
        ),
    );
  }

  static void _draw(Canvas canvas, ui.Image image, Rect to, Paint paint) =>
      canvas.drawImageRect(
        image,
        Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
        to,
        paint,
      );

  @override
  bool shouldRepaint(FloatingMisbahaPainter old) =>
      old.style != style ||
      old.dark != dark ||
      old.handleOpacity != handleOpacity ||
      old.c != c ||
      old.center != center;
}
