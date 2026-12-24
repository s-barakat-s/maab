import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import '../../tasbeeh/domain/misbaha_geometry.dart';
import '../domain/floating_motion.dart';

/// A value gliding to a new target from wherever it is.
class _Glide {
  _Glide(double value) : _from = value, to = value;

  double _from, to, _at = 0, _for = 0;

  void go(double target, double now, double seconds) {
    _from = at(now);
    to = target;
    _at = now;
    _for = seconds;
  }

  void set(double value) {
    _from = to = value;
    _for = 0;
  }

  double raw(double now) => _for <= 0 ? 1 : Misbaha.clamp01((now - _at) / _for);
  double at(double now) =>
      Misbaha.lerp(_from, to, Misbaha.easeOut(0, 1, raw(now)));
  double soft(double now) =>
      Misbaha.lerp(_from, to, Misbaha.easeInOut(0, 1, raw(now)));
}

/// Counting, the three modes, and every running animation.
class FloatingMisbahaController extends ChangeNotifier {
  FloatingMisbahaController({
    required TickerProvider vsync,
    int count = 0,
    int target = 33,
    int phrase = 0,
    this.vibration = true,
    this.restAfter = const Duration(seconds: 5),
    this.onCount,
    this.onReset,
    this.onUndo,
    this.onWindow,
    this.manual = false,
  }) : _count = count,
       _target = target,
       _phrase = phrase {
    _ticker = vsync.createTicker(_onTick);
    _progress.set(_beadsDone(count));
    _ring.set(ringShare);
  }

  late final Ticker _ticker;
  bool vibration;
  bool reduceMotion = false;
  Duration restAfter;

  /// The new count, after every tap.
  ValueChanged<int>? onCount;

  /// The count that was cleared / that is back.
  ValueChanged<int>? onReset, onUndo;

  /// Asks the system window for another size. Resolves to how far down the
  /// window had to be pushed to stay on the screen (0 when it did not).
  Future<double> Function(FloatingWindow window)? onWindow;

  /// Frames are stepped by [advance] instead of the clock.
  final bool manual;

  // --- clock --------------------------------------------------------------
  double _now = 0, _base = 0, _busyUntil = 0;
  bool _gone = false;

  void _run(double seconds) {
    if (_gone) return;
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

  void advance(double dt) {
    _step(_now + dt);
    if (manual && _idleAt != null && _now >= _idleAt!) _onIdle();
  }

  void _step(double now) {
    _now = now;
    final shrink = _shrinkAt;
    if (shrink != null && _now >= shrink) {
      _shrinkAt = null;
      _ask(FloatingWindow.of(_mode));
    }
    final rewind = _rewindAt;
    if (rewind != null && _now >= rewind) {
      _rewindAt = null;
      _progress.go(0, _now, _t(FloatingMotion.rewind));
      _run(FloatingMotion.rewind);
    }
    notifyListeners();
  }

  double _t(double seconds) => reduceMotion ? .001 : seconds;

  // --- modes --------------------------------------------------------------
  FloatingMode _mode = FloatingMode.rest;
  FloatingMode get mode => _mode;
  final _wake = _Glide(0), _open = _Glide(0);
  double? _shrinkAt;
  int _turn = 0;

  /// 0 = resting on the edge, 1 = out.
  double get wake => _wake.at(_now);

  /// 0 = one bead, 1 = the whole small misbaha.
  double get open => _open.soft(_now);

  double _shift = 0;

  /// How far the open window was pushed to stay on the screen.
  double get shift => _shift;

  Future<double> _ask(FloatingWindow w) async => await onWindow?.call(w) ?? 0;

  /// Growing: the window first, then the motion. Shrinking: the reverse.
  Future<void> go(FloatingMode next) async {
    if (next == _mode) return _keepAwake();
    final turn = ++_turn;
    final grows = next.index > _mode.index;
    _mode = next;
    if (grows) {
      _shrinkAt = null;
      final shift = await _ask(FloatingWindow.of(next));
      if (turn != _turn || _gone) return;
      if (next == FloatingMode.open) _shift = shift;
    }
    final slow = switch (next) {
      FloatingMode.rest => FloatingMotion.sleep,
      FloatingMode.count => grows ? FloatingMotion.wake : FloatingMotion.close,
      FloatingMode.open => FloatingMotion.open,
    };
    _wake.go(next == FloatingMode.rest ? 0 : 1, _now, _t(slow));
    _open.go(next == FloatingMode.open ? 1 : 0, _now, _t(slow));
    if (!grows) _shrinkAt = _now + _t(slow);
    _run(slow + .05);
    _keepAwake();
  }

  Timer? _idle;
  double? _idleAt;

  /// Restarts the wait before the bead goes back to the edge.
  void _keepAwake() {
    _idle?.cancel();
    _idleAt = null;
    if (_mode == FloatingMode.rest || restAfter <= Duration.zero) return;
    final wait = _mode == FloatingMode.open ? restAfter * 2 : restAfter;
    if (manual) {
      _idleAt = _now + wait.inMicroseconds / 1e6;
    } else {
      _idle = Timer(wait, _onIdle);
    }
  }

  void _onIdle() {
    if (_gone || _held) return _keepAwake();
    go(_mode == FloatingMode.open ? FloatingMode.count : FloatingMode.rest);
  }

  // --- counting -------------------------------------------------------------
  int _count, _target, _phrase;
  int get count => _count;

  /// 0 or less = no goal; the ring then fills once every 33.
  int get target => _target;
  int get phrase => _phrase;
  int get beads => FloatingMotion.beadsFor(_target);

  /// The strand is full: with a goal above 100 this happens once every 33.
  bool get _full => _count > 0 && _count % beads == 0;
  bool get _reached => _target > 0 ? _count >= _target : _full;
  double _beadsDone(int n) =>
      n > 0 && n % beads == 0 ? beads.toDouble() : (n % beads).toDouble();
  double get ringShare =>
      _target > 0 ? math.min(1, _count / _target) : _beadsDone(_count) / beads;

  final _progress = _Glide(0), _ring = _Glide(0), _slide = _Glide(0);
  double? _rewindAt;
  double _tapAt = -10, _lightAt = -10;

  /// Beads that crossed the gap, fractional while one is travelling.
  double get progress => _progress.at(_now);
  double get ring => _ring.at(_now);

  /// Beads that passed behind the round window since the start.
  double get slide => _slide.at(_now);

  /// 1 at the moment of a tap, fading to 0.
  double get pulse => 1 - Misbaha.clamp01((_now - _tapAt) / .36);

  /// 0..1 while light runs through a finished round, else null.
  double? get light {
    final t = (_now - _lightAt) / FloatingMotion.light;
    return t >= 0 && t < 1 ? t : null;
  }

  void tap() {
    _cleared = null;
    final fresh = _target > 0 && _count >= _target;
    // A full circle looks exactly like an untouched one: start over unseen.
    if (fresh || _full) _progress.set(0);
    if (_reached) _ring.set(0);
    _rewindAt = null;
    _count = fresh ? 1 : _count + 1;
    _tapAt = _now;
    _progress.go(_beadsDone(_count), _now, _t(FloatingMotion.cross));
    _ring.go(ringShare, _now, _t(FloatingMotion.slide));
    _slide.go(_slide.to + 1, _now, _t(FloatingMotion.slide));
    _run(FloatingMotion.cross);
    if (_reached) {
      _lightAt = _now + (reduceMotion ? 0 : .22);
      if (!FloatingMotion.closes(beads)) {
        _rewindAt = _lightAt + FloatingMotion.light;
      }
      _run(.22 + FloatingMotion.light + .05);
      if (vibration) HapticFeedback.heavyImpact();
    } else if (vibration) {
      HapticFeedback.lightImpact();
    }
    _keepAwake();
    _sent.add(_count);
    if (_sent.length > 64) _sent.removeAt(0);
    onCount?.call(_count);
  }

  /// Taps the app has not confirmed yet.
  final _sent = <int>[];

  /// The app's own value. A late confirmation of an earlier tap is ignored, so
  /// it never pulls the count back while the user is tapping fast.
  void sync({int? count, int? target, int? phrase}) {
    if (target != null && target != _target) {
      _target = target;
      _settle();
    }
    final known = count == null ? -1 : _sent.indexOf(count);
    if (known >= 0) {
      _sent.removeRange(0, known + 1);
    } else if (count != null && count != _count) {
      _sent.clear();
      _count = count;
      _settle();
    }
    if (phrase != null && phrase != _phrase) _showPhrase(phrase, 1);
  }

  void _settle() {
    _rewindAt = null;
    _progress.go(_beadsDone(_count), _now, _t(.5));
    _ring.go(ringShare, _now, _t(.5));
    _run(.55);
  }

  // --- reset, with a way back -------------------------------------------------
  int? _cleared;

  /// The first button is "undo" until the next tap.
  bool get canUndo => _cleared != null;

  void reset() {
    _keepAwake();
    final back = _cleared;
    if (back != null) {
      _cleared = null;
      _count = back;
      _sent.clear();
      _settle();
      onUndo?.call(back);
      return;
    }
    if (_count == 0) return;
    _cleared = _count;
    _count = 0;
    _sent.clear();
    _settle();
    if (vibration) HapticFeedback.mediumImpact();
    onReset?.call(_cleared!);
  }

  // --- dhikr --------------------------------------------------------------
  int _oldPhrase = 0;
  final _phraseIn = _Glide(1);
  int get oldPhrase => _oldPhrase;
  double get phraseIn => _phraseIn.at(_now);

  void showPhrase(int index) {
    _keepAwake();
    _showPhrase(index, 1);
  }

  void _showPhrase(int index, int direction) {
    _oldPhrase = _phrase;
    _phrase = index;
    _phraseIn.set(0);
    _phraseIn.go(1, _now, _t(FloatingMotion.phrase));
    _run(FloatingMotion.phrase + .05);
  }

  // --- finger -------------------------------------------------------------
  bool _held = false;
  final _press = _Glide(0);

  /// 0..1 while a finger holds the bead.
  double get press => _press.at(_now);

  void hold(bool down) {
    if (_held == down) return;
    _held = down;
    _press.go(down ? 1 : 0, _now, _t(FloatingMotion.press));
    _run(FloatingMotion.press + .05);
    _keepAwake();
  }

  @override
  void dispose() {
    _gone = true;
    _idle?.cancel();
    _ticker.dispose();
    super.dispose();
  }
}
