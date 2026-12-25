import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Where the fixed pieces of the radio pages sit on this screen.
///
/// The one play button travels between pages, so its places are worked out
/// here instead of being left to each page's own layout.
@immutable
class RadioMetrics {
  RadioMetrics({
    required this.size,
    required this.padding,
    required this.textScaler,
  });

  factory RadioMetrics.of(BuildContext context) => RadioMetrics(
    size: MediaQuery.sizeOf(context),
    padding: MediaQuery.paddingOf(context),
    textScaler: MediaQuery.textScalerOf(context),
  );

  final Size size;
  final EdgeInsets padding;
  final TextScaler textScaler;

  double get width => size.width;
  double get height => size.height;

  /// Too short for a sky above and a list below: phones on their side.
  bool get short => height < 560;

  /// A small phone: the air between things gives way first.
  bool get tight => height < 680;

  /// Logical pixels per design unit of the drawn sky (390 units wide).
  late final double skyUnit = (width / 390).clamp(.8, 1.5);

  double scaled(double fontSize, {double lines = 1, double height = 1.45}) =>
      textScaler.scale(fontSize) * lines * height;

  /// Rows never grow wider than a comfortable line.
  late final double side = math.max(
    math.max(padding.left, padding.right) + 28,
    (width - 560) / 2,
  );

  late final double headerTop = padding.top + 10;
  static const headerHeight = 46.0;
  double get headerBottom => headerTop + headerHeight;

  // ------------------------------------------------------------------ home

  late final double homeApex = (height * .367).clamp(headerBottom + 44, 420);
  late final double nameTop = homeApex + (short ? 22 : 38);
  late final double nameHeight = math.min(scaled(35, height: 1.5), 84);
  late final double statusTop = nameTop + nameHeight + 2;
  late final double statusHeight = scaled(14);
  late final double controlsTop = statusTop + statusHeight + (short ? 12 : 24);
  static const controlsHeight = 72.0;
  double get homePlayY => controlsTop + controlsHeight / 2;
  late final double sectionsTop = controlsTop + controlsHeight + 34;

  // ------------------------------------------------------------------ mini

  static const miniHeight = 64.0;
  late final double miniWidth = math.min(width - 32, 560);
  late final double miniLeft = (width - miniWidth) / 2;
  late final double miniTop =
      height - math.max(padding.bottom + 10, 22) - miniHeight;
  Offset get miniPlay => Offset(miniLeft + 32, miniTop + miniHeight / 2);

  /// Room a list leaves so its last row clears the mini player.
  double get listEnd => height - miniTop + 24;

  // --------------------------------------------------------------- journey

  late final double journeyApex = math.max(height * .168, headerBottom + 40);

  // --------------------------------------------------------------- driving

  late final double drivingPlay = short
      ? (height * .40).clamp(96, 170)
      : math.min(math.min(width * .52, height * .238), 260);
  double get drivingPlayY => short ? height * .60 : height * .5;

  // ----------------------------------------------------------- sleep timer

  late final double timerApex = short
      ? headerBottom + 14
      : (height * .355).clamp(headerBottom + 40, 400);

  // --------------------------------------------------------------- library

  late final double libraryNameTop = headerBottom + (short ? 4 : 34);
  late final double libraryNameHeight = short
      ? 64
      : math.min(scaled(44, lines: 2, height: 1.25), 150);
  late final double libraryApex =
      libraryNameTop +
      math.min(scaled(15), 40) +
      libraryNameHeight +
      (short ? 44 : 62);
  static const libraryPlay = 80.0;

  @override
  bool operator ==(Object other) =>
      other is RadioMetrics &&
      other.size == size &&
      other.padding == padding &&
      other.textScaler == textScaler;

  @override
  int get hashCode => Object.hash(size, padding, textScaler);
}
