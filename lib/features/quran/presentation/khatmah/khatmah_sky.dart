import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_light.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';

import 'khatmah_style.dart';

/// One moment of the horizon: where it stands, and how much of it is lit.
@immutable
final class KhatmahScene {
  const KhatmahScene({
    required this.apex,
    required this.unit,
    required this.read,
    this.arc = 1,
    this.rest = 0,
    this.light = 1,
    this.held = 0,
  });

  /// Top of the line, logical pixels.
  final double apex;

  /// Logical pixels per design unit.
  final double unit;

  /// Part of the mushaf already read, 0 at the right edge to 1 at the left.
  final double read;

  /// How visible the progress is.
  final double arc;

  /// 0 the light follows the bead, 1 it rests in the middle.
  final double rest;
  final double light;

  /// The bead grows a little under the finger.
  final double held;

  double radius(double width) => math.max(600 * unit, width * .9);

  /// The bead always stays whole inside the screen.
  double _reach(double width) =>
      math.asin((width / 2 - 24 * unit) / radius(width));

  double _angle(double width) => _reach(width) * (1 - 2 * read);

  Offset bead(double width) {
    final r = radius(width), a = _angle(width);
    return Offset(width / 2 + math.sin(a) * r, apex + r - math.cos(a) * r);
  }

  /// The part of the line under [x], the other way around.
  double readAt(double x, double width) {
    final sin = ((x - width / 2) / radius(width)).clamp(-1.0, 1.0);
    return ((1 - math.asin(sin) / _reach(width)) / 2).clamp(0.0, 1.0);
  }
}

/// The sky, the horizon and the progress along it.
class KhatmahSkyPainter extends CustomPainter {
  KhatmahSkyPainter({
    required this.scene,
    required this.style,
    required this.shader,
    required this.pixels,
    super.repaint,
  });

  /// Read on every frame, so the sky moves without rebuilding a widget.
  final ValueGetter<KhatmahScene> scene;
  final KhatmahStyle style;
  final ui.FragmentShader? shader;
  final double pixels;

  static final _night = () {
    final l = HorizonLights.of(dark: true).afterPrayer;
    return (double angle) => HorizonLight(
      hot: l.hot,
      mid: l.mid,
      far: l.far,
      top: l.top,
      bottom: l.bottom,
      farAmount: l.farAmount,
      width: .74,
      stars: .5,
      angle: angle,
    );
  }();

  @override
  void paint(Canvas canvas, Size size) {
    final s = scene();
    final r = s.radius(size.width);
    final centre = Offset(size.width / 2, s.apex + r);
    final bead = s.bead(size.width);
    final glowX = ui.lerpDouble(bead.dx, centre.dx, s.rest)!;
    canvas.clipRect(Offset.zero & size);
    if (style.dark) {
      HorizonPainter(
        frames: [
          HorizonFrame(
            light: _night((glowX - centre.dx) / (size.width / 2) * .92),
            apex: s.apex,
            radius: r,
            angleScale: r / 195,
            glow: s.unit,
            power: s.light,
            details: s.light,
          ),
        ],
        shaders: [?shader],
        day: 0,
        time: 7.3,
        pixels: pixels,
      ).paint(canvas, size);
    } else {
      _pearl(canvas, size, s, centre, r, glowX);
    }
    if (s.arc > .003) _progress(canvas, size, s, centre, r, bead);
  }

  static const _deep = Color(0xFF0B7A57), _bright = Color(0xFF19A878);
  static const _ivory = Color(0xFFFBFAF6);

  void _pearl(
    Canvas canvas,
    Size size,
    KhatmahScene s,
    Offset centre,
    double r,
    double glowX,
  ) {
    final rect = Offset.zero & size;
    final span = math.max(s.apex, 60 * s.unit) + 30 * s.unit;
    final reach = r + span;
    const white = Color(0xFFFFFFFF);
    Color tint(Color c) => Color.lerp(_ivory, c, s.light)!;
    double at(double t) => (r + span * t) / reach;
    canvas
      ..drawRect(rect, Paint()..color = _ivory)
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            reach,
            [
              tint(_bright),
              tint(Color.lerp(_bright, _deep, .25)!),
              tint(Color.lerp(_bright, white, .30)!),
              tint(Color.lerp(_bright, const Color(0xFFFFFDF8), .68)!),
              tint(Color.lerp(_bright, const Color(0xFFFCFBF7), .90)!),
              _ivory,
            ],
            [at(0), at(.05), at(.16), at(.36), at(.66), 1],
          ),
      );
    // The light gathers where the reader has arrived.
    final top = Offset(
      glowX,
      centre.dy - math.sqrt(r * r - math.pow(glowX - centre.dx, 2)),
    );
    canvas
      ..drawRect(
        rect,
        Paint()
          ..shader = ui.Gradient.radial(
            top,
            150 * s.unit,
            [
              for (final a in const [.85, .42, .16, .0])
                Color.fromRGBO(255, 255, 248, a * s.light),
            ],
            const [0, .14, .44, 1],
          ),
      )
      ..drawCircle(centre, r, Paint()..color = style.ground)
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            r,
            [
              for (final a in const [.0, .06, .18])
                _bright.withValues(alpha: a * s.light),
            ],
            [1 - 46 * s.unit / r, 1 - 14 * s.unit / r, 1],
          ),
      )
      ..drawCircle(
        centre,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2 * s.unit
          ..color = white,
      );
  }

  void _progress(
    Canvas canvas,
    Size size,
    KhatmahScene s,
    Offset centre,
    double r,
    Offset bead,
  ) {
    final u = s.unit;
    final circle = Rect.fromCircle(center: centre, radius: r);
    final edge = math.asin(size.width / 2 / r) + .05;
    // With the last page the light reaches the very end of the line.
    final at = ui.lerpDouble(
      s._angle(size.width),
      -edge,
      ((s.read - .98) / .02).clamp(0.0, 1.0),
    )!;
    Color fade(Color c) => c.withValues(alpha: c.a * s.arc);
    final line = Paint()
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 8 * u;
    void arc(double from, double to, Paint paint) =>
        canvas.drawArc(circle, -math.pi / 2 + from, to - from, false, paint);
    arc(-edge, at, line..color = fade(style.track));
    if (style.dark) {
      arc(
        at,
        edge,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = 12 * u
          ..color = fade(const Color(0x998CF0C6))
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 7 * u),
      );
    }
    arc(at, edge, line..color = fade(style.lit));

    // The bead leaves together with the last page: a finished khatmah has
    // nothing left to point at.
    final shown = s.arc * ((1 - s.read) * 60).clamp(0.0, 1.0);
    if (shown <= .003) return;
    final size0 = (12 + 3 * s.held) * u;
    final ring = style.dark ? const Color(0xFF8CF0C6) : style.lit;
    canvas
      ..drawCircle(
        bead + Offset(0, style.dark ? 0 : 3 * u),
        size0 + 3 * u,
        Paint()
          ..color = (style.dark ? ring : const Color(0xFF064A38)).withValues(
            alpha: (style.dark ? .75 : .30) * shown,
          )
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, 9 * u),
      )
      ..drawCircle(
        bead,
        size0,
        Paint()..color = const Color(0xFFFFFFFF).withValues(alpha: shown),
      )
      ..drawCircle(
        bead,
        size0,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4 * u
          ..color = ring.withValues(alpha: shown),
      );
  }

  @override
  bool shouldRepaint(KhatmahSkyPainter old) =>
      old.scene != scene ||
      old.style != style ||
      old.shader != shader ||
      old.pixels != pixels;
}

/// Lends the night shader to a widget while it is on screen.
mixin KhatmahShader<T extends StatefulWidget> on State<T> {
  ui.FragmentShader? shader;

  void loadShader() {
    shader = HorizonShader.create();
    if (shader != null) return;
    HorizonShader.load().then((_) {
      if (mounted && shader == null) {
        setState(() => shader = HorizonShader.create());
      }
    });
  }

  @override
  void dispose() {
    shader?.dispose();
    super.dispose();
  }
}
