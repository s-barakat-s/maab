import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

import 'appearance_model.dart';
import 'appearance_palette.dart';
import 'appearance_turn.dart';

/// Loads `shaders/appearance_sky.frag` once.
abstract final class AppearanceSkyShader {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  /// Safe to call often. Until it is ready, or if it cannot be loaded, plain
  /// gradients are drawn instead and the page still works.
  static Future<void> load() => _loading ??=
      ui.FragmentProgram.fromAsset('shaders/appearance_sky.frag').then<void>(
        (program) => _program = program,
        onError: (Object error) => debugPrint('appearance_sky.frag: $error'),
      );

  static ui.FragmentShader? create() => _program?.fragmentShader();
}

/// Where the horizon lies on a page of a given size.
@immutable
class HorizonLine {
  const HorizonLine({required this.top, required this.radius});

  /// The planet keeps the proportions of the design on every width.
  /// Without the [colors] there is less to put on it, so it stands lower.
  factory HorizonLine.fit({
    required double width,
    required double height,
    bool colors = true,
  }) => HorizonLine(
    top: colors
        ? (height * .4787).clamp(290.0, 480.0)
        : (height * .62).clamp(290.0, 680.0),
    radius: width * 560 / 390,
  );

  final double top, radius;

  /// How far the arc has dropped at the edges of the page.
  double drop(double width) =>
      radius - math.sqrt(radius * radius - width * width / 4);

  @override
  bool operator ==(Object other) =>
      other is HorizonLine && other.top == top && other.radius == radius;

  @override
  int get hashCode => Object.hash(top, radius);
}

/// Draws the sky, and both skies while one is giving way to the other.
class AppearanceSkyPainter extends CustomPainter {
  AppearanceSkyPainter({
    required this.turn,
    required this.open,
    required this.line,
    required this.tone,
    required this.shader,
    required this.pixels,
  }) : super(repaint: Listenable.merge([turn, open]));

  final ValueListenable<AppearanceTurn> turn;

  /// The page opening, 0 to 1: the horizon rises into place.
  final Animation<double> open;
  final HorizonLine line;
  final AppearanceTone tone;
  final ui.FragmentShader? shader;

  /// Device pixels per logical pixel.
  final double pixels;

  @override
  void paint(Canvas canvas, Size size) {
    final t = turn.value;
    final paint = Paint();
    final shader = this.shader;
    final rise = AppearanceMotion.out.transform(
      const Interval(0, .73).transform(open.value),
    );
    final top = line.top + 70 * (1 - rise);
    if (shader == null) {
      _fallback(paint, t.nearest, size, top);
    } else {
      _set(shader, t, size, top);
      paint.shader = shader;
    }
    canvas.drawRect(Offset.zero & size, paint);
  }

  void _set(ui.FragmentShader shader, AppearanceTurn t, Size size, double top) {
    var i = 0;
    void put(double v) => shader.setFloat(i++, v);
    void color(Color c, {required bool linear}) {
      for (final v in [c.r, c.g, c.b]) {
        put(linear ? toLinear(v) : v);
      }
    }

    void sky(AppearanceSky name) {
      final palette = SkyPalette.of(name);
      final n = palette.night;
      final dark = tone.dark;
      color(dark ? n.hot : palette.near, linear: dark);
      color(dark ? n.mid : palette.above, linear: dark);
      color(n.far, linear: true);
      put(n.farAmount);
      color(n.top, linear: true);
      color(n.low, linear: true);
      put(n.width);
      put(n.stars);
      put(n.starSide);
      put(n.rays);
    }

    // The same order as the uniforms in appearance_sky.frag.
    put(size.width);
    put(size.height);
    put(pixels);
    put(top);
    put(line.radius);
    put(t.edge);
    put(AppearanceTurn.softness);
    put(t.side);
    put(t.oldSky);
    put(t.newSky);
    put(tone.dark ? 0 : 1);
    sky(t.from.sky);
    sky(t.to.sky);
  }

  void _fallback(Paint paint, AppearanceSky name, Size size, double top) {
    final palette = SkyPalette.of(name);
    final near = tone.dark ? palette.night.mid : palette.near;
    final high = tone.dark ? palette.night.low : tone.ground;
    final r = line.radius;
    final reach = r + top;
    paint.shader = ui.Gradient.radial(
      Offset(size.width / 2, top + r),
      reach,
      [tone.ground, tone.ground, near, Color.lerp(near, high, .7)!, high],
      [0, (r - 1) / reach, r / reach, (r + top * .3) / reach, 1],
    );
  }

  @override
  bool shouldRepaint(AppearanceSkyPainter old) =>
      old.turn != turn ||
      old.open != open ||
      old.line != line ||
      old.tone != tone ||
      old.shader != shader ||
      old.pixels != pixels;
}
