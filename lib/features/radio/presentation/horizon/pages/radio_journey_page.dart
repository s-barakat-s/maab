import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

/// «رحلة الاستماع»: the week as one line that can be touched.
class RadioJourneyPage extends StatefulWidget {
  const RadioJourneyPage({
    required this.host,
    required this.metrics,
    required this.scroll,
    required this.entrance,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final ScrollController scroll;
  final Animation<double> entrance;

  @override
  State<RadioJourneyPage> createState() => _RadioJourneyPageState();
}

class _RadioJourneyPageState extends State<RadioJourneyPage>
    with TickerProviderStateMixin {
  late final _draw = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1900),
  );
  late final _rows = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );

  /// Where the bead rests: 0 the oldest day .. 6 today.
  late final _bead = AnimationController(
    vsync: this,
    lowerBound: 0,
    upperBound: 6,
    value: 6,
  );

  /// Brings the bead under the finger, as fast as the finger goes.
  late final _follow = createTicker(_chase);
  Duration _chased = Duration.zero;
  double _finger = 6;
  late RadioWeek _week;
  bool _held = false;

  @override
  void initState() {
    super.initState();
    _read();
    widget.host.scope.listeningStats.addListener(_refresh);
    unawaited(widget.host.scope.listeningStats.loaded.then((_) => _refresh()));
    widget.entrance.addListener(_begin);
    _begin();
  }

  /// The line starts once the page has mostly arrived.
  void _begin() {
    if (widget.entrance.value < .68 ||
        _draw.status != AnimationStatus.dismissed) {
      return;
    }
    if (MediaQueryData.fromView(
      WidgetsBinding.instance.platformDispatcher.views.first,
    ).disableAnimations) {
      _draw.value = 1;
      _rows.value = 1;
      return;
    }
    unawaited(_draw.forward());
    Future<void>.delayed(const Duration(milliseconds: 300), () {
      if (mounted) unawaited(_rows.forward());
    });
  }

  @override
  void dispose() {
    widget.entrance.removeListener(_begin);
    widget.host.scope.listeningStats.removeListener(_refresh);
    _follow.dispose();
    _draw.dispose();
    _rows.dispose();
    _bead.dispose();
    super.dispose();
  }

  void _read() => _week = RadioWeek.of(
    widget.host.scope.listeningStats.record,
    DateTime.now(),
  );

  void _refresh() {
    if (mounted) setState(_read);
  }

  int get _day => _bead.value.round();

  void _touch(double x, _Curve curve) {
    _finger = curve.dayAt(x);
    if (!_held) setState(() => _held = true);
    if (_follow.isActive) return;
    _bead.stop();
    _chased = Duration.zero;
    unawaited(_follow.start());
  }

  void _chase(Duration now) {
    final step = (now - _chased).inMicroseconds / 1e6;
    _chased = now;
    final before = _day;
    final left = _finger - _bead.value;
    if (left.abs() < .002) {
      _bead.value = _finger;
      _follow.stop();
    } else {
      _bead.value += left * (1 - math.exp(-step * 26));
    }
    if (_day != before) widget.host.scope.requestSelectionHaptic();
  }

  void _leave() {
    if (!_held) return;
    _follow.stop();
    setState(() => _held = false);
    unawaited(
      _bead.animateTo(
        6,
        duration: const Duration(milliseconds: 580),
        curve: Curves.easeInOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = widget.metrics;
    final record = widget.host.scope.listeningStats.record;
    final reciters = record.reciterMs.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final groups = widget.host.scope.repository.stationsByReciterCode;
    final top = [
      for (final entry in reciters.take(3))
        if (groups[entry.key]?.firstOrNull case final station?)
          (
            radioCleanDisplayText(
              station.reciterName ?? radioStationDisplayName(station),
            ),
            Duration(milliseconds: entry.value),
          ),
    ];
    final chartWidth = m.width - m.side * 2 + 8;
    final chartHeight = m.short ? 130.0 : (m.height * .18).clamp(120.0, 190.0);
    final curve = _Curve(_week.days, Size(chartWidth, chartHeight));
    return Column(
      children: [
        RadioPageHeader(
          metrics: m,
          title: 'رحلة الاستماع',
          onBack: widget.host.back,
          color: look.skyText,
          onSky: true,
        ),
        Expanded(
          child: Padding(
            // The sky and its line stay clear while the page scrolls.
            padding: EdgeInsets.only(
              top: m.journeyApex - m.headerBottom + (m.short ? 14 : 22),
            ),
            child: SingleChildScrollView(
              controller: widget.scroll,
              padding: EdgeInsets.fromLTRB(
                m.side - 4,
                m.short ? 0 : 10,
                m.side - 4,
                m.padding.bottom + 28,
              ),
              child: Column(
                children: [
                  _Total(week: _week, draw: _draw, bead: _bead, held: _held),
                  SizedBox(height: m.short ? 10 : 26),
                  Semantics(
                    label: [
                      for (var i = 0; i < 7; i++)
                        '${_week.name(i)} ${radioHours(_week.days[i])}',
                    ].join('، '),
                    excludeSemantics: true,
                    child: GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onHorizontalDragDown: (d) =>
                          _touch(d.localPosition.dx, curve),
                      onHorizontalDragUpdate: (d) =>
                          _touch(d.localPosition.dx, curve),
                      onHorizontalDragEnd: (_) => _leave(),
                      onHorizontalDragCancel: _leave,
                      child: SizedBox(
                        width: chartWidth,
                        height: chartHeight + 34,
                        child: _Chart(
                          curve: curve,
                          week: _week,
                          draw: _draw,
                          bead: _bead,
                          held: _held,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 14),
                  if (top.isNotEmpty)
                    _Arrive(
                      parent: _rows,
                      at: 0,
                      child: Align(
                        alignment: AlignmentDirectional.centerStart,
                        child: Text(
                          'الأكثر استماعًا',
                          style: look.sans(15, weight: FontWeight.w700),
                        ),
                      ),
                    ),
                  for (final (i, (name, time)) in top.indexed)
                    _Arrive(
                      parent: _rows,
                      at: .12 + i * .13,
                      child: _TopRow(
                        name: name,
                        time: time,
                        last: i == top.length - 1,
                      ),
                    ),
                  const SizedBox(height: 18),
                  _Arrive(
                    parent: _rows,
                    at: .5,
                    child: Text(
                      _week.total == Duration.zero
                          ? 'استمع إلى أي إذاعة، وسترى أسبوعك هنا'
                          : 'محفوظة على جهازك فقط',
                      textAlign: TextAlign.center,
                      style: look.sans(12.5, color: look.faint),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _Total extends StatelessWidget {
  const _Total({
    required this.week,
    required this.draw,
    required this.bead,
    required this.held,
  });

  final RadioWeek week;
  final Animation<double> draw, bead;
  final bool held;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([draw, bead]),
      builder: (context, _) {
        final day = bead.value.round();
        final time = held
            ? week.days[day]
            : week.total * Curves.easeInOutCubic.transform(draw.value);
        final note = held ? 'يوم ${week.name(day)}' : 'ساعات هذا الأسبوع';
        return Column(
          children: [
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                radioHours(time),
                style: RadioLook.digits(
                  look.sans(72, height: 1.1),
                ).copyWith(letterSpacing: -1),
              ),
            ),
            const SizedBox(height: 4),
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 160),
              child: Text(
                note,
                key: ValueKey(note),
                style: look.sans(15, color: look.soft),
              ),
            ),
          ],
        );
      },
    );
  }
}

/// The week as a smooth line. Time runs from right to left, as it is read.
class _Curve {
  _Curve(this.days, this.size) {
    final peak = math.max(
      days.fold(0, (top, day) => math.max(top, day.inMinutes)),
      30,
    );
    points = [
      for (var i = 0; i < 7; i++)
        Offset(
          size.width - _pad - i * (size.width - _pad * 2) / 6,
          size.height - 8 - days[i].inMinutes / peak * (size.height - 28),
        ),
    ];
  }

  static const _pad = 16.0;

  final List<Duration> days;
  final Size size;
  late final List<Offset> points;

  double dayAt(double x) =>
      ((size.width - _pad - x) / (size.width - _pad * 2) * 6).clamp(0, 6);

  /// The bead travels on the drawn line itself.
  Offset at(double day) {
    final i = day.floor().clamp(0, 5);
    final a = points[i], b = points[i + 1];
    final x = a.dx + (b.dx - a.dx) * (day - i);
    // Solves the segment for the wanted x: both handles sit halfway across.
    var low = 0.0, high = 1.0;
    for (var k = 0; k < 18; k++) {
      final s = (low + high) / 2;
      final at = _bezier(0, .5, .5, 1, s);
      at < day - i ? low = s : high = s;
    }
    return Offset(x, _bezier(a.dy, a.dy, b.dy, b.dy, (low + high) / 2));
  }

  static double _bezier(double a, double b, double c, double d, double s) {
    final r = 1 - s;
    return r * r * r * a +
        3 * r * r * s * b +
        3 * r * s * s * c +
        s * s * s * d;
  }

  Path line() {
    final path = Path()..moveTo(points.first.dx, points.first.dy);
    for (var i = 1; i < points.length; i++) {
      final a = points[i - 1], b = points[i];
      final middle = (a.dx + b.dx) / 2;
      path.cubicTo(middle, a.dy, middle, b.dy, b.dx, b.dy);
    }
    return path;
  }
}

class _Chart extends StatelessWidget {
  const _Chart({
    required this.curve,
    required this.week,
    required this.draw,
    required this.bead,
    required this.held,
  });

  final _Curve curve;
  final RadioWeek week;
  final Animation<double> draw, bead;
  final bool held;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return AnimatedBuilder(
      animation: Listenable.merge([draw, bead]),
      builder: (context, _) {
        final drawn = Curves.easeInOutCubic.transform(draw.value);
        final day = draw.isCompleted ? bead.value : drawn * 6;
        final spot = curve.at(day);
        final marked = day.round();
        return Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned.fill(
              child: CustomPaint(
                painter: _LinePainter(curve, look, drawn, held ? spot : null),
              ),
            ),
            for (var i = 0; i < 7; i++)
              Positioned(
                left: curve.points[i].dx - 22,
                width: 44,
                top: curve.size.height + 8,
                child: Center(
                  child: Text(
                    week.letter(i),
                    textScaler: MediaQuery.textScalerOf(
                      context,
                    ).clamp(maxScaleFactor: 1.5),
                    style: look.sans(
                      13,
                      weight: i == marked ? FontWeight.w700 : FontWeight.w500,
                      color: i == marked ? look.text : look.faint,
                    ),
                  ),
                ),
              ),
            if (drawn > .01)
              Positioned(
                left: spot.dx - 15,
                top: spot.dy - 15,
                child: AnimatedScale(
                  duration: const Duration(milliseconds: 200),
                  curve: Curves.easeOutCubic,
                  scale: held ? 1.22 : 1,
                  child: const RadioBead(RadioTint.emerald, size: 30),
                ),
              ),
          ],
        );
      },
    );
  }
}

class _LinePainter extends CustomPainter {
  const _LinePainter(this.curve, this.look, this.drawn, this.mark);

  final _Curve curve;
  final RadioLook look;
  final double drawn;
  final Offset? mark;

  @override
  void paint(Canvas canvas, Size size) {
    if (drawn <= 0) return;
    final floor = curve.size.height;
    final right = curve.points.first.dx, left = curve.points.last.dx;
    final line = curve.line();
    canvas
      ..save()
      ..clipRect(
        Rect.fromLTRB(
          right + (left - right) * drawn - (drawn >= 1 ? 4 : 0),
          -40,
          right + 4,
          floor + 4,
        ),
      )
      ..drawPath(
        Path.from(line)
          ..lineTo(left, floor)
          ..lineTo(right, floor)
          ..close(),
        Paint()
          ..shader = ui.Gradient.linear(const Offset(0, 0), Offset(0, floor), [
            look.dark ? const Color(0x525BD6A3) : const Color(0x7338B98A),
            const Color(0x005BD6A3),
          ]),
      );
    if (look.dark) {
      canvas.drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 5
          ..color = const Color(0x8C4CC393)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 7),
      );
    }
    canvas
      ..drawPath(
        line,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeCap = StrokeCap.round
          ..strokeWidth = look.dark ? 2.2 : 2.8
          ..color = look.dark
              ? const Color(0xFF8CF0C6)
              : const Color(0xFF0F7A59),
      )
      ..restore();
    if (mark case final spot?) {
      canvas.drawLine(
        spot,
        Offset(spot.dx, floor),
        Paint()
          ..strokeWidth = 1.5
          ..color = look.accent.withValues(alpha: .55),
      );
    }
  }

  @override
  bool shouldRepaint(_LinePainter old) =>
      old.drawn != drawn ||
      old.mark != mark ||
      old.look != look ||
      old.curve != curve;
}

class _Arrive extends StatelessWidget {
  const _Arrive({required this.parent, required this.at, required this.child});

  final Animation<double> parent;
  final double at;
  final Widget child;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: parent,
    child: child,
    builder: (context, child) {
      final p = Curves.easeOutQuart.transform(
        ((parent.value - at) / .5).clamp(0, 1),
      );
      return Opacity(
        opacity: p,
        child: Transform.translate(
          offset: Offset(0, 18 * (1 - p)),
          child: child,
        ),
      );
    },
  );
}

class _TopRow extends StatelessWidget {
  const _TopRow({required this.name, required this.time, required this.last});

  final String name;
  final Duration time;
  final bool last;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return Container(
      constraints: const BoxConstraints(minHeight: 58),
      decoration: BoxDecoration(
        border: last ? null : Border(bottom: BorderSide(color: look.line)),
      ),
      child: Row(
        children: [
          Expanded(child: Text(name, style: look.serif(17))),
          const SizedBox(width: 12),
          Text(
            radioHours(time),
            style: RadioLook.digits(look.sans(15, color: look.soft)),
          ),
        ],
      ),
    );
  }
}
