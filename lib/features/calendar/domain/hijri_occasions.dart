import 'package:tasbeh/core/time/hijri_date.dart';

import 'calendar_days.dart';
import 'calendar_words.dart';

/// A line of the list under the calendar.
class HijriOccasion {
  const HijriOccasion({
    required this.name,
    required this.date,
    required this.when,
    required this.day,
  });

  final String name, date, when;

  /// The day it starts on.
  final int day;
}

/// What comes next, computed from the Umm al-Qura calendar.
abstract final class HijriOccasions {
  static const _fixed = <(int month, int day, String name)>[
    (1, 1, 'رأس السنة الهجرية'),
    (1, 10, 'يوم عاشوراء'),
    (9, 1, 'أول رمضان'),
    (10, 1, 'عيد الفطر'),
    (12, 1, 'أول ذي الحجة'),
    (12, 9, 'يوم عرفة'),
    (12, 10, 'عيد الأضحى'),
  ];

  static const whiteDays = (first: 13, last: 15);

  static bool isWhiteDay(int hijriDay) =>
      hijriDay >= whiteDays.first && hijriDay <= whiteDays.last;

  /// The next big day, the white days, then the rest of the coming year.
  static List<HijriOccasion> from(int today) {
    final coming = [
      for (final (month, day, name) in _fixed) _next(today, month, day, name),
    ];
    final start = CalendarDays.hijri(today);
    final next = start.month == 12
        ? HijriDate(year: start.year + 1, month: 1, day: 1)
        : HijriDate(year: start.year, month: start.month + 1, day: 1);
    final nextDay = CalendarDays.ofHijri(next);
    if (coming.every((o) => o.day != nextDay)) {
      coming.add(_occasion(today, nextDay, 'أول ${next.monthName}'));
    }
    coming.sort((a, b) => a.day.compareTo(b.day));
    final big = coming.firstWhere((o) => _fixed.any((f) => f.$3 == o.name));
    return [big, _white(today), ...coming.where((o) => o != big)];
  }

  static HijriOccasion _next(int today, int month, int day, String name) {
    final year = CalendarDays.hijri(today).year;
    var at = CalendarDays.ofHijri(
      HijriDate(year: year, month: month, day: day),
    );
    if (at < today) {
      at = CalendarDays.ofHijri(
        HijriDate(year: year + 1, month: month, day: day),
      );
    }
    return _occasion(today, at, name);
  }

  static HijriOccasion _occasion(int today, int day, String name) =>
      HijriOccasion(
        name: name,
        date: CalendarWords.gregorian(day),
        when: CalendarWords.after(day - today),
        day: day,
      );

  static HijriOccasion _white(int today) {
    final now = CalendarDays.hijri(today);
    var year = now.year, month = now.month;
    if (now.day > whiteDays.last) {
      month = month % 12 + 1;
      if (month == 1) year++;
    }
    final first = HijriDate(year: year, month: month, day: whiteDays.first);
    final day = CalendarDays.ofHijri(first);
    return HijriOccasion(
      name: 'الأيام البيض',
      date: '13 و14 و15 ${first.monthName}',
      when: switch (today - day) {
        0 => 'أولها اليوم',
        1 => 'ثانيها اليوم',
        2 => 'آخرها اليوم',
        _ => CalendarWords.after(day - today),
      },
      day: day,
    );
  }
}
