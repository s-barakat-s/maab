import 'package:flutter/foundation.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

/// Pages of the Madani mushaf, and what the khatmah pages say about them.
/// Display only: nothing here is stored.
abstract final class KhatmahMushaf {
  static const pages = 604;
  static const juzCount = 30;

  static const _juzStarts = <int>[
    1, 22, 42, 62, 82, 102, 121, 142, 162, 182, //
    201, 222, 242, 262, 282, 302, 322, 342, 362, 382,
    402, 422, 442, 462, 482, 502, 522, 542, 562, 582,
  ];

  /// The first page that opens with an ayah of each surah, as the reader names
  /// its pages. 0: the surah never opens a page.
  static const _surahOpens = <int>[
    1, 2, 50, 77, 107, 128, 151, 177, 187, 208, //
    222, 236, 249, 256, 262, 268, 282, 294, 305, 313,
    322, 332, 342, 350, 360, 367, 377, 386, 397, 405,
    411, 415, 418, 428, 435, 441, 446, 453, 459, 468,
    477, 483, 490, 496, 499, 503, 507, 511, 516, 518,
    521, 524, 526, 529, 532, 535, 538, 542, 546, 549,
    552, 553, 555, 556, 558, 560, 562, 565, 567, 569,
    571, 572, 574, 576, 578, 579, 581, 582, 584, 585,
    0, 587, 588, 590, 0, 591, 592, 593, 594, 595,
    0, 596, 0, 597, 0, 598, 0, 599, 0, 600,
    0, 0, 601, 0, 0, 602, 0, 0, 603, 0,
    0, 604, 0, 0,
  ];

  static int juzStart(int juz) => _juzStarts[juz - 1];

  static int juzEnd(int juz) => juz == juzCount ? pages : _juzStarts[juz] - 1;

  static int juzLength(int juz) => juzEnd(juz) - juzStart(juz) + 1;

  static int juzOfPage(int page) {
    for (var juz = juzCount; juz > 1; juz--) {
      if (page >= juzStart(juz)) return juz;
    }
    return 1;
  }

  /// Number of the surah [page] opens with.
  static int surahOfPage(int page) {
    var surah = 1;
    for (var i = 0; i < _surahOpens.length; i++) {
      final opens = _surahOpens[i];
      if (opens != 0 && opens <= page) surah = i + 1;
    }
    return surah;
  }

  /// How much of [juz] is read once [read] pages are, 0 to 1.
  static double juzFill(int juz, double read) =>
      ((read - juzStart(juz) + 1) / juzLength(juz)).clamp(0, 1).toDouble();
}

/// The day a khatmah ends when it goes on at the same pace.
@immutable
final class KhatmahPace {
  KhatmahPace({
    required int remainingPages,
    required this.dailyPages,
    required DateTime today,
  }) : assert(dailyPages > 0),
       days = remainingPages <= 0 ? 0 : (remainingPages / dailyPages).ceil(),
       _today = LocalDay.date(today);

  /// Null without a daily goal, or when nothing is left to read.
  static KhatmahPace? of(QuranKhatmah khatmah, DateTime today) {
    final goal = khatmah.dailyGoalPages;
    if (goal == null || goal <= 0 || khatmah.remainingPages == 0) return null;
    return KhatmahPace(
      remainingPages: khatmah.remainingPages,
      dailyPages: goal,
      today: today,
    );
  }

  final int dailyPages;

  /// Reading days left, today included.
  final int days;
  final DateTime _today;

  /// Built from calendar parts, so a clock change never moves the day.
  DateTime get finish => DateTime(
    _today.year,
    _today.month,
    _today.day + (days > 0 ? days - 1 : 0),
  );
}

abstract final class KhatmahWords {
  static const _months = [
    'يناير',
    'فبراير',
    'مارس',
    'أبريل',
    'مايو',
    'يونيو',
    'يوليو',
    'أغسطس',
    'سبتمبر',
    'أكتوبر',
    'نوفمبر',
    'ديسمبر',
  ];

  static String month(DateTime day) => _months[day.month - 1];

  /// The year is said only when the day alone could be taken for a nearer one.
  static bool _far(DateTime day, DateTime today) =>
      day.difference(today).inDays.abs() > 330;

  /// «19 يناير».
  static String date(DateTime day, DateTime today) =>
      '${day.day} ${monthOf(day, today)}';

  /// «يناير», or «يناير 2028» when it is far away.
  static String monthOf(DateTime day, DateTime today) =>
      '${month(day)}${_far(day, today) ? ' ${day.year}' : ''}';

  static String pages(int count) =>
      _count(count, 'صفحة واحدة', 'صفحتان', 'صفحات', 'صفحة');

  static String pagesAfterPreposition(int count) =>
      count == 2 ? 'صفحتين' : pages(count);

  static String daysAfterPreposition(int count) =>
      _count(count, 'يوم واحد', 'يومين', 'أيام', 'يومًا');

  static String _count(
    int count,
    String one,
    String two,
    String few,
    String many,
  ) {
    if (count == 1) return one;
    if (count == 2) return two;
    final tail = count % 100;
    if (tail >= 3 && tail <= 10) return '$count $few';
    // 100, 101, 102, 200...: the counted noun stays singular.
    if (tail < 3) return '$count ${many == 'يومًا' ? 'يوم' : many}';
    return '$count $many';
  }
}
