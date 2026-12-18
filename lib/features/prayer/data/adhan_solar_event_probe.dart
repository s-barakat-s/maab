import 'dart:math' as math;

import 'package:adhan_dart/adhan_dart.dart' as adhan;
// Private primitives pinned to 2.0.2. Recheck the model, conversion, and
// PrayerTimes selection rules against source and fixtures before any upgrade.
// ignore: implementation_imports
import 'package:adhan_dart/src/Astronomical.dart';
// ignore: implementation_imports
import 'package:adhan_dart/src/DateUtils.dart' as adhan_date;
// ignore: implementation_imports
import 'package:adhan_dart/src/MathUtils.dart';
// ignore: implementation_imports
import 'package:adhan_dart/src/SolarTime.dart';
// ignore: implementation_imports
import 'package:adhan_dart/src/TimeComponents.dart';

enum AdhanCrossingStatus { present, missing, unverifiable }

typedef AdhanCrossing = ({AdhanCrossingStatus status, DateTime? instantUtc});

/// One unadjusted model cycle on a UTC Gregorian carrier.
final class AdhanSolarEventProbe {
  AdhanSolarEventProbe(this.carrier, adhan.Coordinates coordinates)
    : _solar = SolarTime(carrier, coordinates);

  final DateTime carrier;
  final SolarTime _solar;

  // Same apparent horizon (degrees) as SolarTime, including refraction.
  static const _horizon = -50.0 / 60.0;
  static const _grazingTolerance = 1e-10;

  DateTime? get transitUtc => _utc(_solar.transit);

  AdhanCrossing get sunrise => _horizonCrossing(false);
  AdhanCrossing get sunset => _horizonCrossing(true);

  AdhanCrossing _horizonCrossing(bool evening) {
    final status = _domain(_horizon);
    if (status != AdhanCrossingStatus.present) {
      return (status: status, instantUtc: null);
    }
    if (!_solar.hasSunriseAndSunset) return _unverifiable;
    final transit = transitUtc;
    final instant = _utc(evening ? _solar.sunset : _solar.sunrise);
    if (transit == null ||
        instant == null ||
        !(evening ? instant.isAfter(transit) : instant.isBefore(transit))) {
      return _unverifiable;
    }
    return (status: AdhanCrossingStatus.present, instantUtc: instant);
  }

  /// Solar altitude in degrees, negative for twilight below the horizon.
  AdhanCrossing angleCrossing(double altitude, {required bool evening}) {
    final status = _domain(altitude);
    if (status != AdhanCrossingStatus.present) {
      return (status: status, instantUtc: null);
    }
    final instant = _utc(_solar.hourAngle(altitude, evening));
    return instant == null
        ? _unverifiable
        : (status: AdhanCrossingStatus.present, instantUtc: instant);
  }

  AdhanCrossing shadowCrossing(adhan.Madhab madhab) {
    // Same altitude input as SolarTime.afternoon, checked before invoking it.
    final tangent = (_solar.observer.latitude - _solar.solar.declination!)
        .abs();
    if (tangent >= 90) return _unverifiable;
    final inverse =
        adhan.shadowLength(madhab) + math.tan(degreesToRadians(tangent));
    final angle = radiansToDegrees(math.atan(1.0 / inverse));
    final status = _domain(angle);
    if (status != AdhanCrossingStatus.present) {
      return (status: status, instantUtc: null);
    }
    final instant = _utc(
      _solar.afternoon(adhan.shadowLength(madhab).toDouble()),
    );
    return instant == null
        ? _unverifiable
        : (status: AdhanCrossingStatus.present, instantUtc: instant);
  }

  AdhanCrossingStatus _domain(double altitude) {
    if (!altitude.isFinite || altitude.abs() > 90) {
      return AdhanCrossingStatus.unverifiable;
    }
    final observer = _solar.observer;
    if (observer.latitude.abs() == 90) return AdhanCrossingStatus.missing;

    // The ratio from Astronomical.hourAngleExists and correctedHourAngle.
    // Check a small band around tangency before the upstream acos guard.
    final latitude = degreesToRadians(observer.latitude);
    final declination = _solar.solar.declination!;
    final delta = degreesToRadians(declination);
    final ratio =
        (math.sin(degreesToRadians(altitude)) -
            math.sin(latitude) * math.sin(delta)) /
        (math.cos(latitude) * math.cos(delta));
    if (!ratio.isFinite || (ratio.abs() - 1).abs() <= _grazingTolerance) {
      return AdhanCrossingStatus.unverifiable;
    }
    return Astronomical.hourAngleExists(altitude, observer, declination)
        ? AdhanCrossingStatus.present
        : AdhanCrossingStatus.missing;
  }

  DateTime? _utc(double hours) {
    // A corrected event can cross UTC midnight. A displacement beyond an
    // adjacent day is outside the model cycle we can safely normalize.
    if (!hours.isFinite || hours < -24 || hours >= 48) return null;
    return TimeComponents(
      hours,
    ).utcDate(carrier.year, carrier.month, carrier.day);
  }

  static const AdhanCrossing _unverifiable = (
    status: AdhanCrossingStatus.unverifiable,
    instantUtc: null,
  );

  /// Pinned PrayerTimes twilight bounds and its northern MSC replacement.
  ({DateTime boundUtc, DateTime? methodReplacementUtc}) twilightSelection(
    adhan.CalculationParameters parameters, {
    required bool evening,
    required DateTime anchorUtc,
    required int nightSeconds,
  }) {
    if (parameters.method != adhan.CalculationMethod.moonsightingCommittee) {
      final portion = parameters
          .nightPortions()[evening ? adhan.Prayer.isha : adhan.Prayer.fajr]!;
      final seconds = (portion * nightSeconds).round();
      return (
        boundUtc: anchorUtc.add(
          Duration(seconds: evening ? seconds : -seconds),
        ),
        methodReplacementUtc: null,
      );
    }
    final latitude = _solar.observer.latitude;
    final day = adhan_date.dayOfYear(carrier);
    final bound = evening
        ? Astronomical.seasonAdjustedEveningTwilight(
            latitude,
            day,
            carrier.year,
            anchorUtc,
            shafaq: parameters.shafaq ?? adhan.Shafaq.general,
          )
        : Astronomical.seasonAdjustedMorningTwilight(
            latitude,
            day,
            carrier.year,
            anchorUtc,
          );
    final seconds = (nightSeconds / 7).round();
    return (
      boundUtc: bound,
      methodReplacementUtc: latitude >= 55
          ? anchorUtc.add(Duration(seconds: evening ? seconds : -seconds))
          : null,
    );
  }
}
