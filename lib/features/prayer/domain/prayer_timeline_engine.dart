import 'prayer_calculation_engine.dart';
import 'prayer_calculation_models.dart';
import 'prayer_civil_date.dart';
import 'prayer_timeline_models.dart';

typedef PrayerCivilDateResolver =
    PrayerCivilDate? Function(DateTime instantUtc, String timezoneId);

final class PrayerTimelineEngine {
  const PrayerTimelineEngine({
    required PrayerCalculationEngine calculationEngine,
    required PrayerCivilDateResolver resolveCivilDate,
  }) : _calculationEngine = calculationEngine,
       _resolveCivilDate = resolveCivilDate;

  final PrayerCalculationEngine _calculationEngine;
  final PrayerCivilDateResolver _resolveCivilDate;

  PrayerTimelineResult calculate(PrayerTimelineRequest request) {
    final nowUtc = request.nowUtc;
    final todayRequest = request.today;
    final timezoneId = todayRequest.timezoneId;
    if (!nowUtc.isUtc) {
      return PrayerTimelineResult.failed(PrayerTimelineFailure.nonUtcNow);
    }
    final civilDate = _resolveCivilDate(nowUtc, timezoneId);
    if (civilDate == null) {
      // An unknown zone or a local date outside the supported civil range.
      return PrayerTimelineResult.failed(PrayerTimelineFailure.invalidTimezone);
    }
    if (todayRequest.date != civilDate) {
      return PrayerTimelineResult.failed(
        PrayerTimelineFailure.civilDateMismatch,
      );
    }

    final PrayerCivilDate previousDate;
    final PrayerCivilDate nextDate;
    try {
      previousDate = civilDate.addDays(-1);
      nextDate = civilDate.addDays(1);
    } on ArgumentError {
      return PrayerTimelineResult.failed(
        PrayerTimelineFailure.adjacentDateOutOfRange,
      );
    }

    final todayResult = _calculationEngine.calculate(todayRequest);
    final today = todayResult.schedule;
    if (today == null) {
      return PrayerTimelineResult.dailyCalculationFailed(
        failedDate: civilDate,
        result: todayResult,
      );
    }
    final previousResult = _calculationEngine.calculate(
      _adjacentRequest(
        todayRequest,
        previousDate,
        request.previousDayIsRamadan,
      ),
    );
    final previous = previousResult.schedule;
    if (previous == null) {
      return PrayerTimelineResult.dailyCalculationFailed(
        failedDate: previousDate,
        result: previousResult,
      );
    }
    final nextResult = _calculationEngine.calculate(
      _adjacentRequest(todayRequest, nextDate, request.nextDayIsRamadan),
    );
    final next = nextResult.schedule;
    if (next == null) {
      return PrayerTimelineResult.dailyCalculationFailed(
        failedDate: nextDate,
        result: nextResult,
      );
    }

    final days = [previous, today, next];
    if (previous.date != previousDate ||
        today.date != civilDate ||
        next.date != nextDate ||
        days.any((day) => day.timezoneId != timezoneId)) {
      return PrayerTimelineResult.failed(
        PrayerTimelineFailure.invalidCrossDaySequence,
      );
    }

    final events = <PrayerTimelineEvent>[];
    for (final day in days) {
      // The enum is declared in schedule order, Fajr through Isha.
      for (final event in PrayerEvent.values) {
        final instant = day.timeFor(event);
        if (!instant.isUtc ||
            (events.isNotEmpty && !instant.isAfter(events.last.instantUtc))) {
          return PrayerTimelineResult.failed(
            PrayerTimelineFailure.invalidCrossDaySequence,
          );
        }
        events.add(
          PrayerTimelineEvent(
            event: event,
            scheduleDate: day.date,
            instantUtc: instant,
            provenance: day.eventProvenance[event]!,
          ),
        );
      }
    }

    PrayerTimelineEvent? currentEvent;
    PrayerTimelineEvent? nextEvent;
    PrayerTimelineEvent? nextPrayer;
    for (final event in events) {
      if (!event.instantUtc.isAfter(nowUtc)) {
        currentEvent = event;
        continue;
      }
      nextEvent ??= event;
      if (event.isObligatoryPrayer) {
        nextPrayer = event;
        break;
      }
    }
    if (currentEvent == null || nextEvent == null || nextPrayer == null) {
      return PrayerTimelineResult.failed(
        PrayerTimelineFailure.eventCoverageUnavailable,
      );
    }

    final previousNight = PrayerNightInterval.fromMaghribAndFajr(
      scheduleDate: previous.date,
      maghribUtc: previous.timeFor(PrayerEvent.maghrib),
      fajrUtc: today.timeFor(PrayerEvent.fajr),
      startProvenance: previous.eventProvenance[PrayerEvent.maghrib]!,
      endProvenance: today.eventProvenance[PrayerEvent.fajr]!,
    );
    final tonight = PrayerNightInterval.fromMaghribAndFajr(
      scheduleDate: today.date,
      maghribUtc: today.timeFor(PrayerEvent.maghrib),
      fajrUtc: next.timeFor(PrayerEvent.fajr),
      startProvenance: today.eventProvenance[PrayerEvent.maghrib]!,
      endProvenance: next.eventProvenance[PrayerEvent.fajr]!,
    );
    if (previousNight == null || tonight == null) {
      return PrayerTimelineResult.failed(
        PrayerTimelineFailure.invalidNightInterval,
      );
    }

    return PrayerTimelineResult.calculated(
      PrayerTimelineSnapshot(
        civilDate: civilDate,
        timezoneId: timezoneId,
        nowUtc: nowUtc,
        previousDay: previous,
        today: today,
        nextDay: next,
        currentEvent: currentEvent,
        nextEvent: nextEvent,
        nextPrayer: nextPrayer,
        previousNight: previousNight,
        tonight: tonight,
      ),
    );
  }

  static PrayerCalculationRequest _adjacentRequest(
    PrayerCalculationRequest today,
    PrayerCivilDate date,
    bool isRamadan,
  ) => PrayerCalculationRequest(
    date: date,
    latitude: today.latitude,
    longitude: today.longitude,
    timezoneId: today.timezoneId,
    profile: PrayerCalculationProfile(
      method: today.profile.method,
      asrConvention: today.profile.asrConvention,
      highLatitudeRule: today.profile.highLatitudeRule,
      adjustments: today.profile.adjustments,
      isRamadan: isRamadan,
      polarPolicy: today.profile.polarPolicy,
    ),
  );
}
