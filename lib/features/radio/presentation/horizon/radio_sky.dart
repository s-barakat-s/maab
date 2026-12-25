import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

/// One moment of the sky behind the radio pages.
@immutable
class RadioSky {
  const RadioSky({
    required this.apex,
    this.night = 0,
    this.power = 1,
    this.veil = 0,
    this.aurora = 0,
    this.stars = .5,
    this.spread = 1.1,
  });

  /// Top of the horizon line, logical pixels from the top of the page.
  final double apex;

  /// 0 the radio's green, 1 the sleep timer's blue.
  final double night;
  final double power;

  /// How far the plain ground has covered the sky.
  final double veil;
  final double aurora, stars, spread;

  RadioSky copyWith({double? apex, double? power}) => RadioSky(
    apex: apex ?? this.apex,
    night: night,
    power: power ?? this.power,
    veil: veil,
    aurora: aurora,
    stars: stars,
    spread: spread,
  );

  static RadioSky lerp(RadioSky a, RadioSky b, double t) => RadioSky(
    apex: _mix(a.apex, b.apex, t),
    night: _mix(a.night, b.night, t),
    power: _mix(a.power, b.power, t),
    veil: _mix(a.veil, b.veil, t),
    aurora: _mix(a.aurora, b.aurora, t),
    stars: _mix(a.stars, b.stars, t),
    spread: _mix(a.spread, b.spread, t),
  );

  @override
  bool operator ==(Object other) =>
      other is RadioSky &&
      other.apex == apex &&
      other.night == night &&
      other.power == power &&
      other.veil == veil &&
      other.aurora == aurora &&
      other.stars == stars &&
      other.spread == spread;

  @override
  int get hashCode =>
      Object.hash(apex, night, power, veil, aurora, stars, spread);
}

double _mix(double a, double b, double t) => a + (b - a) * t;

/// Radius of the horizon, in design units.
const radioHorizonRadius = 560.0;

/// Keeps the last resting night sky as a picture, so scrolling and listening
/// move an image instead of running the shader again on every frame.
class RadioSkyCache {
  ui.Image? _image;
  Object? _key;

  ui.Image resolve(Object key, ui.Image Function() bake) {
    final image = _image;
    if (image != null && _key == key) return image;
    image?.dispose();
    _key = key;
    return _image = bake();
  }

  void dispose() {
    _image?.dispose();
    _image = null;
    _key = null;
  }
}

class RadioSkyPainter extends CustomPainter {
  RadioSkyPainter({
    required this.sky,
    required this.dark,
    required this.ground,
    required this.unit,
    required this.pixelRatio,
    required this.shader,
    this.cache,
    this.shift = 0,
  });

  final RadioSky sky;
  final bool dark;
  final Color ground;

  /// Logical pixels per design unit.
  final double unit;
  final double pixelRatio;

  /// Null while loading; soft gradients stand in for it.
  final ui.FragmentShader? shader;

  /// Given only while the sky rests.
  final RadioSkyCache? cache;

  /// The page scrolled the whole sky up by this much.
  final double shift;

  @override
  void paint(Canvas canvas, Size size) {
    final page = Offset.zero & size;
    canvas.drawRect(page, Paint()..color = ground);
    if (sky.veil >= .998 || sky.apex - shift < -60 * unit) return;
    canvas.clipRect(page);
    final cache = this.cache;
    if (dark && cache != null && shader != null) {
      final image = cache.resolve((size, sky, pixelRatio), () {
        final recorder = ui.PictureRecorder();
        final c = Canvas(recorder)..scale(pixelRatio);
        _night(c, size);
        final picture = recorder.endRecording();
        final image = picture.toImageSync(
          (size.width * pixelRatio).ceil(),
          (size.height * pixelRatio).ceil(),
        );
        picture.dispose();
        return image;
      });
      canvas.drawImageRect(
        image,
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Offset(0, -shift) &
            Size(image.width / pixelRatio, image.height / pixelRatio),
        Paint()..filterQuality = FilterQuality.low,
      );
    } else {
      canvas.save();
      canvas.translate(0, -shift);
      dark ? _night(canvas, size) : _pearl(canvas, size);
      canvas.restore();
    }
    if (sky.veil > 0) {
      canvas.drawRect(
        page,
        Paint()..color = ground.withValues(alpha: sky.veil.clamp(0, 1)),
      );
    }
  }

  // ----------------------------------------------------------------- dark

  static List<double> _linear(int hex) => [
    for (final shift in const [16, 8, 0])
      math.pow(((hex >> shift) & 0xFF) / 255, 2.2).toDouble(),
  ];

  static final _green = [
    for (final hex in const [0xF1FFF6, 0x4CC393, 0x0F6B4D, 0x04140F, 0x07281F])
      _linear(hex),
  ];
  static final _blue = [
    for (final hex in const [0xEEF4FF, 0x7FA6F5, 0x33539E, 0x050B18, 0x091428])
      _linear(hex),
  ];
  static final _ground = _linear(0x04100E);

  void _night(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(unit);
    final wide = size.width / unit;
    final area = Rect.fromLTWH(0, 0, wide, size.height / unit);
    final s = shader;
    if (s == null) {
      _nightFallback(canvas, area);
      canvas.restore();
      return;
    }
    var i = 0;
    void put(List<double> values) {
      for (final v in values) {
        s.setFloat(i++, v);
      }
    }

    List<double> tone(int at) => [
      for (var c = 0; c < 3; c++) _mix(_green[at][c], _blue[at][c], sky.night),
    ];

    // The same order as the uniforms of shaders/horizon.frag.
    put([pixelRatio * unit, 7.3]);
    put([wide / 2, sky.apex / unit, radioHorizonRadius]);
    put([
      .10 * sky.night,
      _mix(sky.spread, .46, sky.night),
      radioHorizonRadius / (wide / 2),
      1,
    ]);
    put([.10, sky.power, 1, 1]);
    put(tone(0));
    put(tone(1));
    put(tone(2));
    put([.13]);
    put(tone(3));
    put(tone(4));
    put(_ground);
    put([_mix(sky.stars, 1, sky.night), 0, 0, 0]);
    put([sky.aurora * (1 - sky.night), 0]);
    put([0, 0]);
    canvas.drawRect(area, Paint()..shader = s);
    canvas.restore();
  }

  void _nightFallback(Canvas canvas, Rect area) {
    final glow = Color.lerp(
      const Color(0xFF4CC393),
      const Color(0xFF7FA6F5),
      sky.night,
    )!;
    final centre = Offset(area.width / 2, sky.apex / unit + radioHorizonRadius);
    const reach = 300.0;
    const total = radioHorizonRadius + reach;
    canvas.drawRect(
      area,
      Paint()
        ..shader = ui.Gradient.radial(
          centre,
          total,
          [
            ground,
            ground,
            Color.lerp(ground, glow, .9 * sky.power)!,
            Color.lerp(ground, glow, .28 * sky.power)!,
            ground,
          ],
          const [
            0,
            (radioHorizonRadius - 2) / total,
            radioHorizonRadius / total,
            (radioHorizonRadius + 40) / total,
            1,
          ],
        ),
    );
  }

  // ---------------------------------------------------------------- pearl

  void _pearl(Canvas canvas, Size size) {
    canvas.save();
    canvas.scale(unit);
    paintPearl(
      canvas,
      Size(size.width / unit, size.height / unit),
      apex: sky.apex / unit,
      deep: Color.lerp(_pearlGreen.$1, _pearlBlue.$1, sky.night)!,
      bright: Color.lerp(_pearlGreen.$2, _pearlBlue.$2, sky.night)!,
      ground: ground,
      power: sky.power,
    );
    canvas.restore();
  }

  static const _pearlGreen = (Color(0xFF0B7A57), Color(0xFF19A878));
  static const _pearlBlue = (Color(0xFF23429E), Color(0xFF5F8CE6));

  @override
  bool shouldRepaint(RadioSkyPainter old) =>
      old.sky != sky ||
      old.shift != shift ||
      old.dark != dark ||
      old.shader != shader ||
      old.unit != unit ||
      old.pixelRatio != pixelRatio ||
      (old.cache == null) != (cache == null);
}

/// «اللؤلؤة»: an ivory sky whose colour gathers at the horizon.
void paintPearl(
  Canvas canvas,
  Size size, {
  required double apex,
  required Color deep,
  required Color bright,
  required Color ground,
  double radius = radioHorizonRadius,
  double? reach,
  double power = 1,
}) {
  const white = Color(0xFFFFFFFF);
  final centre = Offset(size.width / 2, apex + radius);
  final sky = reach ?? math.max(apex, 142) + 30;
  final total = radius + sky;
  Color tone(Color a, Color b, double t) =>
      Color.lerp(ground, Color.lerp(a, b, t)!, power)!;
  final area = Offset.zero & size;

  canvas.drawRect(
    area,
    Paint()
      ..shader = ui.Gradient.radial(
        centre,
        total,
        [
          tone(bright, deep, 0),
          tone(bright, deep, .25),
          tone(bright, white, .30),
          tone(bright, const Color(0xFFFFFDF8), .68),
          tone(bright, const Color(0xFFFCFBF7), .90),
          ground,
        ],
        [
          for (final t in const [0.0, .05, .16, .36, .66, 1.0])
            (radius + sky * t) / total,
        ],
      ),
  );
  // The light about to rise, widest along the line itself.
  canvas
    ..save()
    ..translate(size.width / 2, apex)
    ..scale(1.5, 1)
    ..drawCircle(
      Offset.zero,
      130,
      Paint()
        ..shader = ui.Gradient.radial(
          Offset.zero,
          130,
          [
            for (final a in const [.80, .50, .24, .08, .0])
              white.withValues(alpha: a * power),
          ],
          const [0, .10, .30, .60, 1],
        ),
    )
    ..restore();
  // A breath of white hugging the line from above.
  canvas.drawCircle(
    centre,
    radius + 18,
    Paint()
      ..shader = ui.Gradient.radial(
        centre,
        radius + 18,
        [white.withValues(alpha: .55), white.withValues(alpha: 0)],
        [radius / (radius + 18), 1],
      ),
  );
  canvas.drawCircle(centre, radius, Paint()..color = ground);
  canvas.drawCircle(
    centre,
    radius,
    Paint()
      ..shader = ui.Gradient.radial(
        centre,
        radius,
        [
          bright.withValues(alpha: 0),
          bright.withValues(alpha: .06 * power),
          bright.withValues(alpha: .18 * power),
        ],
        [(radius - 46) / radius, (radius - 14) / radius, 1],
      ),
  );
  canvas.drawCircle(
    centre,
    radius,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..color = white,
  );
}
