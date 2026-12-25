import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';

/// Every movement of the adhan pages.
///
/// Each page has one progress value, 0 closed .. 1 open, and draws itself from
/// it; closing plays the same value backwards, so it can turn around halfway.
/// Listeners are told only while something moves. The slow life of the sky is
/// separate, in [life], and repaints the sky alone.
class AdhanMotion extends ChangeNotifier {
  AdhanMotion(TickerProvider vsync, {required int current})
    : _current = current,
      _vsync = vsync {
    _opening = _page(2200, 200);
    _list = _page(900, 800);
    _one = _page(900, 800);
    _voice = _page(950, 850);
    _month = _page(900, 800);
    _moment = _page(1300, 1000);
    _momentWords = _page(2000, 1);
    _momentLeave = _page(450, 1);
    _play = _page(400, 400);
    _looking = _page(250, 400);
    _sky = _place(current.toDouble());
    _active = _place(current.toDouble());
    _look = _place(current.toDouble());
    prayer = _place(current.toDouble());
    day = _place(0);
    voice = _place(0);
    _follower = vsync.createTicker(_follow);
    _fast = vsync.createTicker(_liveFast);
  }

  final TickerProvider _vsync;
  final _controllers = <AnimationController>[];
  late final AnimationController _opening, _list, _one, _voice, _month;
  late final AnimationController _moment, _momentWords, _momentLeave;
  late final AnimationController _play, _looking, _sky, _active, _look;

  /// Which prayer, day and voice the inner pages show; fractions while moving.
  late final AnimationController prayer, day, voice;

  AnimationController _page(int open, int close) => _keep(
    AnimationController(
      vsync: _vsync,
      duration: Duration(milliseconds: open),
      reverseDuration: Duration(milliseconds: close),
    ),
  );

  AnimationController _place(double value) =>
      _keep(AnimationController.unbounded(vsync: _vsync, value: value));

  AnimationController _keep(AnimationController controller) {
    _controllers.add(controller..addListener(notifyListeners));
    return controller;
  }

  // ---- What the pages draw from.

  /// Seconds since the first opening began, as the design counts them.
  double get opening => _opening.value * 2.2;
  double get list => AdhanCurve.smooth(_list.value);
  double get one => AdhanCurve.smooth(_one.value);
  double get voicePage => AdhanCurve.smooth(_voice.value);
  double get month => AdhanCurve.smooth(_month.value);
  double get moment => AdhanCurve.smooth(_moment.value);

  /// Seconds since the adhan began, and how far its words have left.
  double get momentWords => _momentWords.value * 2;
  double get momentLeave => AdhanCurve.smooth(_momentLeave.value);
  double get playing => AdhanCurve.smooth(_play.value);

  /// How much the finger on the row leads the page, 0..1.
  double get looking => AdhanCurve.smooth(_looking.value);
  bool get isLooking => _looking.value > 0;
  double get look => _look.value;

  /// The colour of the sky and the prayer lit in the row. 5 is fajr again.
  double get sky => AdhanCurve.mix(_sky.value, look, looking);
  double get active => AdhanCurve.mix(_active.value, look, looking);

  // ---- Pages.

  bool get hasInnerPage =>
      _opens(_list) || _opens(_month) || _opens(_moment) || _opens(_one);

  bool get atNumber =>
      _list.value == 0 && _month.value == 0 && _moment.value == 0;

  static bool _opens(AnimationController page) => page.isForwardOrCompleted;

  /// The first arrival on the page.
  void arrive() {
    if (_opening.value == 0) _opening.forward();
  }

  void openList() {
    stopLooking();
    _list.forward();
  }

  void openPrayer(int index) {
    prayer.value = index.toDouble();
    _one.forward();
  }

  void openVoice() => _voice.forward();

  void openMonth() {
    stopLooking();
    _month.forward();
  }

  void closeMonth() => _month.reverse();

  /// The month follows the finger; [delta] is a share of its whole way.
  void dragMonth(double delta) {
    stopLooking();
    _dragged ??= _month.value > .5;
    _month.value += delta;
  }

  /// A third of the way is enough to turn the page, in both directions.
  void releaseMonth(double velocity) {
    final wasOpen = _dragged ?? _month.value > .5;
    _dragged = null;
    final open = velocity.abs() > 250
        ? velocity > 0
        : _month.value > (wasOpen ? .7 : .3);
    open ? _month.forward() : _month.reverse();
  }

  /// Whether the month was open when the finger took it.
  bool? _dragged;

  /// Closes the page on top. False when only the number page is left.
  bool back() {
    if (_opens(_voice)) {
      _voice.reverse();
      play(false);
    } else if (_opens(_one)) {
      _one.reverse();
    } else if (_opens(_list)) {
      _list.reverse();
    } else if (_opens(_month)) {
      _month.reverse();
    } else {
      return false;
    }
    return true;
  }

  void closeAll() {
    play(false);
    for (final page in [_voice, _one, _list, _month]) {
      page.reverse();
    }
  }

  bool get isPlaying => _opens(_play);

  void play(bool on) {
    on ? _play.forward() : _play.reverse();
    _updateLife();
  }

  // ---- The adhan.

  Future<void> startAdhan() async {
    _momentLeave.value = 0;
    _momentWords.forward(from: 0);
    _updateLife();
    await _moment.forward().orCancel.catchError((Object _) {});
  }

  Future<void> stopAdhan() async {
    _momentLeave.forward();
    await _moment.reverse().orCancel.catchError((Object _) {});
    _momentWords.value = 0;
    _momentLeave.value = 0;
    _updateLife();
  }

  // ---- The place in the day.

  int _current;

  /// Moves to [current]; [melt] is how far its sky has turned into the next.
  void setPlace(int current, double melt, {bool animate = true}) {
    _current = current;
    _go(_sky, current + AdhanCurve.smooth(melt), 900, animate);
    _go(_active, current.toDouble(), 550, animate);
  }

  void _go(AnimationController place, double target, int ms, bool animate) {
    if (!animate) {
      place.value = target;
      return;
    }
    // From isha the way to fajr goes forward: 4 to 5, and 5 is 0.
    if (target < place.value - 2) target += 5;
    if ((target - place.value).abs() < .0001) return;
    place
        .animateTo(
          target,
          duration: Duration(milliseconds: ms),
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(() {
          if (place.value >= 5) place.value -= 5;
        });
  }

  // ---- Looking along the row.

  late final Ticker _follower;
  Timer? _hold;
  double _finger = 0;
  Duration _followed = Duration.zero;

  void lookAt(double position) {
    _hold?.cancel();
    if (!isLooking) _look.value = _current.toDouble();
    _look.stop();
    // Asked on every move of the finger: starting it again each time would
    // hold it at its beginning.
    if (!_looking.isForwardOrCompleted) _looking.forward();
    _finger = AdhanCurve.magnet(position.clamp(0, 4).toDouble());
    if (!_follower.isActive) {
      _followed = Duration.zero;
      _follower.start();
    }
  }

  /// A little behind the finger, so that a shaky finger moves smoothly.
  void _follow(Duration elapsed) {
    final seconds = (elapsed - _followed).inMicroseconds / 1e6;
    _followed = elapsed;
    _look.value += (_finger - _look.value) * (1 - math.exp(-seconds * 16));
    if ((_finger - _look.value).abs() < .0005) {
      _look.value = _finger;
      _follower.stop();
    }
  }

  void lookBriefly(int index) {
    lookAt(index.toDouble());
    endLook(after: const Duration(milliseconds: 1900));
  }

  /// Returns to the present after a moment.
  void endLook({Duration after = const Duration(milliseconds: 280)}) {
    _hold?.cancel();
    _hold = Timer(after, stopLooking);
  }

  void stopLooking() {
    _hold?.cancel();
    _follower.stop();
    if (!isLooking) return;
    _look
        .animateTo(
          _current.toDouble(),
          duration: const Duration(milliseconds: 750),
          curve: Curves.easeInOutCubic,
        )
        .whenComplete(() {
          if (!_follower.isActive) _looking.reverse();
        });
  }

  // ---- Inner pages that move sideways.

  /// Rests on the whole number the throw leads to.
  void settle(
    AnimationController place,
    double velocity, {
    required int last,
    double? from,
  }) {
    var target = (place.value + velocity * .22).roundToDouble();
    if (from != null) target = target.clamp(from - 1, from + 1);
    glide(place, target.clamp(0, last).toInt());
  }

  void glide(AnimationController place, int target) => place.animateTo(
    target.toDouble(),
    duration: Duration(
      milliseconds:
          420 + (60 * (target - place.value).abs()).round().clamp(0, 280),
    ),
    curve: Curves.easeOutCubic,
  );

  // ---- The slow life of the sky.

  static const _calmStep = Duration(milliseconds: 50);
  final _life = _Signal();
  late final Ticker _fast;
  Timer? _calm;
  Duration _lived = Duration.zero;
  bool _alive = false;
  double _seconds = 7;

  /// Told when only the light changes.
  Listenable get life => _life;
  double get seconds => _seconds;

  /// The sky breathes only while someone can see it.
  void setAlive(bool alive) {
    if (_alive == alive) return;
    _alive = alive;
    _updateLife();
  }

  /// Twenty small steps a second are enough for a slow breath and let the
  /// screen rest in between; a voice needs every frame.
  void _updateLife() {
    final voice =
        _alive && (isPlaying || _momentWords.value > 0 || _opens(_moment));
    if (voice && !_fast.isActive) {
      _lived = Duration.zero;
      _fast.start();
    } else if (!voice) {
      _fast.stop();
    }
    if (_alive && !voice) {
      _calm ??= Timer.periodic(_calmStep, (_) => _live(.05));
    } else {
      _calm?.cancel();
      _calm = null;
    }
  }

  void _liveFast(Duration elapsed) {
    _live((elapsed - _lived).inMicroseconds / 1e6);
    _lived = elapsed;
  }

  void _live(double seconds) {
    _seconds += seconds;
    _life.tell();
  }

  @override
  void dispose() {
    _hold?.cancel();
    _calm?.cancel();
    _follower.dispose();
    _fast.dispose();
    for (final controller in _controllers) {
      controller.dispose();
    }
    _life.dispose();
    super.dispose();
  }
}

class _Signal extends ChangeNotifier {
  void tell() => notifyListeners();
}
