import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:tasbeh/features/radio/application/radio_sleep_timer.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_status.dart';

/// «مؤقت النوم»: one number, set by pulling a ruler under a sapphire bead.
class RadioTimerPage extends StatefulWidget {
  const RadioTimerPage({required this.host, required this.metrics, super.key});

  final RadioStageHost host;
  final RadioMetrics metrics;

  @override
  State<RadioTimerPage> createState() => _RadioTimerPageState();
}

class _RadioTimerPageState extends State<RadioTimerPage>
    with SingleTickerProviderStateMixin {
  static const _low = radioSleepCustomMinimumMinutes;
  static const _high = radioSleepCustomMaximumMinutes;

  /// Points per minute on the ruler.
  static const _step = 11.0;

  late final _minutes = AnimationController.unbounded(vsync: this, value: 30)
    ..addListener(_onMove);
  int _shown = 30;
  bool _starting = false;

  /// What the page said when it was left: it goes away unchanged.
  ({bool active, String? label})? _leaving;

  RadioSleepTimer get _timer => widget.host.scope.sleepTimer;

  @override
  void initState() {
    super.initState();
    if (_timer.isActive) {
      _shown = _timer.duration.inMinutes.clamp(_low, _high);
      _minutes.value = _shown.toDouble();
    }
  }

  @override
  void dispose() {
    _minutes.dispose();
    super.dispose();
  }

  void _onMove() {
    final now = _minutes.value.round().clamp(_low, _high);
    if (now == _shown) return;
    setState(() => _shown = now);
    widget.host.scope.requestSelectionHaptic();
  }

  void _drag(DragUpdateDetails details) {
    var by = details.primaryDelta! / _step;
    final at = _minutes.value;
    // Past the ends the ruler resists instead of stopping dead.
    if (at < _low || at > _high) by *= .35;
    _minutes.value = (at + by).clamp(_low - 4.0, _high + 4.0);
  }

  void _release(DragEndDetails details) {
    final speed = details.primaryVelocity! / _step;
    final rest = (_minutes.value + speed * .16)
        .roundToDouble()
        .clamp(_low, _high)
        .toDouble();
    unawaited(
      _minutes.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 130, damping: 23),
          _minutes.value,
          rest,
          speed,
          snapToEnd: true,
        ),
      ),
    );
  }

  void _nudge(int by) => unawaited(
    _minutes.animateTo(
      (_shown + by).clamp(_low, _high).toDouble(),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    ),
  );

  bool get _fades => widget.host.scope.settings.sleepFadeOutDefault;

  Future<void> _start() async {
    if (_starting) return;
    _starting = true;
    final host = widget.host;
    final length = Duration(minutes: _shown);
    try {
      // The timer belongs to a listening session, so a silent radio starts
      // together with it.
      if (!host.scope.playbackState.hasActivePlaybackIntent) {
        await host.scope.togglePrimary();
      }
      if (!mounted) return;
      _leaving = (active: _timer.isActive, label: radioTimerLabel(host));
      if (_timer.start(duration: length, fadeOut: _fades)) {
        host.back();
      } else {
        _leaving = null;
        host.say('شغّل إذاعة أولًا، ثم ابدأ المؤقت');
      }
    } finally {
      _starting = false;
    }
  }

  void _cancel() {
    _leaving = (active: true, label: radioTimerLabel(widget.host));
    _timer.cancel();
    widget.host.back();
  }

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = widget.metrics;
    return Column(
      children: [
        RadioPageHeader(
          metrics: m,
          title: 'مؤقت النوم',
          onBack: widget.host.back,
          color: look.nightText,
          onSky: true,
        ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, box) => SingleChildScrollView(
              child: ConstrainedBox(
                constraints: BoxConstraints(minHeight: box.maxHeight),
                child: IntrinsicHeight(
                  child: ListenableBuilder(
                    listenable: Listenable.merge([_timer, widget.host.scope]),
                    builder: (context, _) => _content(look, m),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _content(RadioLook look, RadioMetrics m) {
    final active = _leaving?.active ?? _timer.isActive;
    final playing = widget.host.scope.playbackState.hasActivePlaybackIntent;
    return Column(
      children: [
        SizedBox(height: m.timerApex - m.headerBottom + (m.tight ? 22 : 44)),
        Semantics(
          label: '$_shown دقيقة',
          excludeSemantics: true,
          child: SizedBox(
            height: m.short ? 64 : math.min(m.scaled(86, height: 1.08), 120),
            child: FittedBox(
              child: Text(
                '$_shown',
                textScaler: TextScaler.noScaling,
                style: RadioLook.digits(
                  look.sans(86, height: 1.05),
                ).copyWith(letterSpacing: -2),
              ),
            ),
          ),
        ),
        const SizedBox(height: 6),
        Padding(
          padding: EdgeInsets.symmetric(horizontal: m.side),
          child: RadioText(
            active
                ? _leaving?.label ?? radioTimerLabel(widget.host) ?? ''
                : _fades
                ? 'دقيقة، ثم يخفت الصوت ويتوقف'
                : 'دقيقة، ثم يتوقف البث',
            look.sans(15.5, color: look.soft),
            align: TextAlign.center,
          ),
        ),
        SizedBox(
          height: m.short
              ? 8
              : m.tight
              ? 14
              : 26,
        ),
        Semantics(
          slider: true,
          label: 'مدة المؤقت',
          value: '$_shown دقيقة',
          increasedValue: '${math.min(_shown + 5, _high)} دقيقة',
          decreasedValue: '${math.max(_shown - 5, _low)} دقيقة',
          onIncrease: () => _nudge(5),
          onDecrease: () => _nudge(-5),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            excludeFromSemantics: true,
            onHorizontalDragDown: (_) => _minutes.stop(),
            onHorizontalDragUpdate: _drag,
            onHorizontalDragEnd: _release,
            child: SizedBox(
              height: 116,
              width: double.infinity,
              child: Stack(
                alignment: Alignment.topCenter,
                children: [
                  Positioned.fill(
                    child: CustomPaint(
                      painter: _RulerPainter(
                        _minutes,
                        look,
                        low: _low,
                        high: _high,
                        step: _step,
                      ),
                    ),
                  ),
                  const Padding(
                    padding: EdgeInsets.only(top: 20),
                    child: RadioBead(RadioTint.night, size: 50),
                  ),
                ],
              ),
            ),
          ),
        ),
        const Spacer(),
        const SizedBox(height: 16),
        Padding(
          padding: EdgeInsets.fromLTRB(
            m.side - 6,
            0,
            m.side - 6,
            math.max(m.padding.bottom + 14, m.tight ? 16 : 56),
          ),
          child: active
              ? Row(
                  children: [
                    Expanded(
                      child: RadioPill(
                        label: 'أوقف المؤقت',
                        quiet: true,
                        onTap: _cancel,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: RadioPill(
                        label: 'ابدأ من جديد',
                        night: true,
                        onTap: () => unawaited(_start()),
                      ),
                    ),
                  ],
                )
              : RadioPill(
                  label: playing ? 'ابدأ المؤقت' : 'شغّل وابدأ المؤقت',
                  night: true,
                  onTap: () => unawaited(_start()),
                ),
        ),
      ],
    );
  }
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(
    this.minutes,
    this.look, {
    required this.low,
    required this.high,
    required this.step,
  }) : super(repaint: minutes);

  final Animation<double> minutes;
  final RadioLook look;
  final int low, high;
  final double step;

  static final _labels = <(int, int), TextPainter>{};

  TextPainter _label(int minute, double alpha) {
    // Eleven shades are enough for a soft edge, and keep the labels cached.
    final shade = (alpha * 10).round();
    final color = look.text.withValues(alpha: .62 * shade / 10);
    return _labels[(minute * (look.dark ? -1 : 1), shade)] ??= TextPainter(
      textDirection: TextDirection.ltr,
      text: TextSpan(
        text: '$minute',
        style: RadioLook.digits(look.sans(16, color: color, height: 1)),
      ),
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final middle = size.width / 2;
    final half = math.min(middle, 330.0) * 1.24;
    final value = minutes.value;
    final line = Paint()..strokeWidth = 1.5;
    const y = 45.0;
    for (var m = low; m <= high; m++) {
      final x = middle + (value - m) * step;
      if (x < -20 || x > size.width + 20) continue;
      final major = m % 5 == 0;
      final near = (1 - (x - middle).abs() / half).clamp(0.0, 1.0);
      final tall = major ? 14.0 : 8.0;
      canvas.drawLine(
        Offset(x, y - tall),
        Offset(x, y + tall),
        line..color = look.text.withValues(alpha: near * (major ? .75 : .35)),
      );
      if (!major) continue;
      // The number under the bead steps aside: it is already written large.
      final alpha =
          (((x - middle).abs() - 22) / 22).clamp(0.0, 1.0) *
          (near * 2.4).clamp(0.0, 1.0);
      if (alpha < .05) continue;
      final label = _label(m, alpha);
      label.paint(canvas, Offset(x - label.width / 2, 78));
    }
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.look != look || old.minutes != minutes;
}
