import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart';

part 'tasbeeh_material.dart';

/// Unwrapped animation coordinates keep the terminal moving through the arc
/// across modulo boundaries; the displayed counter never depends on this.
abstract final class TasbeehStrandGeometry {
  static double phase(double count, int beads) => count % beads;
  static bool isTerminal(int beadIndex, int beads) =>
      beadIndex > 0 && beadIndex % beads == 0;
  static bool goalReached(int count, int? goal) =>
      goal != null && count >= goal;
}

Color beadColor(TasbeehBeadStyle style) => switch (style) {
  TasbeehBeadStyle.emerald => const Color(0xFF159E80),
  TasbeehBeadStyle.amber => const Color(0xFFDFA32A),
  TasbeehBeadStyle.agate => const Color(0xFFC34840),
  TasbeehBeadStyle.lapis => const Color(0xFF477CD2),
  TasbeehBeadStyle.pearl => const Color(0xFFDAD7C9),
  TasbeehBeadStyle.onyx => const Color(0xFF343E3D),
};

/// A single timeline drives the camera, strand and foreground layers. The
/// fractional position is only a drawing coordinate, never recorded progress.
class TasbeehStrand extends StatefulWidget {
  const TasbeehStrand({
    required this.count,
    required this.beadCount,
    required this.style,
    this.completed = false,
    this.animate = true,
    this.arcTop = .413,
    this.controls,
    this.counter,
    this.completion,
    super.key,
  });

  final int count, beadCount;
  final TasbeehBeadStyle style;
  final bool completed, animate;
  final double arcTop;
  final Widget? controls, counter;
  final TasbeehGoalCompletion? completion;

  @override
  State<TasbeehStrand> createState() => _TasbeehStrandState();
}

const _duration = Duration(milliseconds: 3550);

Animation<double> _interval(Animation<double> clock, int start, int end) =>
    clock.drive(
      CurveTween(
        curve: Interval(
          start / _duration.inMilliseconds,
          end / _duration.inMilliseconds,
          curve: Curves.easeOut,
        ),
      ),
    );

class _TasbeehStrandState extends State<TasbeehStrand>
    with TickerProviderStateMixin {
  late final _position = AnimationController.unbounded(
    vsync: this,
    value: widget.count.toDouble(),
  );
  late final _finish = AnimationController(
    vsync: this,
    duration: _duration,
    value: widget.completed ? 1 : 0,
  );
  bool get _reduced =>
      !widget.animate || MediaQuery.disableAnimationsOf(context);

  void _sync() {
    _position.value = widget.count.toDouble();
    _finish.value = widget.completed ? 1 : 0;
  }

  @override
  void didUpdateWidget(covariant TasbeehStrand oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_reduced ||
        widget.count < oldWidget.count ||
        oldWidget.beadCount != widget.beadCount ||
        (oldWidget.completed && !widget.completed)) {
      _sync();
      return;
    }
    if (widget.count != oldWidget.count) {
      final target = widget.count.toDouble();
      // Bound catch-up after batched notifications without queuing tap timers.
      if (target - _position.value > 3) _position.value = target - 3;
      _position.animateTo(
        target,
        duration: const Duration(milliseconds: 300),
        curve: const Cubic(.25, .06, .26, 1),
      );
    }
    if (widget.completed && !oldWidget.completed) _finish.forward(from: 0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_reduced) _sync();
  }

  @override
  void dispose() {
    _position.dispose();
    _finish.dispose();
    super.dispose();
  }

  Widget _outgoing(Widget child, int start, int end) => IgnorePointer(
    ignoring: widget.completed,
    child: ExcludeSemantics(
      excluding: widget.completed,
      child: FadeTransition(
        opacity: ReverseAnimation(_interval(_finish, start, end)),
        child: child,
      ),
    ),
  );

  @override
  Widget build(BuildContext context) => Stack(
    fit: StackFit.expand,
    children: [
      IgnorePointer(
        child: RepaintBoundary(
          child: CustomPaint(
            key: const ValueKey('tasbeeh-strand'),
            painter: _StrandPainter(
              position: _position,
              clock: _finish,
              beads: widget.beadCount,
              style: widget.style,
              arcTop: widget.arcTop,
              preview: widget.controls == null,
              endCount: widget.completed ? widget.count : null,
              dark: Theme.of(context).brightness == Brightness.dark,
            ),
          ),
        ),
      ),
      if (widget.controls != null) _outgoing(widget.controls!, 65, 470),
      if (widget.counter != null) _outgoing(widget.counter!, 805, 1160),
      if (widget.completed && widget.completion != null)
        _FinishScope(clock: _finish, child: widget.completion!),
    ],
  );
}

// Reference frame at 5.5 s: centre (195,338), radius 158 on 390 x 844.
// Reserve the lower area for the suspended threads and both actions.
class _Ring {
  _Ring(Size size)
    : radius = math.min(
        size.width * .405,
        math.max(0, size.height - 112) * .217,
      ),
      center = Offset(
        size.width * (size.height < 400 ? .25 : .5),
        math.min(size.height * .4, math.max(0, size.height - 112) * .46),
      );
  final double radius;
  final Offset center;
}

class _StrandPainter extends CustomPainter {
  _StrandPainter({
    required this.position,
    required this.clock,
    required this.beads,
    required this.style,
    required this.endCount,
    required this.dark,
    required this.arcTop,
    required this.preview,
  }) : super(repaint: Listenable.merge([position, clock]));

  final Animation<double> position, clock;
  final int beads;
  final int? endCount;
  final TasbeehBeadStyle style;
  final bool dark, preview;
  final double arcTop;
  static const _turn = 2 * math.pi;

  // Samples every six frames from 2.0 s in the 30 fps clip. The apex rises
  // more slowly than the radius shrinks. Rotation lags both until mid-zoom.
  double _sample(List<double> values, double seconds) {
    final index = ((seconds - .133) * 5).clamp(0.0, values.length - 1.0);
    final i = index.floor();
    return lerpDouble(
      values[i],
      values[math.min(i + 1, values.length - 1)],
      index - i,
    )!;
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (size.isEmpty) return;
    final ring = _Ring(size);
    final seconds = clock.value * _duration.inMilliseconds / 1000;
    final zoom = _sample(const [
      0,
      .055,
      .19,
      .36,
      .50,
      .62,
      .74,
      .84,
      .92,
      .975,
      1,
    ], seconds);
    final rise = _sample(const [
      0,
      .015,
      .05,
      .13,
      .25,
      .40,
      .56,
      .72,
      .84,
      .94,
      1,
    ], seconds);
    final turn = _sample(const [
      0,
      .02,
      .08,
      .18,
      .31,
      .465,
      .604,
      .75,
      .865,
      .945,
      .99,
      1,
    ], seconds);
    final scale = math.min(
      size.width / 390,
      size.height / (preview ? 125 : 560),
    );
    // Keep the returning side of the loop below both lower corners.
    final openRadius = math.max(size.width * .80, size.height * .37);
    final radius = lerpDouble(openRadius, ring.radius, zoom)!;
    final top = lerpDouble(
      size.height * arcTop,
      ring.center.dy - ring.radius,
      rise,
    )!;
    final center = Offset(
      lerpDouble(size.width / 2, ring.center.dx, zoom)!,
      top + radius,
    );
    final slots = beads + 1;
    final step = _turn / slots;
    final pitch = 50 * scale / openRadius;

    // The terminal has its own physical slot, but consumes no repetition.
    // At a coincident goal the last bead comes to the apex while the cap
    // holds its place on the right (frames 56-63) before turning clockwise.
    final hold =
        endCount != null && TasbeehStrandGeometry.isTerminal(endCount!, beads);
    final progress = position.value;
    final last = hold ? (progress - endCount! + 1).clamp(0.0, 1.0) : 0.0;
    final phase = TasbeehStrandGeometry.phase(progress - last, beads);
    final travel = phase + math.max(0.0, phase - (beads - 1));

    // Preserve the visible pitch for long strands. Extra slots are packed
    // around the hidden back, then redistributed evenly as the circle opens.
    final front = math.min(slots / 2 - 1, size.width / (100 * scale) + 2);
    double angle(int k) {
      final rel = (k - travel) % slots;
      final signed = rel > slots / 2 + .5 ? rel - slots : rel;
      final x = signed - .5;
      final distance = x.abs();
      final spread = distance < .5
          ? distance * 2.72
          : distance <= front
          ? distance + .86
          : lerpDouble(
              front + .86,
              math.pi / pitch,
              (distance - front) / (slots / 2 - front),
            )!;
      var a = x.sign * spread * pitch;
      if (last > 0) {
        if (k == beads) a *= 1 - last;
        if (x < 0) a += .36 * last * pitch * (front - distance).clamp(0.0, 1.0);
      }
      return a;
    }

    final anchor = angle(0);
    final rotation = (math.pi - anchor) * turn;
    final terminal = anchor + rotation;
    double at(int k) {
      final a = angle(k);
      if (zoom == 0) return a;
      final delta = (a - anchor) % _turn;
      return terminal + lerpDouble(delta, k * step, zoom)!;
    }

    Offset point(double a) =>
        center + Offset(math.sin(a), -math.cos(a)) * radius;
    final material = _BeadMaterial(style, dark);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.drawCircle(
      center,
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..color = const Color(0xFFAE8847)
        ..strokeWidth = lerpDouble(1.05, .85, zoom)!,
    );
    final bead = lerpDouble(
      24.7 * scale,
      ring.radius * math.sin(step / 2) * .94,
      zoom,
    )!;
    final visible = (Offset.zero & size).inflate(bead * 2);
    for (var k = 1; k <= beads; k++) {
      final a = at(k);
      final p = point(a);
      if (!visible.contains(p)) continue;
      final spacing = math.min(
        (at(k + 1) - a) % _turn,
        (a - at(k - 1)) % _turn,
      );
      final r = math.min(bead, radius * math.sin(spacing / 2));
      material.glass(canvas, p, r, r);
    }
    final fraction = progress % 1;
    final swing =
        math.sin(fraction * math.pi) * (hold ? .045 : .085) +
        // Let the fringe swing clear of the numerals as it passes left.
        .22 * (1 - (anchor + .22).abs() / .21).clamp(0.0, 1.0) * (1 - zoom) +
        _sample(const [
          0,
          -.05,
          -.10,
          -.18,
          -.25,
          -.29,
          -.265,
          -.245,
          -.19,
          -.105,
          -.04,
          .012,
          0,
        ], seconds);
    material.tassel(canvas, point(terminal), bead, swing);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_StrandPainter old) =>
      position != old.position ||
      clock != old.clock ||
      beads != old.beads ||
      endCount != old.endCount ||
      style != old.style ||
      arcTop != old.arcTop ||
      preview != old.preview ||
      dark != old.dark;
}

class _FinishScope extends InheritedWidget {
  const _FinishScope({required this.clock, required super.child});
  final Animation<double> clock;
  @override
  bool updateShouldNotify(_FinishScope old) => clock != old.clock;
}

class TasbeehGoalCompletion extends StatelessWidget {
  const TasbeehGoalCompletion({
    required this.text,
    required this.count,
    required this.onNext,
    required this.onAgain,
    super.key,
  });
  final String text;
  final int count;
  final VoidCallback onNext, onAgain;

  @override
  Widget build(BuildContext context) {
    final clock =
        context.dependOnInheritedWidgetOfExactType<_FinishScope>()?.clock ??
        const AlwaysStoppedAnimation(1.0);
    final colors = context.appColors;
    final message = _interval(clock, 2230, 2670);
    final actions = _interval(clock, 3000, 3550);
    return LayoutBuilder(
      builder: (context, constraints) {
        final ring = _Ring(constraints.biggest);
        final compact = constraints.maxHeight < 400;
        final radius = ring.radius;
        final bottom = math.min(44.0, constraints.maxHeight * .052);
        return Stack(
          children: [
            Positioned.fromRect(
              rect: compact
                  ? Rect.fromLTWH(
                      constraints.maxWidth * .48,
                      0,
                      constraints.maxWidth * .50,
                      math.max(0, constraints.maxHeight - 110),
                    )
                  : Rect.fromCenter(
                      center: ring.center.translate(0, -radius * .12),
                      width: radius * 1.44,
                      height: radius * 1.03,
                    ),
              child: FadeTransition(
                opacity: message,
                child: SlideTransition(
                  position: Tween(
                    begin: const Offset(0, .10),
                    end: Offset.zero,
                  ).animate(message),
                  child: Center(
                    child: SingleChildScrollView(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'تقبّل الله منك',
                              style: TextStyle(
                                fontFamily: AppFonts.expressive,
                                fontSize: 38,
                                height: 1.55,
                                color: colors.textPrimary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(height: 7),
                          Text(
                            '${ArabicNumerals.integer(count)} مرة',
                            style: TextStyle(
                              color: colors.textSecondary,
                              fontSize: 16,
                            ),
                          ),
                          Text(
                            text,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: AppFonts.editorialFor(text),
                              fontSize: 16,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: bottom,
              left: 24,
              right: 24,
              child: AnimatedBuilder(
                animation: actions,
                builder: (_, child) => IgnorePointer(
                  ignoring: actions.value == 0,
                  child: Opacity(
                    opacity: actions.value,
                    child: Transform.translate(
                      offset: Offset(0, 20 * (1 - actions.value)),
                      child: child,
                    ),
                  ),
                ),
                child: MediaQuery.withClampedTextScaling(
                  maxScaleFactor: 1.4,
                  child: Column(
                    children: [
                      FilledButton(
                        key: const ValueKey('tasbeeh-completion-next'),
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(54),
                          textStyle: const TextStyle(
                            fontFamily: AppFonts.ui,
                            fontSize: 17,
                            fontWeight: FontWeight.w600,
                          ),
                          shape: const StadiumBorder(),
                        ),
                        onPressed: onNext,
                        child: const Text('الذكر التالي'),
                      ),
                      TextButton(
                        key: const ValueKey('tasbeeh-completion-again'),
                        onPressed: onAgain,
                        child: const Text('مرة أخرى'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}
