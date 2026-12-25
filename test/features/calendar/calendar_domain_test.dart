import 'dart:math' as math;

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/calendar/domain/calendar_days.dart';
import 'package:tasbeh/features/calendar/domain/calendar_words.dart';
import 'package:tasbeh/features/calendar/domain/hijri_occasions.dart';
import 'package:tasbeh/features/calendar/domain/moon_phase.dart';

void main() {
  // Thursday 24 December 2026, 15 Rajab 1448.
  final day = CalendarDays.ofDate(DateTime(2026, 12, 24));

  test('days and Hijri dates agree in both directions', () {
    final hijri = CalendarDays.hijri(day);
    expect((hijri.day, hijri.month, hijri.year), (15, 7, 1448));
    expect(CalendarDays.gregorian(day), DateTime(2026, 12, 24));
    for (var d = day - 800; d < day + 800; d++) {
      expect(CalendarDays.ofHijri(CalendarDays.hijri(d)), d);
    }
  });

  test('the first and the last day stay inside the tables', () {
    expect(CalendarDays.clamp(-100000), CalendarDays.firstDay);
    expect(CalendarDays.clamp(1000000), CalendarDays.lastDay);
    expect(CalendarDays.hijri(CalendarDays.firstDay).day, 1);
    expect(CalendarDays.hijri(CalendarDays.lastDay).month, 12);
    final last = CalendarDays.monthStart(CalendarDays.monthCount - 1);
    expect((last.year, last.month), (CalendarDays.lastYear, 12));
  });

  test('distances are worded in correct Arabic', () {
    expect(
      [0, 1, 2, 3, 10, 11, 46, 99, 100, 101, 103, 111].map(CalendarWords.after),
      [
        'اليوم',
        'غدًا',
        'بعد يومين',
        'بعد 3 أيام',
        'بعد 10 أيام',
        'بعد 11 يومًا',
        'بعد 46 يومًا',
        'بعد 99 يومًا',
        'بعد 100 يوم',
        'بعد 101 يوم',
        'بعد 103 أيام',
        'بعد 111 يومًا',
      ],
    );
    expect(CalendarWords.gregorianFull(day), 'الخميس، 24 ديسمبر 2026');
    expect(
      CalendarWords.gregorianMonths(
        CalendarDays.monthOf(CalendarDays.hijri(day)),
      ),
      'ديسمبر ويناير',
    );
  });

  test('the coming occasions, the next big one first', () {
    final list = HijriOccasions.from(day);
    expect(list.first.name, 'أول رمضان');
    expect(list.first.when, 'بعد 46 يومًا');
    expect(list.first.date, 'الاثنين، 8 فبراير');
    expect(list[1].name, 'الأيام البيض');
    expect(list[1].when, 'آخرها اليوم');
    expect(list[2].name, 'أول شعبان');
    expect(list[2].when, 'بعد 16 يومًا');
    expect(list[2].date, 'السبت، 9 يناير');
    expect(list.map((o) => o.name).toSet().length, list.length);
  });

  test('the occasions never point to the past, on any day of two years', () {
    for (var d = day; d < day + 720; d++) {
      final list = HijriOccasions.from(d);
      expect(list.where((o) => o.name == 'الأيام البيض').length, 1);
      for (final o in list) {
        expect(
          o.day,
          greaterThanOrEqualTo(o.name == 'الأيام البيض' ? d - 2 : d),
        );
      }
    }
  });

  test('the moon is full on the 15th and moves without a jump', () {
    expect(MoonPhase.ofHijriDay(15), math.pi);
    expect(MoonPhase.ofHijriDay(1), inInclusiveRange(.3, .7));
    double lit(double p) => (1 - math.cos(MoonPhase.at(p))) / 2;
    var before = lit(day.toDouble());
    for (var p = day + .02; p < day + 90; p += .02) {
      final next = lit(p);
      expect((next - before).abs(), lessThan(.02));
      before = next;
    }
  });
}
