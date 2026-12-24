import 'dart:math' as math;
import 'dart:ui';
import 'package:tasbeh/features/floating_misbaha/domain/floating_motion.dart';

/// Converts approved logical window sizes to the patched plugin's physical
/// layout coordinates. Position reads from that plugin are logical instead.
class FloatingWindowLayout {
  static double fitScale(double requested, Size screen) => math.min(
    requested,
    math.min(
      screen.width / FloatingWindow.open.width,
      screen.height / FloatingWindow.open.height,
    ),
  );

  FloatingWindowLayout({
    required FloatingWindow window,
    required Size screen,
    required double pixelRatio,
    required double beadY,
    required bool left,
    required bool opened,
  }) : width = (window.width * pixelRatio).round(),
       height = (window.height * pixelRatio).round(),
       x = ((left ? 0 : math.max(0, screen.width - window.width)) * pixelRatio)
           .round(),
       top = opened
           ? (beadY - window.anchor)
                 .clamp(0.0, math.max(0.0, screen.height - window.height))
                 .toDouble()
           : beadY - window.anchor {
    y = (top * pixelRatio).round();
    shift = top - (beadY - window.anchor);
  }
  final int width, height, x;
  final double top;
  late final int y;
  late final double shift;
}
