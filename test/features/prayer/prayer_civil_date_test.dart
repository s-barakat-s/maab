import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/prayer/domain/prayer_civil_date.dart';

void main() {
  test('accepts Gregorian leap day and rejects non-leap February 29', () {
    expect(
      PrayerCivilDate(2000, 2, 29).toUtcDateCarrier(),
      DateTime.utc(2000, 2, 29),
    );
    expect(() => PrayerCivilDate(2026, 2, 29), throwsArgumentError);
    expect(() => PrayerCivilDate(2100, 2, 29), throwsArgumentError);
  });

  test('rejects invalid fields instead of accepting normalized dates', () {
    expect(() => PrayerCivilDate(2024, 2, 30), throwsArgumentError);
    expect(() => PrayerCivilDate(2026, 4, 31), throwsArgumentError);
    expect(() => PrayerCivilDate(2026, 1, 0), throwsArgumentError);
    expect(() => PrayerCivilDate(2026, 13, 1), throwsArgumentError);
  });

  test(
    'moves across leap day, month and year boundaries in both directions',
    () {
      expect(
        PrayerCivilDate(2024, 2, 28).addDays(2),
        PrayerCivilDate(2024, 3, 1),
      );
      expect(
        PrayerCivilDate(2026, 2, 28).addDays(1),
        PrayerCivilDate(2026, 3, 1),
      );
      expect(
        PrayerCivilDate(2026, 4, 30).addDays(1),
        PrayerCivilDate(2026, 5, 1),
      );
      expect(
        PrayerCivilDate(2026, 5, 1).addDays(-1),
        PrayerCivilDate(2026, 4, 30),
      );
      expect(
        PrayerCivilDate(2026, 12, 31).addDays(1),
        PrayerCivilDate(2027, 1, 1),
      );
      expect(
        PrayerCivilDate(2027, 1, 1).addDays(-1),
        PrayerCivilDate(2026, 12, 31),
      );
    },
  );

  test(
    'has value equality, a consistent hash and an explicit UTC date carrier',
    () {
      final date = PrayerCivilDate(2026, 4, 24);
      expect(date, PrayerCivilDate(2026, 4, 24));
      expect(date.hashCode, PrayerCivilDate(2026, 4, 24).hashCode);
      expect(date, isNot(PrayerCivilDate(2026, 4, 23)));
      expect(date.toUtcDateCarrier(), DateTime.utc(2026, 4, 24));
      expect(date.toUtcDateCarrier().isUtc, isTrue);
    },
  );

  test(
    'enforces the inclusive Maab v1 range during construction and arithmetic',
    () {
      final first = PrayerCivilDate(1900, 1, 1);
      final last = PrayerCivilDate(2100, 12, 31);
      expect(first.addDays(0), first);
      expect(last.addDays(0), last);
      expect(() => PrayerCivilDate(1899, 12, 31), throwsArgumentError);
      expect(() => PrayerCivilDate(2101, 1, 1), throwsArgumentError);
      expect(() => first.addDays(-1), throwsArgumentError);
      expect(() => last.addDays(1), throwsArgumentError);
      expect(() => first.addDays(0x7fffffffffffffff), throwsArgumentError);
    },
  );
}
