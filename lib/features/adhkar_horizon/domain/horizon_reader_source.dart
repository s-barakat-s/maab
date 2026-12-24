import 'dart:ui';

import 'horizon_light.dart';

/// The actual visible arc, including scrolling and the phone's design scale.
/// Captured by the hub immediately before opening a reader route.
class HorizonReaderSource {
  const HorizonReaderSource({
    required this.frame,
    required this.designSize,
    required this.viewport,
    required this.dark,
    required this.time,
  });

  final HorizonFrame frame;
  final Size designSize;
  final Rect viewport;
  final bool dark;
  final double time;

  double get scale => viewport.width / designSize.width;
}
