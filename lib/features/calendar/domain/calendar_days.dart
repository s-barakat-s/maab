import 'package:tasbeh/core/time/hijri_date.dart';

/// Days and Hijri months as plain numbers, so the page can slide between them.
///
/// A day is counted from 1 January 1970, a month from Muharram [firstYear].
abstract final class CalendarDays {
  /// The Umm al-Qura tables cover 1356 to 1500; one year is left at each end.
  static const firstYear = 1357, lastYear = 1499;
  static const monthCount = (lastYear - firstYear + 1) * 12;

  static final int firstDay = ofHijri(
    const HijriDate(year: firstYear, month: 1, day: 1),
  );
  static final int lastDay = ofHijri(
    HijriDate(
      year: lastYear,
      month: 12,
      day: HijriDate.getDaysInMonth(lastYear, 12),
    ),
  );

  static final _hijri = <int, HijriDate>{};

  static int today() => ofDate(DateTime.now());

  static int ofDate(DateTime date) =>
      (DateTime.utc(date.year, date.month, date.day).millisecondsSinceEpoch /
              Duration.millisecondsPerDay)
          .floor();

  static int ofHijri(HijriDate date) => ofDate(date.toGregorian());

  static DateTime gregorian(int day) {
    final d = DateTime.fromMillisecondsSinceEpoch(
      day * Duration.millisecondsPerDay,
      isUtc: true,
    );
    return DateTime(d.year, d.month, d.day);
  }

  static HijriDate hijri(int day) =>
      _hijri[day] ??= HijriDate.fromGregorian(gregorian(day));

  static int clamp(int day) => day.clamp(firstDay, lastDay);

  static int monthOf(HijriDate date) =>
      ((date.year - firstYear) * 12 + date.month - 1).clamp(0, monthCount - 1);

  /// The first day of a counted month, as a Hijri date.
  static HijriDate monthStart(int month) =>
      HijriDate(year: firstYear + month ~/ 12, month: month % 12 + 1, day: 1);
}
