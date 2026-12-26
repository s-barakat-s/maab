import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/physics.dart';
import 'package:flutter/services.dart';

import 'khatmah_style.dart';

enum KhatmahGlyph { back, close, menu, plus, minus, trash, bookmark }

class KhatmahIcon extends StatelessWidget {
  const KhatmahIcon(
    this.glyph, {
    required this.color,
    this.size = 20,
    super.key,
  });

  final KhatmahGlyph glyph;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(glyph, color),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color);

  final KhatmahGlyph glyph;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Path();
    void line(double x0, double y0, double x1, double y1) => p
      ..moveTo(x0, y0)
      ..lineTo(x1, y1);
    switch (glyph) {
      case KhatmahGlyph.back:
        p
          ..moveTo(9, 5)
          ..lineTo(16, 12)
          ..lineTo(9, 19);
      case KhatmahGlyph.close:
        line(6, 6, 18, 18);
        line(18, 6, 6, 18);
      case KhatmahGlyph.menu:
        line(4, 7, 20, 7);
        line(4, 12, 20, 12);
        line(4, 17, 20, 17);
      case KhatmahGlyph.plus:
        line(12, 5, 12, 19);
        line(5, 12, 19, 12);
      case KhatmahGlyph.minus:
        line(5, 12, 19, 12);
      case KhatmahGlyph.trash:
        line(4.5, 7, 19.5, 7);
        p
          ..moveTo(9.5, 7)
          ..lineTo(9.5, 4.5)
          ..lineTo(14.5, 4.5)
          ..lineTo(14.5, 7)
          ..moveTo(6.5, 7)
          ..lineTo(7.4, 19.5)
          ..lineTo(16.6, 19.5)
          ..lineTo(17.5, 7);
      case KhatmahGlyph.bookmark:
        p
          ..moveTo(6.5, 3.5)
          ..lineTo(17.5, 3.5)
          ..lineTo(17.5, 20.5)
          ..lineTo(12, 16.5)
          ..lineTo(6.5, 20.5)
          ..close();
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.8
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color;
}

class KhatmahRound extends StatelessWidget {
  const KhatmahRound({
    required this.label,
    required this.size,
    required this.onTap,
    required this.child,
    super.key,
  });

  final String label;
  final double size;
  final VoidCallback? onTap;
  final Widget child;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: label,
    excludeFromSemantics: true,
    child: Semantics(
      button: true,
      label: label,
      child: Material(
        color: KhatmahStyle.of(context).disc,
        shape: const CircleBorder(),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: SizedBox.square(
            dimension: size,
            child: Center(child: child),
          ),
        ),
      ),
    ),
  );
}

/// + and −: a tap moves one page, a held finger keeps going, faster and
/// faster.
class KhatmahStep extends StatefulWidget {
  const KhatmahStep({
    required this.label,
    required this.glyph,
    required this.size,
    required this.onStep,
    super.key,
  });

  final String label;
  final KhatmahGlyph glyph;
  final double size;
  final VoidCallback onStep;

  @override
  State<KhatmahStep> createState() => _KhatmahStepState();
}

class _KhatmahStepState extends State<KhatmahStep> {
  Timer? _repeat;

  void _hold() {
    var steps = 0;
    void next() {
      widget.onStep();
      steps++;
      _repeat = Timer(
        Duration(milliseconds: math.max(28, 130 - steps * 6)),
        next,
      );
    }

    next();
  }

  void _stop() {
    _repeat?.cancel();
    _repeat = null;
  }

  @override
  void dispose() {
    _stop();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    return GestureDetector(
      onLongPressStart: (_) => _hold(),
      onLongPressEnd: (_) => _stop(),
      onLongPressCancel: _stop,
      child: KhatmahRound(
        label: widget.label,
        size: widget.size,
        onTap: widget.onStep,
        child: KhatmahIcon(
          widget.glyph,
          color: style.sky,
          size: widget.size * .44,
        ),
      ),
    );
  }
}

/// The one filled button of the page; its words may be on their way to others.
class KhatmahButton extends StatelessWidget {
  const KhatmahButton({
    required this.label,
    required this.onTap,
    required this.unit,
    super.key,
  });

  final String label;
  final VoidCallback? onTap;
  final double unit;

  @override
  Widget build(BuildContext context) {
    final style = KhatmahStyle.of(context);
    final radius = BorderRadius.circular(30 * unit);
    return AnimatedOpacity(
      duration: const Duration(milliseconds: 180),
      opacity: onTap == null ? .45 : 1,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: radius,
          boxShadow: style.primaryShadow,
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: style.primary,
          ),
        ),
        child: Material(
          type: MaterialType.transparency,
          borderRadius: radius,
          clipBehavior: Clip.antiAlias,
          child: InkWell(
            onTap: onTap,
            child: SizedBox(
              height: 58 * unit,
              width: double.infinity,
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 20 * unit),
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 260),
                  child: FittedBox(
                    key: ValueKey(label),
                    fit: BoxFit.scaleDown,
                    child: Text(
                      label,
                      style: style.sans(
                        16.5 * unit,
                        bold: true,
                        color: style.onPrimary,
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Pages a day, chosen by sliding a ruler under a glass bead.
class KhatmahRuler extends StatefulWidget {
  const KhatmahRuler({
    required this.value,
    required this.onChanged,
    required this.unit,
    super.key,
  });

  final int value;
  final ValueChanged<int> onChanged;
  final double unit;

  static const low = 1, high = 60;

  @override
  State<KhatmahRuler> createState() => _KhatmahRulerState();
}

class _KhatmahRulerState extends State<KhatmahRuler>
    with SingleTickerProviderStateMixin {
  late final _at = AnimationController.unbounded(
    vsync: this,
    value: widget.value.toDouble(),
  )..addListener(_moved);
  late int _said = widget.value;

  double get _step => 47 * widget.unit;

  @override
  void dispose() {
    _at.dispose();
    super.dispose();
  }

  void _moved() {
    final now = _at.value.round().clamp(KhatmahRuler.low, KhatmahRuler.high);
    if (now == _said) return;
    _said = now;
    HapticFeedback.selectionClick();
    widget.onChanged(now);
  }

  void _drag(DragUpdateDetails details) {
    var by = details.delta.dx / _step;
    // Past the ends the ruler resists instead of stopping dead.
    if (_at.value < KhatmahRuler.low || _at.value > KhatmahRuler.high) {
      by *= .35;
    }
    _at.value = (_at.value + by).clamp(
      KhatmahRuler.low - 1.2,
      KhatmahRuler.high + 1.2,
    );
  }

  void _release(DragEndDetails details) {
    final speed = details.velocity.pixelsPerSecond.dx / _step;
    final rest = (_at.value + speed * .22).roundToDouble().clamp(
      KhatmahRuler.low.toDouble(),
      KhatmahRuler.high.toDouble(),
    );
    unawaited(
      _at.animateWith(
        SpringSimulation(
          const SpringDescription(mass: 1, stiffness: 120, damping: 22),
          _at.value,
          rest,
          speed,
          snapToEnd: true,
        ),
      ),
    );
  }

  void _nudge(int by) => unawaited(
    _at.animateTo(
      (_said + by).clamp(KhatmahRuler.low, KhatmahRuler.high).toDouble(),
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOutCubic,
    ),
  );

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: 'صفحات اليوم',
    value: '$_said',
    increasedValue: '${math.min(_said + 1, KhatmahRuler.high)}',
    decreasedValue: '${math.max(_said - 1, KhatmahRuler.low)}',
    onIncrease: () => _nudge(1),
    onDecrease: () => _nudge(-1),
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      excludeFromSemantics: true,
      onHorizontalDragDown: (_) => _at.stop(),
      onHorizontalDragUpdate: _drag,
      onHorizontalDragEnd: _release,
      onHorizontalDragCancel: () => _release(DragEndDetails()),
      onTapUp: (d) {
        final box = context.size!;
        _nudge(-((d.localPosition.dx - box.width / 2) / _step).round());
      },
      child: CustomPaint(
        size: Size(double.infinity, 92 * widget.unit),
        painter: _RulerPainter(_at, KhatmahStyle.of(context), widget.unit),
      ),
    ),
  );
}

class _RulerPainter extends CustomPainter {
  _RulerPainter(this.at, this.style, this.unit) : super(repaint: at);

  final Animation<double> at;
  final KhatmahStyle style;
  final double unit;

  static final _numbers = <(int, double, Color), TextPainter>{};

  @override
  void paint(Canvas canvas, Size size) {
    final u = unit;
    final middle = size.width / 2, y = 28 * u, tick = 9.4 * u;
    final value = at.value;
    final first = ((value * 5) - middle / tick).floor() - 1;
    final last = ((value * 5) + middle / tick).ceil() + 1;
    for (var i = first; i <= last; i++) {
      final whole = i % 5 == 0;
      if (i < KhatmahRuler.low * 5 || i > KhatmahRuler.high * 5) continue;
      // More pages stand to the left, as the numbers run in Arabic.
      final x = middle - (i - value * 5) * tick;
      final far = (x - middle).abs();
      final seen = (1 - far / (middle * 1.08)).clamp(0.0, 1.0);
      final half = (whole ? 14 : 9) * u;
      canvas.drawLine(
        Offset(x, y - half),
        Offset(x, y + half),
        Paint()
          ..strokeWidth = (whole ? 1.8 : 1.2) * u
          ..strokeCap = StrokeCap.round
          ..color = style.text.withValues(alpha: seen * .9),
      );
      if (!whole) continue;
      final near = (far / (34 * u) - .35).clamp(0.0, 1.0);
      final alpha = ((seen * near) * 16).round() / 16;
      if (alpha <= 0) continue;
      final color = style.faint.withValues(alpha: style.faint.a * alpha);
      if (_numbers.length > 400) {
        for (final painter in _numbers.values) {
          painter.dispose();
        }
        _numbers.clear();
      }
      final text = _numbers[(i ~/ 5, u, color)] ??= TextPainter(
        text: TextSpan(
          text: '${i ~/ 5}',
          style: style.number(15 * u, color: color),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      text.paint(canvas, Offset(x - text.width / 2, y + 27 * u));
    }
    _jewel(canvas, Offset(middle, y), 25 * u);
  }

  void _jewel(Canvas canvas, Offset centre, double r) {
    final circle = Rect.fromCircle(center: centre, radius: r);
    canvas
      ..drawCircle(
        centre.translate(0, r * .3),
        r * .86,
        Paint()
          ..color =
              (style.dark ? const Color(0xFF38B98A) : const Color(0xFF064A38))
                  .withValues(alpha: .32)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .34),
      )
      ..drawCircle(
        centre,
        r,
        Paint()
          ..shader = const RadialGradient(
            center: Alignment(0, .95),
            radius: 1.15,
            colors: [
              Color(0xFF59C89E),
              Color(0xFF38B98A),
              Color(0xFF0F7A59),
              Color(0xFF064A38),
            ],
            stops: [0, .22, .58, 1],
          ).createShader(circle),
      )
      ..save()
      ..translate(centre.dx - r * .30, centre.dy - r * .48)
      ..rotate(-.62)
      ..drawOval(
        Rect.fromCenter(center: Offset.zero, width: r * .52, height: r * .27),
        Paint()
          ..color = const Color(0xD9FFFFFF)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * .045),
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_RulerPainter old) =>
      old.style != style || old.unit != unit || old.at != at;
}
