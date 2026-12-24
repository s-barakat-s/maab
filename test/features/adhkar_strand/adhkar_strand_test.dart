import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/adhkar_strand/data/mushaf_passages.dart';
import 'package:tasbeh/features/adhkar_strand/data/wird_from_json.dart';
import 'package:tasbeh/features/adhkar_strand/domain/mushaf_passage.dart';
import 'package:tasbeh/features/adhkar_strand/domain/strand_motion.dart';

Map<String, dynamic> _part(String id, int? count, {String? surah}) => {
  'id': id,
  'text': 'نص',
  'repeatCount': count,
  'quran': {
    'isQuran': surah != null,
    'surah': surah,
    'ayahFrom': null,
    'ayahTo': null,
  },
};

void main() {
  test('compound adhkar share one bead, and repeat as a whole', () {
    final wird = wirdFromJson('النوم', [
      {..._part('b', 3), 'order': 2, 'steps': <dynamic>[]},
      {
        ..._part('a', 3),
        'order': 1,
        'steps': [_part('a1', 1, surah: 'الإخلاص'), _part('a2', 1)],
      },
    ]);
    expect(wird.slots, 2);
    expect(wird.steps.map((s) => s.id).join(','), 'a1,a2,a1,a2,a1,a2,b');
    expect(wird.steps[2].round, 2);
    expect(wird.steps[0].passage != null, true);
    expect(wird.endsSlot(4), false);
    expect(wird.endsSlot(5), true);
  });

  test('up to seven beads are all on screen, from start to end', () {
    for (var n = 2; n <= 7; n++) {
      for (var p = 0; p <= n; p++) {
        for (var i = 1; i <= n; i++) {
          final x = Strand.at(
            Strand.position(i, n, p.toDouble()),
            Strand.apexBeads,
          ).x;
          final r = Strand.beadRadius(n);
          expect(x - r > 0 && x + r < 390, true);
        }
      }
    }
  });

  test('the rising bead lands exactly on its place in the wird strand', () {
    const exit = ExitTimeline(joins: true, light: false);
    final beads = <BeadSprite>[];
    final x = Strand.slotX(4, 27);
    exit.build(
      exit.landing - .001,
      n: 3,
      apex: Strand.apexBeads,
      targetX: x,
      beads: beads,
      lights: [],
    );
    expect(beads.length, 1);
    expect(beads.first.x, closeTo(x, .5));
    expect(beads.first.y, closeTo(Strand.topY, .5));
    expect(beads.first.r, closeTo(Strand.slotRadius, .1));
  });

  test('the wird strand closes into a full circle', () {
    final a = WirdEnding.point(-.5, 1, 350), b = WirdEnding.point(.5, 1, 350);
    expect(a.x, closeTo(b.x, .01));
    expect(
      a.y,
      closeTo(WirdEnding.circleTop + 2 * WirdEnding.circleRadius, .01),
    );
  });

  test('every ayah closes with its mark in the printed mushaf', () {
    for (final p in mushafPassages.values) {
      final marks = MushafPassage.mark.allMatches(p.rows.join()).length;
      expect(marks, p.ayat.length);
    }
  });
}
