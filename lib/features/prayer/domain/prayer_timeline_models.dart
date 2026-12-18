import 'prayer_calculation_models.dart';
import 'prayer_civil_date.dart';

final class PrayerTimelineRequest {
  const PrayerTimelineRequest({
    required this.today,
    required this.nowUtc,
    required this.previousDayIsRamadan,
    required this.nextDayIsRamadan,
  });

  final PrayerCalculationRequest today;
  final DateTime nowUtc;
  final bool previousDayIsRamadan;
  final bool nextDayIsRamadan;
}

final class PrayerTimelineEvent {
  PrayerTimelineEvent({
    required this.event,
    required this.scheduleDate,
    required this.instantUtc,
    required this.provenance,
  }) {
    if (!instantUtc.isUtc) {
      throw ArgumentError.value(instantUtc, 'instantUtc', 'Must be UTC');
    }
  }

  final PrayerEvent event;

  /// The civil date whose schedule supplied this event.
  final PrayerCivilDate scheduleDate;
  final DateTime instantUtc;
  final PrayerEventProvenance provenance;

  bool get isObligatoryPrayer => event != PrayerEvent.sunrise;
}

final class PrayerNightInterval {
  const PrayerNightInterval._({
    required this.scheduleDate,
    required this.startUtc,
    required this.endUtc,
    required this.startProvenance,
    required this.endProvenance,
    required this.midpointUtc,
    required this.lastThirdStartUtc,
  });

  /// Computes the fractions of the schedule's effective Maghrib-to-Fajr
  /// interval, flooring them to whole elapsed seconds.
  static PrayerNightInterval? fromMaghribAndFajr({
    required PrayerCivilDate scheduleDate,
    required DateTime maghribUtc,
    required DateTime fajrUtc,
    required PrayerEventProvenance startProvenance,
    required PrayerEventProvenance endProvenance,
  }) {
    if (!maghribUtc.isUtc || !fajrUtc.isUtc || !fajrUtc.isAfter(maghribUtc)) {
      return null;
    }

    final seconds = fajrUtc.difference(maghribUtc).inSeconds;
    final midpoint = maghribUtc.add(Duration(seconds: seconds ~/ 2));
    final lastThird = maghribUtc.add(Duration(seconds: (2 * seconds) ~/ 3));
    if (!midpoint.isAfter(maghribUtc) ||
        !lastThird.isAfter(midpoint) ||
        !fajrUtc.isAfter(lastThird)) {
      return null;
    }

    return PrayerNightInterval._(
      scheduleDate: scheduleDate,
      startUtc: maghribUtc,
      endUtc: fajrUtc,
      startProvenance: startProvenance,
      endProvenance: endProvenance,
      midpointUtc: midpoint,
      lastThirdStartUtc: lastThird,
    );
  }

  final PrayerCivilDate scheduleDate;
  final DateTime startUtc;
  final DateTime endUtc;
  final PrayerEventProvenance startProvenance;
  final PrayerEventProvenance endProvenance;
  final DateTime midpointUtc;
  final DateTime lastThirdStartUtc;

  bool get isEstimated =>
      startProvenance.isEstimated || endProvenance.isEstimated;
}

/// A schedule lookup at one explicit instant. The current event conveys
/// schedule order and does not determine the religious validity of a prayer.
final class PrayerTimelineSnapshot {
  PrayerTimelineSnapshot({
    required this.civilDate,
    required this.timezoneId,
    required this.nowUtc,
    required this.previousDay,
    required this.today,
    required this.nextDay,
    required this.currentEvent,
    required this.nextEvent,
    required this.nextPrayer,
    required this.previousNight,
    required this.tonight,
  }) : currentPrayer = currentEvent.isObligatoryPrayer ? currentEvent : null,
       untilNextEvent = nextEvent.instantUtc.difference(nowUtc),
       untilNextPrayer = nextPrayer.instantUtc.difference(nowUtc) {
    if (!nowUtc.isUtc ||
        currentEvent.instantUtc.isAfter(nowUtc) ||
        untilNextEvent <= Duration.zero ||
        untilNextPrayer < untilNextEvent ||
        !nextPrayer.isObligatoryPrayer) {
      throw ArgumentError(
        'Timeline events do not match the UTC lookup instant',
      );
    }
  }

  final PrayerCivilDate civilDate;
  final String timezoneId;
  final DateTime nowUtc;
  final PrayerDaySchedule previousDay;
  final PrayerDaySchedule today;
  final PrayerDaySchedule nextDay;
  final PrayerTimelineEvent currentEvent;
  final PrayerTimelineEvent? currentPrayer;
  final PrayerTimelineEvent nextEvent;
  final PrayerTimelineEvent nextPrayer;
  final Duration untilNextEvent;
  final Duration untilNextPrayer;
  final PrayerNightInterval previousNight;
  final PrayerNightInterval tonight;

  bool get hasEstimatedEvents =>
      previousDay.hasEstimatedEvents ||
      today.hasEstimatedEvents ||
      nextDay.hasEstimatedEvents;
}

enum PrayerTimelineStatus { calculated, invalidInput, unavailable }

enum PrayerTimelineFailure {
  nonUtcNow,
  invalidTimezone,
  civilDateMismatch,
  adjacentDateOutOfRange,
  dailyCalculationFailed,
  invalidCrossDaySequence,
  invalidNightInterval,
  eventCoverageUnavailable,
}

final class PrayerTimelineResult {
  const PrayerTimelineResult._(
    this.status, {
    this.snapshot,
    this.failure,
    this.failedDate,
    this.dailyFailure,
  });

  factory PrayerTimelineResult.calculated(PrayerTimelineSnapshot snapshot) =>
      PrayerTimelineResult._(
        PrayerTimelineStatus.calculated,
        snapshot: snapshot,
      );

  factory PrayerTimelineResult.failed(PrayerTimelineFailure failure) {
    final status = switch (failure) {
      PrayerTimelineFailure.nonUtcNow ||
      PrayerTimelineFailure.invalidTimezone ||
      PrayerTimelineFailure.civilDateMismatch =>
        PrayerTimelineStatus.invalidInput,
      PrayerTimelineFailure.adjacentDateOutOfRange ||
      PrayerTimelineFailure.invalidCrossDaySequence ||
      PrayerTimelineFailure.invalidNightInterval ||
      PrayerTimelineFailure.eventCoverageUnavailable =>
        PrayerTimelineStatus.unavailable,
      PrayerTimelineFailure.dailyCalculationFailed => throw ArgumentError(
        'Daily failures require a date and daily result',
      ),
    };
    return PrayerTimelineResult._(status, failure: failure);
  }

  factory PrayerTimelineResult.dailyCalculationFailed({
    required PrayerCivilDate failedDate,
    required PrayerCalculationResult result,
  }) {
    final status = switch (result.status) {
      PrayerCalculationStatus.invalidInput => PrayerTimelineStatus.invalidInput,
      PrayerCalculationStatus.unavailable => PrayerTimelineStatus.unavailable,
      PrayerCalculationStatus.calculated => throw ArgumentError(
        'A calculated day cannot be a daily failure',
      ),
    };
    return PrayerTimelineResult._(
      status,
      failure: PrayerTimelineFailure.dailyCalculationFailed,
      failedDate: failedDate,
      dailyFailure: result.failure,
    );
  }

  final PrayerTimelineStatus status;
  final PrayerTimelineSnapshot? snapshot;
  final PrayerTimelineFailure? failure;
  final PrayerCivilDate? failedDate;
  final PrayerCalculationFailure? dailyFailure;
}
