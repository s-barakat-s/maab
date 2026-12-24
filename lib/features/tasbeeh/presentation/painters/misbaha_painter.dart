import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';

import '../../domain/bead_style.dart';
import '../../domain/misbaha_geometry.dart';
import 'misbaha_assets.dart';

/// Draws one [MisbahaFrame]. Holds no state and no animation of its own.
class MisbahaPainter extends CustomPainter {
  MisbahaPainter({
    required this.frame,
    required this.assets,
    required this.dark,
    required this.style,
    this.previousStyle,
    this.styleBlend = 1,
    this.sweep,
    this.sweepStrength = 1,
    this.dx = 0,
  });

  final MisbahaFrame frame;
  final MisbahaAssets assets;
  final bool dark;
  final BeadStyle style;
  final BeadStyle? previousStyle;
  final double styleBlend;

  /// Angular position of the light wave, measured from the imam. Null = off.
  final double? sweep;
  final double sweepStrength;

  /// Horizontal shift when the design space is wider than 390.
  final double dx;

  /// bead_*.png contains the bead plus a 3 % margin.
  static const double _beadScale = 1.03;

  /// imam_*.png is 5 x 11 imam units; the string passes at (2.5, 1.0).
  static const double _imamW = 5, _imamH = 11, _imamAnchorX = 2.5, _imamAnchorY = 1;

  static final Paint _image = Paint()..filterQuality = FilterQuality.medium;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.translate(dx, 0);
    final r = frame.beadRadius;
    final center = Offset(Misbaha.centerX, frame.centerY);

    // 1. string
    canvas.save();
    canvas.clipRect(Rect.fromLTRB(-dx, 0, size.width - dx, frame.stringBottom));
    canvas.drawCircle(
      center,
      frame.radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = math.max(1, r * .055)
        ..color = dark
            ? const Color.fromRGBO(217, 182, 107, .85)
            : const Color.fromRGBO(150, 112, 44, .85),
    );
    canvas.restore();

    // 2. shadow and coloured light under every bead
    final glow = Color.lerp(
      Color((previousStyle ?? style).glow),
      Color(style.glow),
      styleBlend,
    )!;
    for (final b in frame.beads) {
      if (dark) {
        _spot(
          canvas,
          b.x,
          b.y + r * .55,
          r * 1.4,
          const Color(0xFF000000),
          .55 * b.opacity,
        );
        _spot(canvas, b.x, b.y + r * 1.15, r * 1.15, glow, .20 * b.opacity);
      } else {
        _spot(
          canvas,
          b.x,
          b.y + r * .62,
          r * 1.35,
          const Color(0xFF142E24),
          .26 * b.opacity,
        );
        _spot(canvas, b.x, b.y + r * 1.25, r * 1.05, glow, .34 * b.opacity);
      }
    }

    // 3. beads
    for (final b in frame.beads) {
      final q = r * _beadScale;
      final rect = Rect.fromLTRB(b.x - q, b.y - q, b.x + q, b.y + q);
      _styled(canvas, assets.beads, rect, b.opacity);
    }

    // 4. light wave
    final wave = sweep;
    if (wave != null) {
      for (final b in frame.beads) {
        var d = (b.angle - math.pi / 2).abs() % (2 * math.pi);
        d = math.min(d, 2 * math.pi - d);
        final e = (d - wave) / .42;
        final a = math.exp(-e * e) * sweepStrength;
        if (a < .02) continue;
        if (dark) {
          _spot(canvas, b.x, b.y, r * 1.7, glow, .85 * a, BlendMode.plus);
        } else {
          _spot(canvas, b.x, b.y, r * 1.05, const Color(0xFFFFFFFF), .55 * a);
        }
      }
    }

    // 5. imam and tassel, always hanging down
    final imam = frame.imam;
    if (imam != null && imam.opacity > 0) {
      final u = frame.imamUnit;
      final rect = Rect.fromLTWH(
        -_imamAnchorX * u,
        -_imamAnchorY * u,
        _imamW * u,
        _imamH * u,
      );
      canvas.save();
      canvas.translate(imam.x, imam.y);
      canvas.rotate(frame.hang);
      _draw(
        canvas,
        assets.imamShadow,
        rect.translate(0, .4 * u),
        Paint()
          ..filterQuality = FilterQuality.low
          ..colorFilter = ColorFilter.mode(
            dark
                ? Color.fromRGBO(0, 0, 0, .55 * imam.opacity)
                : Color.fromRGBO(60, 45, 10, .30 * imam.opacity),
            BlendMode.srcIn,
          ),
      );
      _styled(canvas, assets.imams, rect, imam.opacity);
      canvas.restore();
    }
  }

  void _styled(
    Canvas canvas,
    Map<BeadStyle, ui.Image> images,
    Rect rect,
    double opacity,
  ) {
    final before = previousStyle;
    if (before != null && before != style && styleBlend < 1) {
      _draw(canvas, images[before]!, rect, _faded(opacity));
      _draw(canvas, images[style]!, rect, _faded(opacity * styleBlend));
    } else {
      _draw(canvas, images[style]!, rect, _faded(opacity));
    }
  }

  static Paint _faded(double opacity) => opacity >= 1
      ? _image
      : (Paint()
          ..filterQuality = FilterQuality.medium
          ..color = Color.fromRGBO(0, 0, 0, Misbaha.clamp01(opacity)));

  static void _draw(Canvas canvas, ui.Image image, Rect to, Paint paint) {
    canvas.drawImageRect(
      image,
      Rect.fromLTWH(0, 0, image.width.toDouble(), image.height.toDouble()),
      to,
      paint,
    );
  }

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

  /// A new painter is only built when the controller ticks.
  @override
  bool shouldRepaint(MisbahaPainter oldDelegate) => true;
}
