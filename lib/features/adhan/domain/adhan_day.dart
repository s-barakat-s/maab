/// The five prayers, in the order of the day.
enum AdhanPrayer {
  fajr('الفجر'),
  dhuhr('الظهر'),
  asr('العصر'),
  maghrib('المغرب'),
  isha('العشاء');

  const AdhanPrayer(this.label);

  final String label;
}

/// The times of one civil day, on the wall clock of the chosen city.
class AdhanDay {
  AdhanDay({
    required this.date,
    required this.sunrise,
    required List<DateTime> prayers,
  }) : assert(prayers.length == AdhanPrayer.values.length),
       prayers = List.unmodifiable(prayers);

  /// Civil date, carried at UTC midnight.
  final DateTime date;
  final DateTime sunrise;
  final List<DateTime> prayers;

  DateTime timeOf(AdhanPrayer prayer) => prayers[prayer.index];
}

/// Where the pages take their times from.
abstract interface class AdhanTimesSource {
  String get city;

  /// The present instant on the city's wall clock.
  DateTime now();

  /// [date] is a civil date carried at UTC midnight. Null when the day cannot
  /// be calculated.
  AdhanDay? day(DateTime date);
}

/// Civil date of a wall clock reading, [days] later.
DateTime civilDate(DateTime wall, [int days = 0]) =>
    DateTime.utc(wall.year, wall.month, wall.day + days);
