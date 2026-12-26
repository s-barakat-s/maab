/// The words of the journey page: Arabic counts, and the stations on the way.
abstract final class JourneyWords {
  /// Under the big number.
  static String streakTitle(int days) {
    if (days == 0) return 'ابدأ سلسلتك اليوم';
    final rest = days % 100;
    if (days == 2) return 'يومان متواصلان';
    if (rest >= 3 && rest <= 10) return 'أيام متواصلة';
    if (rest >= 11) return 'يومًا متواصلًا';
    return 'يوم متواصل';
  }

  /// "يومان", "5 أيام", "21 يومًا".
  static String days(int count) {
    if (count == 1) return 'يوم واحد';
    if (count == 2) return 'يومان';
    final rest = count % 100;
    if (rest >= 3 && rest <= 10) return '$count أيام';
    if (rest >= 11) return '$count يومًا';
    return '$count يوم';
  }
}

/// One station of the journey: a number of days in a row.
class JourneyStation {
  const JourneyStation(this.days, this.title, this.length);

  final int days;
  final String title;

  /// [days] in words.
  final String length;

  static const all = [
    JourneyStation(1, 'بداية الطريق', 'أول يوم مكتمل'),
    JourneyStation(7, 'أسبوع من المداومة', 'سبعة أيام'),
    JourneyStation(30, 'شهر من الاستمرار', 'ثلاثون يومًا'),
    JourneyStation(100, 'مئة يوم من المداومة', 'مئة يوم'),
  ];

  /// The first station the current streak has not reached; null after the last.
  static JourneyStation? next(int streak) =>
      all.where((station) => station.days > streak).firstOrNull;
}
