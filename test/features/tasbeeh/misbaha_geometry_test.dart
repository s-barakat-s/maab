import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/tasbeeh/domain/misbaha_geometry.dart';

void main() {
  test('counting: counted beads left of the gap, remaining on the right', () {
    final f = Misbaha.solve(count: 33, progress: 12);
    final left = f.beads.firstWhere((b) => b.index == 12);
    final right = f.beads.firstWhere((b) => b.index == 13);
    expect(left.x, closeTo(127, 1.5));
    expect(right.x, closeTo(263, 1.5));
    expect(left.y, closeTo(right.y, .01));
  });

  test('neighbouring beads touch without overlapping', () {
    final f = Misbaha.solve(count: 33, progress: 12);
    final a = f.beads.firstWhere((b) => b.index == 13);
    final b = f.beads.firstWhere((b) => b.index == 14);
    final d = math.sqrt(math.pow(a.x - b.x, 2) + math.pow(a.y - b.y, 2));
    expect(d / f.beadRadius, closeTo(2.013, .02));
  });

  for (final count in [33, 99, 100]) {
    test('$count beads close a full circle with the imam at the bottom', () {
      final f = Misbaha.solve(
          count: count, progress: count.toDouble(), zoom: 1, reveal: 1);
      expect(f.beads.length, count);
      expect(f.imam!.x, closeTo(Misbaha.centerX, .1));
      expect(f.imam!.y, closeTo(Misbaha.fullCenterY + Misbaha.fullRadius, .1));
      for (final b in f.beads) {
        final r = math.sqrt(math.pow(b.x - Misbaha.centerX, 2) +
            math.pow(b.y - Misbaha.fullCenterY, 2));
        expect(r, closeTo(Misbaha.fullRadius, .001));
        expect(b.opacity, closeTo(1, .001));
      }
    });
  }

  test('the tassel stays clear of the number on the last bead', () {
    for (var t = 0.0; t < .85; t += 1 / 60) {
      final f = Misbaha.solve(
        count: 33,
        progress: 32 + Misbaha.easeOut(0, RevealTimeline.lastBeadTravel, t),
        zoom: RevealTimeline.zoom(t),
        reveal: RevealTimeline.lowerHalf(t),
      );
      final imam = f.imam;
      if (imam != null) expect(imam.x - f.imamUnit > 268, isTrue);
    }
  });
}
