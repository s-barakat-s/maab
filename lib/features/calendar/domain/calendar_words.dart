import 'package:tasbeh/core/time/hijri_date.dart';

import 'calendar_days.dart';

/// Arabic wording of dates and distances.
abstract final class CalendarWords {
  /// Monday first, as in [DateTime.weekday].
  static const weekdays = [
    'الاثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  static const _letters = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  static String letter(int day) =>
      _letters[CalendarDays.gregorian(day).weekday - 1];

  static String _month(DateTime date) =>
      HijriDate.gregorianMonthNames[date.month - 1];

  /// "الخميس، 24 ديسمبر"
  static String gregorian(int day) {
    final date = CalendarDays.gregorian(day);
    return '${weekdays[date.weekday - 1]}، ${date.day} ${_month(date)}';
  }

  /// "الخميس، 24 ديسمبر 2026"
  static String gregorianFull(int day) =>
      '${gregorian(day)} ${CalendarDays.gregorian(day).year}';

  /// The Gregorian months a Hijri month falls in: "ديسمبر ويناير".
  static String gregorianMonths(int month) {
    final start = CalendarDays.monthStart(month);
    final from = start.toGregorian();
    final to = CalendarDays.gregorian(
      CalendarDays.ofDate(from) +
          HijriDate.getDaysInMonth(start.year, start.month) -
          1,
    );
    return from.month == to.month
        ? _month(from)
        : '${_month(from)} و${_month(to)}';
  }

  /// "اليوم", "غدًا", "بعد يومين", "بعد 5 أيام", "بعد 46 يومًا".
  static String after(int days) {
    if (days <= 0) return 'اليوم';
    if (days == 1) return 'غدًا';
    if (days == 2) return 'بعد يومين';
    final rest = days % 100;
    final unit = rest >= 3 && rest <= 10
        ? 'أيام'
        : rest >= 11
        ? 'يومًا'
        : 'يوم';
    return 'بعد $days $unit';
  }
}
