import 'dart:math' as math;

import 'horizon_motion.dart';

typedef Rgb = (double, double, double);

Rgb _hex(int c) {
  double f(int v) => math.pow(v / 255, 2.2).toDouble();
  return (f(c >> 16 & 255), f(c >> 8 & 255), f(c & 255));
}

Rgb mixRgb(Rgb a, Rgb b, double t) => (
  Horizon.lerp(a.$1, b.$1, t),
  Horizon.lerp(a.$2, b.$2, t),
  Horizon.lerp(a.$3, b.$3, t),
);

/// The light of one wird: its colours and its one small detail.
class HorizonLight {
  const HorizonLight({
    required this.hot,
    required this.mid,
    required this.far,
    required this.top,
    required this.bottom,
    this.angle = 0,
    this.width = .6,
    this.farAmount = .13,
    this.stars = 0,
    this.starSide = 0,
    this.rays = 0,
    this.spark = 0,
    this.aurora = 0,
    this.moon = 0,
    this.soft = 0,
  });

  /// The line itself, the glow around it, the last glow far away; then the sky.
  final Rgb hot, mid, far, top, bottom;

  /// Where on the line the light is (-1 left edge .. 1 right edge), how wide.
  final double angle, width, farAmount;
  final double stars, starSide, rays, spark, aurora, moon;

  /// Light theme only: 1 = a pale day sky, 0 = a deep one.
  final double soft;

  static HorizonLight mix(HorizonLight a, HorizonLight b, double t) {
    double m(double x, double y) => Horizon.lerp(x, y, t);
    return HorizonLight(
      hot: mixRgb(a.hot, b.hot, t),
      mid: mixRgb(a.mid, b.mid, t),
      far: mixRgb(a.far, b.far, t),
      top: mixRgb(a.top, b.top, t),
      bottom: mixRgb(a.bottom, b.bottom, t),
      angle: m(a.angle, b.angle),
      width: m(a.width, b.width),
      farAmount: m(a.farAmount, b.farAmount),
      stars:
          m(a.stars, b.stars) *
          (a.starSide == b.starSide ? 1 : (1 - 2 * t).abs()),
      starSide: t < .5 ? a.starSide : b.starSide,
      rays: m(a.rays, b.rays),
      spark: m(a.spark, b.spark),
      aurora: m(a.aurora, b.aurora),
      moon: m(a.moon, b.moon),
      soft: m(a.soft, b.soft),
    );
  }

  static final ground = _hex(0x04100E), paper = _hex(0xF7F5EC);
}

/// The approved lights. [duas] is the top of Hisn al-Muslim.
class HorizonLights {
  HorizonLights._({
    required this.morning,
    required this.evening,
    required this.afterPrayer,
    required this.sleep,
    required this.custom,
    required this.duas,
  });

  final HorizonLight morning, evening, afterPrayer, sleep, custom, duas;

  static HorizonLights of({required bool dark}) => dark ? _dark : _light;

  static final _dark = HorizonLights._(
    morning: HorizonLight(
      angle: .42,
      width: .62,
      stars: .55,
      starSide: -1,
      rays: 1,
      spark: 1,
      hot: _hex(0xFFF3D6),
      mid: _hex(0xFFB04A),
      far: _hex(0xD8761E),
      top: _hex(0x061C1C),
      bottom: _hex(0x0A2A25),
    ),
    evening: HorizonLight(
      angle: -.46,
      width: .66,
      stars: .5,
      starSide: 1,
      moon: 1,
      farAmount: .24,
      hot: _hex(0xFFF1E2),
      mid: _hex(0xFF8A4C),
      far: _hex(0x9C3448),
      top: _hex(0x070B1C),
      bottom: _hex(0x17132C),
    ),
    afterPrayer: HorizonLight(
      width: .70,
      stars: .42,
      aurora: 1,
      hot: _hex(0xF1FFF6),
      mid: _hex(0x4CC393),
      far: _hex(0x0F6B4D),
      top: _hex(0x04140F),
      bottom: _hex(0x07281F),
    ),
    sleep: HorizonLight(
      angle: .10,
      width: .46,
      stars: 1,
      hot: _hex(0xEEF4FF),
      mid: _hex(0x7FA6F5),
      far: _hex(0x33539E),
      top: _hex(0x050B18),
      bottom: _hex(0x091428),
    ),
    custom: HorizonLight(
      stars: .3,
      hot: _hex(0xFFFFFF),
      mid: _hex(0xD8DAC6),
      far: _hex(0x6C7565),
      top: _hex(0x06120F),
      bottom: _hex(0x0C1E19),
    ),
    duas: HorizonLight(
      width: .70,
      stars: .3,
      hot: _hex(0xFBFFF6),
      mid: _hex(0x7FC9A4),
      far: _hex(0x1F6B50),
      top: _hex(0x04140F),
      bottom: _hex(0x07281F),
    ),
  );

  static final _light = HorizonLights._(
    morning: HorizonLight(
      angle: .42,
      width: .80,
      rays: 1,
      spark: 1,
      soft: 1,
      hot: _hex(0xFFFDF2),
      mid: _hex(0xFFC25E),
      far: _hex(0xFBDDA0),
      top: _hex(0xD3E7E0),
      bottom: _hex(0xF4ECD2),
    ),
    evening: HorizonLight(
      angle: -.46,
      width: .80,
      stars: .6,
      starSide: 1,
      moon: 1,
      soft: 1,
      hot: _hex(0xFFF8F0),
      mid: _hex(0xFF9F76),
      far: _hex(0xF3BFB2),
      top: _hex(0xC6CAE4),
      bottom: _hex(0xF0DCDA),
    ),
    afterPrayer: HorizonLight(
      width: .70,
      stars: .4,
      aurora: 2.4,
      farAmount: .22,
      hot: _hex(0xF1FFF6),
      mid: _hex(0x5BD6A3),
      far: _hex(0x1E8C66),
      top: _hex(0x063A30),
      bottom: _hex(0x135B48),
    ),
    sleep: HorizonLight(
      angle: .10,
      width: .46,
      stars: 1,
      farAmount: .20,
      hot: _hex(0xEEF4FF),
      mid: _hex(0x8FB3FA),
      far: _hex(0x4A6EC6),
      top: _hex(0x0F1D49),
      bottom: _hex(0x2A4388),
    ),
    custom: HorizonLight(
      width: .80,
      stars: .6,
      soft: 1,
      hot: _hex(0xF4FFFE),
      mid: _hex(0x5CC0C6),
      far: _hex(0xA9DDDC),
      top: _hex(0xD3E6EA),
      bottom: _hex(0xDCEFEA),
    ),
    duas: HorizonLight(
      width: .70,
      stars: .3,
      farAmount: .22,
      hot: _hex(0xFBFFF6),
      mid: _hex(0x5BD6A3),
      far: _hex(0x1E8C66),
      top: _hex(0x0A4A3C),
      bottom: _hex(0x1B6B55),
    ),
  );
}

/// One drawing of the horizon: a light, and where the line is.
class HorizonFrame {
  const HorizonFrame({
    required this.light,
    required this.apex,
    required this.radius,
    this.centerX,
    double? angleScale,
    this.power = 1,
    this.wide = 1,
    this.edge = .10,
    this.glow = 1,
    this.skyAlpha = 1,
    this.groundAlpha = 1,
    this.details = 1,
    this.opacity = 1,
  }) : angleScale = angleScale ?? radius / 195;

  /// The line of an open wird. [line] is its natural height on the screen;
  /// once it passes the top it stays there as a header.
  factory HorizonFrame.at(
    HorizonLight light,
    double line, {
    double power = 1,
    double wide = 1,
  }) {
    final c = Horizon.clamp01((Horizon.apex - line) / 356);
    final e = c * c * (3 - 2 * c);
    final radius = Horizon.lerp(Horizon.radius, Horizon.radiusSmall, e);
    return HorizonFrame(
      light: light.fading(
        stars: 1 - .4 * e,
        moon: 1 - Horizon.smooth(.15, .5, c),
      ),
      apex: line > Horizon.apex
          ? line
          : Horizon.lerp(Horizon.apex, Horizon.apexSmall, e),
      radius: radius,
      power: power,
      wide: wide,
    );
  }

  final HorizonLight light;
  final double apex, radius, angleScale, power, wide, edge, glow;
  final double skyAlpha, groundAlpha, details, opacity;

  /// Null: the middle of the screen.
  final double? centerX;
}

extension HorizonLightFade on HorizonLight {
  HorizonLight fading({
    double stars = 1,
    double moon = 1,
    double details = 1,
    Rgb? top,
    Rgb? bottom,
    double? soft,
  }) => HorizonLight(
    hot: hot,
    mid: mid,
    far: far,
    top: top ?? this.top,
    bottom: bottom ?? this.bottom,
    angle: angle,
    width: width,
    farAmount: farAmount,
    stars: this.stars * stars * details,
    starSide: starSide,
    rays: rays * details,
    spark: spark * details,
    aurora: aurora * details,
    moon: this.moon * moon * details,
    soft: soft ?? this.soft,
  );
}
