import 'dart:math' as math;

import 'calendar_days.dart';

/// How the moon looks on a Hijri night: a thin crescent on the 1st, full on
/// the 15th. It follows the calendar and is not an astronomical computation.
abstract final class MoonPhase {
  /// A little slower than the real moon, so that the crescent of the first
  /// night is thin and still clearly there.
  static const _perDay = 10.6 * math.pi / 180;
  static const _turn = 2 * math.pi;

  /// Average length of a lunar month, in days.
  static const month = 29.53;

  /// 0 new moon, pi full moon.
  static double ofHijriDay(int day) => math.pi + (day - 15) * _perDay;

  /// Between two nights the moon grows or shrinks without a jump, also across
  /// the end of a month.
  static double at(double position) {
    final day = position.floor();
    final a = ofHijriDay(CalendarDays.hijri(day).day);
    final f = position - day;
    if (f == 0) return a;
    var b = ofHijriDay(CalendarDays.hijri(day + 1).day);
    if (b < a) b += _turn;
    return a + (b - a) * f;
  }
}
