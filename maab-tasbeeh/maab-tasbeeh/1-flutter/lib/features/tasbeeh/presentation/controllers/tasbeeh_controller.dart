import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../domain/bead_style.dart';
import '../../domain/misbaha_geometry.dart';

enum TasbeehPhase { counting, revealing, done }

/// Owns the count and every running animation, driven by one [Ticker].
/// The ticker stops by itself as soon as nothing is moving.
class TasbeehController extends ChangeNotifier {
  TasbeehController({
    required TickerProvider vsync,
    int count = 0,
    int target = 33,
    BeadStyle style = BeadStyle.emerald,
    this.vibration = true,
    this.onCountChanged,
    this.onCompleted,
  }) : assert(target > 0),
       _count = count.clamp(0, target),
       _target = target,
       _style = style,
       _previousStyle = style,
       _phase = count >= target ? TasbeehPhase.done : TasbeehPhase.counting,
       _from = count.clamp(0, target).toDouble(),
       _to = count.clamp(0, target).toDouble() {
    _ticker = vsync.createTicker(_onTick);
  }

  late final Ticker _ticker;
  final ValueChanged<int>? onCountChanged;

  /// Called once, at the moment the last bead is counted.
  final VoidCallback? onCompleted;

  bool vibration;

  /// Set from MediaQuery.disableAnimations: jumps straight to the final states.
  bool reduceMotion = false;

  // --- state -------------------------------------------------------------
  int _count;
  int _target;
  BeadStyle _style;
  BeadStyle _previousStyle;
  TasbeehPhase _phase;
  bool _customizing = false;

  int get count => _count;
  int get target => _target;
  BeadStyle get style => _style;
  BeadStyle get previousStyle => _previousStyle;
  TasbeehPhase get phase => _phase;
  bool get customizing => _customizing;

  // --- clock ---------------------------------------------------------------
  double _now = 0; // seconds, keeps growing across ticker restarts
  double _base = 0;
  double _busyUntil = 0;

  void _run(double seconds) {
    final until = _now + seconds;
    if (until > _busyUntil) _busyUntil = until;
    if (!_ticker.isActive) {
      _base = _now;
      _ticker.start();
    }
    notifyListeners();
  }

  void _onTick(Duration elapsed) {
    _now = _base + elapsed.inMicroseconds / 1e6;
    if (_phase == TasbeehPhase.revealing && _now - _revealAt >= RevealTimeline.total) {
      _phase = TasbeehPhase.done;
    }
    if (_leavingAt != null && _now - _leavingAt! >= _leaveOut) _finishLeaving();
    if (_now >= _busyUntil) _ticker.stop();
    notifyListeners();
  }

  // --- bead travel ---------------------------------------------------------
  double _from;
  double _to;
  double _moveAt = 0;
  double _moveFor = 0;
  double _drag = 0;

  /// Counted beads, fractional while a bead is travelling.
  double get progress {
    if (_dragging) return _from + _drag;
    if (_moveFor == 0) return _to;
    return Misbaha.lerp(_from, _to, Misbaha.easeOut(_moveAt, _moveAt + _moveFor, _now));
  }

  void _moveTo(double value, double seconds) {
    _from = progress;
    _dragging = false;
    _drag = 0;
    _to = value;
    _moveAt = _now;
    _moveFor = reduceMotion ? 0 : seconds;
    _run(seconds);
  }

  // --- counting --------------------------------------------------------------
  final List<double> _taps = [];
  double _pulseAt = -10;
  Offset? rippleAt;

  bool get _canCount =>
      _phase == TasbeehPhase.counting && !_customizing && _leavingAt == null;

  void tap([Offset? position]) {
    if (!_canCount || _count >= _target) return;
    rippleAt = position;
    _countOne();
  }

  void _countOne() {
    _count++;
    final last = _count == _target;
    _pulseAt = _now;
    if (!reduceMotion) {
      _taps.add(_now);
      if (_taps.length > 6) _taps.removeAt(0);
    }
    _moveTo(
      _count.toDouble(),
      last ? RevealTimeline.lastBeadTravel : RevealTimeline.beadTravel,
    );
    _run(2); // tassel swing after the tap
    if (vibration) {
      last ? HapticFeedback.heavyImpact() : HapticFeedback.selectionClick();
    }
    onCountChanged?.call(_count);
    if (last) {
      _revealAt = _now;
      _phase = reduceMotion ? TasbeehPhase.done : TasbeehPhase.revealing;
      _run(RevealTimeline.total + .1);
      onCompleted?.call();
    }
  }

  // --- pulling a bead with the finger -------------------------------------------
  static const double _dragLength = (Misbaha.pitch + Misbaha.gap) * Misbaha.arcBeadRadius;
  bool _dragging = false;

  void dragStart() {
    if (!_canCount || _count >= _target) return;
    _from = _count.toDouble();
    _drag = 0;
    _dragging = true;
  }

  /// [dx] in design points; the bead travels from right to left.
  void dragUpdate(double dx) {
    if (!_dragging) return;
    _drag = Misbaha.clamp01(_drag - dx / _dragLength);
    notifyListeners();
  }

  void dragEnd({bool fling = false}) {
    if (!_dragging) return;
    if (_drag > .35 || (fling && _drag > .05)) {
      rippleAt = null;
      _countOne();
    } else {
      _moveTo(_count.toDouble(), .28);
    }
  }

  // --- completion ------------------------------------------------------------
  double _revealAt = -100;

  /// Seconds since the last tap, or null while counting.
  double? get revealTime => switch (_phase) {
    TasbeehPhase.counting => null,
    TasbeehPhase.revealing => _now - _revealAt,
    TasbeehPhase.done => RevealTimeline.total,
  };

  static const double _leaveOut = .26;
  static const double _leaveIn = .42;
  double? _leavingAt;
  double _arrivedAt = -10;
  VoidCallback? _afterLeaving;

  /// Fades the finished misbaha out and starts a fresh round.
  void startAgain({VoidCallback? whenHidden}) {
    if (_phase == TasbeehPhase.counting || _leavingAt != null) return;
    _afterLeaving = whenHidden;
    if (reduceMotion) return _finishLeaving();
    _leavingAt = _now;
    _run(_leaveOut + _leaveIn + .05);
  }

  void _finishLeaving() {
    _leavingAt = null;
    _phase = TasbeehPhase.counting;
    _count = 0;
    _from = _to = 0;
    _moveFor = 0;
    _taps.clear();
    _arrivedAt = _now;
    _afterLeaving?.call();
    _afterLeaving = null;
    onCountChanged?.call(0);
    notifyListeners();
  }

  /// Opacity of the whole page content while switching rounds.
  double get stageOpacity {
    if (reduceMotion) return 1;
    if (_leavingAt != null) {
      return 1 - Misbaha.easeInOut(_leavingAt!, _leavingAt! + _leaveOut, _now);
    }
    return Misbaha.easeOut(_arrivedAt, _arrivedAt + _leaveIn, _now);
  }

  /// Rolls the beads back to zero.
  void reset() {
    if (!_canCount || _count == 0) return;
    _count = 0;
    _moveTo(0, .70);
    if (vibration) HapticFeedback.mediumImpact();
    onCountChanged?.call(0);
  }

  // --- "شكل السبحة" sheet --------------------------------------------------------
  double _sheetFrom = 0;
  double _sheetTo = 0;
  double _sheetAt = -10;
  double _styleAt = -10;
  late BeadStyle _savedStyle = _style;

  double get sheet => reduceMotion
      ? _sheetTo
      : Misbaha.lerp(
          _sheetFrom,
          _sheetTo,
          Misbaha.easeOut(_sheetAt, _sheetAt + .46, _now),
        );

  /// 0 = previous bead style, 1 = current one.
  double get styleBlend =>
      reduceMotion ? 1 : Misbaha.easeInOut(_styleAt, _styleAt + .32, _now);

  void openStyles() {
    if (!_canCount) return;
    _savedStyle = _style;
    _customizing = true;
    _slideSheet(1);
  }

  /// [save] false restores the bead the user had before opening the sheet.
  void closeStyles({required bool save, int? target}) {
    if (!_customizing) return;
    if (!save) previewStyle(_savedStyle);
    _customizing = false;
    if (save && target != null && target != _target) {
      _target = target;
      _count = 0;
      _moveTo(0, .70);
      onCountChanged?.call(0);
    }
    _slideSheet(0);
  }

  void _slideSheet(double to) {
    _sheetFrom = sheet;
    _sheetTo = to;
    _sheetAt = _now;
    _run(.5);
  }

  void previewStyle(BeadStyle next) {
    if (next == _style) return;
    _previousStyle = _style;
    _style = next;
    _styleAt = _now;
    if (vibration) HapticFeedback.selectionClick();
    _run(.36);
  }

  // --- values read by the view ------------------------------------------------------
  double get hang {
    if (reduceMotion) return 0;
    var a = 0.0;
    for (final t in _taps) {
      a += RevealTimeline.tapSwing(_now - t);
    }
    final reveal = revealTime;
    if (_phase == TasbeehPhase.revealing && reveal != null) {
      a += RevealTimeline.hang(reveal);
    }
    return a;
  }

  /// 0..1 while the touch ripple is alive, otherwise null.
  double? get ripple {
    final t = (_now - _pulseAt) / .55;
    return reduceMotion || t < 0 || t >= 1 ? null : t;
  }

  double get numberScale {
    final t = (_now - _pulseAt) / .39;
    if (reduceMotion || t < 0 || t >= 1) return 1;
    return 1 + .045 * (4 * t * (1 - t));
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
