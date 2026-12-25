import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../domain/qibla_reading.dart';
import 'painters/qibla_sky_painter.dart';
import 'qibla_screen.dart';

const qiblaRouteName = 'qibla';

/// Opens the qibla. With [origin], the middle of the pressed button in global
/// coordinates, the page opens out of that button with a soft edge; the adhan
/// page has the same horizon in the same place, so only the colour seems to
/// change. Without it the page fades in like the rest of the app.
Route<void> qiblaRoute({required QiblaSource source, Offset? origin}) {
  QiblaSkyShader.load();
  return PageRouteBuilder<void>(
    settings: const RouteSettings(name: qiblaRouteName),
    transitionDuration: Duration(milliseconds: origin == null ? 180 : 1150),
    reverseTransitionDuration: Duration(
      milliseconds: origin == null ? 160 : 520,
    ),
    pageBuilder: (_, _, _) => QiblaScreen(source: source),
    transitionsBuilder: (context, animation, _, child) =>
        origin == null || MediaQuery.disableAnimationsOf(context)
        ? FadeTransition(opacity: animation, child: child)
        : _Reveal(animation: animation, origin: origin, child: child),
  );
}

class _Reveal extends StatelessWidget {
  const _Reveal({
    required this.animation,
    required this.origin,
    required this.child,
  });

  final Animation<double> animation;
  final Offset origin;
  final Widget child;

  /// Width of the soft edge, as a part of the way to the far corner.
  static const _edge = .36;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      // Always the same tree, so the page keeps its state when this ends.
      final done = animation.isCompleted;
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (bounds) {
          if (done) {
            return const LinearGradient(
              colors: [Color(0xFF000000), Color(0xFF000000)],
            ).createShader(bounds);
          }
          final far = [
            bounds.topLeft,
            bounds.topRight,
            bounds.bottomLeft,
            bounds.bottomRight,
          ].map((c) => (c - origin).distance).reduce((a, b) => a > b ? a : b);
          final t = Curves.easeInOutSine.transform(animation.value);
          final radius = far * (1 + _edge) * t;
          final solid = ((radius - far * _edge) / (radius + .001)).clamp(
            0.0,
            1.0,
          );
          return ui.Gradient.radial(
            origin,
            radius + .001,
            const [Color(0xFF000000), Color(0xFF000000), Color(0x00000000)],
            [0, solid, 1],
          );
        },
        child: child,
      );
    },
  );
}
