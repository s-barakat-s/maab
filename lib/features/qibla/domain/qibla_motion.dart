import 'dart:math' as math;

import 'qibla_reading.dart';

/// Turns raw readings into what the page draws: a calm angle, an arrival that
/// does not flicker, and scenes that change one after the other.
///
/// Pure Dart; the screen calls [advance] once per frame.
class QiblaMotion {
  // --- the rules -------------------------------------------------------------
  /// The user has arrived after staying this close, for this long.
  static const catchAngle = 3.0, catchSeconds = .25;

  /// A shaky hand stays inside; a real turn leaves.
  static const releaseAngle = 6.0;

  /// Below this the page says «اقتربت».
  static const nearAngle = 10.0;

  /// The turn changes side only this far past the middle, or past the back.
  static const sideMargin = 1.5, backMargin = 10.0;

  // --- durations, in seconds ---------------------------------------------------
  static const arriveSeconds = .75, leaveSeconds = .45;
  static const sceneSeconds = .32, rippleSeconds = 1.75;
  static const _follow = .09, _settle = .13;

  QiblaStatus? _scene;
  double _sceneTime = 0;
  bool _locked = false;
  double _held = 0;
  double _raw = 0;
  double _angle = 0;
  double _arrival = 0;
  double _sinceArrival = double.infinity;
  double _known = 0;
  double _near = 0;
  int _side = 1, _label = 1;
  double _labelTime = 1;
  double _presence = 1;
  int _number = 0;
  int _arrivals = 0;

  /// The scene on screen. It changes only while nothing of it is visible.
  QiblaStatus get scene => _scene ?? QiblaStatus.needsLocation;

  /// 0..1, how much of [scene] is visible.
  double get sceneOpacity => smooth(0, 1, _sceneTime);

  bool get locked => _locked;

  /// How many times the user has arrived; the screen gives one haptic for each.
  int get arrivals => _arrivals;

  /// Degrees left, smoothed. Zero while [locked].
  double get angle => _angle;

  /// 0 turning .. 1 arrived.
  double get arrival => _arrival;
  double get sinceArrival => _sinceArrival;

  /// 0..1, how much the light knows where to stand.
  double get known => _known * presence;

  /// 0..1. The light and the Kaaba leave one edge and return at the other when
  /// the user turns past the back, instead of sweeping across the page.
  double get presence => smooth(0, 1, _presence);

  /// 0..1, whether to say «اقتربت».
  double get near => _near;

  /// The whole number on screen.
  int get number => _number;

  /// Which way to turn, and how visible those words are while they change.
  bool get turnRight => _label > 0;
  double get turnOpacity => smooth(0, 1, _labelTime);

  /// Position of the light on the horizon, -1..1. The middle is sensitive; far
  /// angles wait at the edge, so the direction is always visible.
  double get position => tanh(_angle / 22);

  /// True while something still has to move.
  bool get moving =>
      _sceneTime < 1 ||
      _labelTime < 1 ||
      _presence < 1 ||
      _arrival != (_locked ? 1 : 0) ||
      _sinceArrival < rippleSeconds ||
      (_known - _knownGoal).abs() > .002 ||
      (_near - _nearGoal).abs() > .002 ||
      (scene == QiblaStatus.ready &&
          ((_angle - (_locked ? 0 : _raw)).abs() > .01 || _held > 0));

  double get _knownGoal => scene == QiblaStatus.ready ? 1 : 0;
  double get _nearGoal => _angle.abs() < nearAngle ? 1 : 0;

  void advance(double dt, QiblaReading reading) {
    _changeScene(dt, reading);
    // A scene on its way out keeps its last look.
    if (_scene == reading.status && _scene == QiblaStatus.ready) {
      _turn(dt, reading);
    }
    _sinceArrival += dt;
    _known = _approach(_known, _knownGoal, dt, .22);
    _near = _approach(_near, _nearGoal, dt, .10);
    _changeLabel(dt);
  }

  void _changeScene(double dt, QiblaReading reading) {
    if (_scene == null) {
      _enter(reading);
      _known = _knownGoal;
    } else if (_scene != reading.status) {
      _sceneTime = math.max(0, _sceneTime - dt / sceneSeconds);
      if (_sceneTime == 0) _enter(reading);
      return;
    }
    _sceneTime = math.min(1, _sceneTime + dt / sceneSeconds);
  }

  void _enter(QiblaReading reading) {
    _scene = reading.status;
    _sceneTime = 0;
    _locked = false;
    _held = 0;
    _arrival = 0;
    _sinceArrival = double.infinity;
    _raw = _angle = reading.remaining;
    _number = _angle.abs().round();
    _side = _label = _angle < 0 ? -1 : 1;
    _labelTime = _presence = 1;
    _near = _nearGoal;
  }

  void _turn(double dt, QiblaReading reading) {
    // Directly behind the user both ways are equal: keep the one on screen.
    var goal = reading.remaining;
    if (goal * _side < 0 && goal.abs() > 180 - backMargin) {
      goal += 360 * _side;
    }
    _raw = goal;

    if (_locked) {
      if (goal.abs() > releaseAngle) {
        _locked = false;
        _held = 0;
      }
    } else {
      _held = goal.abs() <= catchAngle ? _held + dt : 0;
      if (_held >= catchSeconds) {
        _locked = true;
        _held = 0;
        _sinceArrival = 0;
        _arrivals++;
      }
    }
    _arrival = _locked
        ? math.min(1, _arrival + dt / arriveSeconds)
        : math.max(0, _arrival - dt / leaveSeconds);

    final target = _locked ? 0.0 : goal;
    if ((target - _angle).abs() > 180) {
      _presence = math.max(0, _presence - dt / .14);
      if (_presence == 0) _angle = target;
    } else {
      _presence = math.min(1, _presence + dt / .22);
      _angle = _approach(_angle, target, dt, _follow);
    }
    if (_angle * _side < -sideMargin) _side = -_side;
    // More than half a degree, so the number does not flicker between two.
    final left = _angle.abs() > 180 ? 360 - _angle.abs() : _angle.abs();
    if ((left - _number).abs() > .62) _number = left.round();
  }

  void _changeLabel(double dt) {
    if (_label != _side) {
      _labelTime = math.max(0, _labelTime - dt / .10);
      if (_labelTime == 0) _label = _side;
    } else {
      _labelTime = math.min(1, _labelTime + dt / .16);
    }
  }

  static double _approach(double from, double to, double dt, double seconds) =>
      to + (from - to) * math.exp(-dt / seconds);

  /// For the number's width, which follows its digits instead of jumping.
  static double settle(double from, double to, double dt) =>
      _approach(from, to, dt, _settle);

  static double smooth(double a, double b, double t) {
    final x = ((t - a) / (b - a)).clamp(0.0, 1.0);
    return x * x * x * (x * (6 * x - 15) + 10);
  }

  static double tanh(double x) => 1 - 2 / (math.exp(2 * x) + 1);
}
