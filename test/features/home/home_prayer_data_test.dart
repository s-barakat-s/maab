import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/home/data/home_prayer_data.dart';
import 'package:tasbeh/features/home/presentation/models/prayer_header_data.dart';

void main() {
  test('Home uses the Adhan city, date and calculated prayer times', () {
    final header = homePrayerData(_Times(DateTime.utc(2026, 12, 26, 16)));
    expect(header.weekday, AppWeekday.saturday);
    expect(header.hijriDate, isNot('22 شوال 1447 هـ'));
    expect(header.currentPrayerName, 'العصر');
    expect(header.remainingLabel, 'مدينة الاختبار · باقي على المغرب 1:00');
    expect(header.prayerTimes.map((prayer) => prayer.time), [
      '5:00',
      '12:00',
      '3:00',
      '5:00',
      '7:00',
    ]);
    expect(
      header.prayerTimes.where((prayer) => prayer.isCurrent).single.name,
      'العصر',
    );
  });

  test(
    'Home follows the previous Isha before Fajr without stale mock times',
    () {
      final header = homePrayerData(_Times(DateTime.utc(2026, 12, 27, 1)));
      expect(header.weekday, AppWeekday.sunday);
      expect(header.currentPrayerName, 'العشاء');
      expect(header.remainingLabel, 'مدينة الاختبار · باقي على الفجر 4:00');
    },
  );
}

class _Times implements AdhanTimesSource {
  _Times(this.instant);
  final DateTime instant;
  @override
  String get city => 'مدينة الاختبار';
  @override
  DateTime now() => instant;
  @override
  AdhanDay day(DateTime date) => AdhanDay(
    date: date,
    sunrise: DateTime.utc(date.year, date.month, date.day, 6),
    prayers: [
      for (final hour in [5, 12, 15, 17, 19])
        DateTime.utc(date.year, date.month, date.day, hour),
    ],
  );
}
