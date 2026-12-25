import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_light.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// The colour of the light on the horizon.
enum HorizonTone {
  emerald(Color(0xFF0B7A57), Color(0xFF19A878), Color(0xFF07402F)),
  dawn(Color(0xFFD98310), Color(0xFFFFB936), Color(0xFF4A2503)),
  dusk(Color(0xFFD2476A), Color(0xFFFF7F55), Color(0xFF4F1130)),
  night(Color(0xFF23429E), Color(0xFF5F8CE6), Color(0xFF0F1D54));

  const HorizonTone(this.deep, this.glow, this.ink);

  /// The light theme: the band above the line, and words over the sky.
  final Color deep, glow, ink;

  Color onSky(HorizonPalette palette) => palette.dark ? palette.text : ink;

  /// The dark theme uses the approved lights of the adhkar pages.
  HorizonLight get _light {
    final lights = HorizonLights.of(dark: true);
    HorizonLight tune(
      HorizonLight l, {
      double? angle,
      double? width,
      double? stars,
      double? spark,
      double? aurora,
    }) => HorizonLight(
      hot: l.hot,
      mid: l.mid,
      far: l.far,
      top: l.top,
      bottom: l.bottom,
      farAmount: l.farAmount,
      starSide: l.starSide,
      angle: angle ?? l.angle,
      width: width ?? l.width,
      stars: stars ?? l.stars,
      spark: spark ?? l.spark,
      aurora: aurora ?? l.aurora,
    );
    return switch (this) {
      emerald => tune(lights.afterPrayer, width: .8, stars: .5, aurora: .35),
      dawn => tune(lights.morning, angle: .1),
      dusk => tune(lights.evening, angle: -.1, spark: 1),
      night => lights.sleep,
    };
  }
}

/// A sky over a curved line of light, filling its box.
///
/// The light theme is a still drawing and costs nothing once painted. The dark
/// one keeps its stars alive at a low frame rate, only while it is visible.
class HorizonSky extends StatefulWidget {
  const HorizonSky({
    required this.tone,
    required this.apex,
    this.radius = 560,
    this.light = kAlwaysCompleteAnimation,
    this.alive = true,
    super.key,
  });

  final HorizonTone tone;

  /// Top of the line, from the top of the box.
  final double apex;

  /// For a box 390 wide; it grows with the width.
  final double radius;

  /// 0 before the light comes up, 1 at rest.
  final Animation<double> light;
  final bool alive;

  @override
  State<HorizonSky> createState() => _HorizonSkyState();
}

class _HorizonSkyState extends State<HorizonSky> {
  static const _frame = Duration(milliseconds: 42);

  /// Where the stars rest when nothing moves.
  final _time = ValueNotifier<double>(7.3);
  Timer? _breath;
  ui.FragmentShader? _shader;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _update();
  }

  @override
  void didUpdateWidget(HorizonSky old) {
    super.didUpdateWidget(old);
    _update();
  }

  void _update() {
    final dark = Theme.of(context).brightness == Brightness.dark;
    if (dark && _shader == null) _loadShader();
    final move =
        dark &&
        widget.alive &&
        TickerMode.valuesOf(context).enabled &&
        !MediaQuery.disableAnimationsOf(context);
    if (!move) {
      _breath?.cancel();
      _breath = null;
    } else {
      _breath ??= Timer.periodic(
        _frame,
        (_) => _time.value += _frame.inMilliseconds / 1000,
      );
    }
  }

  void _loadShader() {
    _shader = HorizonShader.create();
    if (_shader != null) return;
    HorizonShader.load().then((_) {
      if (mounted && _shader == null) {
        setState(() => _shader = HorizonShader.create());
      }
    });
  }

  @override
  void dispose() {
    _breath?.cancel();
    _time.dispose();
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return RepaintBoundary(
      child: CustomPaint(
        size: Size.infinite,
        painter: dark
            ? _NightSky(
                tone: widget.tone,
                apex: widget.apex,
                radius: widget.radius,
                shader: _shader,
                light: widget.light,
                time: _time,
                pixels: MediaQuery.devicePixelRatioOf(context),
              )
            : PearlSky(
                tone: widget.tone,
                apex: widget.apex,
                radius: widget.radius,
                light: widget.light,
              ),
      ),
    );
  }
}

/// One still drawing of the sky, for pictures made outside the widget tree.
void paintHorizonSky(
  Canvas canvas,
  Size size, {
  required HorizonTone tone,
  required double apex,
  required bool dark,
  double radius = 560,
  double pixels = 1,
  ui.FragmentShader? shader,
}) =>
    (dark
            ? _NightSky(
                tone: tone,
                apex: apex,
                radius: radius,
                shader: shader,
                light: kAlwaysCompleteAnimation,
                time: const AlwaysStoppedAnimation(7.3),
                pixels: pixels,
              )
            : PearlSky(
                tone: tone,
                apex: apex,
                radius: radius,
                light: kAlwaysCompleteAnimation,
              ))
        .paint(canvas, size);

class _NightSky extends CustomPainter {
  _NightSky({
    required this.tone,
    required this.apex,
    required this.radius,
    required this.shader,
    required this.light,
    required this.time,
    required this.pixels,
  }) : super(repaint: Listenable.merge([light, time]));

  final HorizonTone tone;
  final double apex, radius, pixels;
  final ui.FragmentShader? shader;
  final Animation<double> light;
  final ValueListenable<double> time;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 390;
    canvas
      ..save()
      ..clipRect(Offset.zero & size);
    HorizonPainter(
      frames: [
        HorizonFrame(
          light: tone._light,
          apex: apex,
          radius: radius * k,
          angleScale: radius / 195 * k,
          glow: k,
          power: light.value,
          details: light.value,
        ),
      ],
      shaders: [?shader],
      day: 0,
      time: time.value,
      pixels: pixels,
    ).paint(canvas, size);
    // The last of the glow melts into the page below, without a seam.
    final ground = HorizonPalette.night.ground;
    final foot = Rect.fromLTRB(0, size.height - 110, size.width, size.height);
    canvas
      ..drawRect(
        foot,
        Paint()
          ..shader = ui.Gradient.linear(foot.topCenter, foot.bottomCenter, [
            ground.withValues(alpha: 0),
            ground,
          ]),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_NightSky old) =>
      tone != old.tone ||
      apex != old.apex ||
      radius != old.radius ||
      shader != old.shader ||
      pixels != old.pixels;
}

/// The light theme: ivory above, the colour gathering at the line.
@visibleForTesting
class PearlSky extends CustomPainter {
  PearlSky({
    required this.tone,
    required this.apex,
    required this.radius,
    required this.light,
  }) : super(repaint: light);

  final HorizonTone tone;
  final double apex, radius;
  final Animation<double> light;

  static const _ivory = Color(0xFFFBFAF6);

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final k = size.width / 390;
    final r = radius * k;
    final center = Offset(size.width / 2, apex + r);
    final ground = HorizonPalette.pearl.ground;
    final power = light.value;
    canvas
      ..save()
      ..clipRect(rect);

    // The sky, from the line upwards.
    final span = apex + 30;
    final reach = r + span;
    Color tint(Color c) => Color.lerp(_ivory, c, power)!;
    double at(double t) => (r + span * t) / reach;
    final glow = tone.glow;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          reach,
          [
            tint(Color.lerp(glow, Colors.white, .55)!),
            tint(glow),
            tint(Color.lerp(glow, tone.deep, .25)!),
            tint(Color.lerp(glow, Colors.white, .30)!),
            tint(Color.lerp(glow, const Color(0xFFFFFDF8), .68)!),
            tint(Color.lerp(glow, const Color(0xFFFCFBF7), .90)!),
            _ivory,
          ],
          [at(0), at(.018), at(.05), at(.16), at(.36), at(.66), 1],
        ),
    );

    // Where the light breaks through.
    final top = Offset(center.dx, apex);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          top,
          150 * k,
          [
            for (final a in [.95, .45, .16, .0])
              Color.fromRGBO(255, 255, 248, a * power),
          ],
          [0, .12, .42, 1],
        ),
    );

    // The ground, with the colour just touching its edge.
    canvas
      ..drawCircle(center, r, Paint()..color = ground)
      ..drawCircle(
        center,
        r,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            r,
            [
              for (final a in [0.0, .06, .18])
                glow.withValues(alpha: a * power),
            ],
            [math.max(0, 1 - 46 * k / r), 1 - 14 * k / r, 1],
          ),
      )
      ..drawCircle(
        center,
        r,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = Colors.white,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(PearlSky old) =>
      tone != old.tone || apex != old.apex || radius != old.radius;
}
