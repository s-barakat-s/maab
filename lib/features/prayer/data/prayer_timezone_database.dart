import 'package:timezone/data/latest_all.dart' as tz_data;
import 'package:timezone/timezone.dart' as tz;

import '../domain/prayer_civil_date.dart';

/// Named zones from the bundled IANA 2026e dataset, initialized once per
/// isolate. The dataset changes only when the app's dependency is updated.
final class PrayerTimezoneDatabase {
  static final Map<String, tz.Location> _bundledLocations = _loadLocations();

  final Map<String, tz.Location> _locations = _bundledLocations;

  static Map<String, tz.Location> _loadLocations() {
    tz_data.initializeTimeZones();
    return Map.unmodifiable(tz.timeZoneDatabase.locations);
  }

  bool contains(String timezoneId) => _locations.containsKey(timezoneId);

  /// Converts a UTC instant to the named zone's Gregorian date and returns
  /// those fields as a UTC-midnight carrier. Unknown identifiers return null.
  DateTime? localDateCarrier(String timezoneId, DateTime instantUtc) {
    if (!instantUtc.isUtc) {
      throw ArgumentError.value(instantUtc, 'instantUtc', 'Must be UTC');
    }
    final location = _locations[timezoneId];
    if (location == null) return null;

    final local = tz.TZDateTime.from(instantUtc, location);
    return DateTime.utc(local.year, local.month, local.day);
  }

  /// Returns the named civil date if the instant, zone and year are supported.
  PrayerCivilDate? civilDateAtUtc(DateTime instantUtc, String timezoneId) {
    // Allow a UTC year on either side of the range for local year rollovers.
    if (!instantUtc.isUtc ||
        instantUtc.year < PrayerCivilDate.minYear - 1 ||
        instantUtc.year > PrayerCivilDate.maxYear + 1) {
      return null;
    }

    final date = localDateCarrier(timezoneId, instantUtc);
    if (date == null ||
        date.year < PrayerCivilDate.minYear ||
        date.year > PrayerCivilDate.maxYear) {
      return null;
    }
    return PrayerCivilDate(date.year, date.month, date.day);
  }
}
