import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';

/// What the number page says at one instant.
///
/// The page follows the day of the prayers, from fajr to the next fajr: after
/// midnight it still belongs to the evening before.
class AdhanMoment {
  const AdhanMoment._({
    required this.day,
    required this.current,
    required this.now,
    required this.nextLabel,
    required this.nextTime,
    required this.nextPrayerTime,
  });

  static AdhanMoment? at(AdhanTimesSource source, DateTime now) {
    var day = source.day(civilDate(now));
    if (day == null) return null;
    if (now.isBefore(day.prayers.first)) {
      day = source.day(civilDate(now, -1));
      if (day == null) return null;
    }
    final current = AdhanPrayer
        .values[day.prayers.lastIndexWhere((time) => !time.isAfter(now))];
    final DateTime nextPrayer;
    final String nextLabel;
    if (current == AdhanPrayer.isha) {
      final tomorrow = source.day(day.date.add(const Duration(days: 1)));
      if (tomorrow == null) return null;
      nextPrayer = tomorrow.prayers.first;
      nextLabel = AdhanPrayer.fajr.label;
    } else {
      final next = AdhanPrayer.values[current.index + 1];
      nextPrayer = day.timeOf(next);
      nextLabel = next.label;
    }
    final beforeSunrise =
        current == AdhanPrayer.fajr && now.isBefore(day.sunrise);
    return AdhanMoment._(
      day: day,
      current: current,
      now: now,
      nextLabel: beforeSunrise ? 'الشروق' : nextLabel,
      nextTime: beforeSunrise ? day.sunrise : nextPrayer,
      nextPrayerTime: nextPrayer,
    );
  }

  /// This same moment at its very end, with nothing left to wait for.
  AdhanMoment arrived() => AdhanMoment._(
    day: day,
    current: current,
    now: nextTime,
    nextLabel: nextLabel,
    nextTime: nextTime,
    nextPrayerTime: nextPrayerTime,
  );

  final AdhanDay day;

  /// The prayer whose time it is.
  final AdhanPrayer current;
  final DateTime now;

  /// What the page counts down to: the next prayer, or sunrise after fajr.
  final String nextLabel;
  final DateTime nextTime;
  final DateTime nextPrayerTime;

  /// The sky starts to turn into the next prayer this long before it.
  static const melting = Duration(minutes: 15);

  int get minutesLeft => _minutes(nextTime.difference(now));

  /// 0 the sky of [current] .. 1 the sky of the next prayer.
  double get melt {
    final left = nextPrayerTime.difference(now);
    if (left >= melting) return 0;
    return 1 - left.inSeconds / melting.inSeconds;
  }

  String get label => 'باقي على $nextLabel';

  String get detail => current == AdhanPrayer.fajr && !now.isBefore(day.sunrise)
      ? 'أشرقت الشمس ${AdhanFormat.clock(day.sunrise)}'
      : 'أنت في وقت ${current.label}';

  /// The same three lines for a prayer looked at by dragging along the row.
  int minutesAt(int index) => index == current.index
      ? minutesLeft
      : _minutes(day.prayers[index].difference(now).abs());

  String labelAt(int index) => index == current.index
      ? label
      : index < current.index
      ? 'مضى على ${AdhanPrayer.values[index].label}'
      : 'باقي على ${AdhanPrayer.values[index].label}';

  String detailAt(int index) => index == current.index
      ? detail
      : 'أذان ${AdhanPrayer.values[index].label} ${AdhanFormat.clock(day.prayers[index])}';

  /// Rounded up, so that zero is shown only when the time has come.
  static int _minutes(Duration left) => (left.inSeconds / 60).ceil();
}
