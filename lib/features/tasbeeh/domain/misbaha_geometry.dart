import 'dart:math' as math;

/// Pure maths for the misbaha. No Flutter imports, so it can be unit-tested.
///
/// Everything lives in a 390 pt wide design space. There is ONE physical
/// strand; the counting screen shows its top arc up close, and the completion
/// animation is simply the camera pulling back until the whole circle is seen.
///
/// Distances along the strand are measured in "bead radii" (r).
/// `s` is the arc length from the top of the circle: + is right, - is left.
abstract final class Misbaha {
  /// Centre-to-centre distance of two touching beads.
  static const double pitch = 2.015;

  /// Room taken on the strand by the imam (the long bead with the tassel).
  static const double imamWidth = 1.75;

  /// Open string between counted (left) and remaining (right) beads.
  static const double gap = 3.5;

  static const double centerX = 195;

  /// Counting view.
  static const double arcCenterY = 634;
  static const double arcRadius = 285;
  static const double arcBeadRadius = 24.96;

  /// Completed view (whole misbaha visible).
  static const double fullCenterY = 338;
  static const double fullRadius = 158;

  /// The imam never gets smaller than this, even with 99 or 100 tiny beads.
  static const double minImamUnit = 9.5;

  static double clamp01(double v) => v < 0 ? 0 : (v > 1 ? 1 : v);
  static double lerp(double a, double b, double t) => a + (b - a) * t;
  static double logLerp(double a, double b, double t) =>
      math.exp(lerp(math.log(a), math.log(b), t));

  /// Quintic ease in-out between times [a] and [b].
  static double easeInOut(double a, double b, double t) {
    final x = clamp01((t - a) / (b - a));
    return x * x * x * (x * (6 * x - 15) + 10);
  }

  /// Cubic ease-out between times [a] and [b].
  static double easeOut(double a, double b, double t) {
    final x = clamp01((t - a) / (b - a));
    final y = 1 - x;
    return 1 - y * y * y;
  }

  /// Bead radius and imam unit that make [count] beads close a circle of [radius].
  static ({double bead, double imam}) fitCircle(int count, double radius) {
    final length = 2 * math.pi * radius;
    final even = length / (count * pitch + imamWidth + gap);
    if (even >= minImamUnit) return (bead: even, imam: even);
    return (
      bead: (length - imamWidth * minImamUnit) / (count * pitch + gap),
      imam: minImamUnit,
    );
  }

  /// Solves one frame.
  ///
  /// * [count]    beads on the strand (33, 99, 100 …)
  /// * [progress] counted beads, fractional while a bead is travelling
  /// * [revealPosition] physical endpoint of the last tap for a partial cycle
  /// * [zoom]     0 = arc close-up, 1 = whole misbaha
  /// * [hang]     tassel swing in radians, 0 = straight down
  /// * [reveal]   0..1, how far the lower half may fade in (see timeline)
  static MisbahaFrame solve({
    required int count,
    required double progress,
    double? revealPosition,
    double zoom = 0,
    double hang = 0,
    double reveal = 0,
    double arcCenterY = Misbaha.arcCenterY,
    double fullCenterY = Misbaha.fullCenterY,
  }) {
    final end = fitCircle(count, fullRadius);
    final radius = logLerp(arcRadius, fullRadius, zoom);
    final r = logLerp(arcBeadRadius, end.bead, zoom);
    final u = logLerp(arcBeadRadius, end.imam, zoom);
    final cy = lerp(arcCenterY, fullCenterY, zoom);

    // While zooming, the gap closes and is shared out between the beads.
    final share = zoom * gap / (count + 1);
    final step = (pitch + share) * r;
    final halfGap = gap * (1 - zoom) * r / 2;
    final imamHalf = imamWidth * u / 2 + share * r / 2;
    final total = count * step + 2 * imamHalf + 2 * halfGap;

    // For the first and the last bead the rest of the strand stays put and only
    // that bead slides over, so the tassel never comes close to the number.
    final hold =
        (clamp01(progress - (count - 1)) - clamp01(1 - progress)) *
        pitch *
        arcBeadRadius /
        arcRadius;
    final endShare = gap / (count + 1);
    final rest =
        math.pi - (imamWidth * end.imam / 2 + endShare * end.bead / 2) / fullRadius;
    // On the closed circle each bead spans 2 * rest / count radians.
    // Rotate to the same bottom anchor from the actual final bead.
    final partial = revealPosition != null && revealPosition != count;
    final endTurn = partial ? rest * (2 * revealPosition / count - 1) : rest;
    final turn = hold + (endTurn - hold) * zoom;

    double wrap(double s) {
      while (s > total / 2) {
        s -= total;
      }
      while (s <= -total / 2) {
        s += total;
      }
      return s;
    }

    // With 99/100 beads the close-up circle is shorter than the strand: whatever
    // does not fit is hidden behind the far side and appears as the camera leaves.
    final limit = math.pi * radius;
    final overflows = total > 2 * limit * 1.001;
    double fit(double s) => overflows ? clamp01((limit - s.abs()) / (pitch * r)) : 1;

    final fadeLine = arcCenterY + 66 + 300 * reveal;
    double below(double y) => clamp01((fadeLine + 60 - y) / 60);

    BeadPose place(double s, int index, {double? visibility}) {
      final angle = -math.pi / 2 + s / radius + turn;
      final y = cy + radius * math.sin(angle);
      return BeadPose(
        index: index,
        x: centerX + radius * math.cos(angle),
        y: y,
        angle: angle,
        opacity: (visibility ?? fit(s)) * below(y),
      );
    }

    final beads = <BeadPose>[];
    for (var i = 1; i <= count; i++) {
      final k = i - progress; // > 0 still to count, <= 0 counted
      final t = clamp01(k);
      final side = lerp(-halfGap, halfGap, t * t * (3 - 2 * t));
      final s = wrap(side + (k - .5) * step);
      if (s.abs() > limit) continue;
      final pose = place(s, i);
      if (pose.opacity > 0) beads.add(pose);
    }

    // Keep the midpoint on the same side of wrap despite rounding.
    final imamS = partial && progress == count / 2
        ? total / 2
        : wrap(halfGap + (count - progress) * step + imamHalf);
    // At half a long strand the imam is exactly on the back seam. It
    // would otherwise stay clipped until the circle fits, then pop in.
    // Use the same one-pitch visibility ramp as the beads as the seam closes.
    final seamFit = partial
        ? clamp01(1 - (total - 2 * limit) / (pitch * r))
        : 0.0;
    final imamFit = seamFit > 0
        ? math.max(seamFit, clamp01((limit - imamS.abs()) / (pitch * r)))
        : fit(imamS);
    return MisbahaFrame(
      centerY: cy,
      radius: radius,
      beadRadius: r,
      imamUnit: u,
      beads: beads,
      imam: imamS.abs() > limit && seamFit == 0
          ? null
          : place(imamS, 0, visibility: imamFit),
      hang: hang,
      stringBottom: fadeLine + 60,
    );
  }
}

class BeadPose {
  const BeadPose({
    required this.index,
    required this.x,
    required this.y,
    required this.angle,
    required this.opacity,
  });

  /// 1-based bead number; 0 for the imam.
  final int index;
  final double x;
  final double y;
  final double angle;
  final double opacity;
}

class MisbahaFrame {
  const MisbahaFrame({
    required this.centerY,
    required this.radius,
    required this.beadRadius,
    required this.imamUnit,
    required this.beads,
    required this.imam,
    required this.hang,
    required this.stringBottom,
  });

  final double centerY;
  final double radius;
  final double beadRadius;
  final double imamUnit;
  final List<BeadPose> beads;

  /// Point on the string where the imam hangs, or null when out of view.
  final BeadPose? imam;
  final double hang;

  /// The string is not drawn below this line while counting.
  final double stringBottom;
}

/// Completion timeline. Every value is in seconds after the LAST tap.
abstract final class RevealTimeline {
  static const double lastBeadTravel = .75;
  static const double beadTravel = .46;
  static const double total = 4.8;

  static double uiOpacity(double t) => 1 - Misbaha.easeInOut(.05, .60, t);
  static double numberOpacity(double t) => 1 - Misbaha.easeInOut(.85, 1.30, t);
  static double zoom(double t) => Misbaha.easeInOut(.10, 2.50, t);
  static double lowerHalf(double t) => Misbaha.easeInOut(.25, .75, t);

  /// Light travelling up both sides of the circle, from the imam to the top.
  static double? sweep(double t) =>
      t > 2.35 && t < 3.90 ? Misbaha.easeInOut(2.35, 3.90, t) * 3.4 : null;
  static double sweepStrength(double t) => 1 - Misbaha.easeInOut(3.40, 3.90, t);

  static double message(double t) => Misbaha.easeOut(2.40, 3.30, t);
  static double buttons(double t) => Misbaha.easeOut(3.05, 3.85, t);

  /// Tassel lags behind the turn, then settles like a pendulum.
  static double hang(double t) {
    const dt = 1 / 60;
    final speed = (zoom(t) - zoom(t - dt)) / dt;
    var a = -speed * .42 * Misbaha.clamp01(t - .10);
    if (t > 1.95) {
      final s = t - 1.95;
      a += .13 * math.sin(s * 5.2) * math.exp(-s * 1.5) * math.min(1, s * 3);
    }
    return a;
  }

  /// Small swing after every single tap. [t] is seconds since that tap.
  static double tapSwing(double t) =>
      t <= 0 || t > 2 ? 0 : .09 * math.sin(t * 9) * math.exp(-t * 3.2);
}
