import 'prayer_civil_date.dart';

enum PrayerEvent {
  fajr,

  /// A solar event.
  sunrise,

  dhuhr,
  asr,
  maghrib,
  isha,
}

/// Internal calculation input for the Asr shadow factor.
enum PrayerAsrConvention { majority, hanafi }

/// Named calculation presets without an automatic country mapping.
enum PrayerMethod {
  egyptian,
  ummAlQura,
  karachi,
  muslimWorldLeague,
  moonsightingCommittee,
}

enum PrayerHighLatitudeRule {
  middleOfTheNight,
  seventhOfTheNight,
  twilightAngle,
}

enum PrayerPolarPolicy { unavailable, referenceLatitude48 }

final class PrayerCalculationProfile {
  PrayerCalculationProfile({
    required this.method,
    required this.highLatitudeRule,
    this.asrConvention = PrayerAsrConvention.majority,
    this.isRamadan = false,
    this.polarPolicy = PrayerPolarPolicy.unavailable,
    Map<PrayerEvent, int> adjustments = const {},
  }) : adjustments = Map.unmodifiable(adjustments);

  final PrayerMethod method;
  final PrayerAsrConvention asrConvention;
  final PrayerHighLatitudeRule highLatitudeRule;
  final bool isRamadan;
  final PrayerPolarPolicy polarPolicy;

  /// Per-event offsets in minutes for calculation.
  final Map<PrayerEvent, int> adjustments;
}

final class PrayerCalculationRequest {
  const PrayerCalculationRequest({
    required this.date,
    required this.latitude,
    required this.longitude,
    required this.timezoneId,
    required this.profile,
  });

  final PrayerCivilDate date;
  final double latitude;
  final double longitude;
  final String timezoneId;
  final PrayerCalculationProfile profile;
}

enum PrayerCalculationStatus { calculated, invalidInput, unavailable }

enum PrayerCalculationFailure {
  invalidCoordinates,
  invalidTimezone,
  invalidAdjustment,
  polarSupportPending,
  invalidEventSequence,
  computationFailed,
  missingSolarAnchor,
  civilDateUnsupported,
  unverifiableEvent,
}

enum PrayerEventBasis {
  astronomical,
  fixedInterval,
  twilightEstimate,
  referenceLatitudeEstimate,
  methodDefined,
}

final class PrayerEventProvenance {
  PrayerEventProvenance(this.basis, {this.referenceLatitude}) {
    if (basis == PrayerEventBasis.referenceLatitudeEstimate
        ? referenceLatitude != 48.0 && referenceLatitude != -48.0
        : referenceLatitude != null) {
      throw ArgumentError(
        'Reference estimates require a signed latitude of 48',
      );
    }
  }

  final PrayerEventBasis basis;
  final double? referenceLatitude;

  bool get isEstimated =>
      basis == PrayerEventBasis.twilightEstimate ||
      basis == PrayerEventBasis.referenceLatitudeEstimate;
}

/// Model-calculated events for a specified civil date and named timezone.
final class PrayerDaySchedule {
  PrayerDaySchedule({
    required this.date,
    required this.timezoneId,
    required this.profile,
    required Map<PrayerEvent, DateTime> eventsUtc,
    required Map<PrayerEvent, PrayerEventProvenance> eventProvenance,
    required this.rawSunsetUtc,
    required this.rawSunsetProvenance,
  }) : eventsUtc = Map.unmodifiable(eventsUtc),
       eventProvenance = Map.unmodifiable(eventProvenance) {
    if (this.eventsUtc.length != PrayerEvent.values.length ||
        !PrayerEvent.values.every(this.eventsUtc.containsKey)) {
      throw ArgumentError('A UTC instant is required for every prayer event');
    }
    if (!rawSunsetUtc.isUtc ||
        this.eventsUtc.values.any((instant) => !instant.isUtc)) {
      throw ArgumentError('Schedule instants must be UTC');
    }
    if (this.eventProvenance.length != this.eventsUtc.length ||
        !this.eventsUtc.keys.every(this.eventProvenance.containsKey)) {
      throw ArgumentError('Provenance is required for every prayer event');
    }
    if (rawSunsetProvenance.basis != PrayerEventBasis.astronomical &&
        rawSunsetProvenance.basis !=
            PrayerEventBasis.referenceLatitudeEstimate) {
      throw ArgumentError(
        'Raw sunset requires astronomical or reference provenance',
      );
    }
    final reference = rawSunsetProvenance.referenceLatitude;
    if ((reference != null &&
            profile.polarPolicy != PrayerPolarPolicy.referenceLatitude48) ||
        this.eventProvenance.values.any(
          (event) => event.referenceLatitude != reference,
        )) {
      throw ArgumentError(
        'The entire reference schedule requires one opted-in latitude',
      );
    }
  }

  final PrayerCivilDate date;
  final String timezoneId;
  final PrayerCalculationProfile profile;
  final Map<PrayerEvent, DateTime> eventsUtc;
  final Map<PrayerEvent, PrayerEventProvenance> eventProvenance;

  /// Unadjusted model sunset at the coordinates used for this schedule.
  final DateTime rawSunsetUtc;
  final PrayerEventProvenance rawSunsetProvenance;

  DateTime? get actualLocationRawSunsetUtc =>
      rawSunsetProvenance.basis == PrayerEventBasis.astronomical
      ? rawSunsetUtc
      : null;

  bool get hasEstimatedEvents =>
      eventProvenance.values.any((provenance) => provenance.isEstimated);

  DateTime timeFor(PrayerEvent event) => eventsUtc[event]!;
}

final class PrayerCalculationResult {
  const PrayerCalculationResult._(this.status, this.schedule, this.failure);

  factory PrayerCalculationResult.calculated(PrayerDaySchedule schedule) =>
      PrayerCalculationResult._(
        PrayerCalculationStatus.calculated,
        schedule,
        null,
      );

  factory PrayerCalculationResult.invalidInput(
    PrayerCalculationFailure failure,
  ) => PrayerCalculationResult._(
    PrayerCalculationStatus.invalidInput,
    null,
    failure,
  );

  factory PrayerCalculationResult.unavailable(
    PrayerCalculationFailure failure,
  ) => PrayerCalculationResult._(
    PrayerCalculationStatus.unavailable,
    null,
    failure,
  );

  final PrayerCalculationStatus status;
  final PrayerDaySchedule? schedule;
  final PrayerCalculationFailure? failure;
}
