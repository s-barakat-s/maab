import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../domain/horizon_light.dart';

/// Loads `shaders/horizon.frag` once.
abstract final class HorizonShader {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  static bool get ready => _program != null;

  /// Safe to call often. If the shader cannot be loaded, plain gradients are
  /// drawn instead and the page still works.
  static Future<void> load() => _loading ??=
      ui.FragmentProgram.fromAsset('shaders/horizon.frag').then<void>(
        (p) => _program = p,
        onError: (Object e) => debugPrint('horizon.frag: $e'),
      );

  static ui.FragmentShader? create() => _program?.fragmentShader();
}

/// Draws the frames of [frames] on top of each other: normally one, two while
/// a wird opens in place.
class HorizonPainter extends CustomPainter {
  HorizonPainter({
    required this.frames,
    required this.shaders,
    required this.day,
    required this.time,
    required this.pixels,
  });

  final List<HorizonFrame> frames;

  /// One shader per frame; empty while loading.
  final List<ui.FragmentShader> shaders;

  /// 0 dark theme, 1 light theme.
  final double day;
  final double time;

  /// Device pixels per design unit.
  final double pixels;

  Rgb get _ground => day > 0 ? HorizonLight.paper : HorizonLight.ground;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..color = day > 0 ? const Color(0xFFF7F5EC) : const Color(0xFF04100E),
    );
    for (var i = 0; i < frames.length; i++) {
      final f = frames[i];
      if (f.opacity <= .002) continue;
      final paint = Paint();
      if (i < shaders.length) {
        _set(shaders[i], f, size);
        paint.shader = shaders[i];
      } else {
        _fallback(paint, f, size);
      }
      if (f.opacity < 1) {
        canvas.saveLayer(
          rect,
          Paint()..color = Color.fromRGBO(0, 0, 0, f.opacity),
        );
        canvas.drawRect(rect, paint);
        canvas.restore();
      } else {
        canvas.drawRect(rect, paint);
      }
    }
  }

  void _set(ui.FragmentShader s, HorizonFrame f, Size size) {
    var i = 0;
    void put(List<double> v) {
      for (final x in v) {
        s.setFloat(i++, x);
      }
    }

    void rgb(Rgb c) => put([c.$1, c.$2, c.$3]);

    final l = f.light;
    // The same order as the uniforms in horizon.frag.
    put([pixels, time]);
    put([f.centerX ?? size.width / 2, f.apex, f.radius]);
    put([l.angle, l.width * f.wide, f.angleScale * 390 / size.width, f.glow]);
    put([f.edge, f.power, f.skyAlpha, f.groundAlpha]);
    rgb(l.hot);
    rgb(l.mid);
    rgb(l.far);
    put([l.farAmount]);
    rgb(l.top);
    rgb(l.bottom);
    rgb(_ground);
    put([
      l.stars * f.details,
      l.starSide,
      l.rays * f.details,
      l.spark * f.details,
    ]);
    put([l.aurora * f.details, l.moon * f.details]);
    put([day, l.soft]);
  }

  /// Without the shader: the same place and colours, no fine detail.
  void _fallback(Paint paint, HorizonFrame f, Size size) {
    Color c(Rgb v, [double a = 1]) => Color.from(
      alpha: a,
      red: v.$1,
      green: v.$2,
      blue: v.$3,
      colorSpace: ui.ColorSpace.sRGB,
    );
    Rgb gamma(Rgb v) => (_g(v.$1), _g(v.$2), _g(v.$3));
    final glow = gamma(mixRgb(f.light.bottom, f.light.mid, .6 * f.power));
    final r = f.radius + 120;
    paint.shader = ui.Gradient.radial(
      Offset(f.centerX ?? size.width / 2, f.apex + f.radius),
      r,
      [
        c(gamma(_ground)),
        c(gamma(_ground)),
        c(gamma(f.light.hot)),
        c(glow),
        c(gamma(f.light.bottom), f.skyAlpha),
      ],
      [0, (f.radius - 1.5) / r, f.radius / r, (f.radius + 4) / r, 1],
    );
  }

  static double _g(double v) => math.pow(v.clamp(0, 1), 1 / 2.2).toDouble();

  @override
  bool shouldRepaint(HorizonPainter old) => true;
}
