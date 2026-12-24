import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/tasbeeh/domain/bead_style.dart';
import 'package:tasbeh/features/tasbeeh/domain/misbaha_geometry.dart';
import 'package:tasbeh/features/tasbeeh/presentation/widgets/misbaha_motion.dart';

MisbahaFrame frame(MisbahaMotion motion, int count) {
  final t = motion.revealTime ?? 0;
  return motion.solve(
    count: count,
    zoom: RevealTimeline.zoom(t),
    hang: motion.hang,
    reveal: RevealTimeline.lowerHalf(t),
    arcCenterY: Misbaha.arcCenterY,
    fullCenterY: Misbaha.fullCenterY,
  );
}

void expectSamePose(MisbahaFrame a, MisbahaFrame b) {
  expect(b.imam?.opacity, a.imam?.opacity);
  expect(b.imam?.x, a.imam?.x);
  expect(b.imam?.y, a.imam?.y);
  expect(b.hang, a.hang);
  expect(
    b.beads.map((p) => (p.index, p.x, p.y, p.opacity)),
    a.beads.map((p) => (p.index, p.x, p.y, p.opacity)),
  );
}

void main() {
  for (final beads in [33, 99, 100]) {
    for (final goal in [20, 33, 50, 100]) {
      testWidgets('continuous reveal at $goal on $beads beads', (tester) async {
        final motion = MisbahaMotion(
          tester,
          BeadStyle.emerald,
          MisbahaMotion.position(goal - 1, beads),
          false,
        );
        addTearDown(motion.dispose);
        final before = frame(motion, beads);
        motion.complete(beads, goal);
        var current = frame(motion, beads);
        expectSamePose(before, current);
        await tester.pump();
        double maxFade = 0, maxMove = 0;
        for (var i = 0; i < 500; i++) {
          final previous = current.imam;
          await tester.pump(const Duration(milliseconds: 5));
          current = frame(motion, beads);
          final next = current.imam;
          maxFade = math.max(
            maxFade,
            ((next?.opacity ?? 0) - (previous?.opacity ?? 0)).abs(),
          );
          if (previous != null &&
              next != null &&
              previous.opacity > 0 &&
              next.opacity > 0) {
            maxMove = math.max(
              maxMove,
              math.max(
                (next.x - previous.x).abs(),
                (next.y - previous.y).abs(),
              ),
            );
          }
        }
        expect(maxFade, lessThan(.15));
        expect(maxMove, lessThan(10));
        expect(current.beads, hasLength(beads));
        expect(current.imam!.opacity, closeTo(1, .0001));
        expect(current.imam!.x, closeTo(Misbaha.centerX, .001));
        expect(
          current.imam!.y,
          closeTo(Misbaha.fullCenterY + Misbaha.fullRadius, .001),
        );
        await tester.pumpAndSettle();
      });
    }
  }

  testWidgets('a drag finishing a partial cycle preserves fractional travel', (
    tester,
  ) async {
    final motion = MisbahaMotion(tester, BeadStyle.emerald, 19, false);
    addTearDown(motion.dispose);
    motion.dragStart();
    motion.dragUpdate(-80);
    final before = frame(motion, 33);
    motion.dragEnd(() => motion.complete(33, 20));
    expect(motion.revealTime, 0);
    expectSamePose(before, frame(motion, 33));
    await tester.pumpAndSettle();
  });

  testWidgets('last tap during a terminal crossing keeps the actual frame', (
    tester,
  ) async {
    final motion = MisbahaMotion(tester, BeadStyle.emerald, 32, false);
    addTearDown(motion.dispose);
    motion.passTerminal(33);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 180));
    final before = frame(motion, 33);
    motion.normalize(33);
    motion.complete(33, 100);
    expectSamePose(before, frame(motion, 33));
    await tester.pumpAndSettle();
  });
}
