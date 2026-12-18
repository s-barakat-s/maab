/// A Gregorian civil date within Maab v1's calculation range.
final class PrayerCivilDate {
  PrayerCivilDate(this.year, this.month, this.day) {
    if (year < minYear ||
        year > maxYear ||
        month < 1 ||
        month > 12 ||
        day < 1 ||
        day > 31) {
      throw ArgumentError('Invalid Maab civil date: $year-$month-$day');
    }

    final carrier = toUtcDateCarrier();
    if (carrier.year != year || carrier.month != month || carrier.day != day) {
      throw ArgumentError('Invalid Gregorian civil date: $year-$month-$day');
    }
  }

  static const minYear = 1900;
  static const maxYear = 2100;

  final int year;
  final int month;
  final int day;

  /// Carries the civil fields at UTC midnight for the calculation engine.
  DateTime toUtcDateCarrier() => DateTime.utc(year, month, day);

  PrayerCivilDate addDays(int days) {
    final carrier = toUtcDateCarrier();
    final first = DateTime.utc(minYear);
    final last = DateTime.utc(maxYear, 12, 31);
    if (days < first.difference(carrier).inDays ||
        days > last.difference(carrier).inDays) {
      throw ArgumentError.value(days, 'days', 'Result outside Maab v1 range');
    }

    final shifted = DateTime.utc(year, month, day + days);
    return PrayerCivilDate(shifted.year, shifted.month, shifted.day);
  }

  @override
  bool operator ==(Object other) =>
      other is PrayerCivilDate &&
      year == other.year &&
      month == other.month &&
      day == other.day;

  @override
  int get hashCode => Object.hash(year, month, day);
}
