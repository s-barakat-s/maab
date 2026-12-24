import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/floating_misbaha/domain/floating_motion.dart';
import 'package:tasbeh/features/tasbeeh/domain/misbaha_geometry.dart';

void main() {
  test('nothing is drawn outside the window it asks for', () {
    const open = FloatingWindow.open,
        count = FloatingWindow.count,
        rest = FloatingWindow.rest;
    expect(
      FloatingMotion.openInset + FloatingMotion.disc <= open.width,
      isTrue,
    );
    expect(open.anchor - FloatingMotion.disc >= 0, isTrue);
    expect(
      open.anchor + FloatingMotion.buttonDrop + FloatingMotion.buttonSize / 2 <=
          open.height,
      isTrue,
    );
    expect(
      FloatingMotion.countInset + FloatingMotion.plate <= count.width,
      isTrue,
    );
    expect(rest.width >= FloatingMotion.restBead, isTrue);
  });

  test('the drawing tells its window from the real height', () {
    for (final mode in FloatingMode.values) {
      final w = FloatingWindow.of(mode);
      expect(FloatingWindow.fromHeight(w.height + 2) == w, isTrue);
    }
  });

  test('beads never overlap, for any goal up to 100', () {
    for (var beads = 2; beads <= 100; beads++) {
      final r = FloatingMotion.strandBead(beads);
      final step = Misbaha.pitch * r / FloatingMotion.strandRadius;
      final first = FloatingMotion.angle(1, 0, beads),
          last = FloatingMotion.angle(beads, 0, beads);
      expect(last - first, closeTo((beads - 1) * step, 1e-9));
      expect(last - first <= 2 * 3.14159265 - step, isTrue);
    }
  });

  test(
    'one tap moves one bead across the gap and leaves the rest touching',
    () {
      final before = FloatingMotion.angle(8, 7, 33),
          after = FloatingMotion.angle(8, 8, 33);
      expect(before > 0 && after < 0, isTrue);
      expect(after, closeTo(-before, 1e-9));
    },
  );

  test('a goal above 100 is shown in rounds of 33', () {
    expect(FloatingMotion.beadsFor(33), 33);
    expect(FloatingMotion.beadsFor(100), 100);
    expect(FloatingMotion.beadsFor(500), 33);
    expect(FloatingMotion.beadsFor(0), 33);
  });
}
