import 'package:adhan_dart/adhan_dart.dart' as adhan;

import '../domain/prayer_calculation_engine.dart';
import '../domain/prayer_calculation_models.dart';
import '../domain/prayer_civil_date.dart';
import 'adhan_solar_event_probe.dart';
import 'prayer_timezone_database.dart';

final class AdhanPrayerCalculationEngine implements PrayerCalculationEngine {
  AdhanPrayerCalculationEngine({
    required PrayerTimezoneDatabase timezoneDatabase,
  }) : _timezoneDatabase = timezoneDatabase;

  final PrayerTimezoneDatabase _timezoneDatabase;

  @override
  PrayerCalculationResult calculate(PrayerCalculationRequest request) {
    final latitude = request.latitude;
    final longitude = request.longitude;
    if (!latitude.isFinite ||
        !longitude.isFinite ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return PrayerCalculationResult.invalidInput(
        PrayerCalculationFailure.invalidCoordinates,
      );
    }
    if (!_timezoneDatabase.contains(request.timezoneId)) {
      return PrayerCalculationResult.invalidInput(
        PrayerCalculationFailure.invalidTimezone,
      );
    }
    if (request.profile.adjustments.values.any(
      (minutes) => minutes < -60 || minutes > 60,
    )) {
      return PrayerCalculationResult.invalidInput(
        PrayerCalculationFailure.invalidAdjustment,
      );
    }

    final actual = _calculateAt(request, latitude);
    if (actual.failure != PrayerCalculationFailure.missingSolarAnchor ||
        request.profile.polarPolicy != PrayerPolarPolicy.referenceLatitude48) {
      return actual;
    }
    return _calculateAt(
      request,
      latitude.isNegative ? -48.0 : 48.0,
      reference: true,
    );
  }

  PrayerCalculationResult _calculateAt(
    PrayerCalculationRequest request,
    double latitude, {
    bool reference = false,
  }) {
    final coordinates = adhan.Coordinates(latitude, request.longitude);
    final cycle = _ownedCycle(request, coordinates);
    if (cycle == null) {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.civilDateUnsupported,
      );
    }

    final previous = _adjacentCycle(cycle, coordinates, -1);
    final next = _adjacentCycle(cycle, coordinates, 1);
    if (previous == null || next == null) {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.civilDateUnsupported,
      );
    }
    final previousRise = previous.sunrise.instantUtc;
    final previousSet = previous.sunset.instantUtc;
    final sunrise = cycle.sunrise.instantUtc;
    final sunset = cycle.sunset.instantUtc;
    final nextRise = next.sunrise.instantUtc;
    final nextSet = next.sunset.instantUtc;
    if (previousRise == null ||
        previousSet == null ||
        sunrise == null ||
        sunset == null ||
        nextRise == null ||
        nextSet == null ||
        !previousSet.isBefore(sunrise) ||
        !sunset.isBefore(nextRise)) {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.missingSolarAnchor,
      );
    }

    final parameters = _parametersFor(request.profile);
    final adhan.PrayerTimes times;
    try {
      // Upstream unresolved mode is called only after all three raw cycles
      // have passed preflight. Its finite guard values are never rise/set times.
      times = adhan.PrayerTimes(
        coordinates: coordinates,
        date: cycle.carrier,
        calculationParameters: parameters,
        precision: true,
      );
    } on UnsupportedError {
      // Adhan's numeric conversions can fail for non-finite solar results.
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.unverifiableEvent,
      );
    } on ArgumentError {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.unverifiableEvent,
      );
    }

    final events = <PrayerEvent, DateTime>{
      PrayerEvent.fajr: times.fajr,
      PrayerEvent.sunrise: times.sunrise,
      PrayerEvent.dhuhr: times.dhuhr,
      PrayerEvent.asr: times.asr,
      PrayerEvent.maghrib: times.maghrib,
      PrayerEvent.isha: times.isha,
    };

    final bases = _verifiedBases(
      events,
      times.sunset,
      cycle,
      parameters,
      previousSet,
      sunrise,
      sunset,
      nextRise,
    );
    if (bases == null) {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.unverifiableEvent,
      );
    }
    if (!_validSequence(
      events,
      sunset,
      request.date.toUtcDateCarrier(),
      request.timezoneId,
    )) {
      return PrayerCalculationResult.unavailable(
        PrayerCalculationFailure.invalidEventSequence,
      );
    }
    final referenceProvenance = reference
        ? PrayerEventProvenance(
            PrayerEventBasis.referenceLatitudeEstimate,
            referenceLatitude: latitude,
          )
        : null;
    return PrayerCalculationResult.calculated(
      PrayerDaySchedule(
        date: request.date,
        timezoneId: request.timezoneId,
        profile: request.profile,
        eventsUtc: events,
        eventProvenance: {
          for (final entry in bases.entries)
            entry.key:
                referenceProvenance ?? PrayerEventProvenance(entry.value),
        },
        rawSunsetUtc: sunset,
        rawSunsetProvenance:
            referenceProvenance ??
            PrayerEventProvenance(PrayerEventBasis.astronomical),
      ),
    );
  }

  AdhanSolarEventProbe? _ownedCycle(
    PrayerCalculationRequest request,
    adhan.Coordinates coordinates,
  ) {
    AdhanSolarEventProbe? match;
    for (final offset in [-1, 0, 1]) {
      final PrayerCivilDate carrierDate;
      try {
        carrierDate = request.date.addDays(offset);
      } on ArgumentError {
        return null;
      }
      final cycle = AdhanSolarEventProbe(
        carrierDate.toUtcDateCarrier(),
        coordinates,
      );
      final transit = cycle.transitUtc;
      if (transit == null ||
          _timezoneDatabase.civilDateAtUtc(transit, request.timezoneId) !=
              request.date) {
        continue;
      }
      if (match != null) return null;
      match = cycle;
    }
    return match;
  }

  static AdhanSolarEventProbe? _adjacentCycle(
    AdhanSolarEventProbe cycle,
    adhan.Coordinates coordinates,
    int dayOffset,
  ) {
    final carrier = cycle.carrier;
    final date = PrayerCivilDate(carrier.year, carrier.month, carrier.day);
    try {
      return AdhanSolarEventProbe(
        date.addDays(dayOffset).toUtcDateCarrier(),
        coordinates,
      );
    } on ArgumentError {
      return null;
    }
  }

  static Map<PrayerEvent, PrayerEventBasis>? _verifiedBases(
    Map<PrayerEvent, DateTime> events,
    DateTime upstreamSunset,
    AdhanSolarEventProbe cycle,
    adhan.CalculationParameters parameters,
    DateTime previousSet,
    DateTime sunrise,
    DateTime sunset,
    DateTime nextRise,
  ) {
    DateTime unadjusted(PrayerEvent event) {
      final prayer = adhan.Prayer.values.byName(event.name);
      final minutes =
          (parameters.adjustments[prayer] ?? 0) +
          (parameters.methodAdjustments[prayer] ?? 0);
      return events[event]!.subtract(Duration(minutes: minutes));
    }

    final transit = cycle.transitUtc!;
    final asr = cycle.shadowCrossing(parameters.madhab!).instantUtc;
    if (asr == null ||
        !_between(asr, transit, sunset) ||
        unadjusted(PrayerEvent.asr) != asr ||
        unadjusted(PrayerEvent.dhuhr) != transit ||
        unadjusted(PrayerEvent.sunrise) != sunrise ||
        upstreamSunset != sunset) {
      return null;
    }

    final nightSeconds = nextRise.difference(sunset).inSeconds;
    final fajrBasis = _twilightBasis(
      cycle,
      parameters,
      unadjusted(PrayerEvent.fajr),
      evening: false,
      lower: previousSet,
      upper: sunrise,
      nightSeconds: nightSeconds,
    );
    final isha = unadjusted(PrayerEvent.isha);
    final interval = parameters.ishaInterval ?? 0;
    final ishaBasis = interval > 0
        ? (isha == sunset.add(Duration(minutes: interval)) &&
                  _between(isha, sunset, nextRise)
              ? PrayerEventBasis.fixedInterval
              : null)
        : _twilightBasis(
            cycle,
            parameters,
            isha,
            evening: true,
            lower: sunset,
            upper: nextRise,
            nightSeconds: nightSeconds,
          );
    if (fajrBasis == null || ishaBasis == null) return null;

    var maghrib = sunset;
    final angle = parameters.maghribAngle;
    if (angle != null) {
      final raw = cycle.angleCrossing(-angle, evening: true).instantUtc;
      if (raw == null || !_between(raw, sunset, nextRise)) return null;
      if (raw.isBefore(isha)) maghrib = raw;
    }
    if (unadjusted(PrayerEvent.maghrib) != maghrib) return null;

    return {
      PrayerEvent.fajr: fajrBasis,
      PrayerEvent.sunrise: PrayerEventBasis.astronomical,
      PrayerEvent.dhuhr: PrayerEventBasis.astronomical,
      PrayerEvent.asr: PrayerEventBasis.astronomical,
      PrayerEvent.maghrib: PrayerEventBasis.astronomical,
      PrayerEvent.isha: ishaBasis,
    };
  }

  static PrayerEventBasis? _twilightBasis(
    AdhanSolarEventProbe cycle,
    adhan.CalculationParameters parameters,
    DateTime selected, {
    required bool evening,
    required DateTime lower,
    required DateTime upper,
    required int nightSeconds,
  }) {
    final angle = evening ? parameters.ishaAngle : parameters.fajrAngle;
    final crossing = cycle.angleCrossing(-angle, evening: evening);
    final raw = crossing.instantUtc;
    if (crossing.status == AdhanCrossingStatus.unverifiable ||
        (raw != null && !_between(raw, lower, upper)) ||
        !_between(selected, lower, upper)) {
      return null;
    }

    final selection = cycle.twilightSelection(
      parameters,
      evening: evening,
      anchorUtc: evening ? lower : upper,
      nightSeconds: nightSeconds,
    );
    final candidate = selection.methodReplacementUtc ?? raw;
    final bound = selection.boundUtc;
    final usesBound =
        candidate == null ||
        (evening ? bound.isBefore(candidate) : bound.isAfter(candidate));
    // With no valid raw crossing, accept only the explicit bound (or MSC
    // replacement after the seasonal limit). The guarded angle is no evidence.
    final expected = usesBound ? bound : candidate;
    if (selected != expected) return null;
    if (raw != null &&
        selected.difference(raw).abs() <= const Duration(seconds: 1)) {
      return PrayerEventBasis.astronomical;
    }
    return usesBound || selection.methodReplacementUtc != null
        ? PrayerEventBasis.twilightEstimate
        : null;
  }

  static bool _between(DateTime instant, DateTime lower, DateTime upper) =>
      instant.isAfter(lower) && instant.isBefore(upper);

  static adhan.CalculationParameters _parametersFor(
    PrayerCalculationProfile profile,
  ) {
    final parameters = switch (profile.method) {
      PrayerMethod.egyptian => adhan.CalculationMethodParameters.egyptian(),
      PrayerMethod.ummAlQura => adhan.CalculationMethodParameters.ummAlQura(),
      PrayerMethod.karachi => adhan.CalculationMethodParameters.karachi(),
      PrayerMethod.muslimWorldLeague =>
        adhan.CalculationMethodParameters.muslimWorldLeague(),
      PrayerMethod.moonsightingCommittee =>
        adhan.CalculationMethodParameters.moonsightingCommittee(),
    };

    parameters.madhab = switch (profile.asrConvention) {
      PrayerAsrConvention.majority => adhan.Madhab.shafi,
      PrayerAsrConvention.hanafi => adhan.Madhab.hanafi,
    };
    parameters.highLatitudeRule = switch (profile.highLatitudeRule) {
      PrayerHighLatitudeRule.middleOfTheNight =>
        adhan.HighLatitudeRule.middleOfTheNight,
      PrayerHighLatitudeRule.seventhOfTheNight =>
        adhan.HighLatitudeRule.seventhOfTheNight,
      PrayerHighLatitudeRule.twilightAngle =>
        adhan.HighLatitudeRule.twilightAngle,
    };
    parameters.polarCircleResolution = adhan.PolarCircleResolution.unresolved;
    parameters.adjustments = {
      for (final offset in profile.adjustments.entries)
        adhan.Prayer.values.byName(offset.key.name): offset.value,
    };
    if (profile.method == PrayerMethod.ummAlQura) {
      parameters.ishaInterval = profile.isRamadan ? 120 : 90;
    }
    return parameters;
  }

  bool _validSequence(
    Map<PrayerEvent, DateTime> events,
    DateTime rawSunset,
    DateTime date,
    String timezoneId,
  ) {
    if (!rawSunset.isUtc || events.values.any((instant) => !instant.isUtc)) {
      return false;
    }

    final followingDate = DateTime.utc(date.year, date.month, date.day + 1);
    DateTime? previous;
    for (final event in PrayerEvent.values) {
      final instant = events[event]!;
      if (previous != null && !instant.isAfter(previous)) return false;
      previous = instant;

      final localDate = _timezoneDatabase.localDateCarrier(timezoneId, instant);
      if (localDate != date &&
          !(event == PrayerEvent.isha && localDate == followingDate)) {
        return false;
      }
    }

    return rawSunset.isAfter(events[PrayerEvent.dhuhr]!) &&
        rawSunset.isBefore(events[PrayerEvent.isha]!) &&
        _timezoneDatabase.localDateCarrier(timezoneId, rawSunset) == date;
  }
}
