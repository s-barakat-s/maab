import 'package:adhan_dart/adhan_dart.dart' as adhan;
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/prayer/data/adhan_prayer_calculation_engine.dart';
import 'package:tasbeh/features/prayer/data/adhan_solar_event_probe.dart';
import 'package:tasbeh/features/prayer/data/prayer_timezone_database.dart';
import 'package:tasbeh/features/prayer/domain/prayer_calculation_engine.dart';
import 'package:tasbeh/features/prayer/domain/prayer_calculation_models.dart';
import 'package:tasbeh/features/prayer/domain/prayer_civil_date.dart';

PrayerCalculationRequest _karachi({
  double latitude = 24.8607,
  double longitude = 67.0011,
  String zone = 'Asia/Karachi',
  PrayerAsrConvention asr = PrayerAsrConvention.majority,
  PrayerPolarPolicy polarPolicy = PrayerPolarPolicy.unavailable,
  Map<PrayerEvent, int> adjustments = const {},
}) => PrayerCalculationRequest(
  date: PrayerCivilDate(2026, 3, 21),
  latitude: latitude,
  longitude: longitude,
  timezoneId: zone,
  profile: PrayerCalculationProfile(
    method: PrayerMethod.karachi,
    highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
    asrConvention: asr,
    polarPolicy: polarPolicy,
    adjustments: adjustments,
  ),
);

PrayerCalculationRequest _mwl(
  PrayerCivilDate date, {
  double latitude = 69.6492,
  double longitude = 18.9553,
  String zone = 'Europe/Oslo',
  PrayerMethod method = PrayerMethod.muslimWorldLeague,
  PrayerHighLatitudeRule rule = PrayerHighLatitudeRule.middleOfTheNight,
  PrayerPolarPolicy policy = PrayerPolarPolicy.unavailable,
  Map<PrayerEvent, int> adjustments = const {},
}) => PrayerCalculationRequest(
  date: date,
  latitude: latitude,
  longitude: longitude,
  timezoneId: zone,
  profile: PrayerCalculationProfile(
    method: method,
    highLatitudeRule: rule,
    polarPolicy: policy,
    adjustments: adjustments,
  ),
);

AdhanSolarEventProbe _probe(
  PrayerCalculationRequest request,
  DateTime carrier,
) => AdhanSolarEventProbe(
  carrier,
  adhan.Coordinates(request.latitude, request.longitude),
);

PrayerCalculationRequest _mecca({
  bool isRamadan = false,
  Map<PrayerEvent, int> adjustments = const {},
}) => PrayerCalculationRequest(
  date: PrayerCivilDate(2016, 1, 5),
  latitude: 21.427009,
  longitude: 39.828685,
  timezoneId: 'Asia/Riyadh',
  profile: PrayerCalculationProfile(
    method: PrayerMethod.ummAlQura,
    highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
    isRamadan: isRamadan,
    adjustments: adjustments,
  ),
);

PrayerDaySchedule _schedule(
  PrayerCalculationEngine engine,
  PrayerCalculationRequest request,
) {
  final result = engine.calculate(request);
  expect(
    result.status,
    PrayerCalculationStatus.calculated,
    reason: '${result.failure}',
  );
  expect(result.failure, isNull);
  expect(result.schedule, isNotNull);
  return result.schedule!;
}

void _expectFailure(
  PrayerCalculationResult result,
  PrayerCalculationStatus status,
  PrayerCalculationFailure failure,
) {
  expect(result.status, status);
  expect(result.failure, failure);
  expect(result.schedule, isNull);
}

void main() {
  late PrayerTimezoneDatabase database;
  late PrayerCalculationEngine engine;

  setUpAll(() {
    database = PrayerTimezoneDatabase();
    engine = AdhanPrayerCalculationEngine(timezoneDatabase: database);
  });

  // Exact-release characterization from P0-FINAL-01 (adhan_dart 2.0.2).
  // The model Asr references separately use the USNO approximate solar
  // equations and Pray Times' shadow definition. No authority timetable is
  // implied by these fixtures or the model comparison tolerance.
  final fixtures = [
    (
      name: 'Cairo',
      request: PrayerCalculationRequest(
        date: PrayerCivilDate(2020, 1, 1),
        latitude: 30.028703,
        longitude: 31.249528,
        timezoneId: 'Africa/Cairo',
        profile: PrayerCalculationProfile(
          method: PrayerMethod.egyptian,
          highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
        ),
      ),
      date: '2020-01-01',
      offset: '+02:00',
      times: [
        '05:18:17',
        '06:50:48',
        '11:59:17',
        '14:47:21',
        '17:05:51',
        '18:28:45',
      ],
      modelAsr: '14:47:13',
    ),
    (
      name: 'Mecca',
      request: _mecca(),
      date: '2016-01-05',
      offset: '+03:00',
      times: [
        '05:38:15',
        '06:59:31',
        '12:25:48',
        '15:31:13',
        '17:52:10',
        '19:22:10',
      ],
      modelAsr: '15:31:04',
    ),
    (
      name: 'Karachi',
      request: _karachi(),
      date: '2026-03-21',
      offset: '+05:00',
      times: [
        '05:19:20',
        '06:35:16',
        '12:40:12',
        '16:05:56',
        '18:43:30',
        '19:59:34',
      ],
      modelAsr: '16:05:39',
    ),
    (
      name: 'Sydney',
      request: PrayerCalculationRequest(
        date: PrayerCivilDate(2026, 4, 4),
        latitude: -33.8688,
        longitude: 151.2093,
        timezoneId: 'Australia/Sydney',
        profile: PrayerCalculationProfile(
          method: PrayerMethod.muslimWorldLeague,
          highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
        ),
      ),
      date: '2026-04-04',
      offset: '+11:00',
      times: [
        '05:46:22',
        '07:09:15',
        '12:59:15',
        '16:16:20',
        '18:46:45',
        '20:04:40',
      ],
      modelAsr: '16:16:28',
    ),
  ];

  for (final fixture in fixtures) {
    test('${fixture.name} matches each exact UTC fixture and raw sunset', () {
      final schedule = _schedule(engine, fixture.request);
      expect(schedule.date, fixture.request.date);
      expect(schedule.timezoneId, fixture.request.timezoneId);
      expect(schedule.profile, same(fixture.request.profile));
      expect(schedule.eventsUtc.keys, unorderedEquals(PrayerEvent.values));

      DateTime? previous;
      for (final event in PrayerEvent.values) {
        final time = fixture.times[event.index];
        final expected = DateTime.parse(
          '${fixture.date}T$time${fixture.offset}',
        );
        final actual = schedule.timeFor(event);
        expect(actual, expected, reason: event.name);
        expect(actual.isUtc, isTrue);
        expect(actual.millisecond, 0);
        expect(actual.microsecond, 0);
        if (previous != null) {
          expect(actual.isAfter(previous), isTrue);
        }
        previous = actual;
      }
      expect(schedule.rawSunsetUtc, schedule.timeFor(PrayerEvent.maghrib));
      expect(schedule.rawSunsetUtc.isUtc, isTrue);
      expect(
        schedule.rawSunsetUtc.isAfter(schedule.timeFor(PrayerEvent.dhuhr)),
        isTrue,
      );
      expect(
        schedule.rawSunsetUtc.isBefore(schedule.timeFor(PrayerEvent.isha)),
        isTrue,
      );
    });

    test(
      '${fixture.name} Asr agrees with the approximate solar model within 180 s',
      () {
        final schedule = _schedule(engine, fixture.request);
        final expected = DateTime.parse(
          '${fixture.date}T${fixture.modelAsr}${fixture.offset}',
        );
        final delta = schedule
            .timeFor(PrayerEvent.asr)
            .difference(expected)
            .abs();
        expect(delta.inMilliseconds, lessThanOrEqualTo(180000));
      },
    );
  }

  test('Sydney Fajr falls on the previous UTC date', () {
    final schedule = _schedule(engine, fixtures.last.request);
    expect(
      schedule.timeFor(PrayerEvent.fajr),
      DateTime.utc(2026, 4, 3, 18, 46, 22),
    );
  });

  test('Karachi default majority and explicit Hanafi change only Asr', () {
    final defaultProfile = PrayerCalculationProfile(
      method: PrayerMethod.karachi,
      highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
    );
    expect(defaultProfile.asrConvention, PrayerAsrConvention.majority);
    final majority = _schedule(engine, _karachi());
    final hanafi = _schedule(engine, _karachi(asr: PrayerAsrConvention.hanafi));
    for (final event in PrayerEvent.values.where(
      (event) => event != PrayerEvent.asr,
    )) {
      expect(
        hanafi.timeFor(event),
        majority.timeFor(event),
        reason: event.name,
      );
    }
    expect(hanafi.rawSunsetUtc, majority.rawSunsetUtc);
    expect(
      majority.timeFor(PrayerEvent.asr),
      DateTime.utc(2026, 3, 21, 11, 5, 56),
    );
    expect(
      hanafi.timeFor(PrayerEvent.asr),
      DateTime.utc(2026, 3, 21, 12, 1, 48),
    );

    // P0-FINAL-01's independent approximate solar model for factor 2.
    final approximateModel = DateTime.parse('2026-03-21T17:01:41.764+05:00');
    expect(
      hanafi
          .timeFor(PrayerEvent.asr)
          .difference(approximateModel)
          .abs()
          .inMilliseconds,
      lessThanOrEqualTo(180000),
    );
  });

  test(
    'Moonsighting Committee keeps preset offsets and accepts an explicit rule',
    () {
      // P0-FINAL-01 London exact-release fixture.
      final request = PrayerCalculationRequest(
        date: PrayerCivilDate(2016, 6, 1),
        latitude: 51.507194,
        longitude: -0.116711,
        timezoneId: 'Europe/London',
        profile: PrayerCalculationProfile(
          method: PrayerMethod.moonsightingCommittee,
          highLatitudeRule: PrayerHighLatitudeRule.twilightAngle,
          asrConvention: PrayerAsrConvention.hanafi,
        ),
      );
      final schedule = _schedule(engine, request);
      expect(
        schedule.timeFor(PrayerEvent.asr),
        DateTime.utc(2016, 6, 1, 17, 31, 23),
      );
      expect(
        schedule.timeFor(PrayerEvent.maghrib).difference(schedule.rawSunsetUtc),
        const Duration(minutes: 3),
      );
    },
  );

  test(
    'copies adjustment maps and never leaks parameter changes between calls',
    () {
      final offsets = {PrayerEvent.dhuhr: 3, PrayerEvent.sunrise: -4};
      final request = _karachi(
        asr: PrayerAsrConvention.hanafi,
        adjustments: offsets,
      );
      final before = _schedule(engine, _karachi());
      offsets.clear();
      offsets[PrayerEvent.dhuhr] = 59;
      final adjusted = _schedule(engine, request);
      expect(adjusted.profile.adjustments, {
        PrayerEvent.dhuhr: 3,
        PrayerEvent.sunrise: -4,
      });
      expect(
        () => adjusted.profile.adjustments.clear(),
        throwsUnsupportedError,
      );
      expect(() => adjusted.eventsUtc.clear(), throwsUnsupportedError);
      expect(
        adjusted
            .timeFor(PrayerEvent.dhuhr)
            .difference(before.timeFor(PrayerEvent.dhuhr)),
        const Duration(minutes: 3),
      );
      expect(
        adjusted
            .timeFor(PrayerEvent.sunrise)
            .difference(before.timeFor(PrayerEvent.sunrise)),
        const Duration(minutes: -4),
      );

      final after = _schedule(engine, _karachi());
      expect(after.eventsUtc, before.eventsUtc);
      expect(after.rawSunsetUtc, before.rawSunsetUtc);
      expect(after.profile.asrConvention, PrayerAsrConvention.majority);
    },
  );

  test(
    'schedule copies the complete map and rejects missing or local instants',
    () {
      final baseline = _schedule(engine, _karachi());
      final times = Map<PrayerEvent, DateTime>.of(baseline.eventsUtc);
      PrayerDaySchedule fromTimes() => PrayerDaySchedule(
        date: baseline.date,
        timezoneId: baseline.timezoneId,
        profile: baseline.profile,
        eventsUtc: times,
        eventProvenance: baseline.eventProvenance,
        rawSunsetUtc: baseline.rawSunsetUtc,
        rawSunsetProvenance: baseline.rawSunsetProvenance,
      );
      final copy = fromTimes();
      times.remove(PrayerEvent.fajr);
      expect(copy.eventsUtc, baseline.eventsUtc);
      expect(fromTimes, throwsArgumentError);
      times[PrayerEvent.fajr] = DateTime(2026, 3, 21, 5);
      expect(fromTimes, throwsArgumentError);
    },
  );

  test(
    'Umm al-Qura applies 90 or 120 minutes after unadjusted sunset, then offsets',
    () {
      final normal = _schedule(engine, _mecca());
      final ramadan = _schedule(engine, _mecca(isRamadan: true));
      const offsets = {
        PrayerEvent.maghrib: 5,
        PrayerEvent.sunrise: 3,
        PrayerEvent.isha: 31,
      };
      final withOffsets = _schedule(engine, _mecca(adjustments: offsets));
      final ramadanWithOffsets = _schedule(
        engine,
        _mecca(isRamadan: true, adjustments: offsets),
      );
      for (final schedule in [
        normal,
        ramadan,
        withOffsets,
        ramadanWithOffsets,
      ]) {
        expect(
          schedule.eventProvenance[PrayerEvent.isha]!.basis,
          PrayerEventBasis.fixedInterval,
        );
        expect(
          schedule.eventProvenance[PrayerEvent.maghrib]!.basis,
          PrayerEventBasis.astronomical,
        );
        expect(schedule.hasEstimatedEvents, isFalse);
        expect(schedule.actualLocationRawSunsetUtc, schedule.rawSunsetUtc);
      }
      final negative = _schedule(
        engine,
        _mecca(isRamadan: true, adjustments: const {PrayerEvent.isha: -6}),
      );
      expect(
        negative.timeFor(PrayerEvent.isha),
        normal.rawSunsetUtc.add(const Duration(minutes: 114)),
      );

      expect(
        normal.timeFor(PrayerEvent.isha),
        normal.rawSunsetUtc.add(const Duration(minutes: 90)),
      );
      expect(
        ramadan.timeFor(PrayerEvent.isha),
        normal.rawSunsetUtc.add(const Duration(minutes: 120)),
      );
      for (final schedule in [withOffsets, ramadanWithOffsets]) {
        expect(schedule.rawSunsetUtc, normal.rawSunsetUtc);
        expect(
          schedule.timeFor(PrayerEvent.maghrib),
          normal.rawSunsetUtc.add(const Duration(minutes: 5)),
        );
        expect(
          schedule.timeFor(PrayerEvent.sunrise),
          normal.timeFor(PrayerEvent.sunrise).add(const Duration(minutes: 3)),
        );
      }
      expect(
        withOffsets.timeFor(PrayerEvent.isha),
        normal.rawSunsetUtc.add(const Duration(minutes: 121)),
      );
      expect(
        ramadanWithOffsets.timeFor(PrayerEvent.isha),
        normal.rawSunsetUtc.add(const Duration(minutes: 151)),
      );
    },
  );

  test(
    'validates both inclusive offset endpoints and negative adjustments',
    () {
      final base = _schedule(engine, _karachi());
      final offsets = _schedule(
        engine,
        _karachi(
          adjustments: const {PrayerEvent.fajr: -60, PrayerEvent.isha: 60},
        ),
      );
      expect(
        offsets.timeFor(PrayerEvent.fajr),
        base.timeFor(PrayerEvent.fajr).subtract(const Duration(hours: 1)),
      );
      expect(
        offsets.timeFor(PrayerEvent.isha),
        base.timeFor(PrayerEvent.isha).add(const Duration(hours: 1)),
      );
    },
  );

  test(
    'coordinates outside the bounds, NaN and infinities return typed failures',
    () {
      for (final latitude in [
        90.001,
        -90.001,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        _expectFailure(
          engine.calculate(_karachi(latitude: latitude)),
          PrayerCalculationStatus.invalidInput,
          PrayerCalculationFailure.invalidCoordinates,
        );
      }
      for (final longitude in [
        180.001,
        -180.001,
        double.nan,
        double.infinity,
        double.negativeInfinity,
      ]) {
        _expectFailure(
          engine.calculate(_karachi(longitude: longitude)),
          PrayerCalculationStatus.invalidInput,
          PrayerCalculationFailure.invalidCoordinates,
        );
      }

      for (final longitude in [-180.0, 180.0]) {
        expect(
          engine.calculate(_karachi(latitude: 0, longitude: longitude)).failure,
          isNot(PrayerCalculationFailure.invalidCoordinates),
        );
      }
      for (final latitude in [-90.0, 90.0]) {
        _expectFailure(
          engine.calculate(_karachi(latitude: latitude)),
          PrayerCalculationStatus.unavailable,
          PrayerCalculationFailure.missingSolarAnchor,
        );
      }
    },
  );

  test('blank, unknown and altered timezone IDs return typed failures', () {
    for (final zone in [
      '',
      '   ',
      'Invalid/Timezone',
      'Asia/karachi',
      'Asia/Karachi ',
    ]) {
      _expectFailure(
        engine.calculate(_karachi(zone: zone)),
        PrayerCalculationStatus.invalidInput,
        PrayerCalculationFailure.invalidTimezone,
      );
    }
  });

  test('offsets beyond plus or minus 60 return typed failures', () {
    for (final minutes in [-61, 61, -0x7fffffffffffffff - 1]) {
      _expectFailure(
        engine.calculate(_karachi(adjustments: {PrayerEvent.fajr: minutes})),
        PrayerCalculationStatus.invalidInput,
        PrayerCalculationFailure.invalidAdjustment,
      );
    }
  });

  test('rejects out-of-order events rather than sorting user adjustments', () {
    final request = _karachi(
      adjustments: const {PrayerEvent.fajr: 60, PrayerEvent.sunrise: -60},
    );
    _expectFailure(
      engine.calculate(request),
      PrayerCalculationStatus.unavailable,
      PrayerCalculationFailure.invalidEventSequence,
    );
  });

  test('rejects events outside their requested named-zone civil day', () {
    _expectFailure(
      engine.calculate(_karachi(zone: 'Pacific/Honolulu')),
      PrayerCalculationStatus.unavailable,
      PrayerCalculationFailure.invalidEventSequence,
    );
  });

  test(
    'calculates Cairo April 23 and 24 independently across midnight DST',
    () {
      PrayerCalculationRequest cairo(int day) => PrayerCalculationRequest(
        date: PrayerCivilDate(2026, 4, day),
        latitude: 30.028703,
        longitude: 31.249528,
        timezoneId: 'Africa/Cairo',
        profile: PrayerCalculationProfile(
          method: PrayerMethod.egyptian,
          highLatitudeRule: PrayerHighLatitudeRule.middleOfTheNight,
        ),
      );

      final first = _schedule(engine, cairo(23));
      final second = _schedule(engine, cairo(24));
      for (final schedule in [first, second]) {
        for (final instant in [
          ...schedule.eventsUtc.values,
          schedule.rawSunsetUtc,
        ]) {
          expect(
            database.localDateCarrier(schedule.timezoneId, instant),
            schedule.date.toUtcDateCarrier(),
          );
        }
      }
      final nextFajr = second.timeFor(PrayerEvent.fajr);
      // Rounded local Fajr example from P0-FINAL-01, with the +03 DST offset.
      final expected = DateTime.parse('2026-04-24T04:46:00+03:00');
      expect(
        nextFajr.difference(expected).abs(),
        lessThanOrEqualTo(const Duration(seconds: 60)),
      );
      expect(
        nextFajr,
        isNot(first.timeFor(PrayerEvent.fajr).add(const Duration(days: 1))),
      );
      expect(nextFajr.millisecond, 0);
      expect(nextFajr.microsecond, 0);
    },
  );

  test(
    'missing Tromsø rise/set fails at both solstices and permits explicit reference',
    () {
      for (final month in [6, 12]) {
        final date = PrayerCivilDate(2026, month, 21);
        final request = _mwl(date);
        final probe = _probe(request, date.toUtcDateCarrier());
        expect(probe.sunrise.status, AdhanCrossingStatus.missing);
        expect(probe.sunset.status, AdhanCrossingStatus.missing);
        _expectFailure(
          engine.calculate(request),
          PrayerCalculationStatus.unavailable,
          PrayerCalculationFailure.missingSolarAnchor,
        );
        final reference = _schedule(
          engine,
          _mwl(date, policy: PrayerPolarPolicy.referenceLatitude48),
        );
        final sameLatitude = _schedule(engine, _mwl(date, latitude: 48.0));
        expect(reference.date, date);
        expect(reference.eventsUtc, sameLatitude.eventsUtc);
        expect(reference.rawSunsetUtc, sameLatitude.rawSunsetUtc);
        expect(reference.actualLocationRawSunsetUtc, isNull);
        expect(reference.hasEstimatedEvents, isTrue);
        for (final provenance in [
          ...reference.eventProvenance.values,
          reference.rawSunsetProvenance,
        ]) {
          expect(provenance.basis, PrayerEventBasis.referenceLatitudeEstimate);
          expect(provenance.referenceLatitude, 48.0);
          expect(provenance.isEstimated, isTrue);
        }
        DateTime? previous;
        for (final instant in reference.eventsUtc.values) {
          expect(instant.isUtc, isTrue);
          expect(database.civilDateAtUtc(instant, request.timezoneId), date);
          if (previous != null) expect(instant.isAfter(previous), isTrue);
          previous = instant;
        }
      }
    },
  );

  test(
    'both hemispheres calculate at and beyond 65 degrees when anchors exist',
    () {
      final date = PrayerCivilDate(2026, 3, 21);
      for (final latitude in [65.0, -65.0, -66.0, -69.6492, 69.6492]) {
        final zone = latitude > 0 ? 'Europe/Oslo' : 'Etc/GMT-1';
        final request = _mwl(date, latitude: latitude, zone: zone);
        final result = _schedule(engine, request);
        final probe = _probe(request, date.toUtcDateCarrier());
        final optIn = _schedule(
          engine,
          _mwl(
            date,
            latitude: latitude,
            zone: zone,
            policy: PrayerPolarPolicy.referenceLatitude48,
          ),
        );
        expect(result.actualLocationRawSunsetUtc, probe.sunset.instantUtc);
        expect(result.timeFor(PrayerEvent.sunrise), probe.sunrise.instantUtc);
        expect(
          result.timeFor(PrayerEvent.fajr),
          probe.angleCrossing(-18, evening: false).instantUtc,
        );
        expect(
          result.timeFor(PrayerEvent.isha),
          probe.angleCrossing(-17, evening: true).instantUtc,
        );
        expect(optIn.eventsUtc, result.eventsUtc);
        expect(optIn.rawSunsetUtc, result.rawSunsetUtc);
        for (final schedule in [result, optIn]) {
          expect(
            schedule.eventProvenance.values.map((p) => p.basis),
            everyElement(PrayerEventBasis.astronomical),
          );
          expect(schedule.hasEstimatedEvents, isFalse);
        }
      }
    },
  );

  test(
    'Oslo summer preserves exact seventh-of-night estimates with missing angles',
    () {
      final request = PrayerCalculationRequest(
        date: PrayerCivilDate(2026, 6, 21),
        latitude: 59.9139,
        longitude: 10.7522,
        timezoneId: 'Europe/Oslo',
        profile: PrayerCalculationProfile(
          method: PrayerMethod.muslimWorldLeague,
          highLatitudeRule: PrayerHighLatitudeRule.seventhOfTheNight,
        ),
      );
      final schedule = _schedule(engine, request);
      expect(
        schedule.timeFor(PrayerEvent.fajr),
        DateTime.utc(2026, 6, 21, 1, 9, 25),
      );
      expect(
        schedule.timeFor(PrayerEvent.isha),
        DateTime.utc(2026, 6, 21, 21, 28, 11),
      );
      expect(schedule.rawSunsetUtc, DateTime.utc(2026, 6, 21, 20, 43, 53));
      expect(schedule.hasEstimatedEvents, isTrue);
      for (final instant in schedule.eventsUtc.values) {
        expect(
          database.localDateCarrier(request.timezoneId, instant),
          request.date.toUtcDateCarrier(),
        );
      }
    },
  );

  test('Isha may extend into the next named civil day', () {
    final request = PrayerCalculationRequest(
      date: PrayerCivilDate(2026, 6, 21),
      latitude: 59.9139,
      longitude: 10.7522,
      timezoneId: 'Europe/Oslo',
      profile: PrayerCalculationProfile(
        method: PrayerMethod.muslimWorldLeague,
        highLatitudeRule: PrayerHighLatitudeRule.seventhOfTheNight,
        adjustments: const {PrayerEvent.isha: 60},
      ),
    );
    final schedule = _schedule(engine, request);
    expect(
      database.localDateCarrier(
        request.timezoneId,
        schedule.timeFor(PrayerEvent.isha),
      ),
      DateTime.utc(2026, 6, 22),
    );
    expect(
      database.localDateCarrier(request.timezoneId, schedule.rawSunsetUtc),
      DateTime.utc(2026, 6, 21),
    );
  });

  test('repeating the same explicit input reproduces every schedule field', () {
    final request = fixtures.last.request;
    final first = _schedule(engine, request);
    final second = _schedule(engine, request);
    expect(second.date, first.date);
    expect(second.timezoneId, first.timezoneId);
    expect(second.profile, same(first.profile));
    expect(second.eventsUtc, first.eventsUtc);
    expect(second.rawSunsetUtc, first.rawSunsetUtc);
  });

  test('Cairo offsets are applied once to verified astronomical twilight', () {
    final original = fixtures.first.request;
    final day = _mwl(
      original.date,
      latitude: original.latitude,
      longitude: original.longitude,
      zone: original.timezoneId,
      method: PrayerMethod.egyptian,
      policy: PrayerPolarPolicy.referenceLatitude48,
      adjustments: const {
        PrayerEvent.fajr: -5,
        PrayerEvent.isha: 7,
        PrayerEvent.dhuhr: -2,
      },
    );
    final schedule = _schedule(engine, day);
    final raw = _probe(day, day.date.toUtcDateCarrier());
    final base = _schedule(engine, original);
    expect(
      schedule.timeFor(PrayerEvent.fajr),
      raw
          .angleCrossing(-19.5, evening: false)
          .instantUtc!
          .subtract(const Duration(minutes: 5)),
    );
    expect(
      schedule.timeFor(PrayerEvent.isha),
      raw
          .angleCrossing(-17.5, evening: true)
          .instantUtc!
          .add(const Duration(minutes: 7)),
    );
    expect(
      schedule.timeFor(PrayerEvent.dhuhr),
      base.timeFor(PrayerEvent.dhuhr).subtract(const Duration(minutes: 2)),
    );
    expect(schedule.rawSunsetUtc, base.rawSunsetUtc);
    expect(
      schedule.eventProvenance.values.map((p) => p.basis),
      everyElement(PrayerEventBasis.astronomical),
    );
  });

  test('Oslo twilight uses each selected night fraction with no surrogate', () {
    final date = PrayerCivilDate(2026, 6, 21);
    for (final (rule, fajrFraction, ishaFraction) in [
      (PrayerHighLatitudeRule.middleOfTheNight, 0.5, 0.5),
      (PrayerHighLatitudeRule.seventhOfTheNight, 1 / 7, 1 / 7),
      (PrayerHighLatitudeRule.twilightAngle, 18 / 60, 17 / 60),
    ]) {
      final day = _mwl(
        date,
        latitude: 59.9139,
        longitude: 10.7522,
        rule: rule,
        policy: PrayerPolarPolicy.referenceLatitude48,
      );
      final schedule = _schedule(engine, day);
      final probe = _probe(day, date.toUtcDateCarrier());
      expect(
        probe.angleCrossing(-18, evening: false).status,
        AdhanCrossingStatus.missing,
      );
      expect(
        probe.angleCrossing(-17, evening: true).status,
        AdhanCrossingStatus.missing,
      );
      final sunset = DateTime.utc(2026, 6, 21, 20, 43, 53);
      final sunrise = DateTime.utc(2026, 6, 21, 1, 53, 43);
      final followingSunrise = DateTime.utc(2026, 6, 22, 1, 53, 57);
      final night = followingSunrise.difference(sunset).inSeconds;
      expect(
        schedule.timeFor(PrayerEvent.fajr),
        sunrise.subtract(Duration(seconds: (night * fajrFraction).round())),
      );
      expect(
        schedule.timeFor(PrayerEvent.isha),
        sunset.add(Duration(seconds: (night * ishaFraction).round())),
      );
      for (final event in [PrayerEvent.fajr, PrayerEvent.isha]) {
        expect(
          schedule.eventProvenance[event]!.basis,
          PrayerEventBasis.twilightEstimate,
        );
        expect(schedule.eventProvenance[event]!.referenceLatitude, isNull);
      }
      expect(schedule.actualLocationRawSunsetUtc, sunset);
    }
  });

  test(
    'London independently verifies missing Fajr and a bound over valid Fajr',
    () {
      for (final (
            date,
            rule,
            rawFajr,
            selectedFajr,
            selectedIsha,
            nextSunrise,
            fraction,
          )
          in [
            (
              PrayerCivilDate(2026, 5, 23),
              PrayerHighLatitudeRule.middleOfTheNight,
              null,
              DateTime.utc(2026, 5, 22, 23, 58, 16),
              DateTime.utc(2026, 5, 23, 23, 9, 7),
              DateTime.utc(2026, 5, 24, 3, 56, 53),
              0.5,
            ),
            (
              PrayerCivilDate(2026, 3, 3),
              PrayerHighLatitudeRule.seventhOfTheNight,
              DateTime.utc(2026, 3, 3, 4, 50, 36),
              DateTime.utc(2026, 3, 3, 4, 50, 45),
              DateTime.utc(2026, 3, 3, 19, 28, 53),
              DateTime.utc(2026, 3, 4, 6, 39, 17),
              1 / 7,
            ),
          ]) {
        final day = _mwl(
          date,
          latitude: 51.5074,
          longitude: -0.1278,
          zone: 'Europe/London',
          rule: rule,
        );
        final probe = _probe(day, date.toUtcDateCarrier());
        final raw = probe.angleCrossing(-18, evening: false);
        expect(
          raw.status,
          rawFajr == null
              ? AdhanCrossingStatus.missing
              : AdhanCrossingStatus.present,
        );
        expect(raw.instantUtc, rawFajr);
        final following = _probe(day, date.addDays(1).toUtcDateCarrier());
        expect(following.sunrise.instantUtc, nextSunrise);
        final seconds =
            (nextSunrise.difference(probe.sunset.instantUtc!).inSeconds *
                    fraction)
                .round();
        final schedule = _schedule(engine, day);
        expect(
          schedule.timeFor(PrayerEvent.fajr),
          probe.sunrise.instantUtc!.subtract(Duration(seconds: seconds)),
        );
        expect(schedule.timeFor(PrayerEvent.fajr), selectedFajr);
        expect(
          schedule.timeFor(PrayerEvent.isha),
          probe.angleCrossing(-17, evening: true).instantUtc,
        );
        expect(schedule.timeFor(PrayerEvent.isha), selectedIsha);
        expect(
          schedule.eventProvenance[PrayerEvent.fajr]!.basis,
          PrayerEventBasis.twilightEstimate,
        );
        expect(
          schedule.eventProvenance[PrayerEvent.isha]!.basis,
          PrayerEventBasis.astronomical,
        );
      }
    },
  );

  test(
    'Moonsighting Committee applies seasonal London and northern Oslo bounds',
    () {
      final date = PrayerCivilDate(2026, 6, 21);
      const londonLatitude = 51.5074;
      final london = _mwl(
        date,
        latitude: londonLatitude,
        longitude: -0.1278,
        zone: 'Europe/London',
        method: PrayerMethod.moonsightingCommittee,
      );
      final schedule = _schedule(engine, london);
      final raw = _probe(london, date.toUtcDateCarrier());
      final n =
          date.toUtcDateCarrier().difference(DateTime.utc(2026)).inDays +
          1 +
          10;
      // The 137 <= n < 183 interpolation in Astronomical.dart, Shafaq.general.
      const morningC = 75 + 32.74 * londonLatitude / 55;
      const morningD = 75 + 48.10 * londonLatitude / 55;
      const eveningC = 75 - 9.21 * londonLatitude / 55;
      const eveningD = 75 + 6.14 * londonLatitude / 55;
      expect(
        raw.angleCrossing(-18, evening: false).status,
        AdhanCrossingStatus.missing,
      );
      expect(
        raw.angleCrossing(-18, evening: true).status,
        AdhanCrossingStatus.missing,
      );
      expect(
        schedule.timeFor(PrayerEvent.fajr),
        raw.sunrise.instantUtc!.subtract(
          Duration(
            seconds: (60 * (morningC + (morningD - morningC) * (n - 137) / 46))
                .round(),
          ),
        ),
      );
      expect(
        schedule.timeFor(PrayerEvent.isha),
        raw.sunset.instantUtc!.add(
          Duration(
            seconds: (60 * (eveningC + (eveningD - eveningC) * (n - 137) / 46))
                .round(),
          ),
        ),
      );
      expect(
        schedule.timeFor(PrayerEvent.maghrib),
        raw.sunset.instantUtc!.add(const Duration(minutes: 3)),
      );
      final oslo = _schedule(
        engine,
        _mwl(
          date,
          latitude: 59.9139,
          longitude: 10.7522,
          method: PrayerMethod.moonsightingCommittee,
          rule: PrayerHighLatitudeRule.twilightAngle,
        ),
      );
      expect(
        oslo.timeFor(PrayerEvent.fajr),
        DateTime.utc(2026, 6, 21, 1, 9, 25),
      );
      expect(
        oslo.timeFor(PrayerEvent.isha),
        DateTime.utc(2026, 6, 21, 21, 28, 11),
      );
      for (final day in [schedule, oslo]) {
        expect(
          day.eventProvenance[PrayerEvent.fajr]!.basis,
          PrayerEventBasis.twilightEstimate,
        );
        expect(
          day.eventProvenance[PrayerEvent.isha]!.basis,
          PrayerEventBasis.twilightEstimate,
        );
      }
    },
  );

  test(
    'a needed adjacent Tromsø cycle can be missing while today has both anchors',
    () {
      final date = PrayerCivilDate(2026, 5, 18);
      final day = _mwl(date);
      final previous = _probe(day, date.addDays(-1).toUtcDateCarrier());
      final current = _probe(day, date.toUtcDateCarrier());
      final next = _probe(day, date.addDays(1).toUtcDateCarrier());
      expect(previous.sunrise.status, AdhanCrossingStatus.present);
      expect(previous.sunset.status, AdhanCrossingStatus.present);
      expect(current.sunrise.instantUtc, DateTime.utc(2026, 5, 17, 22, 52, 9));
      expect(current.sunset.instantUtc, DateTime.utc(2026, 5, 18, 23, 51, 15));
      expect(next.sunrise.status, AdhanCrossingStatus.missing);
      expect(next.sunset.status, AdhanCrossingStatus.missing);
      _expectFailure(
        engine.calculate(day),
        PrayerCalculationStatus.unavailable,
        PrayerCalculationFailure.missingSolarAnchor,
      );
      final reference = _schedule(
        engine,
        _mwl(date, policy: PrayerPolarPolicy.referenceLatitude48),
      );
      expect(reference.rawSunsetProvenance.referenceLatitude, 48.0);
    },
  );

  test(
    'exact poles and southern winter require the signed explicit reference',
    () {
      for (final (latitude, month) in [(90.0, 3), (-90.0, 3), (-69.6492, 6)]) {
        final date = PrayerCivilDate(2026, month, 21);
        final zone = latitude > 0 ? 'Europe/Oslo' : 'Etc/GMT-1';
        _expectFailure(
          engine.calculate(_mwl(date, latitude: latitude, zone: zone)),
          PrayerCalculationStatus.unavailable,
          PrayerCalculationFailure.missingSolarAnchor,
        );
        final schedule = _schedule(
          engine,
          _mwl(
            date,
            latitude: latitude,
            zone: zone,
            policy: PrayerPolarPolicy.referenceLatitude48,
          ),
        );
        final signed = latitude < 0 ? -48.0 : 48.0;
        expect(
          schedule.eventsUtc,
          _schedule(engine, _mwl(date, latitude: signed, zone: zone)).eventsUtc,
        );
        expect(schedule.actualLocationRawSunsetUtc, isNull);
        expect(
          [
            ...schedule.eventProvenance.values,
            schedule.rawSunsetProvenance,
          ].map((p) => p.referenceLatitude),
          everyElement(signed),
        );
      }
    },
  );

  test(
    'reference opt-in preserves typed invalid input, ordering and unverifiable failures',
    () {
      const policy = PrayerPolarPolicy.referenceLatitude48;
      for (final (input, failure) in [
        (
          _karachi(latitude: double.nan, polarPolicy: policy),
          PrayerCalculationFailure.invalidCoordinates,
        ),
        (
          _karachi(longitude: double.infinity, polarPolicy: policy),
          PrayerCalculationFailure.invalidCoordinates,
        ),
        (
          _karachi(latitude: 90, zone: 'Missing/Zone', polarPolicy: policy),
          PrayerCalculationFailure.invalidTimezone,
        ),
        (
          _karachi(
            latitude: 90,
            adjustments: const {PrayerEvent.isha: 61},
            polarPolicy: policy,
          ),
          PrayerCalculationFailure.invalidAdjustment,
        ),
      ]) {
        _expectFailure(
          engine.calculate(input),
          PrayerCalculationStatus.invalidInput,
          failure,
        );
      }
      _expectFailure(
        engine.calculate(
          _karachi(
            adjustments: const {PrayerEvent.fajr: 60, PrayerEvent.sunrise: -60},
            polarPolicy: policy,
          ),
        ),
        PrayerCalculationStatus.unavailable,
        PrayerCalculationFailure.invalidEventSequence,
      );
      final winter = PrayerCivilDate(2026, 1, 16);
      final day = _mwl(winter, policy: policy);
      for (final delta in [-1, 0, 1]) {
        final cycle = _probe(day, winter.addDays(delta).toUtcDateCarrier());
        expect(cycle.sunrise.status, AdhanCrossingStatus.present);
        expect(cycle.sunset.status, AdhanCrossingStatus.present);
      }
      final winterProbe = _probe(day, winter.toUtcDateCarrier());
      final shadow = winterProbe.shadowCrossing(adhan.Madhab.shafi);
      expect(shadow.status, AdhanCrossingStatus.unverifiable);
      expect(shadow.instantUtc, isNull);
      expect(
        winterProbe.sunset.instantUtc,
        DateTime.utc(2026, 1, 16, 11, 35, 54),
      );
      _expectFailure(
        engine.calculate(day),
        PrayerCalculationStatus.unavailable,
        PrayerCalculationFailure.unverifiableEvent,
      );
    },
  );

  test(
    'date line transits own the UTC cycles without translating timestamps',
    () {
      final date = PrayerCivilDate(2026, 3, 21);
      for (final (
            zone,
            latitude,
            longitude,
            utcCarrier,
            rawTransit,
            fajr,
            sunset,
          )
          in [
            (
              'Pacific/Kiritimati',
              1.8721,
              -157.4278,
              DateTime.utc(2026, 3, 20),
              DateTime.utc(2026, 3, 20, 22, 37, 2),
              DateTime.utc(2026, 3, 20, 15, 25, 4),
              DateTime.utc(2026, 3, 21, 4, 40, 19),
            ),
            (
              'Pacific/Honolulu',
              21.3069,
              -157.8583,
              DateTime.utc(2026, 3, 21),
              DateTime.utc(2026, 3, 21, 22, 38, 27),
              DateTime.utc(2026, 3, 21, 15, 20, 21),
              DateTime.utc(2026, 3, 22, 4, 42, 56),
            ),
          ]) {
        final day = _mwl(
          date,
          latitude: latitude,
          longitude: longitude,
          zone: zone,
        );
        final matching = [
          for (final delta in [-1, 0, 1])
            if (database.civilDateAtUtc(
                  _probe(
                    day,
                    date.addDays(delta).toUtcDateCarrier(),
                  ).transitUtc!,
                  zone,
                ) ==
                date)
              date.addDays(delta).toUtcDateCarrier(),
        ];
        expect(matching, [utcCarrier]);
        expect(_probe(day, utcCarrier).transitUtc, rawTransit);
        final schedule = _schedule(engine, day);
        expect(schedule.date, date);
        expect(
          schedule.timeFor(PrayerEvent.dhuhr),
          rawTransit.add(const Duration(minutes: 1)),
        );
        expect(schedule.timeFor(PrayerEvent.fajr), fajr);
        expect(schedule.rawSunsetUtc, sunset);
        for (final instant in [...schedule.eventsUtc.values, sunset]) {
          expect(database.civilDateAtUtc(instant, zone), date);
        }
      }
    },
  );

  test(
    'Apia skips December 30 and associates December 29 and 31 with their transits',
    () {
      const zone = 'Pacific/Apia';
      for (final day in [29, 30, 31]) {
        final date = PrayerCivilDate(2011, 12, day);
        final request = _mwl(
          date,
          latitude: -13.8333,
          longitude: -171.7667,
          zone: zone,
          policy: PrayerPolarPolicy.referenceLatitude48,
        );
        final matches = [
          for (final delta in [-1, 0, 1])
            if (database.civilDateAtUtc(
                  _probe(
                    request,
                    date.addDays(delta).toUtcDateCarrier(),
                  ).transitUtc!,
                  zone,
                ) ==
                date)
              date.addDays(delta).toUtcDateCarrier(),
        ];
        if (day == 30) {
          expect(matches, isEmpty);
          _expectFailure(
            engine.calculate(request),
            PrayerCalculationStatus.unavailable,
            PrayerCalculationFailure.civilDateUnsupported,
          );
        } else {
          final carrierDay = day == 29 ? 29 : 30;
          expect(matches, [DateTime.utc(2011, 12, carrierDay)]);
          final schedule = _schedule(engine, request);
          expect(
            schedule.timeFor(PrayerEvent.dhuhr),
            DateTime.utc(2011, 12, carrierDay, 23, 30, day == 29 ? 10 : 39),
          );
          expect(
            schedule.rawSunsetUtc,
            DateTime.utc(
              2011,
              12,
              day == 29 ? 30 : 31,
              5,
              57,
              day == 29 ? 16 : 41,
            ),
          );
          for (final instant in [
            ...schedule.eventsUtc.values,
            schedule.rawSunsetUtc,
          ]) {
            expect(database.civilDateAtUtc(instant, zone), date);
          }
        }
      }
    },
  );

  test('Kwajalein repeated civil date refuses two valid transit matches', () {
    final date = PrayerCivilDate(1969, 9, 30);
    const zone = 'Pacific/Kwajalein';
    final request = _mwl(
      date,
      latitude: 8.717,
      longitude: -167.733,
      zone: zone,
      policy: PrayerPolarPolicy.referenceLatitude48,
    );
    final matches = [
      for (final delta in [-1, 0, 1])
        if (database.civilDateAtUtc(
              _probe(
                request,
                date.addDays(delta).toUtcDateCarrier(),
              ).transitUtc!,
              zone,
            ) ==
            date)
          date.addDays(delta).toUtcDateCarrier(),
    ];
    expect(matches, [DateTime.utc(1969, 9, 29), DateTime.utc(1969, 9, 30)]);
    _expectFailure(
      engine.calculate(request),
      PrayerCalculationStatus.unavailable,
      PrayerCalculationFailure.civilDateUnsupported,
    );
  });

  test(
    'unrepresentable neighboring UTC carriers fail closed at both boundaries',
    () {
      for (final date in [
        PrayerCivilDate(1900, 1, 1),
        PrayerCivilDate(2100, 12, 31),
      ]) {
        _expectFailure(
          engine.calculate(
            _mwl(
              date,
              latitude: 0,
              longitude: 0,
              zone: 'Etc/UTC',
              policy: PrayerPolarPolicy.referenceLatitude48,
            ),
          ),
          PrayerCalculationStatus.unavailable,
          PrayerCalculationFailure.civilDateUnsupported,
        );
      }
    },
  );

  test(
    'provenance maps are defensive, complete and consistent with raw sunset',
    () {
      final baseline = _schedule(engine, _karachi());
      final provenance = Map<PrayerEvent, PrayerEventProvenance>.of(
        baseline.eventProvenance,
      );
      final actual = baseline.rawSunsetProvenance;
      final north = PrayerEventProvenance(
        PrayerEventBasis.referenceLatitudeEstimate,
        referenceLatitude: 48,
      );
      final south = PrayerEventProvenance(
        PrayerEventBasis.referenceLatitudeEstimate,
        referenceLatitude: -48,
      );
      final twilight = PrayerEventProvenance(PrayerEventBasis.twilightEstimate);
      PrayerDaySchedule build({
        PrayerEventProvenance? sunset,
        PrayerCalculationProfile? profile,
      }) => PrayerDaySchedule(
        date: baseline.date,
        timezoneId: baseline.timezoneId,
        profile: profile ?? baseline.profile,
        eventsUtc: baseline.eventsUtc,
        eventProvenance: provenance,
        rawSunsetUtc: baseline.rawSunsetUtc,
        rawSunsetProvenance: sunset ?? actual,
      );
      final copy = build();
      provenance.remove(PrayerEvent.isha);
      expect(copy.eventProvenance, baseline.eventProvenance);
      expect(build, throwsArgumentError);
      expect(
        () => copy.eventProvenance[PrayerEvent.isha] = twilight,
        throwsUnsupportedError,
      );
      // PrayerEvent has exactly the six keys. A foreign key cannot enter even
      // through an untyped map supplied by a caller.
      final rawMap = <Object, Object?>{
        ...baseline.eventProvenance,
        'extra': twilight,
      };
      expect(
        () => Map<PrayerEvent, PrayerEventProvenance>.from(rawMap),
        throwsA(isA<TypeError>()),
      );
      rawMap.remove('extra');
      rawMap[PrayerEvent.isha] = null;
      expect(
        () => Map<PrayerEvent, PrayerEventProvenance>.from(rawMap),
        throwsA(isA<TypeError>()),
      );
      provenance[PrayerEvent.isha] = twilight;
      expect(build().hasEstimatedEvents, isTrue);
      expect(() => build(sunset: twilight), throwsArgumentError);
      expect(
        () => PrayerEventProvenance(
          PrayerEventBasis.astronomical,
          referenceLatitude: 48,
        ),
        throwsArgumentError,
      );
      for (final invalid in [null, 0.0, double.nan, double.infinity]) {
        expect(
          () => PrayerEventProvenance(
            PrayerEventBasis.referenceLatitudeEstimate,
            referenceLatitude: invalid,
          ),
          throwsArgumentError,
        );
      }
      provenance.updateAll((_, _) => north);
      expect(() => build(sunset: north), throwsArgumentError);
      final optIn = _karachi(
        polarPolicy: PrayerPolarPolicy.referenceLatitude48,
      ).profile;
      expect(
        build(sunset: north, profile: optIn).actualLocationRawSunsetUtc,
        isNull,
      );
      provenance[PrayerEvent.isha] = south;
      expect(() => build(sunset: north, profile: optIn), throwsArgumentError);
    },
  );
}
