import 'dart:math' as math;

import 'package:flutter/widgets.dart';

/// Turns the heights of the design (a 390 x 844 screen) into this screen's.
///
/// Every page is a set of fixed places, so that a word can travel from its
/// place on one page to its place on the next. Distances stretch with the
/// screen; text keeps its size, except the large display words.
class AdhanLayout {
  AdhanLayout({
    required this.size,
    required this.safe,
    required double navHeight,
  }) : navTop = size.height - navHeight {
    _page = (size.height - safe.top - safe.bottom) / 763;
    _number = (navTop - safe.top) / 701;
    unit = size.width / 390;
    display = math
        .min(math.min(unit, 1.45), math.min(_page, _number) * 1.05)
        .clamp(.62, 1.45);
    if ((display - 1).abs() < .06) display = 1;
  }

  /// Shorter screens (landscape) scroll instead of squeezing.
  static const minHeight = 600.0;

  /// How much larger the reader's text may be: a row of the alerts list has to
  /// hold its two lines on this screen.
  double get textLimit => ((listRow - 28) / 43).clamp(1.0, 1.25);

  final Size size;
  final EdgeInsets safe;

  /// Where the app's navigation bar starts.
  final double navTop;
  late final double _page, _number;

  /// The sky's scale, and the scale of the large words.
  late final double unit;
  late double display;

  double get width => size.width;
  double get height => size.height;

  /// Heights on the pages without the navigation bar.
  double page(double design) => safe.top + (design - 47) * _page;

  /// Heights on the number page, which ends at the navigation bar.
  double number(double design) => safe.top + (design - 47) * _number;

  double span(double design) => design * _page;

  /// Margin of a column of rows, which stays readable on wide screens.
  double margin(double design) => math.max(design, (width - 520) / 2 + design);

  double get rowWidth => math.min(width, 560);
  double get rowItem => (rowWidth - 28) / 5;

  /// Middle of prayer [index] in the row; fajr is on the right.
  double rowX(double index) =>
      (width + rowWidth) / 2 - 14 - rowItem * (index + .5);

  double rowIndex(double x) => ((width + rowWidth) / 2 - 14 - x) / rowItem - .5;

  /// The alerts list.
  double listTop(int index) => page(124 + 98.0 * index);
  double get listRow => span(98);
}
