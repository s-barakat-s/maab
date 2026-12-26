import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../domain/hijri_occasions.dart';
import '../calendar_controller.dart';
import '../calendar_style.dart';
import '../painters/calendar_sky.dart';
import '../painters/moon_painter.dart';
import '../widgets/calendar_buttons.dart';
import '../widgets/date_sheet.dart';
import '../widgets/month_view.dart';
import '../widgets/night_view.dart';

/// The Hijri calendar: the moon of one night, and the month it belongs to.
///
/// One moon serves both views. It shrinks from the top of the night to the
/// horizon of the month while the words fade.
class HijriCalendarScreen extends StatefulWidget {
  const HijriCalendarScreen({super.key});

  @override
  State<HijriCalendarScreen> createState() => _HijriCalendarScreenState();
}

class _HijriCalendarScreenState extends State<HijriCalendarScreen>
    with TickerProviderStateMixin {
  late final _c = CalendarController(this);
  final _nightScroll = ScrollController();
  final _monthScroll = ScrollController();
  late List<HijriOccasion> _occasions = HijriOccasions.from(_c.today);
  late final AppLifecycleListener _lifecycle;

  // Leaving, moving, arriving.
  late final _travel = CurvedAnimation(
    parent: _c.view,
    curve: Curves.easeInOutCubic,
  );
  late final _sky = CurvedAnimation(
    parent: _c.view,
    curve: const Interval(.12, .88, curve: Curves.easeInOut),
  );
  late final _night = ReverseAnimation(
    CurvedAnimation(
      parent: _c.view,
      curve: const Interval(0, .38, curve: Curves.easeOut),
    ),
  );
  late final _month = CurvedAnimation(
    parent: _c.view,
    curve: const Interval(.55, 1, curve: Curves.easeOut),
  );

  /// The view that takes the touches; it changes as soon as a turn begins.
  bool _showsMonth = false;

  @override
  void initState() {
    super.initState();
    MoonArt.instance.load();
    _c.view.addStatusListener(_onView);
    _lifecycle = AppLifecycleListener(
      onResume: () {
        if (_c.refreshToday()) {
          setState(() => _occasions = HijriOccasions.from(_c.today));
        }
      },
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _c.reduceMotion = MediaQuery.disableAnimationsOf(context);
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _travel.dispose();
    _sky.dispose();
    _month.dispose();
    _c.dispose();
    _nightScroll.dispose();
    _monthScroll.dispose();
    super.dispose();
  }

  void _onView(AnimationStatus status) {
    final month = status.isForwardOrCompleted;
    if (month != _showsMonth) setState(() => _showsMonth = month);
  }

  static double _offset(ScrollController scroll) =>
      scroll.hasClients ? scroll.offset : 0;

  void _back() {
    if (_showsMonth) {
      _c.openNight();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _chooseDate() async {
    final day = await showCalendarDateSheet(context, initial: _c.date);
    if (day != null && mounted) _c.show(day);
  }

  @override
  Widget build(BuildContext context) {
    final style = CalendarStyle.of(context);
    final padding = MediaQuery.paddingOf(context);
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: style.dark
            ? Brightness.light
            : Brightness.dark,
        statusBarBrightness: style.dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: style.dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: PopScope(
        canPop: !_showsMonth,
        onPopInvokedWithResult: (popped, _) {
          if (!popped) _c.openNight();
        },
        child: Scaffold(
          backgroundColor: style.ground,
          body: ScrollConfiguration(
            behavior: ScrollConfiguration.of(
              context,
            ).copyWith(overscroll: false, scrollbars: false),
            child: LayoutBuilder(
              builder: (context, box) {
                final unit =
                    math.min(box.maxWidth, CalendarLayout.maxWidth) /
                    CalendarLayout.width;
                return _page(style, box.biggest, unit, padding);
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _page(
    CalendarStyle style,
    Size size,
    double unit,
    EdgeInsets padding,
  ) {
    final bottom = padding.bottom + 44 * unit;
    return Stack(
      fit: StackFit.expand,
      children: [
        _skies(style, unit),
        IgnorePointer(
          child: RepaintBoundary(
            child: CustomPaint(
              painter: MoonPainter(
                rect: () => _moonRect(style, size.width, unit),
                phase: () => _c.phase,
                style: style,
                pixels: MediaQuery.devicePixelRatioOf(context),
                repaint: Listenable.merge([
                  _c.position,
                  _travel,
                  _nightScroll,
                  _monthScroll,
                  MoonArt.instance,
                ]),
              ),
            ),
          ),
        ),
        _view(
          active: !_showsMonth,
          opacity: _night,
          child: NightView(
            controller: _c,
            scroll: _nightScroll,
            occasions: _occasions,
            style: style,
            unit: unit,
            bottom: bottom,
          ),
        ),
        _view(
          active: _showsMonth,
          opacity: _month,
          child: MonthView(
            controller: _c,
            scroll: _monthScroll,
            occasions: _occasions,
            today: _c.today,
            style: style,
            unit: unit,
            bottom: bottom,
          ),
        ),
        _edges(style, unit, padding),
        _header(style, unit, padding.top),
      ],
    );
  }

  Widget _view({
    required bool active,
    required Animation<double> opacity,
    required Widget child,
  }) => IgnorePointer(
    ignoring: !active,
    child: ExcludeSemantics(
      excluding: !active,
      child: FadeTransition(opacity: opacity, child: child),
    ),
  );

  Rect _moonRect(CalendarStyle style, double width, double unit) {
    Rect place(Rect r, ScrollController scroll) => Rect.fromCenter(
      center: Offset(width / 2, r.center.dy * unit - _offset(scroll)),
      width: r.width * unit,
      height: r.height * unit,
    );
    return Rect.lerp(
      place(CalendarLayout.nightMoon, _nightScroll),
      place(style.monthMoon, _monthScroll),
      _travel.value,
    )!;
  }

  Widget _skies(CalendarStyle style, double unit) {
    Widget sky(bool month, double height, ScrollController scroll) =>
        AnimatedBuilder(
          animation: scroll,
          builder: (context, child) => Transform.translate(
            offset: Offset(0, -_offset(scroll)),
            child: child,
          ),
          child: OverflowBox(
            alignment: Alignment.topCenter,
            minHeight: height * unit,
            maxHeight: height * unit,
            child: CalendarSky(month: month, style: style, unit: unit),
          ),
        );
    return IgnorePointer(
      child: Stack(
        fit: StackFit.expand,
        children: [
          sky(false, CalendarLayout.nightSky, _nightScroll),
          FadeTransition(
            opacity: _sky,
            child: ColoredBox(
              color: style.ground,
              child: sky(true, CalendarLayout.monthSky, _monthScroll),
            ),
          ),
        ],
      ),
    );
  }

  /// The list melts into the ground at the bottom, and under the buttons once
  /// it is scrolled.
  Widget _edges(CalendarStyle style, double unit, EdgeInsets padding) {
    final clear = style.ground.withValues(alpha: 0);
    Widget edge(double height, bool top) => SizedBox(
      height: height,
      width: double.infinity,
      child: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: top ? Alignment.topCenter : Alignment.bottomCenter,
            end: top ? Alignment.bottomCenter : Alignment.topCenter,
            colors: [style.ground, style.ground, clear],
            stops: [0, top ? .62 : .38, 1],
          ),
        ),
      ),
    );
    return IgnorePointer(
      child: Stack(
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: edge(padding.bottom + 56 * unit, false),
          ),
          AnimatedBuilder(
            animation: Listenable.merge([_nightScroll, _monthScroll, _travel]),
            builder: (context, child) {
              final offset =
                  _offset(_nightScroll) * (1 - _travel.value) +
                  _offset(_monthScroll) * _travel.value;
              return Opacity(
                opacity: ((offset / unit - 150) / 130).clamp(0, 1),
                child: child,
              );
            },
            child: edge(padding.top + 92 * unit, true),
          ),
        ],
      ),
    );
  }

  Widget _header(CalendarStyle style, double unit, double top) => Positioned(
    top: math.max(top + 9 * unit, 20 * unit),
    left: 0,
    right: 0,
    child: Center(
      child: SizedBox(
        width: CalendarLayout.width * unit,
        height: 46 * unit,
        child: AnimatedBuilder(
          animation: _travel,
          builder: (context, _) {
            final t = _travel.value;
            final color = Color.lerp(style.nightButton, style.monthButton, t)!;
            CalendarButton button(
              String tooltip,
              VoidCallback onTap,
              Widget glyph,
            ) => CalendarButton(
              style: style,
              color: color,
              unit: unit,
              tooltip: tooltip,
              onTap: onTap,
              child: glyph,
            );
            return Stack(
              children: [
                PositionedDirectional(
                  start: 22 * unit,
                  child: button(
                    'رجوع',
                    _back,
                    BackGlyph(color: style.ink, size: 20 * unit),
                  ),
                ),
                // Beside the list button in the month, clear of its moon.
                Transform.translate(
                  offset: Offset(-84 * t * unit, 0),
                  child: Center(child: _todayPill(style, color, unit)),
                ),
                PositionedDirectional(
                  end: 22 * unit,
                  child: IgnorePointer(
                    ignoring: _showsMonth,
                    child: ExcludeSemantics(
                      excluding: _showsMonth,
                      child: Opacity(
                        opacity: (1 - t * 2.2).clamp(0, 1),
                        child: button(
                          'بحث عن تاريخ',
                          _chooseDate,
                          SearchGlyph(color: style.ink, size: 20 * unit),
                        ),
                      ),
                    ),
                  ),
                ),
                PositionedDirectional(
                  end: (22 + 56 * (1 - t)) * unit,
                  child: button(
                    _showsMonth ? 'اختيار الشهر' : 'ليل الشهر',
                    _showsMonth ? _chooseDate : _c.openMonth,
                    ListGlyph(color: style.ink, size: 20 * unit),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    ),
  );

  /// Back to today, only when another day is open.
  Widget _todayPill(CalendarStyle style, Color color, double unit) =>
      ValueListenableBuilder(
        valueListenable: _c.selected,
        builder: (context, day, child) {
          final away = day != _c.today;
          return IgnorePointer(
            ignoring: !away,
            child: ExcludeSemantics(
              excluding: !away,
              child: AnimatedOpacity(
                opacity: away ? 1 : 0,
                duration: const Duration(milliseconds: 220),
                child: child,
              ),
            ),
          );
        },
        child: DecoratedBox(
          decoration: ShapeDecoration(
            shape: const StadiumBorder(),
            color: color,
            shadows: style.buttonShadow,
          ),
          child: Material(
            type: MaterialType.transparency,
            shape: const StadiumBorder(),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => _c.show(_c.today),
              child: Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: 20 * unit,
                  vertical: 9 * unit,
                ),
                child: Text(
                  'اليوم',
                  textScaler: MediaQuery.textScalerOf(
                    context,
                  ).clamp(maxScaleFactor: 1.2),
                  style: style.sans(14 * unit, bold: true, color: style.ink),
                ),
              ),
            ),
          ),
        ),
      );
}
