import 'dart:math' as math;

/// The two curves of the adhan pages: [smooth] for every page turn, so that
/// going back is the same movement reversed, and [settle] for arrivals.
abstract final class AdhanCurve {
  static double unit(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);

  static double smooth(double x) {
    final t = unit(x);
    return t < .5 ? 4 * t * t * t : 1 - math.pow(2 - 2 * t, 3) / 2;
  }

  static double settle(double x) => 1 - math.pow(1 - unit(x), 3.2).toDouble();

  static double wave(double x) => math.sin(x);

  static double mix(double a, double b, double t) => a + (b - a) * t;

  /// The part of [x] between [from] and [to], as 0..1.
  static double part(double x, double from, double to) =>
      unit((x - from) / (to - from));

  /// Holds on every whole number, so each prayer keeps its colour for a while
  /// under a moving finger.
  static double magnet(double position) {
    final whole = position.floorToDouble();
    return whole + smooth((position - whole - .27) / .46);
  }
}
