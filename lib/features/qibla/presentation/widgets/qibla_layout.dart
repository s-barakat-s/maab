import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/foundation.dart';
import 'package:flutter/painting.dart' show EdgeInsets;

/// Where everything is, in design units (a 390 x 844 phone is 1:1). The horizon
/// stays two thirds of the way down on every screen.
@immutable
class QiblaLayout {
  QiblaLayout(this.screen, this.padding)
    : unit = math
          .min(screen.width / 390, screen.height / 640)
          .clamp(.80, 1.35)
          .toDouble();

  final Size screen;
  final EdgeInsets padding;

  /// Logical pixels per design unit.
  final double unit;

  double get width => screen.width / unit;
  double get height => screen.height / unit;

  /// Top of the horizon and the radius of its circle.
  double get apex => height * .6706;
  double get radius => width * 620 / 390;

  /// Arc angle where the horizon meets the edge of the screen.
  double get edgeAngle => math.asin(width / 2 / radius);

  double get headerTop => math.max(padding.top / unit, 24) + 8;
  static const headerHeight = 46.0;
  double get skyTop => headerTop + headerHeight;

  /// Free space under the horizon.
  double get groundHeight => height - apex - padding.bottom / unit;

  /// A phone on its side: little room under the horizon, but a wide one.
  bool get low => groundHeight < 226 && width > 480;

  static const discRadius = 41.0, movingRadius = 29.0;

  /// Horizontal place of the light for a position of -1..1. The Kaaba stops
  /// just inside the edge.
  double lightX(double position) => width / 2 + (width / 2 - 39) * position;

  double lightAngle(double position) =>
      math.asin((lightX(position) - width / 2) / radius);

  Offset onHorizon(double x) {
    final dx = x - width / 2;
    return Offset(x, apex + radius - math.sqrt(radius * radius - dx * dx));
  }

  @override
  bool operator ==(Object other) =>
      other is QiblaLayout &&
      other.screen == screen &&
      other.padding == padding;

  @override
  int get hashCode => Object.hash(screen, padding);
}
