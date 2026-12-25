import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart'
    show HorizonShader;
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_driving_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_explore_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_home_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_journey_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_library_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_stations_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/pages/radio_timer_page.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_play_button.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_sky.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_status.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_voice.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

/// What a radio page may ask of the stage it stands on.
abstract interface class RadioStageHost {
  RadioFeatureScope get scope;
  RadioVoice get voice;

  /// The shared night-sky shader; null while loading.
  ui.FragmentShader? createShader();

  /// The sleep timer has just stopped the radio.
  bool get timerFinished;

  /// Which side the current station came from: 1 right, -1 left, 0 neither.
  int get direction;

  void open(RadioPlace place, {RadioShelf? shelf});
  void back();
  void returnHome();
  void togglePlay();
  void next();
  void previous();
  void play(RadioStation station, List<RadioStation> among, String label);
  Future<void> toggleFavorite(RadioStation station);
  void say(String message);
}

/// The radio: one sky, one wave and one play button, with pages that come and
/// go in front of them. The horizon moves from page to page instead of being
/// drawn again by each.
class RadioStage extends StatefulWidget {
  const RadioStage({required this.scope, super.key});

  final RadioFeatureScope scope;

  @override
  State<RadioStage> createState() => _RadioStageState();
}

class _Entry {
  _Entry(this.place, this.shelf, TickerProvider vsync, Duration duration)
    : motion = AnimationController(vsync: vsync, duration: duration) {
    curve = CurvedAnimation(parent: motion, curve: Curves.easeInOutCubic);
  }

  final RadioPlace place;
  final RadioShelf? shelf;
  final key = GlobalKey();
  final scroll = ScrollController();
  final AnimationController motion;
  late final CurvedAnimation curve;
  bool closing = false;

  void dispose() {
    curve.dispose();
    motion.dispose();
    scroll.dispose();
  }
}

double _offset(ScrollController scroll) =>
    scroll.hasClients && scroll.position.hasPixels ? scroll.offset : 0;

class _RadioStageState extends State<RadioStage>
    with TickerProviderStateMixin
    implements RadioStageHost {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
  );
  final _homeScroll = ScrollController();

  /// Pages above the home page, lowest first.
  final _entries = <_Entry>[];
  final _skyCache = RadioSkyCache();
  ui.FragmentShader? _shader;
  bool _still = false;
  bool _timerWasEnding = false;

  @override
  late final RadioVoice voice = RadioVoice(this);
  @override
  bool timerFinished = false;
  @override
  int direction = 0;
  @override
  RadioFeatureScope get scope => widget.scope;

  @override
  void initState() {
    super.initState();
    scope.addListener(_onRadio);
    scope.sleepTimer.addListener(_onTimer);
    if (HorizonShader.ready) {
      _shader = HorizonShader.create();
    } else {
      unawaited(
        HorizonShader.load().then((_) {
          if (mounted) setState(() => _shader = HorizonShader.create());
        }),
      );
    }
    _onRadio();
    unawaited(_intro.forward());
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _still = MediaQuery.disableAnimationsOf(context);
    voice.calm = _still;
    if (_still) _intro.value = 1;
  }

  @override
  void dispose() {
    scope.removeListener(_onRadio);
    scope.sleepTimer.removeListener(_onTimer);
    for (final entry in _entries) {
      entry.dispose();
    }
    _intro.dispose();
    _homeScroll.dispose();
    voice.dispose();
    _skyCache.dispose();
    _shader?.dispose();
    super.dispose();
  }

  void _onRadio() {
    final status = scope.playbackState.status;
    if (status == RadioPlaybackStatus.stopped && _timerWasEnding) {
      timerFinished = true;
    } else if (scope.playbackState.hasActivePlaybackIntent) {
      timerFinished = false;
    }
    voice.mode = radioVoiceMode(status);
  }

  void _onTimer() {
    final timer = scope.sleepTimer;
    voice.fade = timer.isFading
        ? (timer.remaining.inMilliseconds / 30000).clamp(.02, 1.0)
        : 1;
    if (timer.isActive) {
      _timerWasEnding = timer.remaining <= const Duration(seconds: 2);
    }
  }

  // ----------------------------------------------------------------- host

  @override
  ui.FragmentShader? createShader() => HorizonShader.create();

  @override
  void open(RadioPlace place, {RadioShelf? shelf}) {
    if (place == RadioPlace.home) return returnHome();
    final top = _entries.lastOrNull;
    // A double tap must not open the same page twice.
    if (top != null && !top.closing && top.place == place && shelf == null) {
      return;
    }
    if (top != null && top.motion.isAnimating && !top.closing) return;
    scope.requestSelectionHaptic();
    final entry = _Entry(
      place,
      shelf,
      this,
      Duration(milliseconds: _still ? 0 : 700),
    );
    setState(() => _entries.add(entry));
    unawaited(entry.motion.forward());
  }

  @override
  void back() {
    final entry = _entries.lastWhere(
      (entry) => !entry.closing,
      orElse: () => throw StateError('No radio page to leave'),
    );
    _close(entry);
  }

  void _close(_Entry entry) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => entry.closing = true);
    unawaited(
      entry.motion.reverse().then((_) {
        if (!mounted) return;
        setState(() => _entries.remove(entry));
        entry.dispose();
      }),
    );
  }

  @override
  void returnHome() {
    final open = [
      for (final entry in _entries)
        if (!entry.closing) entry,
    ];
    if (open.isNotEmpty) {
      // The pages in between are fully covered: only the top one is seen
      // leaving.
      final top = open.removeLast();
      _entries.removeWhere(open.contains);
      for (final entry in open) {
        entry.dispose();
      }
      _close(top);
    }
    if (_offset(_homeScroll) > 0) {
      unawaited(
        _homeScroll.animateTo(
          0,
          duration: Duration(milliseconds: _still ? 1 : 700),
          curve: Curves.easeInOutCubic,
        ),
      );
    }
  }

  @override
  void togglePlay() {
    if (scope.selectedStation == null) {
      open(RadioPlace.explore);
      return;
    }
    unawaited(scope.togglePrimary());
  }

  @override
  void next() => _step(1);
  @override
  void previous() => _step(-1);

  void _step(int by) {
    if (by > 0 ? !scope.canSelectNext : !scope.canSelectPrevious) return;
    direction = by;
    unawaited(by > 0 ? scope.selectNext() : scope.selectPrevious());
  }

  @override
  void play(RadioStation station, List<RadioStation> among, String label) {
    direction = 0;
    unawaited(scope.playStation(station, scope: among, scopeLabel: label));
  }

  @override
  Future<void> toggleFavorite(RadioStation station) async {
    scope.requestSelectionHaptic();
    try {
      await scope.repository.toggleFavorite(station.stationId);
    } on Object {
      say('تعذر حفظ التغيير في المفضلة');
    }
  }

  @override
  void say(String message) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..clearSnackBars()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  // ---------------------------------------------------------------- scene

  RadioScene _scene(RadioMetrics m) {
    var scene = RadioScene.of(RadioPlace.home, m, scroll: _offset(_homeScroll));
    for (final entry in _entries) {
      scene = RadioScene.lerp(
        scene,
        RadioScene.of(entry.place, m, scroll: _offset(entry.scroll)),
        entry.curve.value,
      );
    }
    return scene;
  }

  Listenable get _moves => Listenable.merge([
    _intro,
    _homeScroll,
    for (final entry in _entries) ...[entry.motion, entry.scroll],
  ]);

  Widget _sky(RadioMetrics m, RadioLook look) => AnimatedBuilder(
    animation: _moves,
    builder: (context, _) {
      final scene = _scene(m);
      final rise = Curves.easeOutQuart.transform(
        ((_intro.value * 1.8 - .1) / 1.4).clamp(0, 1),
      );
      final between = _entries.any((entry) => !entry.motion.isCompleted);
      final top = _entries.lastOrNull;
      // At rest the sky is one picture; only its place changes.
      final scroll = between
          ? 0.0
          : _offset(top == null ? _homeScroll : top.scroll);
      final entering = 42 * m.skyUnit * (1 - rise);
      final sky = scene.sky.copyWith(apex: scene.sky.apex + scroll);
      return Stack(
        fit: StackFit.expand,
        children: [
          CustomPaint(
            painter: RadioSkyPainter(
              sky: rise < 1 && _entries.isEmpty
                  ? RadioSky(apex: sky.apex)
                  : sky,
              dark: look.dark,
              ground: look.ground,
              unit: m.skyUnit,
              pixelRatio: MediaQuery.devicePixelRatioOf(context),
              shader: _shader,
              cache: between ? null : _skyCache,
              shift: scroll - entering,
            ),
          ),
          if (rise < 1)
            ColoredBox(color: look.ground.withValues(alpha: 1 - rise)),
          if (scene.wash > 0)
            Opacity(
              opacity: scene.wash,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      look.dark
                          ? const Color(0xFF0B2B22)
                          : const Color(0xFFE6F4EB),
                      look.ground,
                    ],
                    stops: const [0, .40],
                  ),
                ),
              ),
            ),
          if (scene.cover > 0)
            ColoredBox(color: look.ground.withValues(alpha: scene.cover)),
          if (scene.halo > 0) _Halo(opacity: scene.halo, look: look),
          if (scene.wave > 0)
            CustomPaint(
              painter: RadioWavePainter(
                voice: voice,
                color: look.dark
                    ? const Color(0xFFBFFFE0)
                    : const Color(0xFF0B7A57),
                dark: look.dark,
                apex: scene.sky.apex + entering,
                unit: m.skyUnit,
                opacity: scene.wave * rise,
              ),
            ),
        ],
      );
    },
  );

  Widget _page(_Entry? entry, RadioMetrics m) {
    final scroll = entry?.scroll ?? _homeScroll;
    return switch (entry?.place ?? RadioPlace.home) {
      RadioPlace.home => RadioHomePage(
        host: this,
        metrics: m,
        scroll: scroll,
        intro: _intro,
      ),
      RadioPlace.stations => RadioStationsPage(
        host: this,
        metrics: m,
        scroll: scroll,
        shelf: entry!.shelf!,
      ),
      RadioPlace.explore => RadioExplorePage(
        host: this,
        metrics: m,
        scroll: scroll,
      ),
      RadioPlace.library => RadioLibraryPage(
        host: this,
        metrics: m,
        scroll: scroll,
      ),
      RadioPlace.journey => RadioJourneyPage(
        host: this,
        metrics: m,
        scroll: scroll,
        entrance: entry!.motion,
      ),
      RadioPlace.driving => RadioDrivingPage(
        host: this,
        metrics: m,
        entrance: entry!.curve,
      ),
      RadioPlace.timer => RadioTimerPage(host: this, metrics: m),
    };
  }

  Widget _layer(int index, RadioMetrics m) {
    final entry = index < 0 ? null : _entries[index];
    final above = _entries.sublist(index + 1);
    final active =
        !(entry?.closing ?? false) && above.every((entry) => entry.closing);
    return Positioned.fill(
      key: ValueKey(entry ?? 'home'),
      child: AnimatedBuilder(
        animation: Listenable.merge([
          if (entry != null) entry.motion,
          for (final cover in above) cover.motion,
        ]),
        builder: (context, child) {
          final own = entry?.curve.value ?? 1;
          var opacity = (own * 2 - 1).clamp(0.0, 1.0);
          for (final cover in above) {
            opacity *= 1 - (cover.curve.value * 2.3).clamp(0.0, 1.0);
          }
          return Visibility(
            visible: opacity > .003,
            maintainState: true,
            child: Transform.translate(
              offset: Offset(0, 40 * (1 - own)),
              child: Opacity(opacity: opacity, child: child),
            ),
          );
        },
        child: IgnorePointer(
          ignoring: !active,
          child: ExcludeSemantics(
            excluding: !active,
            child: KeyedSubtree(key: entry?.key, child: _page(entry, m)),
          ),
        ),
      ),
    );
  }

  Widget _foot(RadioMetrics m, RadioLook look) => AnimatedBuilder(
    animation: _moves,
    child: _MiniCard(host: this, look: look),
    builder: (context, card) {
      final scene = _scene(m);
      final shown = (scene.mini * 1.7 - .7).clamp(0.0, 1.0);
      return Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            height: 84 + m.padding.bottom + 66 * scene.mini,
            child: IgnorePointer(
              child: Opacity(
                opacity: scene.fade,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [look.ground.withValues(alpha: 0), look.ground],
                      stops: const [0, .72],
                    ),
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: m.miniLeft,
            top: m.miniTop + 40 * (1 - scene.mini),
            width: m.miniWidth,
            height: RadioMetrics.miniHeight,
            child: Visibility(
              visible: shown > 0,
              maintainState: true,
              child: Opacity(opacity: shown, child: card),
            ),
          ),
        ],
      );
    },
  );

  Widget _playButton(RadioMetrics m) => AnimatedBuilder(
    animation: _moves,
    builder: (context, _) {
      final scene = _scene(m);
      final entered = ((_intro.value * 1.8 - .6) / .9).clamp(0.0, 1.0);
      final opacity = scene.playOpacity * entered;
      final box = scene.playSize + RadioPlayButton.margin * 2;
      return Stack(
        children: [
          Positioned(
            left: scene.playCentre.dx - box / 2,
            top: scene.playCentre.dy - box / 2,
            width: box,
            height: box,
            child: Visibility(
              visible: opacity > .003,
              maintainState: true,
              child: Opacity(
                opacity: opacity,
                child: IgnorePointer(
                  ignoring: opacity < .6,
                  child: RadioPlayButton(host: this, size: scene.playSize),
                ),
              ),
            ),
          ),
        ],
      );
    },
  );

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = RadioMetrics.of(context);
    final canLeave = _entries.every((entry) => entry.closing);
    return PopScope(
      canPop: canLeave,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && !canLeave) back();
      },
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: look.dark
            ? SystemUiOverlayStyle.light.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              )
            : SystemUiOverlayStyle.dark.copyWith(
                statusBarColor: Colors.transparent,
                systemNavigationBarColor: Colors.transparent,
              ),
        child: Scaffold(
          backgroundColor: look.ground,
          resizeToAvoidBottomInset: false,
          body: Stack(
            fit: StackFit.expand,
            children: [
              RepaintBoundary(child: _sky(m, look)),
              for (var i = -1; i < _entries.length; i++) _layer(i, m),
              _foot(m, look),
              _playButton(m),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void didUpdateWidget(RadioStage old) {
    super.didUpdateWidget(old);
    if (old.scope == widget.scope) return;
    old.scope.removeListener(_onRadio);
    old.scope.sleepTimer.removeListener(_onTimer);
    scope.addListener(_onRadio);
    scope.sleepTimer.addListener(_onTimer);
    _onRadio();
  }
}

/// The round light of the driving mode.
class _Halo extends StatelessWidget {
  const _Halo({required this.opacity, required this.look});

  final double opacity;
  final RadioLook look;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: opacity,
    child: DecoratedBox(
      decoration: BoxDecoration(
        gradient: RadialGradient(
          center: const Alignment(0, -.05),
          radius: 1.12,
          colors: look.dark
              ? const [Color(0xFF0F4A37), Color(0xFF020A08)]
              : const [Color(0xFFA4DABF), Color(0xFFFBFAF5)],
        ),
      ),
    ),
  );
}

/// The playing station, one touch away from every list.
class _MiniCard extends StatelessWidget {
  const _MiniCard({required this.host, required this.look});

  final RadioStageHost host;
  final RadioLook look;

  @override
  Widget build(BuildContext context) => RadioPressable(
    label: 'افتح أفق الصوت',
    onTap: host.returnHome,
    sink: .02,
    child: DecoratedBox(
      decoration: BoxDecoration(
        color: look.sheet,
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: look.cardLine),
        boxShadow: look.cardShadow,
      ),
      child: Padding(
        // The play button floats over the left end.
        padding: const EdgeInsets.fromLTRB(70, 7, 24, 7),
        child: Column(
          children: [
            Expanded(
              flex: 3,
              child: ListenableBuilder(
                listenable: host.scope,
                builder: (context, _) => RadioNameSwitcher(
                  name:
                      radioStationDisplayNameOrNull(
                        host.scope.selectedStation,
                      ) ??
                      'الإذاعة',
                  style: look.serif(16, height: 1.5),
                  direction: host.direction,
                  travel: 14,
                  alignment: Alignment.centerRight,
                ),
              ),
            ),
            Expanded(
              flex: 2,
              child: Align(
                alignment: Alignment.centerRight,
                child: RadioStatusLine(
                  host: host,
                  size: 12,
                  dot: false,
                  timer: false,
                ),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}
