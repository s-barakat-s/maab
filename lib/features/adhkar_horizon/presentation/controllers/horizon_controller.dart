import 'package:flutter/foundation.dart';
import 'package:flutter/scheduler.dart';

import '../../domain/horizon_motion.dart';
import '../../domain/horizon_scene.dart';

/// The page behind the wirds: the page itself, or one that opened from it.
enum HorizonPanel { none, editor, duas }

/// Which wird is open, which panel is open, and the clock of every transition.
/// Its ticker stops as soon as nothing moves.
class HorizonController extends ChangeNotifier {
  HorizonController({required TickerProvider vsync, required PageState page})
    : _page = page {
    _ticker = vsync.createTicker((elapsed) {
      _now = _base + elapsed.inMicroseconds / 1e6;
      _advance();
      if (_now >= _busyUntil) {
        _base = _now;
        _ticker.stop();
      }
      notifyListeners();
    });
  }

  late final Ticker _ticker;
  double _now = 0, _base = 0, _busyUntil = 0;
  double get now => _now;

  bool reduceMotion = false;

  /// Moves the scroll view along with a transition.
  ValueChanged<double>? onScroll;

  void run(double seconds) {
    _busyUntil = _busyUntil > _now + seconds ? _busyUntil : _now + seconds;
    if (!_ticker.isActive) {
      _base = _now;
      _ticker.start();
    }
    notifyListeners();
  }

  void _advance() {
    final next = _next;
    if (next != null) {
      onScroll?.call(scrollNow);
      if (elapsed >= _seconds) _finish();
    }
    if (_panel != HorizonPanel.none && !_entering && openness <= 0) {
      _panel = HorizonPanel.none;
    }
  }

  // --- which wird is open ---------------------------------------------------
  PageState _page;
  PageState? _next;
  double _at = 0;
  bool _walking = false;

  /// The page as it was before the running transition, or as it is.
  PageState get page => _page;
  PageState? get next => _next;
  bool get walking => _walking;
  double get elapsed => _now - _at;
  double get _seconds => _walking ? Horizon.walk : Horizon.place;
  bool get moving => _next != null;

  /// Rows ignore taps while they are still travelling.
  bool get busy => _next != null && elapsed < Horizon.settled;
  String get open => (_next ?? _page).open;

  double get scrollNow => _next == null
      ? _page.scroll
      : Horizon.lerp(
          _page.scroll,
          _next!.scroll,
          Horizon.spring(elapsed, _walking ? 1.1 : Horizon.placeMove),
        );

  void choose(PageState next, {required double scroll, required bool walk}) {
    if (_next != null) _finish();
    if (next.open == _page.open) return;
    _page = _page.scrolled(scroll);
    if (reduceMotion) {
      _page = next;
      onScroll?.call(next.scroll);
      notifyListeners();
      return;
    }
    _next = next;
    _walking = walk;
    _at = _now;
    run(_seconds);
  }

  void _finish() {
    _page = _next!;
    _next = null;
    onScroll?.call(_page.scroll);
  }

  /// The list of wirds changed: show [page] at once.
  void replace(PageState page) {
    _next = null;
    _page = page;
    notifyListeners();
  }

  // --- panels ---------------------------------------------------------------
  HorizonPanel _panel = HorizonPanel.none;
  HorizonPanel get panel => _panel;
  double _panelAt = 0, _panelFrom = 0;
  bool _entering = false;
  bool get entering => _entering;

  double get panelSeconds => switch (_panel) {
    HorizonPanel.duas => Horizon.duasIn,
    _ => Horizon.editorIn,
  };

  /// 0 the wirds .. 1 the panel.
  double get openness {
    if (_panel == HorizonPanel.none) return 0;
    if (reduceMotion) return _entering ? 1 : 0;
    final t = _now - _panelAt;
    if (_entering) return Horizon.clamp01(_panelFrom + t / panelSeconds);
    final out = _panel == HorizonPanel.duas
        ? Horizon.duasOut
        : Horizon.editorOut;
    return Horizon.clamp01(_panelFrom - t / out);
  }

  /// When the panel was opened, for what appears inside it.
  double get panelAt => _panelAt;

  void enter(HorizonPanel panel) {
    if (_next != null) _finish();
    _panelFrom = _panel == panel ? openness : 0;
    _panel = panel;
    _entering = true;
    _panelAt = _now;
    run(panelSeconds + .5);
  }

  void leave() {
    if (_panel == HorizonPanel.none || !_entering) return;
    _panelFrom = openness;
    _entering = false;
    _panelAt = _now;
    if (reduceMotion) _panel = HorizonPanel.none;
    run(1.2);
  }

  // --- leaving for the reader -------------------------------------------------
  double _awayAt = -10;
  bool _away = false;
  bool get leavingForReader => _away;

  /// The words of the page: they step aside while the reader fades in.
  double get presence {
    if (reduceMotion) return 1;
    final t = _now - _awayAt;
    return _away ? 1 - Horizon.clamp01(t / .24) : Horizon.smooth(.1, .6, t);
  }

  void stepAside({required bool away}) {
    if (_away == away) return;
    _away = away;
    _awayAt = _now;
    run(.7);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}
