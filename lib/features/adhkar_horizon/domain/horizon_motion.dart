import 'dart:math' as math;

/// Every size and duration of the adhkar pages. Design units: 390 wide.
abstract final class Horizon {
  // --- curves -------------------------------------------------------------
  static double clamp01(double x) => x < 0 ? 0 : (x > 1 ? 1 : x);
  static double lerp(double a, double b, double t) => a + (b - a) * t;

  /// Smooth at both ends, between [a] and [b].
  static double smooth(double a, double b, double t) {
    final x = clamp01((t - a) / (b - a));
    return x * x * x * (x * (6 * x - 15) + 10);
  }

  /// Fast start, soft landing.
  static double out(double a, double b, double t) =>
      1 - math.pow(1 - clamp01((t - a) / (b - a)), 3).toDouble();

  /// A calm spring without a bounce: everything that moves uses it.
  static double spring(double t, double seconds, [double stiffness = 7.2]) {
    if (t <= 0) return 0;
    if (t >= seconds) return 1;
    double f(double v) => 1 - math.exp(-stiffness * v) * (1 + stiffness * v);
    return f(t / seconds) / f(1);
  }

  /// 0 -> 1 -> 0, for a press.
  static double pulse(double t, double seconds) =>
      t <= 0 || t >= seconds ? 0 : math.sin(math.pi * t / seconds);

  // --- durations, in seconds ------------------------------------------------
  /// Another basic wird: the horizon stays, the light walks along it.
  static const walk = 1.75;

  /// A wird further down opens where it is.
  static const place = 1.25, placeMove = 1.18;

  /// Into the customise page and into Hisn al-Muslim, and back.
  static const editorIn = 1.25, editorOut = 1.15, duasIn = 1.3, duasOut = 1.15;

  /// A new list appears after choosing a section.
  static const list = 1.0;

  /// Rows accept a new tap once the motion looks settled.
  static const settled = .85;

  // --- the page ---------------------------------------------------------------
  static const top = 100.0, row = 68.0, open = 436.0, sky = 168.0;
  static const card = 92.0, gap = 12.0, afterBasics = 24.0, duasCard = 164.0;

  /// Top of the line at rest, and when it is only a header.
  static const apex = 268.0, apexSmall = 86.0;

  /// Scrolling this far turns the open wird into the header.
  static const collapse = 352.0;
  static const radius = 560.0, radiusSmall = 760.0;

  /// Size of a name in a row, relative to the open one (42).
  static const nameScale = 19 / 42;
}

/// Where everything is on the page, from its top.
class HorizonLayout {
  HorizonLayout({
    required List<String> basics,
    required List<String> customs,
    required this.open,
    required this.bottom,
    required double viewport,
  }) {
    var y = Horizon.top;
    for (final id in basics) {
      _y[id] = y;
      y += id == open ? Horizon.open : Horizon.row;
    }
    y += Horizon.afterBasics;
    for (final id in customs) {
      _y[id] = y;
      y += (id == open ? Horizon.open : Horizon.card) + Horizon.gap;
    }
    duas = y;
    // On any phone there is enough to scroll for the horizon to become a header.
    height = math.max(
      y + Horizon.duasCard + bottom,
      basics.first == open ? viewport + Horizon.collapse : 0,
    );
  }

  final String open;

  /// Free space under the last card: the navigation bar and some air.
  final double bottom;
  final _y = <String, double>{};
  late final double duas, height;

  double operator [](String id) => _y[id]!;

  double maxScroll(double viewport) => math.max(0, height - viewport);

  /// Scroll offset that shows [id] opened.
  double home(String id, double viewport, {required bool basic}) =>
      basic ? 0 : math.min(maxScroll(viewport), math.max(0, _y[id]! - 124));
}

/// How far an open wird has collapsed into the header, from the height of its
/// line on the screen.
class OpenLook {
  OpenLook(double line)
    : collapsed = Horizon.clamp01((Horizon.apex - line) / 356) {
    shift = line < Horizon.apex
        ? (349 - (Horizon.apex - line) * .62) - (line + 81)
        : 0;
    name = 1 - Horizon.smooth(.12, .55, collapsed);
    progress = 1 - Horizon.smooth(.12, .5, collapsed);
    actions = 1 - Horizon.smooth(.35, .75, collapsed);
    header = Horizon.smooth(.72, 1, collapsed);
  }

  final double collapsed;
  late final double shift, name, progress, actions, header;
}
