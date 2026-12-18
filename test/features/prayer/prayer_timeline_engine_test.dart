import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/prayer/data/adhan_prayer_calculation_engine.dart';
import 'package:tasbeh/features/prayer/data/prayer_timezone_database.dart';
import 'package:tasbeh/features/prayer/domain/prayer_calculation_engine.dart';
import 'package:tasbeh/features/prayer/domain/prayer_calculation_models.dart';
import 'package:tasbeh/features/prayer/domain/prayer_civil_date.dart';
import 'package:tasbeh/features/prayer/domain/prayer_timeline_engine.dart';
import 'package:tasbeh/features/prayer/domain/prayer_timeline_models.dart';

typedef _DailyAnswer =
    PrayerCalculationResult Function(PrayerCalculationRequest);

final class _RecordingDailyEngine implements PrayerCalculationEngine {
  _RecordingDailyEngine([this._answer = _syntheticResult]);

  final _DailyAnswer _answer;
  final requests = <PrayerCalculationRequest>[];

  @override
  PrayerCalculationResult calculate(PrayerCalculationRequest request) {
    requests.add(request);
    return _answer(request);
  }
}

PrayerCalculationRequest _day(
  PrayerCivilDate date, {
  String zone = 'Etc/UTC',
  double latitude = 0,
  double longitude = 0,
  PrayerMethod method = PrayerMethod.muslimWorldLeague,
  PrayerAsrConvention asr = PrayerAsrConvention.majority,
  PrayerHighLatitudeRule rule = PrayerHighLatitudeRule.middleOfTheNight,
  PrayerPolarPolicy polarPolicy = PrayerPolarPolicy.unavailable,
  bool isRamadan = false,
  Map<PrayerEvent, int> adjustments = const {},
}) => PrayerCalculationRequest(
  date: date,
  latitude: latitude,
  longitude: longitude,
  timezoneId: zone,
  profile: PrayerCalculationProfile(
    method: method,
    asrConvention: asr,
    highLatitudeRule: rule,
    polarPolicy: polarPolicy,
    isRamadan: isRamadan,
    adjustments: adjustments,
  ),
);

PrayerTimelineRequest _at(
  PrayerCalculationRequest today,
  DateTime utc, {
  bool previousRamadan = false,
  bool nextRamadan = false,
}) => PrayerTimelineRequest(
  today: today,
  nowUtc: utc,
  previousDayIsRamadan: previousRamadan,
  nextDayIsRamadan: nextRamadan,
);

DateTime _utc(
  PrayerCivilDate date,
  int hour, [
  int minute = 0,
  int second = 0,
]) => DateTime.utc(date.year, date.month, date.day, hour, minute, second);

// These are test-only synthetic schedules with simple UTC hours.
const _fixtureHours = {
  PrayerEvent.fajr: 6,
  PrayerEvent.sunrise: 7,
  PrayerEvent.dhuhr: 12,
  PrayerEvent.asr: 15,
  PrayerEvent.maghrib: 18,
  PrayerEvent.isha: 20,
};

PrayerDaySchedule _syntheticDay(
  PrayerCalculationRequest request, {
  PrayerCivilDate? returnedDate,
  String? returnedZone,
  Map<PrayerEvent, DateTime> times = const {},
  Map<PrayerEvent, PrayerEventProvenance> provenance = const {},
}) => PrayerDaySchedule(
  date: returnedDate ?? request.date,
  timezoneId: returnedZone ?? request.timezoneId,
  profile: request.profile,
  eventsUtc: {
    for (final fixture in _fixtureHours.entries)
      fixture.key: _utc(
        request.date,
        fixture.value,
      ).add(Duration(minutes: request.profile.adjustments[fixture.key] ?? 0)),
    ...times,
  },
  rawSunsetUtc: _utc(request.date, 18),
  rawSunsetProvenance: PrayerEventProvenance(PrayerEventBasis.astronomical),
  eventProvenance: {
    for (final event in PrayerEvent.values)
      event: PrayerEventProvenance(PrayerEventBasis.astronomical),
    ...provenance,
  },
);

PrayerCalculationResult _syntheticResult(PrayerCalculationRequest request) =>
    PrayerCalculationResult.calculated(_syntheticDay(request));

PrayerCivilDate? _utcFixtureResolver(DateTime utc, String zone) =>
    zone == 'Etc/UTC' ? PrayerCivilDate(utc.year, utc.month, utc.day) : null;

PrayerTimelineSnapshot _snapshot(
  PrayerTimelineEngine engine,
  PrayerTimelineRequest request,
) {
  final result = engine.calculate(request);
  expect(
    result.status,
    PrayerTimelineStatus.calculated,
    reason: 'failure=${result.failure}, dailyFailure=${result.dailyFailure}',
  );
  expect(result.failure, isNull);
  expect(result.failedDate, isNull);
  expect(result.dailyFailure, isNull);
  final snapshot = result.snapshot!;
  expect(snapshot.civilDate, request.today.date);
  expect(snapshot.timezoneId, request.today.timezoneId);
  expect(snapshot.nowUtc, request.nowUtc);
  return snapshot;
}

void _expectFailure(
  PrayerTimelineResult result,
  PrayerTimelineStatus status,
  PrayerTimelineFailure failure, {
  PrayerCivilDate? failedDate,
  PrayerCalculationFailure? dailyFailure,
}) {
  expect(result.status, status);
  expect(result.failure, failure);
  expect(result.snapshot, isNull);
  expect(result.failedDate, failedDate);
  expect(result.dailyFailure, dailyFailure);
}

typedef _Event = (PrayerEvent, PrayerCivilDate, DateTime);

_Event _fixture(PrayerCivilDate date, PrayerEvent event) =>
    (event, date, _utc(date, _fixtureHours[event]!));

_Event _event(PrayerTimelineEvent value) =>
    (value.event, value.scheduleDate, value.instantUtc);

void _expectEvents(
  PrayerTimelineSnapshot snapshot, {
  required _Event current,
  required _Event nextEvent,
  _Event? nextPrayer,
}) {
  final obligatory = nextPrayer ?? nextEvent;
  expect(_event(snapshot.currentEvent), current);
  expect(_event(snapshot.nextEvent), nextEvent);
  expect(_event(snapshot.nextPrayer), obligatory);
  expect(
    snapshot.currentEvent.isObligatoryPrayer,
    current.$1 != PrayerEvent.sunrise,
  );
  if (current.$1 == PrayerEvent.sunrise) {
    expect(snapshot.currentPrayer, isNull);
  } else {
    expect(snapshot.currentPrayer, same(snapshot.currentEvent));
  }
  expect(
    snapshot.nextEvent.isObligatoryPrayer,
    nextEvent.$1 != PrayerEvent.sunrise,
  );
  expect(snapshot.nextPrayer.isObligatoryPrayer, isTrue);
  expect(snapshot.untilNextEvent, nextEvent.$3.difference(snapshot.nowUtc));
  expect(snapshot.untilNextPrayer, obligatory.$3.difference(snapshot.nowUtc));
  expect(snapshot.untilNextEvent, greaterThan(Duration.zero));
  expect(snapshot.untilNextPrayer, greaterThan(Duration.zero));
  for (final event in [
    snapshot.currentEvent,
    snapshot.nextEvent,
    snapshot.nextPrayer,
  ]) {
    expect(event.instantUtc.isUtc, isTrue);
  }
}

typedef _Night = (PrayerCivilDate, DateTime, DateTime, DateTime, DateTime);

_Night _night(PrayerNightInterval value) => (
  value.scheduleDate,
  value.startUtc,
  value.midpointUtc,
  value.lastThirdStartUtc,
  value.endUtc,
);

void _expectNight(PrayerNightInterval actual, _Night expected) {
  expect(_night(actual), expected);
  final times = [
    actual.startUtc,
    actual.midpointUtc,
    actual.lastThirdStartUtc,
    actual.endUtc,
  ];
  expect(times.every((instant) => instant.isUtc), isTrue);
  for (var index = 1; index < times.length; index++) {
    expect(times[index].isAfter(times[index - 1]), isTrue);
  }
}

void main() {
  final date = PrayerCivilDate(2026, 3, 21);
  final previousDate = date.addDays(-1);
  final nextDate = date.addDays(1);
  late _RecordingDailyEngine fake;
  late PrayerTimelineEngine fixtureTimeline;
  late PrayerTimezoneDatabase database;
  late AdhanPrayerCalculationEngine adhan;
  late PrayerTimelineEngine realTimeline;

  setUpAll(() {
    database = PrayerTimezoneDatabase();
    adhan = AdhanPrayerCalculationEngine(timezoneDatabase: database);
    realTimeline = PrayerTimelineEngine(
      calculationEngine: adhan,
      resolveCivilDate: database.civilDateAtUtc,
    );
  });

  setUp(() {
    fake = _RecordingDailyEngine();
    fixtureTimeline = PrayerTimelineEngine(
      calculationEngine: fake,
      resolveCivilDate: _utcFixtureResolver,
    );
  });

  group('exact schedule boundaries', () {
    final previousIsha = _fixture(previousDate, PrayerEvent.isha);
    final fajr = _fixture(date, PrayerEvent.fajr);
    final sunrise = _fixture(date, PrayerEvent.sunrise);
    final dhuhr = _fixture(date, PrayerEvent.dhuhr);
    final asr = _fixture(date, PrayerEvent.asr);
    final maghrib = _fixture(date, PrayerEvent.maghrib);
    final isha = _fixture(date, PrayerEvent.isha);
    final nextFajr = _fixture(nextDate, PrayerEvent.fajr);
    const microsecond = Duration(microseconds: 1);
    final cases = [
      ('before Fajr', _utc(date, 5), previousIsha, fajr, fajr),
      (
        'one microsecond before Fajr',
        fajr.$3.subtract(microsecond),
        previousIsha,
        fajr,
        fajr,
      ),
      ('exact Fajr', fajr.$3, fajr, sunrise, dhuhr),
      (
        'one microsecond after Fajr',
        fajr.$3.add(microsecond),
        fajr,
        sunrise,
        dhuhr,
      ),
      ('exact sunrise', sunrise.$3, sunrise, dhuhr, dhuhr),
      ('between sunrise and Dhuhr', _utc(date, 9), sunrise, dhuhr, dhuhr),
      ('exact Dhuhr', dhuhr.$3, dhuhr, asr, asr),
      ('exact Asr', asr.$3, asr, maghrib, maghrib),
      ('exact Maghrib', maghrib.$3, maghrib, isha, isha),
      ('exact Isha', isha.$3, isha, nextFajr, nextFajr),
      ('after Isha', _utc(date, 23), isha, nextFajr, nextFajr),
    ];
    for (final (name, now, current, nextEvent, nextPrayer) in cases) {
      test(name, () {
        final snapshot = _snapshot(fixtureTimeline, _at(_day(date), now));
        _expectEvents(
          snapshot,
          current: current,
          nextEvent: nextEvent,
          nextPrayer: nextPrayer,
        );
        expect(fake.requests.map((request) => request.date), [
          date,
          previousDate,
          nextDate,
        ]);
      });
    }
  });

  test(
    'late Isha owns the previous schedule through the midnight boundary',
    () {
      final lateIsha = _utc(date, 0, 30);
      final timeline = PrayerTimelineEngine(
        calculationEngine: _RecordingDailyEngine((request) {
          final late = request.date == previousDate
              ? {PrayerEvent.isha: lateIsha}
              : const <PrayerEvent, DateTime>{};
          return PrayerCalculationResult.calculated(
            _syntheticDay(request, times: late),
          );
        }),
        resolveCivilDate: _utcFixtureResolver,
      );
      final isha = (PrayerEvent.isha, previousDate, lateIsha);
      final fajr = _fixture(date, PrayerEvent.fajr);
      final sunrise = _fixture(date, PrayerEvent.sunrise);

      _expectEvents(
        _snapshot(
          timeline,
          _at(_day(date), lateIsha.subtract(const Duration(microseconds: 1))),
        ),
        current: _fixture(previousDate, PrayerEvent.maghrib),
        nextEvent: isha,
      );
      for (final now in [
        lateIsha,
        lateIsha.add(const Duration(microseconds: 1)),
      ]) {
        _expectEvents(
          _snapshot(timeline, _at(_day(date), now)),
          current: isha,
          nextEvent: fajr,
        );
      }
      _expectEvents(
        _snapshot(timeline, _at(_day(date), fajr.$3)),
        current: fajr,
        nextEvent: sunrise,
        nextPrayer: _fixture(date, PrayerEvent.dhuhr),
      );
    },
  );

  test('real Oslo after-midnight Isha retains its owning June 21 schedule', () {
    // Characterization of the accepted P1-A calculation with a +60 Isha offset.
    final june21 = PrayerCivilDate(2026, 6, 21);
    final june22 = PrayerCivilDate(2026, 6, 22);
    final day = _day(
      june22,
      zone: 'Europe/Oslo',
      latitude: 59.9139,
      longitude: 10.7522,
      rule: PrayerHighLatitudeRule.seventhOfTheNight,
      adjustments: const {PrayerEvent.isha: 60},
    );
    final ishaUtc = DateTime.utc(2026, 6, 21, 22, 28, 11);
    final isha = (PrayerEvent.isha, june21, ishaUtc);
    final fajr = (
      PrayerEvent.fajr,
      june22,
      DateTime.utc(2026, 6, 22, 1, 9, 38),
    );

    _expectEvents(
      _snapshot(
        realTimeline,
        _at(day, ishaUtc.subtract(const Duration(microseconds: 1))),
      ),
      current: (
        PrayerEvent.maghrib,
        june21,
        DateTime.utc(2026, 6, 21, 20, 43, 53),
      ),
      nextEvent: isha,
    );
    for (final now in [ishaUtc, ishaUtc.add(const Duration(microseconds: 1))]) {
      final snapshot = _snapshot(realTimeline, _at(day, now));
      _expectEvents(snapshot, current: isha, nextEvent: fajr);
      expect(
        snapshot.currentEvent.provenance,
        same(snapshot.previousDay.eventProvenance[PrayerEvent.isha]),
      );
      expect(
        snapshot.nextEvent.provenance,
        same(snapshot.today.eventProvenance[PrayerEvent.fajr]),
      );
      expect(
        snapshot.currentEvent.provenance.basis,
        PrayerEventBasis.twilightEstimate,
      );
      expect(
        snapshot.nextEvent.provenance.basis,
        PrayerEventBasis.twilightEstimate,
      );
      expect(snapshot.hasEstimatedEvents, isTrue);
    }
    final atFajr = _snapshot(realTimeline, _at(day, fajr.$3));
    expect(_event(atFajr.currentEvent), fajr);
    expect(atFajr.nextEvent.event, PrayerEvent.sunrise);
    expect(atFajr.nextPrayer.event, PrayerEvent.dhuhr);
  });

  group('daily calculation and validation order', () {
    test(
      'three independent calls copy the profile and repeat deterministically',
      () {
        final today = _day(
          date,
          latitude: 21.427009,
          longitude: 39.828685,
          method: PrayerMethod.ummAlQura,
          asr: PrayerAsrConvention.hanafi,
          rule: PrayerHighLatitudeRule.twilightAngle,
          isRamadan: true,
          adjustments: const {PrayerEvent.asr: -3, PrayerEvent.maghrib: 5},
        );
        final request = _at(today, _utc(date, 17, 10));
        final first = _snapshot(fixtureTimeline, request);
        final second = _snapshot(fixtureTimeline, request);

        expect(fake.requests, hasLength(6));
        for (final start in [0, 3]) {
          final triplet = fake.requests.sublist(start, start + 3);
          expect(triplet.first, same(today));
          expect(triplet.map((entry) => entry.date), [
            date,
            previousDate,
            nextDate,
          ]);
          expect(triplet.map((entry) => entry.profile.isRamadan), [
            true,
            false,
            false,
          ]);
          for (final entry in triplet) {
            expect(
              (entry.latitude, entry.longitude, entry.timezoneId),
              (today.latitude, today.longitude, today.timezoneId),
            );
            expect(entry.profile.method, today.profile.method);
            expect(entry.profile.asrConvention, today.profile.asrConvention);
            expect(
              entry.profile.highLatitudeRule,
              today.profile.highLatitudeRule,
            );
            expect(entry.profile.adjustments, today.profile.adjustments);
          }
          expect(triplet[1].profile, isNot(same(today.profile)));
          expect(triplet[2].profile, isNot(same(today.profile)));
          expect(
            triplet[1].profile.adjustments,
            isNot(same(today.profile.adjustments)),
          );
          expect(
            triplet[2].profile.adjustments,
            isNot(same(today.profile.adjustments)),
          );
        }

        expect(_event(second.currentEvent), _event(first.currentEvent));
        expect(_event(second.currentPrayer!), _event(first.currentPrayer!));
        expect(_event(second.nextEvent), _event(first.nextEvent));
        expect(_event(second.nextPrayer), _event(first.nextPrayer));
        expect(second.untilNextEvent, first.untilNextEvent);
        expect(second.untilNextPrayer, first.untilNextPrayer);
        expect(_night(second.previousNight), _night(first.previousNight));
        expect(_night(second.tonight), _night(first.tonight));
        expect(second.previousDay.eventsUtc, first.previousDay.eventsUtc);
        expect(second.today.eventsUtc, first.today.eventsUtc);
        expect(second.nextDay.eventsUtc, first.nextDay.eventsUtc);
        expect(second.previousDay.rawSunsetUtc, first.previousDay.rawSunsetUtc);
        expect(second.today.rawSunsetUtc, first.today.rawSunsetUtc);
        expect(second.nextDay.rawSunsetUtc, first.nextDay.rawSunsetUtc);
        expect(today.profile.isRamadan, isTrue);
        expect(today.profile.adjustments, {
          PrayerEvent.asr: -3,
          PrayerEvent.maghrib: 5,
        });
      },
    );

    test('real Umm al-Qura neighbouring flags give 90/120/90 minutes', () {
      // Synthetic explicit flags, independent of the Ramadan calendar.
      final meccaDate = PrayerCivilDate(2016, 1, 5);
      final today = _day(
        meccaDate,
        zone: 'Asia/Riyadh',
        latitude: 21.427009,
        longitude: 39.828685,
        method: PrayerMethod.ummAlQura,
        isRamadan: true,
      );
      final daily = _RecordingDailyEngine(adhan.calculate);
      final timeline = PrayerTimelineEngine(
        calculationEngine: daily,
        resolveCivilDate: database.civilDateAtUtc,
      );
      final snapshot = _snapshot(
        timeline,
        _at(today, DateTime.utc(2016, 1, 5, 15)),
      );
      final days = [snapshot.previousDay, snapshot.today, snapshot.nextDay];
      expect(daily.requests.map((r) => r.date), [
        meccaDate,
        meccaDate.addDays(-1),
        meccaDate.addDays(1),
      ]);
      expect(days.map((s) => s.profile.isRamadan), [false, true, false]);
      expect(
        days.map(
          (s) =>
              s.timeFor(PrayerEvent.isha).difference(s.rawSunsetUtc).inMinutes,
        ),
        [90, 120, 90],
      );
      expect(days.map((s) => s.timeFor(PrayerEvent.isha)), [
        DateTime.utc(2016, 1, 4, 16, 21, 31),
        DateTime.utc(2016, 1, 5, 16, 52, 10),
        DateTime.utc(2016, 1, 6, 16, 22, 50),
      ]);
    });

    for (final (label, failingDate, dailyStatus, reason, expectedCalls) in [
      (
        'today',
        date,
        PrayerTimelineStatus.invalidInput,
        PrayerCalculationFailure.invalidCoordinates,
        [date],
      ),
      (
        'previous',
        previousDate,
        PrayerTimelineStatus.unavailable,
        PrayerCalculationFailure.polarSupportPending,
        [date, previousDate],
      ),
      (
        'next',
        nextDate,
        PrayerTimelineStatus.unavailable,
        PrayerCalculationFailure.computationFailed,
        [date, previousDate, nextDate],
      ),
    ]) {
      test(
        'propagates the first daily failure on $label with its civil date',
        () {
          final daily = _RecordingDailyEngine((request) {
            if (request.date != failingDate) return _syntheticResult(request);
            return dailyStatus == PrayerTimelineStatus.invalidInput
                ? PrayerCalculationResult.invalidInput(reason)
                : PrayerCalculationResult.unavailable(reason);
          });
          final timeline = PrayerTimelineEngine(
            calculationEngine: daily,
            resolveCivilDate: _utcFixtureResolver,
          );
          _expectFailure(
            timeline.calculate(_at(_day(date), _utc(date, 12))),
            dailyStatus,
            PrayerTimelineFailure.dailyCalculationFailed,
            failedDate: failingDate,
            dailyFailure: reason,
          );
          expect(daily.requests.map((r) => r.date), expectedCalls);
        },
      );
    }

    for (final (overlapOwner, affectedDay, minute) in [
      (previousDate, date, 1),
      (date, nextDate, 0),
    ]) {
      test(
        'rejects an overlapping or equal cross-day Isha/Fajr pair at day ${affectedDay.day}',
        () {
          final daily = _RecordingDailyEngine(
            (request) => PrayerCalculationResult.calculated(
              _syntheticDay(
                request,
                times: {
                  if (request.date == overlapOwner)
                    PrayerEvent.isha: _utc(affectedDay, 6, minute),
                },
              ),
            ),
          );
          final timeline = PrayerTimelineEngine(
            calculationEngine: daily,
            resolveCivilDate: _utcFixtureResolver,
          );
          _expectFailure(
            timeline.calculate(_at(_day(date), _utc(date, 12))),
            PrayerTimelineStatus.unavailable,
            PrayerTimelineFailure.invalidCrossDaySequence,
          );
          expect(daily.requests.map((r) => r.date), [
            date,
            previousDate,
            nextDate,
          ]);
        },
      );
    }

    for (final wrongZone in [false, true]) {
      test(
        'rejects a daily response with the wrong ${wrongZone ? 'zone' : 'owner date'}',
        () {
          final daily = _RecordingDailyEngine(
            (request) => PrayerCalculationResult.calculated(
              _syntheticDay(
                request,
                returnedDate: !wrongZone && request.date == previousDate
                    ? date
                    : null,
                returnedZone: wrongZone && request.date == nextDate
                    ? 'Asia/Tokyo'
                    : null,
              ),
            ),
          );
          final timeline = PrayerTimelineEngine(
            calculationEngine: daily,
            resolveCivilDate: _utcFixtureResolver,
          );
          _expectFailure(
            timeline.calculate(_at(_day(date), _utc(date, 12))),
            PrayerTimelineStatus.unavailable,
            PrayerTimelineFailure.invalidCrossDaySequence,
          );
          expect(daily.requests.map((r) => r.date), [
            date,
            previousDate,
            nextDate,
          ]);
        },
      );
    }
  });

  group('schedule-based nights', () {
    test('returns both night fractions and original evening owner dates', () {
      final snapshot = _snapshot(
        fixtureTimeline,
        _at(_day(date), _utc(date, 12)),
      );
      _expectNight(snapshot.previousNight, (
        previousDate,
        _utc(previousDate, 18),
        _utc(date, 0),
        _utc(date, 2),
        _utc(date, 6),
      ));
      _expectNight(snapshot.tonight, (
        date,
        _utc(date, 18),
        _utc(nextDate, 0),
        _utc(nextDate, 2),
        _utc(nextDate, 6),
      ));
    });

    test('floors both fractions of an 11h 00m 01s night', () {
      final daily = _RecordingDailyEngine(
        (request) => PrayerCalculationResult.calculated(
          _syntheticDay(
            request,
            times: {
              if (request.date == nextDate)
                PrayerEvent.fajr: _utc(nextDate, 5, 0, 1),
            },
          ),
        ),
      );
      final timeline = PrayerTimelineEngine(
        calculationEngine: daily,
        resolveCivilDate: _utcFixtureResolver,
      );
      final snapshot = _snapshot(timeline, _at(_day(date), _utc(date, 12)));
      expect(
        snapshot.tonight.endUtc.difference(snapshot.tonight.startUtc),
        const Duration(hours: 11, seconds: 1),
      );
      _expectNight(snapshot.tonight, (
        date,
        _utc(date, 18),
        _utc(date, 23, 30),
        _utc(nextDate, 1, 20),
        _utc(nextDate, 5, 0, 1),
      ));
    });

    test('uses adjusted Maghrib once and leaves raw sunset unchanged', () {
      final now = _utc(date, 12);
      final ordinary = _snapshot(fixtureTimeline, _at(_day(date), now));
      final adjusted = _snapshot(
        fixtureTimeline,
        _at(_day(date, adjustments: const {PrayerEvent.maghrib: 5}), now),
      );
      expect(adjusted.today.rawSunsetUtc, ordinary.today.rawSunsetUtc);
      expect(adjusted.today.rawSunsetUtc, _utc(date, 18));
      _expectNight(adjusted.tonight, (
        date,
        _utc(date, 18, 5),
        _utc(nextDate, 0, 2, 30),
        _utc(nextDate, 2, 1, 40),
        _utc(nextDate, 6),
      ));
      expect(
        adjusted.tonight.startUtc.difference(ordinary.tonight.startUtc),
        const Duration(minutes: 5),
      );
      expect(
        adjusted.tonight.midpointUtc.difference(ordinary.tonight.midpointUtc),
        const Duration(seconds: 150),
      );
      expect(
        adjusted.tonight.lastThirdStartUtc.difference(
          ordinary.tonight.lastThirdStartUtc,
        ),
        const Duration(seconds: 100),
      );
    });

    test(
      'rejects a strictly ordered schedule whose night fractions coincide',
      () {
        final daily = _RecordingDailyEngine(
          (request) => PrayerCalculationResult.calculated(
            _syntheticDay(
              request,
              times: {
                if (request.date == previousDate) ...{
                  PrayerEvent.maghrib: _utc(date, 5, 59, 58),
                  PrayerEvent.isha: _utc(date, 5, 59, 59),
                },
              },
            ),
          ),
        );
        final timeline = PrayerTimelineEngine(
          calculationEngine: daily,
          resolveCivilDate: _utcFixtureResolver,
        );
        _expectFailure(
          timeline.calculate(_at(_day(date), _utc(date, 12))),
          PrayerTimelineStatus.unavailable,
          PrayerTimelineFailure.invalidNightInterval,
        );
      },
    );
  });

  group('named civil dates on the real calculator', () {
    test('Cairo Fajr and elapsed night across the midnight DST gap', () {
      // Fajr instants characterized in P0-FINAL-01 and P1-A.01.
      final april23 = PrayerCivilDate(2026, 4, 23);
      final april24 = PrayerCivilDate(2026, 4, 24);
      PrayerCalculationRequest cairo(PrayerCivilDate value) => _day(
        value,
        zone: 'Africa/Cairo',
        latitude: 30.028703,
        longitude: 31.249528,
        method: PrayerMethod.egyptian,
      );
      final april23Fajr = DateTime.utc(2026, 4, 23, 1, 47, 16);
      final april24Fajr = DateTime.utc(2026, 4, 24, 1, 46);
      final day = _snapshot(
        realTimeline,
        _at(cairo(april23), DateTime.utc(2026, 4, 23, 18)),
      );
      expect(day.today.timeFor(PrayerEvent.fajr), april23Fajr);
      expect(day.nextDay.timeFor(PrayerEvent.fajr), april24Fajr);
      expect(
        adhan.calculate(cairo(april24)).schedule!.timeFor(PrayerEvent.fajr),
        april24Fajr,
      );
      _expectEvents(
        day,
        current: (
          PrayerEvent.isha,
          april23,
          DateTime.utc(2026, 4, 23, 17, 49, 44),
        ),
        nextEvent: (PrayerEvent.fajr, april24, april24Fajr),
      );
      final start = DateTime.utc(2026, 4, 23, 16, 27, 12);
      expect(
        day.tonight.endUtc.difference(day.tonight.startUtc),
        const Duration(hours: 9, minutes: 18, seconds: 48),
      );
      final expected = (
        april23,
        start,
        DateTime.utc(2026, 4, 23, 21, 6, 36),
        DateTime.utc(2026, 4, 23, 22, 39, 44),
        april24Fajr,
      );
      _expectNight(day.tonight, expected);
      final following = _snapshot(
        realTimeline,
        _at(cairo(april24), april24Fajr),
      );
      expect(_event(following.currentEvent), (
        PrayerEvent.fajr,
        april24,
        april24Fajr,
      ));
      _expectNight(following.previousNight, expected);
    });

    test(
      'London repeated 01:30 shares the civil date and keeps distinct countdowns',
      () {
        final day = PrayerCivilDate(2026, 10, 25);
        final request = _day(
          day,
          zone: 'Europe/London',
          latitude: 51.507194,
          longitude: -0.116711,
        );
        final first = _snapshot(
          realTimeline,
          _at(request, DateTime.utc(2026, 10, 25, 0, 30)),
        );
        final second = _snapshot(
          realTimeline,
          _at(request, DateTime.utc(2026, 10, 25, 1, 30)),
        );
        final priorIsha = (
          PrayerEvent.isha,
          day.addDays(-1),
          DateTime.utc(2026, 10, 24, 18, 33, 59),
        );
        final fajr = (
          PrayerEvent.fajr,
          day,
          DateTime.utc(2026, 10, 25, 4, 49, 27),
        );
        _expectEvents(first, current: priorIsha, nextEvent: fajr);
        _expectEvents(second, current: priorIsha, nextEvent: fajr);
        expect(
          first.untilNextPrayer,
          const Duration(hours: 4, minutes: 19, seconds: 27),
        );
        expect(
          second.untilNextPrayer,
          const Duration(hours: 3, minutes: 19, seconds: 27),
        );
        expect(
          first.previousNight.endUtc.difference(first.previousNight.startUtc),
          const Duration(hours: 12, seconds: 45),
        );
        expect(_night(second.previousNight), _night(first.previousNight));
      },
    );

    test(
      'Sydney Fajr before UTC midnight belongs to the next UTC calendar date',
      () {
        final day = PrayerCivilDate(2026, 4, 4);
        final request = _day(
          day,
          zone: 'Australia/Sydney',
          latitude: -33.8688,
          longitude: 151.2093,
        );
        final fajr = DateTime.utc(2026, 4, 3, 18, 46, 22);
        _expectEvents(
          _snapshot(realTimeline, _at(request, fajr)),
          current: (PrayerEvent.fajr, day, fajr),
          nextEvent: (
            PrayerEvent.sunrise,
            day,
            DateTime.utc(2026, 4, 3, 20, 9, 15),
          ),
          nextPrayer: (
            PrayerEvent.dhuhr,
            day,
            DateTime.utc(2026, 4, 4, 1, 59, 15),
          ),
        );
      },
    );

    for (final (label, now, currentDate, previous, next) in [
      (
        'month rollover',
        DateTime.utc(2026, 4, 30, 20),
        PrayerCivilDate(2026, 4, 30),
        PrayerCivilDate(2026, 4, 29),
        PrayerCivilDate(2026, 5, 1),
      ),
      (
        'year rollover',
        DateTime.utc(2026, 12, 31, 20),
        PrayerCivilDate(2026, 12, 31),
        PrayerCivilDate(2026, 12, 30),
        PrayerCivilDate(2027, 1, 1),
      ),
      (
        'leap-day rollover',
        DateTime.utc(2024, 2, 29, 20),
        PrayerCivilDate(2024, 2, 29),
        PrayerCivilDate(2024, 2, 28),
        PrayerCivilDate(2024, 3, 1),
      ),
    ]) {
      test('$label calculates the named civil dates and direct next Fajr', () {
        PrayerCalculationRequest cairo(PrayerCivilDate date) => _day(
          date,
          zone: 'Africa/Cairo',
          latitude: 30.028703,
          longitude: 31.249528,
          method: PrayerMethod.egyptian,
        );
        final snapshot = _snapshot(realTimeline, _at(cairo(currentDate), now));
        final directFajr = adhan
            .calculate(cairo(next))
            .schedule!
            .timeFor(PrayerEvent.fajr);
        expect(snapshot.previousDay.date, previous);
        expect(snapshot.today.date, currentDate);
        expect(snapshot.nextDay.date, next);
        expect(_event(snapshot.nextPrayer), (
          PrayerEvent.fajr,
          next,
          directFajr,
        ));
      });
    }
  });

  group('invalid or unavailable timeline inputs', () {
    test(
      'rejects non-UTC now before resolving a date or making daily calls',
      () {
        final timeline = PrayerTimelineEngine(
          calculationEngine: fake,
          resolveCivilDate: (_, _) => throw StateError('Resolver must not run'),
        );
        _expectFailure(
          timeline.calculate(_at(_day(date), DateTime(2026, 3, 21, 12))),
          PrayerTimelineStatus.invalidInput,
          PrayerTimelineFailure.nonUtcNow,
        );
        expect(fake.requests, isEmpty);
      },
    );

    test(
      'rejects blank, unknown and out-of-range local dates with no daily calls',
      () {
        final timeline = PrayerTimelineEngine(
          calculationEngine: fake,
          resolveCivilDate: database.civilDateAtUtc,
        );
        for (final zone in ['', '  ', 'Mars/Olympus']) {
          _expectFailure(
            timeline.calculate(_at(_day(date, zone: zone), _utc(date, 12))),
            PrayerTimelineStatus.invalidInput,
            PrayerTimelineFailure.invalidTimezone,
          );
        }
        final last = PrayerCivilDate(2100, 12, 31);
        _expectFailure(
          timeline.calculate(
            _at(_day(last, zone: 'Pacific/Kiritimati'), _utc(last, 10)),
          ),
          PrayerTimelineStatus.invalidInput,
          PrayerTimelineFailure.invalidTimezone,
        );
        expect(fake.requests, isEmpty);
      },
    );

    test(
      'rejects today when it matches the UTC date but differs from Sydney civil date',
      () {
        final wrong = PrayerCivilDate(2026, 4, 3);
        final timeline = PrayerTimelineEngine(
          calculationEngine: fake,
          resolveCivilDate: database.civilDateAtUtc,
        );
        _expectFailure(
          timeline.calculate(
            _at(
              _day(wrong, zone: 'Australia/Sydney'),
              DateTime.utc(2026, 4, 3, 18, 46, 22),
            ),
          ),
          PrayerTimelineStatus.invalidInput,
          PrayerTimelineFailure.civilDateMismatch,
        );
        expect(fake.requests, isEmpty);
      },
    );

    test('rejects either civil range endpoint before daily calculations', () {
      for (final boundary in [
        PrayerCivilDate(1900, 1, 1),
        PrayerCivilDate(2100, 12, 31),
      ]) {
        _expectFailure(
          fixtureTimeline.calculate(_at(_day(boundary), _utc(boundary, 12))),
          PrayerTimelineStatus.unavailable,
          PrayerTimelineFailure.adjacentDateOutOfRange,
        );
      }
      expect(fake.requests, isEmpty);
    });

    test(
      'returns unavailable when the three schedules cannot cover the instant',
      () {
        final timeline = PrayerTimelineEngine(
          calculationEngine: fake,
          resolveCivilDate: (_, _) => date,
        );
        for (final now in [_utc(previousDate, 5), _utc(nextDate, 20)]) {
          _expectFailure(
            timeline.calculate(_at(_day(date), now)),
            PrayerTimelineStatus.unavailable,
            PrayerTimelineFailure.eventCoverageUnavailable,
          );
        }
        expect(fake.requests, hasLength(6));
      },
    );

    test(
      'real Apia skipped civil date fails instead of jumping to the next existing date',
      () {
        final dec29 = PrayerCivilDate(2011, 12, 29);
        final dec30 = PrayerCivilDate(2011, 12, 30);
        final daily = _RecordingDailyEngine(adhan.calculate);
        final timeline = PrayerTimelineEngine(
          calculationEngine: daily,
          resolveCivilDate: database.civilDateAtUtc,
        );
        final today = _day(
          dec29,
          zone: 'Pacific/Apia',
          latitude: -13.8333,
          longitude: -171.75,
        );
        _expectFailure(
          timeline.calculate(_at(today, DateTime.utc(2011, 12, 29, 22))),
          PrayerTimelineStatus.unavailable,
          PrayerTimelineFailure.dailyCalculationFailed,
          failedDate: dec30,
          dailyFailure: PrayerCalculationFailure.civilDateUnsupported,
        );
        expect(daily.requests.map((r) => r.date), [
          dec29,
          PrayerCivilDate(2011, 12, 28),
          dec30,
        ]);
      },
    );

    test(
      'real daily invalid coordinates and missing polar anchors keep their reasons',
      () {
        final summer = PrayerCivilDate(2026, 6, 21);
        final daily = _RecordingDailyEngine(adhan.calculate);
        final timeline = PrayerTimelineEngine(
          calculationEngine: daily,
          resolveCivilDate: database.civilDateAtUtc,
        );
        final now = DateTime.utc(2026, 6, 21, 12);
        _expectFailure(
          timeline.calculate(_at(_day(summer, latitude: 91), now)),
          PrayerTimelineStatus.invalidInput,
          PrayerTimelineFailure.dailyCalculationFailed,
          failedDate: summer,
          dailyFailure: PrayerCalculationFailure.invalidCoordinates,
        );
        final tromso = _day(
          summer,
          zone: 'Europe/Oslo',
          latitude: 69.6492,
          longitude: 18.9553,
        );
        _expectFailure(
          timeline.calculate(_at(tromso, now)),
          PrayerTimelineStatus.unavailable,
          PrayerTimelineFailure.dailyCalculationFailed,
          failedDate: summer,
          dailyFailure: PrayerCalculationFailure.missingSolarAnchor,
        );
        expect(daily.requests.map((r) => r.date), [summer, summer]);
      },
    );
  });

  test(
    'reference timeline carries signed provenance through all three days and both nights',
    () {
      final date = PrayerCivilDate(2026, 6, 21);
      final daily = _RecordingDailyEngine(adhan.calculate);
      final timeline = PrayerTimelineEngine(
        calculationEngine: daily,
        resolveCivilDate: database.civilDateAtUtc,
      );
      final today = _day(
        date,
        zone: 'Europe/Oslo',
        latitude: 69.6492,
        longitude: 18.9553,
        rule: PrayerHighLatitudeRule.seventhOfTheNight,
        polarPolicy: PrayerPolarPolicy.referenceLatitude48,
      );
      final isha = DateTime.utc(2026, 6, 21, 19, 55, 37);
      final snapshot = _snapshot(
        timeline,
        _at(today, isha, previousRamadan: true, nextRamadan: true),
      );
      expect(daily.requests.map((r) => r.date), [
        date,
        date.addDays(-1),
        date.addDays(1),
      ]);
      expect(
        daily.requests.map((r) => r.profile.polarPolicy),
        everyElement(PrayerPolarPolicy.referenceLatitude48),
      );
      expect(daily.requests.map((r) => r.profile.isRamadan), [
        false,
        true,
        true,
      ]);
      expect(snapshot.hasEstimatedEvents, isTrue);
      for (final day in [
        snapshot.previousDay,
        snapshot.today,
        snapshot.nextDay,
      ]) {
        expect(day.hasEstimatedEvents, isTrue);
        expect(day.actualLocationRawSunsetUtc, isNull);
        expect(
          [
            ...day.eventProvenance.values,
            day.rawSunsetProvenance,
          ].map((p) => p.referenceLatitude),
          everyElement(48.0),
        );
      }
      expect(_event(snapshot.currentEvent), (PrayerEvent.isha, date, isha));
      expect(_event(snapshot.nextEvent), (
        PrayerEvent.fajr,
        date.addDays(1),
        DateTime.utc(2026, 6, 22, 1, 36, 34),
      ));
      expect(
        snapshot.currentEvent.provenance,
        same(snapshot.today.eventProvenance[PrayerEvent.isha]),
      );
      expect(
        snapshot.nextEvent.provenance,
        same(snapshot.nextDay.eventProvenance[PrayerEvent.fajr]),
      );
      for (final (night, startDay, endDay) in [
        (snapshot.previousNight, snapshot.previousDay, snapshot.today),
        (snapshot.tonight, snapshot.today, snapshot.nextDay),
      ]) {
        expect(
          night.startProvenance,
          same(startDay.eventProvenance[PrayerEvent.maghrib]),
        );
        expect(
          night.endProvenance,
          same(endDay.eventProvenance[PrayerEvent.fajr]),
        );
        expect(night.isEstimated, isTrue);
      }
      expect(
        snapshot.previousNight.startUtc,
        DateTime.utc(2026, 6, 20, 18, 47, 12),
      );
      expect(
        snapshot.previousNight.endUtc,
        DateTime.utc(2026, 6, 21, 1, 36, 22),
      );
      expect(snapshot.tonight.startUtc, DateTime.utc(2026, 6, 21, 18, 47, 26));
      expect(snapshot.tonight.endUtc, DateTime.utc(2026, 6, 22, 1, 36, 34));
      expect(snapshot.tonight.midpointUtc, DateTime.utc(2026, 6, 21, 22, 12));
      expect(
        snapshot.tonight.lastThirdStartUtc,
        DateTime.utc(2026, 6, 21, 23, 20, 11),
      );
    },
  );

  test(
    'an isolated estimate marks its owner and only nights using that endpoint',
    () {
      final date = PrayerCivilDate(2026, 1, 1);
      final estimate = PrayerEventProvenance(PrayerEventBasis.twilightEstimate);
      final fixed = PrayerEventProvenance(PrayerEventBasis.fixedInterval);
      final daily = _RecordingDailyEngine(
        (request) => PrayerCalculationResult.calculated(
          _syntheticDay(
            request,
            provenance: {
              if (request.date == date) PrayerEvent.fajr: estimate,
              if (request.date == date.addDays(-1)) PrayerEvent.isha: fixed,
            },
          ),
        ),
      );
      final timeline = PrayerTimelineEngine(
        calculationEngine: daily,
        resolveCivilDate: _utcFixtureResolver,
      );
      final before = _snapshot(timeline, _at(_day(date), _utc(date, 5)));
      expect(before.hasEstimatedEvents, isTrue);
      expect(before.currentEvent.scheduleDate, date.addDays(-1));
      expect(before.currentEvent.provenance, same(fixed));
      expect(before.nextPrayer.provenance, same(estimate));
      expect(before.previousNight.startProvenance.isEstimated, isFalse);
      expect(before.previousNight.endProvenance, same(estimate));
      expect(before.previousNight.isEstimated, isTrue);
      expect(before.tonight.isEstimated, isFalse);
      final at = _snapshot(timeline, _at(_day(date), _utc(date, 6)));
      expect(at.currentEvent.provenance, same(estimate));
      expect(at.nextEvent.provenance.basis, PrayerEventBasis.astronomical);
    },
  );
}
