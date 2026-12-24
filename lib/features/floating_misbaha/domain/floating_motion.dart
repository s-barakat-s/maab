import 'dart:math' as math;

import '../../tasbeeh/domain/misbaha_geometry.dart';

/// rest: half a bead on the edge. count: one bead, every tap counts.
/// open: the whole small misbaha with its buttons.
enum FloatingMode { rest, count, open }

enum FloatingSide { left, right }

/// Size the system window needs in a mode, in logical pixels.
///
/// [anchor] is the height inside the window of the point that must stay still
/// on the screen while the window changes size.
class FloatingWindow {
  const FloatingWindow(this.width, this.height, this.anchor);

  final double width, height, anchor;

  FloatingWindow operator *(double k) =>
      FloatingWindow(width * k, height * k, anchor * k);

  static const rest = FloatingWindow(40, 84, 42);
  static const count = FloatingWindow(112, 112, 56);
  static const open = FloatingWindow(240, 294, 116);

  static FloatingWindow of(FloatingMode mode) => switch (mode) {
    FloatingMode.rest => rest,
    FloatingMode.count => count,
    FloatingMode.open => open,
  };

  /// The window as it is right now, told from its height. The system may apply
  /// a new size a frame late, so the drawing never assumes it.
  static FloatingWindow fromHeight(double height) {
    var best = rest;
    for (final w in const [rest, count, open]) {
      if ((w.height - height).abs() < (best.height - height).abs()) best = w;
    }
    return best;
  }
}

/// Every size and duration of the floating misbaha. Pure Dart.
abstract final class FloatingMotion {
  // Distance of the bead's centre from the screen edge, per mode.
  static const double restInset = 0, countInset = 56, openInset = 120;

  static const double restBead = 28, bead = 33;
  static const double ringRadius = 38.5, ringWidth = 5, plate = 43;

  static const double disc = 104, strandRadius = 84;
  static const double maxStrandBead = 9;

  /// Open string at the top of the small misbaha, in bead radii.
  static const double gap = 4.6;

  static const double buttonSize = 42, buttonStep = 50, buttonDrop = 141;

  /// Middle of the dhikr line, below the centre of the disc.
  static const double phraseDrop = 37;

  // Seconds.
  static const double wake = .46, sleep = .50, open = .62, close = .46;
  static const double slide = .36, cross = .42, press = .16;
  static const double phrase = .36, light = 1.30, rewind = .60;

  /// Distance between two beads passing behind the round window, in radii.
  static const double porthole = 2.36;

  static double strandBead(int beads) => math.min(
    maxStrandBead,
    2 * math.pi * strandRadius / (beads * Misbaha.pitch + gap),
  );

  /// True when the beads close the circle, so a full round looks like a new one.
  static bool closes(int beads) => strandBead(beads) < maxStrandBead;

  /// Beads drawn for a goal: the goal itself up to 100, else rounds of 33.
  static int beadsFor(int target) => target >= 1 && target <= 100 ? target : 33;

  /// Angle of bead [index] (1-based) from the top, clockwise positive.
  static double angle(int index, double progress, int beads) {
    final r = strandBead(beads);
    final k = index - progress;
    final t = Misbaha.clamp01(k);
    final side = Misbaha.lerp(-gap / 2, gap / 2, t * t * (3 - 2 * t));
    return (side + (k - .5) * Misbaha.pitch) * r / strandRadius;
  }
}
