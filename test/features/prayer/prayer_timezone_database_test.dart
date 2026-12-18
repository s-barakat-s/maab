import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/prayer/data/prayer_timezone_database.dart';
import 'package:tasbeh/features/prayer/domain/prayer_civil_date.dart';
import 'package:timezone/timezone.dart' as tz;

void main() {
  late PrayerTimezoneDatabase database;

  setUpAll(() {
    database = PrayerTimezoneDatabase();
  });

  group('civilDateAtUtc', () {
    test('Apia advances from December 29 directly to December 31', () {
      const zone = 'Pacific/Apia';
      final jump = DateTime.utc(2011, 12, 30, 10);
      expect(
        database.civilDateAtUtc(
          jump.subtract(const Duration(microseconds: 1)),
          zone,
        ),
        PrayerCivilDate(2011, 12, 29),
      );
      expect(
        database.civilDateAtUtc(jump, zone),
        PrayerCivilDate(2011, 12, 31),
      );
      expect(
        database.localDateCarrier(zone, DateTime.utc(2011, 12, 30, 23, 29, 39)),
        DateTime.utc(2011, 12, 31),
      );
    });

    test('rejects unknown, blank, non-UTC and out-of-range local dates', () {
      final instant = DateTime.utc(2026, 4, 4);
      expect(database.civilDateAtUtc(instant, 'Mars/Olympus'), isNull);
      expect(database.civilDateAtUtc(instant, ''), isNull);
      expect(database.civilDateAtUtc(instant, '   '), isNull);
      expect(database.civilDateAtUtc(DateTime(2026, 4, 4), 'Etc/UTC'), isNull);
      expect(
        database.civilDateAtUtc(DateTime.utc(1899, 12, 31), 'Etc/UTC'),
        isNull,
      );
      expect(
        database.civilDateAtUtc(
          DateTime.utc(2100, 12, 31, 10),
          'Pacific/Kiritimati',
        ),
        isNull,
      );
      expect(
        database.civilDateAtUtc(
          DateTime.utc(2101, 1, 1, 5),
          'Pacific/Honolulu',
        ),
        PrayerCivilDate(2100, 12, 31),
      );
    });

    test('uses Sydney civil fields even on the preceding UTC date', () {
      final fajr = DateTime.utc(2026, 4, 3, 18, 46, 22);
      expect(
        database.civilDateAtUtc(fajr, 'Australia/Sydney'),
        PrayerCivilDate(2026, 4, 4),
      );
    });

    test(
      'resolves the same UTC instant to distinct Kiritimati and Honolulu dates',
      () {
        final instant = DateTime.utc(2026, 4, 24, 10, 30);
        expect(
          database.civilDateAtUtc(instant, 'Pacific/Kiritimati'),
          PrayerCivilDate(2026, 4, 25),
        );
        expect(
          database.civilDateAtUtc(instant, 'Pacific/Honolulu'),
          PrayerCivilDate(2026, 4, 24),
        );
      },
    );

    test(
      'resolves both London repeated 01:30 instants to the same civil date',
      () {
        for (final hour in [0, 1]) {
          final instant = DateTime.utc(2026, 10, 25, hour, 30);
          expect(
            database.civilDateAtUtc(instant, 'Europe/London'),
            PrayerCivilDate(2026, 10, 25),
          );
        }
      },
    );

    test('advances the Cairo civil day at the midnight DST gap', () {
      final gap = DateTime.utc(2026, 4, 23, 22);
      expect(
        database.civilDateAtUtc(
          gap.subtract(const Duration(microseconds: 1)),
          'Africa/Cairo',
        ),
        PrayerCivilDate(2026, 4, 23),
      );
      expect(
        database.civilDateAtUtc(gap, 'Africa/Cairo'),
        PrayerCivilDate(2026, 4, 24),
      );
    });
  });

  test('loads the all variant once and uses exact identifiers', () {
    expect(database.contains('Europe/Oslo'), isTrue);
    final oslo = tz.getLocation('Europe/Oslo');
    final anotherDatabase = PrayerTimezoneDatabase();
    expect(anotherDatabase.contains('Europe/Oslo'), isTrue);
    expect(identical(tz.getLocation('Europe/Oslo'), oslo), isTrue);

    for (final identifier in [
      '',
      '   ',
      'europe/oslo',
      'Europe/Oslo ',
      'Mars/Olympus',
    ]) {
      expect(database.contains(identifier), isFalse);
      expect(database.localDateCarrier(identifier, DateTime.utc(2026)), isNull);
    }
    expect(
      () => database.localDateCarrier('Europe/Oslo', DateTime(2026)),
      throwsArgumentError,
    );
  });

  // P0-FINAL-01 checked these instants against UK clock rules and IANA
  // 2026e's Egypt and New South Wales transition rules.
  final transitions = [
    (
      name: 'London spring',
      zone: 'Europe/London',
      instant: DateTime.utc(2026, 3, 29, 1),
      before: 0,
      after: 1,
      previousDate: DateTime.utc(2026, 3, 29),
      nextDate: DateTime.utc(2026, 3, 29),
    ),
    (
      name: 'London fall',
      zone: 'Europe/London',
      instant: DateTime.utc(2026, 10, 25, 1),
      before: 1,
      after: 0,
      previousDate: DateTime.utc(2026, 10, 25),
      nextDate: DateTime.utc(2026, 10, 25),
    ),
    (
      name: 'Cairo midnight spring',
      zone: 'Africa/Cairo',
      instant: DateTime.utc(2026, 4, 23, 22),
      before: 2,
      after: 3,
      previousDate: DateTime.utc(2026, 4, 23),
      nextDate: DateTime.utc(2026, 4, 24),
    ),
    (
      name: 'Sydney fall',
      zone: 'Australia/Sydney',
      instant: DateTime.utc(2026, 4, 4, 16),
      before: 11,
      after: 10,
      previousDate: DateTime.utc(2026, 4, 5),
      nextDate: DateTime.utc(2026, 4, 5),
    ),
  ];

  for (final transition in transitions) {
    test(
      '${transition.name} preserves the UTC instant and named civil date',
      () {
        final previousInstant = transition.instant.subtract(
          const Duration(seconds: 1),
        );
        final zone = tz.getLocation(transition.zone);
        final before = tz.TZDateTime.from(previousInstant, zone);
        final after = tz.TZDateTime.from(transition.instant, zone);

        expect(before.timeZoneOffset, Duration(hours: transition.before));
        expect(after.timeZoneOffset, Duration(hours: transition.after));
        expect(before.toUtc().isAtSameMomentAs(previousInstant), isTrue);
        expect(after.toUtc().isAtSameMomentAs(transition.instant), isTrue);
        expect(
          database.localDateCarrier(transition.zone, previousInstant),
          transition.previousDate,
        );
        expect(
          database.localDateCarrier(transition.zone, transition.instant),
          transition.nextDate,
        );
      },
    );
  }

  test('London repeated 01:30 represents two distinct UTC instants', () {
    final zone = tz.getLocation('Europe/London');
    final firstUtc = DateTime.utc(2026, 10, 25, 0, 30);
    final secondUtc = DateTime.utc(2026, 10, 25, 1, 30);
    final first = tz.TZDateTime.from(firstUtc, zone);
    final second = tz.TZDateTime.from(secondUtc, zone);
    expect((first.hour, first.minute), (1, 30));
    expect((second.hour, second.minute), (1, 30));
    expect(first.toUtc().isAtSameMomentAs(firstUtc), isTrue);
    expect(second.toUtc().isAtSameMomentAs(secondUtc), isTrue);
    expect(second.difference(first), const Duration(hours: 1));
    expect(
      database.localDateCarrier(zone.name, firstUtc),
      DateTime.utc(2026, 10, 25),
    );
    expect(
      database.localDateCarrier(zone.name, secondUtc),
      DateTime.utc(2026, 10, 25),
    );
  });
}
