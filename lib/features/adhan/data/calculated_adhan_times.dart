import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/prayer/data/adhan_prayer_calculation_engine.dart';
import 'package:tasbeh/features/prayer/data/prayer_timezone_database.dart';
import 'package:tasbeh/features/prayer/domain/prayer_calculation_models.dart';
import 'package:tasbeh/features/prayer/domain/prayer_civil_date.dart';
import 'package:timezone/timezone.dart' as tz;

/// Real times from the app's own calculation engine, for one fixed city.
///
/// The app has no location or saved calculation method yet, so this stays on
/// Cairo with the Egyptian method. Replace the constructor's values when they
/// exist; the pages only know [AdhanTimesSource].
class CalculatedAdhanTimes implements AdhanTimesSource {
  CalculatedAdhanTimes({DateTime Function()? clock})
    : _clock = clock ?? DateTime.now;

  static const _latitude = 30.0444, _longitude = 31.2357;
  static const _timezone = 'Africa/Cairo';
  static final _profile = PrayerCalculationProfile(
    method: PrayerMethod.egyptian,
    highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
  );

  final DateTime Function() _clock;
  final _engine = AdhanPrayerCalculationEngine(
    timezoneDatabase: PrayerTimezoneDatabase(),
  );
  late final _location = tz.getLocation(_timezone);
  final _days = <DateTime, AdhanDay?>{};

  @override
  String get city => 'القاهرة';

  @override
  DateTime now() => tz.TZDateTime.from(_clock(), _location);

  @override
  AdhanDay? day(DateTime date) => _days.putIfAbsent(date, () {
    final schedule = _engine
        .calculate(
          PrayerCalculationRequest(
            date: PrayerCivilDate(date.year, date.month, date.day),
            latitude: _latitude,
            longitude: _longitude,
            timezoneId: _timezone,
            profile: _profile,
          ),
        )
        .schedule;
    if (schedule == null) return null;
    DateTime wall(PrayerEvent event) =>
        tz.TZDateTime.from(schedule.timeFor(event), _location);
    return AdhanDay(
      date: date,
      sunrise: wall(PrayerEvent.sunrise),
      prayers: [
        wall(PrayerEvent.fajr),
        wall(PrayerEvent.dhuhr),
        wall(PrayerEvent.asr),
        wall(PrayerEvent.maghrib),
        wall(PrayerEvent.isha),
      ],
    );
  });
}
