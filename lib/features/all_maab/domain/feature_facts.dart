import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/features/home/domain/adhkar_time_period.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';

/// What the app already knows about the user's day. Plain values, so the
/// wording below can be tested without any storage.
class FeatureFacts {
  const FeatureFacts({
    required this.now,
    required this.dark,
    this.tasbeehToday = 0,
    this.tasbeehTotal = 0,
    this.wirdDone = 0,
    this.wirdCount = 0,
    this.streak = 0,
  });

  final DateTime now;
  final bool dark;
  final int tasbeehToday, tasbeehTotal;
  final int wirdDone, wirdCount;
  final int streak;

  /// The short line on a card, or null when there is nothing true to say yet.
  String? of(HomeFeature feature) => switch (feature) {
    HomeFeature.radio => 'بث مباشر',
    HomeFeature.tasbeeh => tasbeehToday > 0 ? grouped(tasbeehToday) : null,
    HomeFeature.adhkar => switch (AdhkarTimePeriod.at(now)) {
      AdhkarTimePeriod.morning => 'الصباح',
      AdhkarTimePeriod.evening => 'المساء',
    },
    HomeFeature.calendar => _hijriDay(HijriDate.fromGregorian(now)),
    HomeFeature.dailyWird => _wird,
    HomeFeature.journey => streak > 0 ? days(streak) : null,
    HomeFeature.tasbeehStatistics =>
      tasbeehTotal > 0 ? 'المجموع ${grouped(tasbeehTotal)}' : null,
    HomeFeature.appearance => dark ? 'داكن' : 'فاتح',
    // Real prayer times are not connected to the app yet.
    HomeFeature.prayerTimes ||
    HomeFeature.quran ||
    HomeFeature.dailyDhikr => null,
  };

  String? get _wird => switch (wirdCount) {
    0 => null,
    _ when wirdDone >= wirdCount => 'اكتمل',
    _ => '$wirdDone من $wirdCount',
  };

  static String _hijriDay(HijriDate date) => '${date.day} ${date.monthName}';

  static String days(int n) {
    final rest = n % 100;
    return switch (n) {
      1 => 'يوم واحد',
      2 => 'يومان',
      _ when rest >= 3 && rest <= 10 => '$n أيام',
      _ when rest >= 11 => '$n يومًا',
      _ => '$n يوم',
    };
  }

  static String grouped(int n) =>
      '$n'.replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (_) => ',');
}
