import 'package:adhan_dart/adhan_dart.dart' as adhan;
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/prayer/data/adhan_solar_event_probe.dart';

void main() {
  test('pinned primitive uses an unadjusted finite UTC cycle', () {
    final cycle = AdhanSolarEventProbe(
      DateTime.utc(2020, 1, 1),
      const adhan.Coordinates(30.028703, 31.249528),
    );
    expect(cycle.sunrise.instantUtc, DateTime.utc(2020, 1, 1, 4, 50, 48));
    expect(cycle.sunset.instantUtc, DateTime.utc(2020, 1, 1, 15, 5, 51));
    expect(cycle.transitUtc!.isAfter(cycle.sunrise.instantUtc!), isTrue);
    expect(cycle.transitUtc!.isBefore(cycle.sunset.instantUtc!), isTrue);
    final majority = cycle.shadowCrossing(adhan.Madhab.shafi).instantUtc!;
    final hanafi = cycle.shadowCrossing(adhan.Madhab.hanafi).instantUtc!;
    expect(majority.isAfter(cycle.transitUtc!), isTrue);
    expect(hanafi.isAfter(majority), isTrue);
    expect(hanafi.isBefore(cycle.sunset.instantUtc!), isTrue);
    for (final invalid in [
      double.nan,
      double.infinity,
      double.negativeInfinity,
      90.1,
      -90.1,
    ]) {
      for (final evening in [false, true]) {
        final crossing = cycle.angleCrossing(invalid, evening: evening);
        expect(crossing.status, AdhanCrossingStatus.unverifiable);
        expect(crossing.instantUtc, isNull);
      }
    }
  });

  test('the solstice horizon rejects the grazing band and absent roots', () {
    AdhanSolarEventProbe at(double latitude) => AdhanSolarEventProbe(
      DateTime.utc(2026, 6, 21),
      adhan.Coordinates(latitude, 18.9553),
    );
    for (final (latitude, status) in [
      (65.6, AdhanCrossingStatus.present),
      // Pinned carrier declination gives |cos(H)| within 1e-10 of one.
      (65.72895087301731, AdhanCrossingStatus.unverifiable),
      (65.85, AdhanCrossingStatus.missing),
      (90.0, AdhanCrossingStatus.missing),
      (-90.0, AdhanCrossingStatus.missing),
    ]) {
      final cycle = at(latitude);
      expect(cycle.transitUtc, DateTime.utc(2026, 6, 21, 10, 45, 59));
      for (final crossing in [cycle.sunrise, cycle.sunset]) {
        expect(crossing.status, status, reason: '$latitude');
        expect(
          crossing.instantUtc,
          status == AdhanCrossingStatus.present ? isNotNull : isNull,
        );
      }
    }
  });
}
