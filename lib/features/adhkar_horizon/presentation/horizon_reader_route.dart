import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../adhkar_strand/domain/strand_motion.dart';
import '../domain/horizon_light.dart';
import '../domain/horizon_motion.dart';
import '../domain/horizon_reader_source.dart';
import 'painters/horizon_painter.dart';

/// The continuous horizon-to-string handoff shown in the supplied reference.
/// The existing reader is built late enough to play its own bead/text entrance.
PageRoute<void> horizonReaderRoute({
  required HorizonReaderSource source,
  required int repetitions,
  required WidgetBuilder builder,
}) => PageRouteBuilder<void>(
  transitionDuration: const Duration(milliseconds: 1450),
  reverseTransitionDuration: const Duration(milliseconds: 1150),
  pageBuilder: (_, animation, _) =>
      _ReaderReveal(animation: animation, builder: builder),
  transitionsBuilder: (_, animation, _, child) => _HorizonReaderTransition(
    source: source,
    repetitions: repetitions,
    animation: animation,
    child: child,
  ),
);

class _ReaderReveal extends StatefulWidget {
  const _ReaderReveal({required this.animation, required this.builder});

  final Animation<double> animation;
  final WidgetBuilder builder;

  @override
  State<_ReaderReveal> createState() => _ReaderRevealState();
}

class _ReaderRevealState extends State<_ReaderReveal> {
  bool _revealed = false;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.animation,
    builder: (context, _) {
      _revealed |= widget.animation.value >= .60;
      return _revealed ? widget.builder(context) : const SizedBox.expand();
    },
  );
}

class _HorizonReaderTransition extends StatefulWidget {
  const _HorizonReaderTransition({
    required this.source,
    required this.repetitions,
    required this.animation,
    required this.child,
  });

  final HorizonReaderSource source;
  final int repetitions;
  final Animation<double> animation;
  final Widget child;

  @override
  State<_HorizonReaderTransition> createState() =>
      _HorizonReaderTransitionState();
}

class _HorizonReaderTransitionState extends State<_HorizonReaderTransition> {
  ui.FragmentShader? _shader;

  @override
  void initState() {
    super.initState();
    _shader = HorizonShader.create();
    if (_shader == null) {
      HorizonShader.load().then((_) {
        if (mounted) setState(() => _shader = HorizonShader.create());
      });
    }
  }

  @override
  void dispose() {
    _shader?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.animation,
    child: widget.child,
    builder: (context, child) {
      final p = widget.animation.value;
      if (p >= 1) return child!;
      final source = widget.source;
      final f = source.frame;
      final viewport = MediaQuery.sizeOf(context);
      // Match WirdScreen's real rope geometry, including tall-screen offset.
      final k = math.min(viewport.width / 390, viewport.height / 800);
      final designHeight = viewport.height / k;
      final targetApex =
          ((widget.repetitions == 1 ? Strand.apexOnce : Strand.apexBeads) +
              (designHeight - 844) / 2) *
          k;
      final travel = Horizon.smooth(.10, .80, p);
      final apex = Horizon.lerp(
        source.viewport.top + f.apex * source.scale,
        targetApex,
        travel,
      );
      final radius = Horizon.lerp(
        f.radius * source.scale,
        Strand.radius * k,
        travel,
      );
      final cx = Horizon.lerp(
        source.viewport.left +
            (f.centerX ?? source.designSize.width / 2) * source.scale,
        viewport.width / 2,
        travel,
      );
      final dissolve = Horizon.smooth(.52, .88, p);
      final projected = HorizonFrame(
        light: f.light,
        apex: apex,
        radius: radius,
        centerX: cx,
        power: f.power * (1 - dissolve),
        wide: Horizon.lerp(f.wide, 1.5, travel),
        glow: f.glow * source.scale,
        edge: f.edge,
        details: f.details * (1 - Horizon.smooth(.12, .48, p)),
      );
      final reveal = Horizon.smooth(.68, .98, p);
      final cover = 1 - reveal;
      return IgnorePointer(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Keep the destination opaque under the dissolving horizon. Fading
            // both layers exposes the hub underneath as a second, static arc.
            child!,
            Opacity(
              // Hub words leave over the first .24s; its actual arc continues.
              opacity: cover * Horizon.smooth(0, .16, p),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  CustomPaint(
                    painter: HorizonPainter(
                      frames: [projected],
                      shaders: [?_shader],
                      day: source.dark ? 0 : 1,
                      time: source.time + p * 1.45,
                      pixels: MediaQuery.devicePixelRatioOf(context),
                    ),
                  ),
                  CustomPaint(
                    painter: _RopeHandoffPainter(
                      apex: apex,
                      radius: radius,
                      cx: cx,
                      scale: k,
                      dark: source.dark,
                      opacity: Horizon.smooth(.46, .88, p),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

class _RopeHandoffPainter extends CustomPainter {
  const _RopeHandoffPainter({
    required this.apex,
    required this.radius,
    required this.cx,
    required this.scale,
    required this.dark,
    required this.opacity,
  });

  final double apex, radius, cx, scale, opacity;
  final bool dark;

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= 0) return;
    final color = dark ? const Color(0xFFD9B66B) : const Color(0xFF96702C);
    canvas.drawCircle(
      Offset(cx, apex + radius),
      radius,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.7 * scale
        ..color = color.withValues(alpha: 217 / 255 * opacity),
    );
  }

  @override
  bool shouldRepaint(_RopeHandoffPainter old) =>
      apex != old.apex ||
      radius != old.radius ||
      cx != old.cx ||
      opacity != old.opacity ||
      scale != old.scale ||
      dark != old.dark;
}
