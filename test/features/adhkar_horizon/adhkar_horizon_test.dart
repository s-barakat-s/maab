import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/adhkar_horizon/data/custom_wird_reader.dart';
import 'package:tasbeh/features/adhkar_horizon/data/example_data.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/adhkar_page_data.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/arabic_text.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_light.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_motion.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_scene.dart';

const _basics = ['morning', 'evening', 'afterPrayer', 'sleep'];

HorizonStage _stage({
  required bool dark,
  List<String> customs = const ['+'],
  double height = 844,
}) {
  final l = HorizonLights.of(dark: dark);
  return HorizonStage(
    basics: _basics,
    customs: customs,
    lights: {
      'morning': l.morning,
      'evening': l.evening,
      'afterPrayer': l.afterPrayer,
      'sleep': l.sleep,
      for (final c in customs) c: l.custom,
    },
    width: 390,
    height: height,
    bottom: 164,
    dark: dark,
  );
}

/// Everything that is visible, as numbers.
Map<String, double> _numbers(HorizonScene s) => {
  for (final e in s.items.entries) ...{
    // Position only counts while something of it can be seen.
    if (e.value.name > .02)
      '${e.key}.y': e.value.y + e.value.shift * e.value.open,
    '${e.key}.name': e.value.name * 60,
    '${e.key}.planet': e.value.planet * 60,
    '${e.key}.count': e.value.count * 60,
    if (!_basics.contains(e.key)) '${e.key}.card': e.value.card * 60,
  },
  // One wird hands its buttons to the next in the same place.
  'actions': s.items.values.fold(0.0, (n, i) => n + i.actions) * 60,
  'duas': s.duasY,
  'header': s.headerOpacity * 60,
};

void main() {
  group('motion', () {
    test('curves start at 0 and end at 1', () {
      expect(Horizon.spring(0, 1), 0);
      expect(Horizon.spring(1, 1), 1);
      expect(Horizon.smooth(0, 1, .5), closeTo(.5, 1e-9));
      expect(Horizon.out(0, 1, 2), 1);
    });

    for (final dark in [true, false]) {
      test('no transition jumps (${dark ? 'dark' : 'light'})', () {
        final stage = _stage(dark: dark);
        final first = PageState(basics: _basics, open: 'morning');
        var worst = 0.0;
        void play(PageState p, PageState n) {
          final walk = stage.isBasic(p.open) && stage.isBasic(n.open);
          final seconds = walk ? Horizon.walk : Horizon.place;
          var was = _numbers(stage.rest(p));
          for (var i = 1; i <= (seconds * 120).ceil() + 1; i++) {
            final x = i / 120;
            final scene = x >= seconds
                ? stage.rest(n)
                : walk
                ? stage.walk(p, n, x)
                : stage.place(p, n, x);
            final now = _numbers(scene);
            for (final k in now.keys) {
              final before = was[k];
              if (before == null) continue;
              final d = (now[k]! - before).abs();
              // A row that moves behind the others does so while invisible.
              if (k.endsWith('.y') &&
                  ((was['${k.split('.').first}.name'] ?? 0) < 4)) {
                continue;
              }
              if (d > worst) worst = d;
              expect(
                d,
                lessThan(17),
                reason: '$k at $x from ${p.open} to ${n.open}',
              );
            }
            was = now;
          }
        }

        for (final to in ['evening', 'sleep', '+']) {
          play(first, stage.opened(to));
          play(first.scrolled(180), stage.opened(to));
          play(first.scrolled(350), stage.opened(to));
        }
        for (final to in _basics) {
          play(stage.opened('+'), stage.opened(to));
        }
      });
    }

    test('any phone can scroll the horizon into a header', () {
      for (final h in [800.0, 844.0, 932.0, 1000.0]) {
        final stage = _stage(dark: true, height: h);
        final p = stage.opened('morning');
        final max = stage.layout(p).maxScroll(h);
        expect(
          stage.rest(p.scrolled(max)).headerOpacity,
          greaterThan(.95),
          reason: '$h',
        );
      }
    });

    test('a chosen custom wird opens near the top', () {
      final stage = _stage(dark: true, customs: ['a', 'b', '+']);
      final p = stage.opened('b');
      expect(stage.layout(p)['b'] - p.scroll, closeTo(124, 1));
      expect(p.basics, _basics);
    });
  });

  group('words', () {
    test('search ignores diacritics, hamza and ة', () {
      final t = ArabicText.plain('اللَّهُمَّ إِنِّي أَسْأَلُكَ رَحْمَةً');
      expect(ArabicText.matches(t, ArabicText.plain('اسالك رحمه')), isTrue);
      expect(ArabicText.matches(t, ArabicText.plain('سفر')), isFalse);
    });

    test('finds the letters to colour', () {
      expect('دعاء السفر'.substring(6 + 1, 10), 'سفر');
      expect(ArabicText.find('دعاء السفر', 'سفر'), (7, 10));
      expect(ArabicText.find('الهمّ', 'هم'), (2, 5));
      expect(ArabicText.find('دعاء', 'سفر'), isNull);
    });

    test('counts read naturally', () {
      expect([1, 2, 3, 10, 11, 27, 100].map(ArabicText.adhkar), [
        'ذكر واحد',
        'ذكران',
        '3 أذكار',
        '10 أذكار',
        '11 ذكرًا',
        '27 ذكرًا',
        '100 ذكر', //
      ]);
      expect([1, 2, 7, 33, 100].map(ArabicText.times), [
        'مرة واحدة', 'مرتان', '7 مرات', '33 مرة', '100 مرة', //
      ]);
      expect(ArabicText.number('٣٣'), 33);
    });
  });

  test('a custom wird is read like the others', () {
    final w = wirdFromCustom(
      const CustomWird(
        name: 'وردي',
        adhkar: [
          CustomDhikr(text: 'سُبْحَانَ اللَّهِ', count: 33, sourceId: 's'),
          CustomDhikr(text: 'اللهم احفظ أهلنا', count: 3),
        ],
      ),
    );
    expect(w.title, 'وردي');
    expect(w.slots, 2);
    expect(w.steps.map((s) => s.count), [33, 3]);
    expect(w.steps.map((s) => s.id), ['s', 'own-1']);
  });

  test('the library has no repeats', () {
    final all = dhikrLibrary(
      [
        [
          {
            'id': 'a',
            'text': 'أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ',
            'repeatCount': 100,
          },
          {'id': 'compound', 'text': null},
        ],
      ],
      first: ExampleData.suggestions,
      duas: ExampleData.duas,
    );
    expect(all.map((c) => c.id).toSet().length, all.length);
    expect(all.any((c) => c.id == 'a'), isFalse);
  });

  test('every example belongs to a section', () {
    final names = ExampleData.sections.map((s) => s.name).toSet();
    for (final d in ExampleData.duas) {
      expect(names, contains(d.section), reason: d.id);
    }
  });
}
