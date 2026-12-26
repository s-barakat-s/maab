import 'package:flutter/physics.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/core/time/hijri_date.dart';

import '../domain/calendar_days.dart';
import '../domain/moon_phase.dart';

/// The words of the night: which day they name, and how visible they are.
typedef NightLabel = ({int day, double opacity, double monthOpacity});

/// The chosen day, and everything that moves with it.
///
/// [position] is the day as a continuous number. The moon, the week and the
/// big number all read it, so a finger or a spring moves them as one.
class CalendarController {
  CalendarController(TickerProvider vsync)
    : _today = CalendarDays.clamp(CalendarDays.today()),
      position = AnimationController.unbounded(vsync: vsync),
      view = AnimationController(
        vsync: vsync,
        duration: const Duration(milliseconds: 720),
      ) {
    position.value = _today.toDouble();
    selected = ValueNotifier(_today);
  }

  static final _spring = SpringDescription.withDampingRatio(
    mass: 1,
    stiffness: 190,
  );

  final AnimationController position;

  /// 0 one night, 1 the month.
  final AnimationController view;
  late final ValueNotifier<int> selected;

  bool reduceMotion = false;

  int _today;
  int get today => _today;

  double get phase => MoonPhase.at(position.value);

  HijriDate get date => CalendarDays.hijri(selected.value);

  /// The move under way, when it was not made by a finger.
  ({double from, int fromDay, double fromOpacity, int to})? _leg;

  void dispose() {
    position.dispose();
    view.dispose();
    selected.dispose();
  }

  /// True when midnight passed since the page was opened.
  bool refreshToday() {
    final now = CalendarDays.clamp(CalendarDays.today());
    if (now == _today) return false;
    final followed = selected.value == _today;
    _today = now;
    if (followed) show(now);
    return true;
  }

  // --- moving ---------------------------------------------------------------

  void dragStart() {
    position.stop();
    _leg = null;
  }

  void dragBy(double days) {
    position.value = (position.value + days).clamp(
      CalendarDays.firstDay.toDouble(),
      CalendarDays.lastDay.toDouble(),
    );
    selected.value = position.value.round();
  }

  /// Lets go with [velocity] in days per second.
  void dragEnd(double velocity) {
    final target = CalendarDays.clamp(
      (position.value + velocity * .16).round(),
    );
    selected.value = target;
    _settle(target, velocity);
  }

  /// Goes to [day]. Months away, the moon turns through its phases once
  /// instead of racing through the years.
  void show(int day) {
    final target = CalendarDays.clamp(day);
    final label = this.label;
    selected.value = target;
    if (reduceMotion) {
      _leg = null;
      position.value = target.toDouble();
      return;
    }
    position.stop();
    var distance = target - position.value;
    if (distance.abs() > MoonPhase.month) {
      distance = distance.remainder(MoonPhase.month);
      final start = target - distance;
      position.value = CalendarDays.clamp(start.floor()) == start.floor()
          ? start
          : target.toDouble();
      distance = target - position.value;
    }
    _leg = (
      from: position.value,
      fromDay: label.day,
      fromOpacity: label.opacity,
      to: target,
    );
    if (distance.abs() <= 1.5) {
      _settle(target, 0);
    } else {
      position.animateTo(
        target.toDouble(),
        duration: Duration(milliseconds: 420 + (distance.abs() * 18).round()),
        curve: Curves.easeInOutCubic,
      );
    }
  }

  void _settle(int target, double velocity) {
    if (reduceMotion) {
      position.value = target.toDouble();
      return;
    }
    position.animateWith(
      SpringSimulation(
        _spring,
        position.value,
        target.toDouble(),
        velocity,
        snapToEnd: true,
      ),
    );
  }

  void openMonth() => _turn(1);
  void openNight() => _turn(0);

  void _turn(double to) {
    if (reduceMotion) {
      view.value = to;
    } else {
      to == 1 ? view.forward() : view.reverse();
    }
  }

  // --- words ------------------------------------------------------------------

  static double _near(double distance) {
    final x = (1 - 2 * distance).clamp(0.0, 1.0);
    return x * x * (3 - 2 * x);
  }

  /// The words fade out as the day leaves and in as the next one arrives; a
  /// longer move names only where it starts and where it ends.
  NightLabel get label {
    final p = position.value;
    final leg = _leg;
    if (leg != null) {
      final leaving = (p - leg.from).abs() < (p - leg.to).abs();
      final opacity = leaving
          ? _near((p - leg.from).abs()) * leg.fromOpacity
          : _near((p - leg.to).abs());
      return _label(
        leaving ? leg.fromDay : leg.to,
        leaving ? leg.to : leg.fromDay,
        opacity,
      );
    }
    final day = p.round();
    return _label(day, p >= day ? day + 1 : day - 1, _near((p - day).abs()));
  }

  static NightLabel _label(int day, int other, double opacity) {
    final a = CalendarDays.hijri(day);
    final b = CalendarDays.hijri(CalendarDays.clamp(other));
    final same = a.month == b.month && a.year == b.year;
    return (day: day, opacity: opacity, monthOpacity: same ? 1 : opacity);
  }
}
