import 'dart:math' as math;
import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../domain/bead_style.dart';
import '../../domain/misbaha_geometry.dart';

enum TasbeehPhase { counting, revealing, done }

/// Presentation-only ticker adapted from the supplied Misbaha engine.
/// The endpoints are strand positions, never a second session counter.
class MisbahaMotion extends ChangeNotifier {
  MisbahaMotion(
    TickerProvider vsync,
    BeadStyle style,
    double position,
    bool complete,
  ) : _style = style,
      _previousStyle = style,
      _from = position,
      _to = position,
      _phase = complete ? TasbeehPhase.done : TasbeehPhase.counting {
    _ticker = vsync.createTicker(_onTick);
  }

  late final Ticker _ticker;
  bool reduceMotion = false;
  bool vibration = false;
  bool rippleEnabled = true;
  BeadStyle _style;
  BeadStyle _previousStyle;
  TasbeehPhase _phase;
  bool _customizing = false;

  BeadStyle get style => _style;
  BeadStyle get previousStyle => _previousStyle;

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
    if (_phase == TasbeehPhase.revealing &&
        _now - _revealAt >= RevealTimeline.total) {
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
    return Misbaha.lerp(
      _from,
      _to,
      Misbaha.easeOut(_moveAt, _moveAt + _moveFor, _now),
    );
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

  bool get canCount => _canCount && sheet == 0;
  void settle(double position, bool complete) {
    _phase = complete ? TasbeehPhase.done : TasbeehPhase.counting;
    _leavingAt = null;
    _afterLeaving = null;
    _dragging = false;
    _moveFor = 0;
    _from = _to = position;
    _taps.clear();
    _pulseAt = -10;

    notifyListeners();
  }

  // The package stops at the last bead. For an unlimited strand, join
  // its two solved endpoint poses along the same circular string.
  MisbahaFrame solve({
    required int count,
    required double zoom,
    required double hang,
    required double reveal,
    required double arcCenterY,
    required double fullCenterY,
  }) {
    final p = progress;
    final cycle = count + 1.0;
    final local = p % cycle;
    MisbahaFrame frame(double value) => Misbaha.solve(
      count: count,
      progress: value,
      revealPosition: revealTime == null ? null : _to,
      zoom: zoom,
      hang: hang,
      reveal: reveal,
      arcCenterY: arcCenterY,
      fullCenterY: fullCenterY,
    );
    if (local <= count) return frame(local);
    final first = frame(0);

    final last = frame(count.toDouble());
    final t = local - count;
    BeadPose slide(BeadPose a, BeadPose b) {
      final angle = Misbaha.lerp(a.angle, b.angle, t);
      return BeadPose(
        index: a.index,
        angle: angle,
        x: Misbaha.centerX + last.radius * math.cos(angle),
        y: last.centerY + last.radius * math.sin(angle),
        opacity: Misbaha.lerp(a.opacity, b.opacity, t),
      );
    }

    final incoming = {for (final b in first.beads) b.index: b};
    final outgoing = {for (final b in last.beads) b.index: b};
    BeadPose hidden(BeadPose b) =>
        BeadPose(index: b.index, x: b.x, y: b.y, angle: b.angle, opacity: 0);
    return MisbahaFrame(
      centerY: last.centerY,
      radius: last.radius,
      beadRadius: last.beadRadius,
      imamUnit: last.imamUnit,
      hang: hang,
      stringBottom: last.stringBottom,
      imam: slide(last.imam!, first.imam!),
      beads: [
        for (final b in last.beads) slide(b, incoming[b.index] ?? hidden(b)),
        for (final b in first.beads)
          if (!outgoing.containsKey(b.index)) slide(hidden(b), b),
      ],
    );
  }

  // Each normal cycle includes one extra visual step for the imam.
  // Keep the motion local even when a long saved session is restored.
  static double position(int sessionCount, int beads) =>
      (sessionCount % beads).toDouble();

  void passTerminal(int beads) {
    advance(beads + 1.0, last: false);
  }

  void normalize(int beads) {
    if (_to <= beads) return;
    // Preserve an unfinished crossing when another tap arrives.
    _from -= beads + 1;
    _to -= beads + 1;
  }

  void undoTerminal(int beads) {
    _from = _to = beads + 1.0;
    _moveFor = 0;
    rewind(beads - 1.0);
  }

  void rewind(double position) => _moveTo(position, .70);

  void complete(int beads, int sessionCount) {
    // Keep the current fractional pose (including a drag or terminal pass).
    // The last tap advances to its real bead, even on a partial strand.
    final end = position(sessionCount, beads);
    advance(end == 0 ? beads.toDouble() : end, last: true);
  }

  void advance(double position, {required bool last}) {
    if (last && customizing) closeStyles(save: false);
    if (!last && _phase != TasbeehPhase.counting) return;
    _pulseAt = _now;
    if (!reduceMotion) {
      _taps.add(_now);
      if (_taps.length > 6) _taps.removeAt(0);
    }
    _moveTo(
      position,
      last ? RevealTimeline.lastBeadTravel : RevealTimeline.beadTravel,
    );
    _run(2); // tassel swing after the tap
    if (last) {
      _revealAt = _now;
      _phase = reduceMotion ? TasbeehPhase.done : TasbeehPhase.revealing;
      _run(RevealTimeline.total + .1);
    }
  }

  // --- pulling a bead with the finger -------------------------------------------
  static const double _dragLength =
      (Misbaha.pitch + Misbaha.gap) * Misbaha.arcBeadRadius;
  bool _dragging = false;

  void dragStart() {
    if (!canCount) return;
    _from = _to;
    _drag = 0;
    _dragging = true;
  }

  /// [dx] in design points; the bead travels from right to left.
  void dragUpdate(double dx) {
    if (!_dragging) return;
    _drag = Misbaha.clamp01(_drag - dx / _dragLength);
    notifyListeners();
  }

  void dragEnd(VoidCallback count, {bool fling = false}) {
    if (!_dragging) return;
    if (_drag > .35 || (fling && _drag > .05)) {
      rippleAt = null;
      count();
    } else {
      cancelDrag();
    }
  }

  void cancelDrag() {
    if (_dragging) _moveTo(_to, .28);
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

    _from = _to = 0;
    _moveFor = 0;
    _taps.clear();
    _arrivedAt = _now;
    _afterLeaving?.call();
    _afterLeaving = null;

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
  void closeStyles({required bool save}) {
    if (!_customizing) return;
    if (!save) previewStyle(_savedStyle);
    _customizing = false;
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
    return !rippleEnabled || reduceMotion || t < 0 || t >= 1 ? null : t;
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
