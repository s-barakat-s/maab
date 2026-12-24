import 'dart:math' as math;

import '../../tasbeeh/domain/misbaha_geometry.dart';

double _io(double a, double b, double t) => Misbaha.easeInOut(a, b, t);
double _out(double a, double b, double t) => Misbaha.easeOut(a, b, t);

/// A bead ready to be painted.
class BeadSprite {
  const BeadSprite(
    this.x,
    this.y,
    this.r, {
    this.opacity = 1,
    this.shadow = 1,
    this.glow = 0,
  });

  final double x, y, r, opacity, shadow, glow;
}

/// A soft spot of light with no bead (travelling along the string).
class LightSprite {
  const LightSprite(this.x, this.y, this.r, this.opacity);

  final double x, y, r, opacity;
}

/// Maths of the reading strand. Same 390 pt design space as the misbaha.
abstract final class Strand {
  static const double centerX = 195;
  static const double radius = 330;

  /// Top of the string: with beads, and lower when a dhikr is read once so
  /// that long texts get the room.
  static const double apexBeads = 562;
  static const double apexOnce = 676;

  /// Up to seven beads are all visible; more than that runs off both edges.
  static bool flows(int n) => n > 7;

  static double beadRadius(int n) =>
      flows(n) ? 25 : math.min(37, 346 / (Misbaha.pitch * n + 2.2));

  static double gap(int n) => flows(n) ? Misbaha.gap : 2.2;

  /// How far a finger pulls one bead.
  static double dragLength(int n) =>
      (gap(n) + (flows(n) ? Misbaha.pitch : 0)) * beadRadius(n);

  static ({double x, double y}) at(double s, double apex) {
    final a = -math.pi / 2 + s / radius;
    return (
      x: centerX + radius * math.cos(a),
      y: apex + radius + radius * math.sin(a),
    );
  }

  /// Arc position of bead [i] (1-based) after [p] repetitions.
  static double position(int i, int n, double p) {
    final r = beadRadius(n);
    final t = Misbaha.clamp01(i - p);
    final side = Misbaha.lerp(-gap(n) / 2, gap(n) / 2, t * t * (3 - 2 * t));
    final base = flows(n) ? i - p - .5 : i - (n + 1) / 2;
    return (base * Misbaha.pitch + side) * r;
  }

  // --- the wird strand along the top ----------------------------------------
  static const double topY = 120;
  static const double slotRadius = 4.4;

  /// First dhikr on the right, as Arabic reads.
  static double slotX(int slot, int slots) {
    final step = slots < 2 ? 0.0 : math.min(26, 334 / (slots - 1));
    return centerX + step * (slots - 1) / 2 - step * slot;
  }
}

/// Seconds after the last repetition of a dhikr.
///
/// [joins] true: its beads melt into one that flies up to the wird strand.
/// False, between the steps of a compound dhikr: they just run on along the
/// string and the next step follows them.
class ExitTimeline {
  const ExitTimeline({required this.joins, required this.light});

  final bool joins;

  /// Read once: there are no beads, only the string and a light.
  final bool light;

  /// When the next dhikr takes over.
  double get swap => joins ? (light ? .78 : 1.05) : (light ? .45 : .72);

  /// When the bead reaches the wird strand.
  double get landing => light ? 1.50 : 1.78;

  /// The next words wait until the rising bead has passed.
  double get textDelay => joins ? (light ? .34 : .42) : .08;

  double get total => swap + 1.3;

  /// Sprites of the dhikr that is leaving.
  void build(
    double t, {
    required int n,
    required double apex,
    required double targetX,
    required List<BeadSprite> beads,
    required List<LightSprite> lights,
  }) {
    if (light) {
      _light(t, apex, targetX, beads, lights);
    } else if (joins) {
      _join(t, n, apex, targetX, beads, lights);
    } else {
      _flow(t, n, apex, beads);
    }
  }

  void _join(
    double t,
    int n,
    double apex,
    double targetX,
    List<BeadSprite> beads,
    List<LightSprite> lights,
  ) {
    final r = Strand.beadRadius(n);
    final g = _io(.34, .92, t);
    if (g < 1) {
      final p = n - 1 + _out(0, .42, t);
      for (var i = math.max(1, n - 11); i <= n; i++) {
        final q = Strand.at(Misbaha.lerp(Strand.position(i, n, p), 0, g), apex);
        beads.add(
          BeadSprite(
            q.x,
            q.y,
            r,
            shadow: 1 - g * (1 - 1 / math.min(n, 12)),
            glow: .5 * g * g * math.min(1, 3 / math.min(n, 12)),
          ),
        );
      }
      return;
    }
    _fly(t, .92, 1.78, r, apex, targetX, beads, lights);
  }

  void _light(
    double t,
    double apex,
    double targetX,
    List<BeadSprite> beads,
    List<LightSprite> lights,
  ) {
    if (joins) {
      final g = _io(0, .55, t);
      if (g < 1) {
        for (final side in const [-1.0, 1.0]) {
          for (var k = 0; k < 9; k++) {
            final q = Strand.at(
              side * 225 * (1 - _io(0, .55, t - k * .012)),
              apex,
            );
            lights.add(
              LightSprite(
                q.x,
                q.y,
                16 - k * 1.1,
                .55 * (1 - k / 9) * _out(0, .15, t),
              ),
            );
          }
        }
      }
      if (t > .45) {
        final r = 17 * _out(.45, .70, t);
        if (t < .70) {
          final q = Strand.at(0, apex);
          beads.add(BeadSprite(q.x, q.y, r, glow: .9 * (1 - _out(.45, .8, t))));
        } else {
          _fly(t, .70, 1.50, 17, apex, targetX, beads, lights);
        }
      }
      return;
    }
    // One light runs along the string, right to left, as reading does.
    final g = _io(0, .62, t);
    if (g >= 1) return;
    for (var k = 0; k < 14; k++) {
      final q = Strand.at(235 - 470 * _io(0, .62, t - k * .011), apex);
      lights.add(
        LightSprite(q.x, q.y, 20.0 - k, .6 * (1 - k / 14) * _out(0, .12, t)),
      );
    }
  }

  void _fly(
    double t,
    double a,
    double b,
    double r,
    double apex,
    double targetX,
    List<BeadSprite> beads,
    List<LightSprite> lights,
  ) {
    if (t >= b) return;
    ({double x, double y}) path(double f) {
      const x0 = Strand.centerX;
      final cx = x0 + (targetX - x0) * .15, cy = Strand.topY + 120;
      final u = 1 - f;
      return (
        x: u * u * x0 + 2 * u * f * cx + f * f * targetX,
        y: u * u * apex + 2 * u * f * cy + f * f * Strand.topY,
      );
    }

    final f = _io(a, b, t);
    for (var k = 1; k < 10; k++) {
      final g = _io(a, b, t - k * .014);
      final q = path(g);
      final size = Misbaha.logLerp(r, Strand.slotRadius, g);
      lights.add(
        LightSprite(q.x, q.y, size * (1.5 - k * .09), .16 * (1 - k / 10)),
      );
    }
    final q = path(f);
    beads.add(
      BeadSprite(
        q.x,
        q.y,
        Misbaha.logLerp(r, Strand.slotRadius, f),
        shadow: 1 - _out(a, a + .2, t),
        glow: .9 * (1 - f) + .25,
      ),
    );
  }

  void _flow(double t, int n, double apex, List<BeadSprite> beads) {
    final p = n - 1 + _out(0, .42, t);
    final away = _io(.50, 1.20, t);
    if (away >= 1) return;
    final r = Strand.beadRadius(n);
    for (var i = math.max(1, n - 22); i <= n; i++) {
      final s = Strand.position(i, n, p) - 640 * away;
      if (s < -300) continue;
      final q = Strand.at(s, apex);
      beads.add(BeadSprite(q.x, q.y, r, glow: _wave(t, .30, .72, s)));
    }
  }

  /// Light passing over the beads from right to left.
  static double _wave(double t, double a, double b, double s) {
    if (t <= a || t >= b) return 0;
    final head = 260 - 520 * (t - a) / (b - a);
    final d = (s - head) / 46;
    return .9 * math.exp(-d * d);
  }
}

/// The last moment of a wird: its strand bends into a full misbaha.
/// Seconds after the last dhikr landed.
abstract final class WirdEnding {
  static const double total = 5.0;
  static const double circleRadius = 150;
  static const double circleTop = 188;

  static double uiOpacity(double t) => 1 - _io(0, .45, t);
  static double bend(double t) => _io(.15, 2.25, t);
  static double imam(double t) => _out(1.95, 2.45, t);
  static double? sweep(double t) =>
      t > 2.35 && t < 3.9 ? _io(2.35, 3.9, t) * 3.4 : null;
  static double sweepStrength(double t) => 1 - _io(3.4, 3.9, t);
  static double message(double t) => _out(2.35, 3.2, t);
  static double buttons(double t) => _out(3.0, 3.8, t);
  static double hang(double t) {
    final s = t - 1.95;
    return s <= 0 ? 0 : .20 * math.sin(s * 5.2) * math.exp(-s * 1.4);
  }

  static double beadRadius(int slots) =>
      math.min(18, 2 * math.pi * circleRadius / (slots * Misbaha.pitch + 2.4));

  /// Point at [u] in -0.5 (left) … 0.5 (right) on the bending strand.
  static ({double x, double y, double tangent}) point(
    double u,
    double bend,
    double flat,
  ) {
    final turn = 2 * math.pi * bend;
    final length = Misbaha.logLerp(flat, 2 * math.pi * circleRadius, bend);
    final y0 = Misbaha.lerp(Strand.topY, circleTop, bend);
    if (turn < 1e-3) return (x: Strand.centerX + u * length, y: y0, tangent: 0);
    final k = length / turn;
    return (
      x: Strand.centerX + math.sin(turn * u) * k,
      y: y0 + (1 - math.cos(turn * u)) * k,
      tangent: turn * u,
    );
  }

  /// Where bead [slot] sits along the strand.
  static double u(int slot, int slots, double bend, double flat) {
    final line = (Strand.slotX(slot, slots) - Strand.centerX) / flat;
    final imamShare = 2.0 * beadRadius(slots) / (2 * math.pi * circleRadius);
    final round = (.5 - (slot + .5) / slots) * (1 - imamShare);
    return Misbaha.lerp(line, round, bend);
  }
}
