import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../../tasbeeh/domain/bead_style.dart';
import '../../../tasbeeh/domain/misbaha_geometry.dart';
import '../../domain/strand_motion.dart';
import '../../domain/wird.dart';

/// Counts through a [Wird] and owns every running animation.
class WirdController extends ChangeNotifier {
  WirdController({
    required TickerProvider vsync,
    required Wird wird,
    int step = 0,
    int count = 0,
    BeadStyle style = BeadStyle.emerald,
    this.vibration = true,
    this.onProgress,
    this.onFinished,
    this.manual = false,
    this.countForStep,
  }) : _wird = wird,
       _style = style,
       _previousStyle = style {
    _ticker = vsync.createTicker(_onTick);
    jump(step, count: count);
  }

  late final Ticker _ticker;

  bool vibration;
  bool reduceMotion = false;

  /// Step index and its count, after every repetition.
  final void Function(int step, int count)? onProgress;
  final VoidCallback? onFinished;

  /// Frames are stepped by [advance] instead of the clock.
  final bool manual;

  /// Existing per-item progress when revisiting a partially read step.
  final int Function(int step)? countForStep;

  // --- clock ------------------------------------------------------------
  double _now = 0, _base = 0, _busyUntil = 0;

  void _run(double seconds) {
    _busyUntil = math.max(_busyUntil, _now + seconds);
    if (!manual && !_ticker.isActive) {
      _base = _now;
      _ticker.start();
    }
    notifyListeners();
  }

  void _onTick(Duration elapsed) {
    _step(_base + elapsed.inMicroseconds / 1e6);
    if (_now >= _busyUntil) _ticker.stop();
  }

  void advance(double dt) => _step(_now + dt);

  void _step(double now) {
    _now = now;
    if (_exit != null && !_swapped && _now - _exitAt >= _exit!.swap) _swap();
    if (_exit != null && _swapped && _now - _exitAt >= _exit!.total) {
      _exit = null;
    }
    if (_landAt != null && _now >= _landAt!) {
      _landedAt = _now;
      _landAt = null;
      _done = math.max(_done, _landSlot + 1);
    }
    if (_endPending != null && _now >= _endPending!) {
      _endPending = null;
      _endAt = _now;
      _run(WirdEnding.total);
      onFinished?.call();
    }
    notifyListeners();
  }

  // --- wird -------------------------------------------------------------
  final Wird _wird;
  Wird get wird => _wird;
  int _index = 0;
  int get index => _index;
  WirdStep get step => _wird.steps[_index];
  int _count = 0;
  int get count => _count;
  int _done = 0;

  /// Beads already on the wird strand.
  int get done => _done;
  double _landedAt = -10;

  /// 0..1 pulse of the bead that just landed.
  double get landing => _pulse(_landedAt, .5);

  bool beadless(int i) => _wird.steps[i].count == 1;

  /// Goes to a step without playing anything.
  void jump(int step, {int? count}) {
    _index = step.clamp(0, _wird.steps.length - 1);
    _count = math.max(0, count ?? countForStep?.call(_index) ?? 0);
    if (_count >= this.step.count) {
      // Saved right after its last repetition: carry on with the next one.
      _count = 0;
      if (_index < _wird.steps.length - 1) _index++;
    }
    _done = this.step.slot;
    _from = _to = _count.toDouble();
    _moveFor = 0;
    _exit = null;
    _swapped = true;
    _gone = null;
    _endAt = null;
    _endPending = null;
    _landAt = null;
    _hidden = false;
    _apexFrom = _apexTo = _apexFor(_index);
    _enteredAt = _now;
    _enterSide = 1;
    _textFrom = .08;
    _run(1.4);
  }

  /// Restore an already recorded completion without replaying or recording it.
  void restoreCompleted() {
    jump(_wird.steps.length - 1);
    _count = step.count;
    _done = _wird.slots;
    _hidden = true;
    _endAt = _now - WirdEnding.total;
    notifyListeners();
  }

  // --- bead travel --------------------------------------------------------
  double _from = 0, _to = 0, _moveAt = 0, _moveFor = 0, _drag = 0;
  bool _dragging = false;

  double get progress {
    if (_dragging) return _from + _drag;
    if (_moveFor == 0) return _to;
    return Misbaha.lerp(
      _from,
      _to,
      Misbaha.easeOut(_moveAt, _moveAt + _moveFor, _now),
    );
  }

  void _moveTo(double v, double seconds) {
    _from = progress;
    _dragging = false;
    _to = v;
    _moveAt = _now;
    _moveFor = reduceMotion ? 0 : seconds;
    _run(seconds);
  }

  // --- input ----------------------------------------------------------------
  Offset? rippleAt;
  double _tapAt = -10;
  double? get ripple {
    final t = (_now - _tapAt) / .55;
    return reduceMotion || t < 0 || t >= 1 ? null : t;
  }

  double get numberScale => 1 + .05 * math.sin(math.pi * _pulse(_tapAt, .39));

  void tap([Offset? position]) {
    if (_endAt != null || _endPending != null) return;
    if (_sheet) return;
    if (_exit != null && !_swapped) {
      // Impatient reader: bring the next dhikr now, count nothing.
      _exitAt = _now - _exit!.swap;
      _swap();
      return;
    }
    rippleAt = position;
    _tapAt = _now;
    _countOne();
  }

  void dragStart() {
    if (_endAt != null ||
        _endPending != null ||
        _sheet ||
        !_swapped ||
        beadless(_index)) {
      return;
    }
    _from = _count.toDouble();
    _drag = 0;
    _dragging = true;
  }

  void dragUpdate(double dx) {
    if (!_dragging) return;
    _drag = Misbaha.clamp01(_drag - dx / Strand.dragLength(step.count));
    notifyListeners();
  }

  void dragEnd({bool fling = false}) {
    if (!_dragging) return;
    if (_drag > .35 || (fling && _drag > .05)) {
      _countOne();
    } else {
      _moveTo(_count.toDouble(), .28);
    }
  }

  void _countOne() {
    _count++;
    final last = _count >= step.count;
    if (!beadless(_index)) _moveTo(_count.toDouble(), .42);
    _run(.6);
    if (vibration) {
      last ? HapticFeedback.mediumImpact() : HapticFeedback.selectionClick();
    }
    onProgress?.call(_index, _count);
    if (last) _complete();
  }

  // --- finishing a dhikr -------------------------------------------------------
  ExitTimeline? _exit;
  double _exitAt = 0;
  bool _swapped = true;
  int _exitCount = 0;
  int _exitSlot = 0;

  void _complete() {
    final ends = _wird.endsSlot(_index);
    final last = _index == _wird.steps.length - 1;
    if (reduceMotion) {
      if (ends) _done = step.slot + 1;
      if (last) {
        _endPending = _now;
        return _run(.1);
      }
      jump(_index + 1);
      onProgress?.call(_index, 0);
      return;
    }
    // Inside a compound dhikr nothing joins the wird strand yet.
    final exit = ExitTimeline(joins: ends, light: beadless(_index));
    _exit = exit;
    _exitAt = _now;
    _exitCount = step.count;
    _exitSlot = step.slot;
    _swapped = false;
    if (ends) {
      _landAt = _now + exit.landing;
      _landSlot = step.slot;
    }
    if (last) _endPending = _now + exit.landing + .30;
    _run(exit.total + .1);
  }

  double? _landAt;
  int _landSlot = 0;

  void _swap() {
    _swapped = true;
    _textFrom = _exit!.textDelay;
    if (_index == _wird.steps.length - 1) {
      _hidden = true;
      return;
    }
    _enter(_index + 1, forward: true);
  }

  bool _hidden = false;

  /// True once the last dhikr has left and nothing follows it.
  bool get empty => _hidden;

  // --- entering ---------------------------------------------------------------
  double _enteredAt = -10;
  double _enterSide = 1;
  double _apexFrom = Strand.apexBeads, _apexTo = Strand.apexBeads;

  double _apexFor(int i) => beadless(i) ? Strand.apexOnce : Strand.apexBeads;

  void _enter(int i, {required bool forward}) {
    _apexFrom = apex;
    _index = i;
    _count = countForStep?.call(i) ?? 0;
    _from = _to = _count.toDouble();
    _moveFor = 0;
    _hidden = false;
    _apexTo = _apexFor(i);
    _enteredAt = _now;
    _enterSide = forward ? 1 : -1;
    _run(1.4);
    onProgress?.call(i, 0);
  }

  double get entered => _now - _enteredAt;

  /// Where the string will rest for this dhikr; text is laid out against it.
  double get restingApex => _apexTo;
  double get apex => reduceMotion
      ? _apexTo
      : Misbaha.lerp(_apexFrom, _apexTo, Misbaha.easeInOut(0, .60, entered));

  /// Beads sliding out after السابق / التالي.
  ({int n, double p, double side, double at})? _gone;

  /// Moves with السابق / التالي, without counting.
  void go(int delta) {
    if (_endAt != null || _endPending != null || _sheet) return;
    final to = _index + delta;
    if (to < 0 || to >= _wird.steps.length) return;
    if (_exit == null && !beadless(_index) && !reduceMotion) {
      _gone = (
        n: step.count,
        p: progress,
        side: delta > 0 ? 1.0 : -1.0,
        at: _now,
      );
    }
    _dragging = false;
    _exit = null;
    _textFrom = .08;
    _landAt = null;
    _swapped = true;
    _done = _wird.steps[to].slot;
    _enter(to, forward: delta > 0);
  }

  double _textFrom = .08;

  double get textOpacity {
    if (reduceMotion) return _endAt != null ? 0 : 1;
    if (_hidden) return 0;
    if (_exit != null && !_swapped) {
      final s = _exit!.swap;
      return 1 - Misbaha.easeInOut(s - .28, s, _now - _exitAt);
    }
    return Misbaha.easeOut(_textFrom, _textFrom + .47, entered);
  }

  double get textShift {
    if (reduceMotion) return 0;
    if (_exit != null && !_swapped) return -14 * (1 - textOpacity);
    return 16 * _enterSide * (1 - textOpacity);
  }

  // --- ending ---------------------------------------------------------------------
  double? _endPending;
  double? _endAt;

  /// Seconds since the wird strand started bending, or null.
  double? get ending => _endAt == null
      ? null
      : (reduceMotion
            ? WirdEnding.total
            : math.min(_now - _endAt!, WirdEnding.total));

  // --- beads look -------------------------------------------------------------------
  BeadStyle _style, _previousStyle;
  double _styleAt = -10;
  BeadStyle get style => _style;
  BeadStyle get previousStyle => _previousStyle;

  // The picker shows a bead live; closing without saving brings the old one back.
  bool _sheet = false;
  bool get picking => _sheet;
  late BeadStyle _saved = _style;

  void openStyles() {
    if (_endAt != null || _endPending != null) return;
    _saved = _style;
    _sheet = true;
    notifyListeners();
  }

  void closeStyles({required bool save}) {
    if (!_sheet) return;
    _sheet = false;
    if (!save) setStyle(_saved);
    notifyListeners();
  }

  void setStyle(BeadStyle next) {
    if (next == _style) return;
    _previousStyle = _style;
    _style = next;
    _styleAt = _now;
    if (vibration) HapticFeedback.selectionClick();
    _run(.95);
  }

  /// The new material passes over the strand from right to left.
  double blendAt(double x) {
    if (reduceMotion) return 1;
    final delay = (390 - x) / 390 * .45;
    return Misbaha.easeInOut(_styleAt + delay, _styleAt + delay + .38, _now);
  }

  double get blend =>
      reduceMotion ? 1 : Misbaha.easeInOut(_styleAt, _styleAt + .8, _now);

  double _pulse(double at, double length) {
    final t = (_now - at) / length;
    return t < 0 || t >= 1 ? 0 : t;
  }

  // --- everything on the reading strand ------------------------------------------------
  ({List<BeadSprite> beads, List<LightSprite> lights}) sprites() {
    final beads = <BeadSprite>[];
    final lights = <LightSprite>[];
    final y = apex;
    final exit = _exit;
    if (exit != null) {
      exit.build(
        _now - _exitAt,
        n: _exitCount,
        apex: y,
        targetX: Strand.slotX(_exitSlot, _wird.slots),
        beads: beads,
        lights: lights,
      );
    }
    if (_gone case final g?) {
      final away = Misbaha.easeInOut(0, .5, _now - g.at);
      if (away < 1) {
        for (
          var i = math.max(1, g.p.floor() - 14);
          i <= math.min(g.n, g.p.floor() + 9);
          i++
        ) {
          final s = Strand.position(i, g.n, g.p) - g.side * 640 * away;
          if (s.abs() > 300) continue;
          final q = Strand.at(s, y);
          beads.add(BeadSprite(q.x, q.y, Strand.beadRadius(g.n)));
        }
      }
    }
    final showCurrent =
        !_hidden && (_exit == null || _swapped) && !beadless(_index);
    if (showCurrent) {
      final n = step.count;
      final r = Strand.beadRadius(n);
      final p = progress;
      final first = Strand.flows(n) ? math.max(1, p.floor() - 14) : 1;
      final last = Strand.flows(n) ? math.min(n, p.floor() + 9) : n;
      for (var i = first; i <= last; i++) {
        var s = Strand.position(i, n, p);
        if (!reduceMotion) {
          final delay = (_enterSide > 0 ? i - first : last - i) * .035;
          s +=
              _enterSide *
              470 *
              (1 - Misbaha.easeOut(delay, delay + .80, entered));
        }
        if (s.abs() > 300) continue;
        final q = Strand.at(s, y);
        beads.add(BeadSprite(q.x, q.y, r));
      }
    }
    return (beads: beads, lights: lights);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
