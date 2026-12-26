import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/adhan/data/calculated_adhan_times.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_moment.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_motion.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_list_page.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_moment_page.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_month_page.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_number_page.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_prayer_page.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_voice_page.dart';
import 'package:tasbeh/features/adhan/presentation/painters/adhan_sky_painter.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_layout.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_theme.dart';

/// The adhan tab: the number, the alerts, the voice, the month and the moment
/// of the adhan. One sky lies under all of them and the pages move over it.
class AdhanScreen extends StatefulWidget {
  const AdhanScreen({
    this.active = true,
    this.onNavBar,
    this.navBarHeight = 96,
    this.onOpenQibla,
    this.times,
    super.key,
  });

  /// Whether the tab is the one on screen.
  final bool active;

  /// Asks the app to show or hide its navigation bar.
  final ValueChanged<bool>? onNavBar;

  /// The navigation bar's height without the bottom inset.
  final double navBarHeight;
  final VoidCallback? onOpenQibla;

  @visibleForTesting
  final AdhanTimesSource? times;

  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen>
    with TickerProviderStateMixin {
  late final AdhanTimesSource _times = widget.times ?? CalculatedAdhanTimes();
  final _alerts = AdhanAlerts();
  late final AppLifecycleListener _lifecycle;
  late AdhanMotion _motion;
  late AdhanMonthDays _days;
  Timer? _minute, _adhanEnd;

  /// What the pages show. While the adhan rises it stays on zero, so nothing
  /// changes under the words that are leaving.
  AdhanMoment? _moment;
  AdhanPrayer? _calling;
  DateTime? _callingSince;
  bool _navBar = true, _visible = true;

  static const _adhanLength = Duration(minutes: 3);

  @override
  void initState() {
    super.initState();
    final now = _times.now();
    _moment = AdhanMoment.at(_times, now);
    _days = AdhanMonthDays.around(now);
    _motion = AdhanMotion(this, current: _moment?.current.index ?? 0)
      ..setPlace(
        _moment?.current.index ?? 0,
        _moment?.melt ?? 0,
        animate: false,
      )
      ..day.value = _days.today.toDouble()
      ..addListener(_tellNavBar);
    _lifecycle = AppLifecycleListener(
      onHide: () => _setVisible(false),
      onShow: () => _setVisible(true),
    );
    if (AdhanSkyShader.ready) {
      if (widget.active) _motion.arrive();
    } else {
      // The horizon rises only once there is a sky to rise in.
      AdhanSkyShader.load().whenComplete(() {
        if (!mounted) return;
        setState(() {});
        if (widget.active) _motion.arrive();
      });
    }
    _waitForMinute();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _updateLife();
  }

  @override
  void didUpdateWidget(AdhanScreen old) {
    super.didUpdateWidget(old);
    if (old.active == widget.active) return;
    if (widget.active) {
      _motion.arrive();
      _refresh(call: false);
    } else {
      _motion.play(false);
    }
    _updateLife();
  }

  @override
  void dispose() {
    _minute?.cancel();
    _adhanEnd?.cancel();
    _lifecycle.dispose();
    _motion.dispose();
    _alerts.dispose();
    super.dispose();
  }

  void _setVisible(bool visible) {
    _visible = visible;
    _updateLife();
    if (visible) {
      _refresh(call: false);
    } else {
      _minute?.cancel();
    }
  }

  void _updateLife() => _motion.setAlive(
    _visible && widget.active && !MediaQuery.disableAnimationsOf(context),
  );

  void _tellNavBar() {
    final show = !_motion.hasInnerPage;
    if (show == _navBar) return;
    _navBar = show;
    // A drag may turn the page while the tree is being built.
    scheduleMicrotask(() {
      if (!mounted) return;
      setState(() {});
      widget.onNavBar?.call(_navBar);
    });
  }

  // ---- Time.

  /// The number changes once a minute, exactly with the prayer times.
  void _waitForMinute() {
    _minute?.cancel();
    final now = _times.now();
    _minute = Timer(
      Duration(milliseconds: 60000 - now.second * 1000 - now.millisecond + 5),
      () => _refresh(call: true),
    );
  }

  /// [call]: a prayer that begins now may open the moment of its adhan.
  void _refresh({required bool call}) {
    _waitForMinute();
    final now = _times.now();
    final before = _moment, after = AdhanMoment.at(_times, now);
    if (!mounted) return;
    final days = AdhanMonthDays.around(now);
    if (days.date(days.today) != _days.date(_days.today)) {
      _days = days;
      _motion.day.value = days.today.toDouble();
    }
    if (after == null) {
      setState(() => _moment = null);
      return;
    }
    _motion.setPlace(after.current.index, after.melt, animate: widget.active);
    final began = before != null && before.current != after.current;
    final calls =
        call &&
        began &&
        widget.active &&
        _alerts.of(after.current.index).mode == AdhanAlertMode.full;
    if (calls) {
      unawaited(_call(before, after));
    } else if (_calling == null) {
      setState(() => _moment = after);
    }
  }

  Future<void> _call(AdhanMoment before, AdhanMoment after) async {
    HapticFeedback.mediumImpact();
    _motion
      ..stopLooking()
      ..closeAll();
    setState(() {
      _moment = before.arrived();
      _calling = after.current;
      _callingSince = after.day.timeOf(after.current);
    });
    // The end belongs to the recording once the app plays one.
    _adhanEnd = Timer(_adhanLength, _stop);
    await _motion.startAdhan();
    if (mounted) {
      setState(() => _moment = AdhanMoment.at(_times, _times.now()));
    }
  }

  Future<void> _stop() async {
    _adhanEnd?.cancel();
    if (_calling == null) return;
    setState(() => _moment = AdhanMoment.at(_times, _times.now()));
    await _motion.stopAdhan();
    if (mounted) setState(() => _calling = null);
  }

  // ---- The sky.

  AdhanTheme get _theme =>
      AdhanTheme.of(dark: Theme.of(context).brightness == Brightness.dark);

  double _numberApex(AdhanLayout layout) {
    final motion = _motion;
    double go(double from, double to, double t) => AdhanCurve.mix(from, to, t);
    var apex = go(
      layout.height + 24,
      layout.number(566),
      AdhanCurve.settle(AdhanCurve.part(motion.opening, .1, 2)),
    );
    apex = go(apex, layout.page(756), motion.list);
    apex = go(apex, layout.page(318), motion.month);
    return go(apex, layout.page(612), motion.moment);
  }

  double _prayerApex(AdhanLayout layout) =>
      AdhanCurve.mix(layout.page(392), layout.page(276), _motion.voicePage);

  (Offset, double)? _spread(AdhanLayout layout, Offset from, double open) =>
      open >= 1
      ? null
      : (
          from,
          open *
              (Offset(layout.width, layout.height).distance +
                  300 * layout.unit),
        );

  double get _breath => .10 + .07 * AdhanCurve.wave(_motion.seconds * 1.7);

  /// The number and the month, under the list.
  List<AdhanSkyLayer> _wideSkies(AdhanLayout layout, AdhanTheme theme) {
    final motion = _motion, time = motion.seconds;
    // The light speaks with the adhan.
    final voice =
        motion.moment *
        (.55 +
            .45 *
                AdhanCurve.wave(time * 2.3) *
                AdhanCurve.wave(time * 1.1 + .6) +
            .12 * AdhanCurve.wave(time * 6.1));
    final apex = _numberApex(layout);
    return [
      if (motion.list < 1 && motion.month < 1)
        AdhanSkyLayer(
          colors: theme.sky(motion.sky),
          apex: apex,
          radius: AdhanCurve.mix(620, 560, motion.moment),
          spread: AdhanCurve.mix(1.7, 1.9, motion.moment),
          breath: _breath + voice * .42,
          richness: motion.moment,
        ),
      if (motion.month > 0)
        AdhanSkyLayer(
          colors: theme.emerald,
          apex: apex,
          lightWidth: .7,
          spark: theme.dark ? 0 : 1,
          reveal: _spread(layout, Offset(layout.width / 2, apex), motion.month),
        ),
    ];
  }

  /// One prayer and its voice, over the list.
  List<AdhanSkyLayer> _prayerSkies(AdhanLayout layout, AdhanTheme theme) {
    final motion = _motion;
    return [
      if (motion.one > 0 && motion.voicePage < 1)
        AdhanSkyLayer(
          colors: theme.sky(motion.prayer.value.clamp(0, 4)),
          apex: _openingApex(layout),
          spread: 1.4,
          breath: _breath * .6,
          clip: _openingClip(layout),
          opacity: AdhanCurve.unit(motion.one * 5),
        ),
      if (motion.voicePage > 0)
        AdhanSkyLayer(
          colors: theme.emerald,
          apex: _prayerApex(layout),
          lightWidth: .7,
          spark: theme.dark ? 0 : 1,
          reveal: _spread(
            layout,
            Offset(layout.width / 2, _prayerApex(layout)),
            motion.voicePage,
          ),
        ),
    ];
  }

  int get _row => _motion.prayer.value.round().clamp(0, 4);

  double _openingApex(AdhanLayout layout) => AdhanCurve.mix(
    layout.listTop(_row) + layout.span(190),
    _prayerApex(layout),
    _motion.one,
  );

  /// The row of the list grows into the whole page.
  RRect? _openingClip(AdhanLayout layout) {
    final open = _motion.one;
    if (open >= 1) return null;
    final side = (layout.margin(28) - 14) * (1 - open);
    return RRect.fromLTRBR(
      side,
      AdhanCurve.mix(layout.listTop(_row) + 6, 0, open),
      layout.width - side,
      AdhanCurve.mix(
        layout.listTop(_row) + layout.listRow - 6,
        layout.height,
        open,
      ),
      Radius.circular(30 * (1 - open)),
    );
  }

  /// The calm paper of the list, spreading from the button that opened it.
  Widget _calm(AdhanLayout layout, AdhanTheme theme) => IgnorePointer(
    child: AnimatedBuilder(
      animation: _motion,
      builder: (_, _) {
        final open = _motion.list;
        if (open <= 0 || _motion.one >= 1) return const SizedBox.shrink();
        final paper = DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [theme.calmTop, theme.ground],
              stops: const [0, .38],
            ),
          ),
          child: const SizedBox.expand(),
        );
        if (open >= 1) return paper;
        final from = Offset(layout.margin(22) + 23, layout.number(56) + 23);
        final radius =
            open * (Offset(layout.width, layout.height).distance + 300);
        return ShaderMask(
          blendMode: BlendMode.dstIn,
          shaderCallback: (rect) => RadialGradient(
            center: Alignment(
              from.dx / rect.width * 2 - 1,
              from.dy / rect.height * 2 - 1,
            ),
            radius: radius / rect.shortestSide,
            colors: const [Color(0xFF000000), Color(0x00000000)],
            stops: [AdhanCurve.unit(1 - 300 / radius), 1],
          ).createShader(rect),
          child: paper,
        );
      },
    ),
  );

  Widget _sky(
    AdhanLayout layout,
    AdhanTheme theme,
    List<AdhanSkyLayer> Function() layers,
  ) => RepaintBoundary(
    child: CustomPaint(
      size: Size.infinite,
      painter: AdhanSkyPainter(
        layers: layers,
        theme: theme,
        time: () => _motion.seconds,
        devicePixels: MediaQuery.devicePixelRatioOf(context),
        repaint: Listenable.merge([_motion, _motion.life]),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = _theme;
    return PopScope(
      canPop: !_motion.hasInnerPage,
      onPopInvokedWithResult: (popped, _) {
        if (popped || !widget.active) return;
        if (_calling != null) {
          unawaited(_stop());
        } else {
          _motion.back();
        }
      },
      child: ColoredBox(
        color: theme.ground,
        child: LayoutBuilder(
          builder: (context, box) {
            if (box.maxHeight >= AdhanLayout.minHeight) {
              return _pages(context, box.biggest, theme);
            }
            return SingleChildScrollView(
              child: SizedBox(
                height: AdhanLayout.minHeight,
                child: _pages(
                  context,
                  Size(box.maxWidth, AdhanLayout.minHeight),
                  theme,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _pages(BuildContext context, Size size, AdhanTheme theme) {
    final safe = MediaQuery.viewPaddingOf(context);
    final layout = AdhanLayout(
      size: size,
      safe: safe,
      navHeight: widget.navBarHeight + safe.bottom,
    );
    final moment = _moment;
    if (moment == null) {
      return Center(
        child: Text(
          'تعذّر حساب المواقيت لهذا المكان',
          style: theme.sans(16, color: theme.soft),
        ),
      );
    }
    final scene = AdhanScene(
      theme: theme,
      layout: layout,
      motion: _motion,
      alerts: _alerts,
      times: _times,
      moment: moment,
    );
    return MediaQuery.withClampedTextScaling(
      maxScaleFactor: layout.textLimit,
      child: Stack(
        fit: StackFit.expand,
        children: [
          _sky(layout, theme, () => _wideSkies(layout, theme)),
          AdhanNumberPage(scene: scene, onOpenQibla: widget.onOpenQibla),
          _calm(layout, theme),
          AdhanListPage(scene: scene),
          IgnorePointer(
            child: _sky(layout, theme, () => _prayerSkies(layout, theme)),
          ),
          AdhanPrayerPage(scene: scene),
          AdhanVoicePage(scene: scene, apex: () => _prayerApex(layout)),
          AdhanMonthPage(scene: scene, days: _days),
          if (_calling case final prayer?)
            AdhanMomentPage(
              scene: scene,
              prayer: prayer,
              time: _callingSince!,
              onStop: _stop,
            ),
        ],
      ),
    );
  }
}
