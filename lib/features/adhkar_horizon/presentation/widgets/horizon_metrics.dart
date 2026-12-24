import 'dart:ui';

/// Size and insets of the page, in design units.
class HorizonMetrics {
  const HorizonMetrics(
    this.size, {
    this.top = 0,
    this.bottom = 0,
    this.keyboard = 0,
  });

  final Size size;
  final double top, bottom, keyboard;

  double get width => size.width;
  double get height => size.height;
}
