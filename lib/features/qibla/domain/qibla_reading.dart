import 'package:flutter/foundation.dart';

/// What the page can show right now.
enum QiblaStatus {
  /// No place yet: ask for the location or let the user choose a city.
  needsLocation,

  /// The compass is not reliable until the phone is moved around.
  needsCalibration,

  /// This phone has no compass, so only the bearing itself can be shown.
  noCompass,

  /// [QiblaReading.heading] can be trusted.
  ready,
}

/// One reading of the place and the compass. Angles are degrees clockwise from
/// true north.
@immutable
class QiblaReading {
  const QiblaReading({
    required this.status,
    this.heading = 0,
    this.bearing = 0,
    this.place = '',
    this.distanceKm,
  });

  final QiblaStatus status;

  /// Where the top of the phone points.
  final double heading;

  /// Direction of the Kaaba from [place].
  final double bearing;

  final String place;
  final int? distanceKm;

  /// Degrees left to the qibla, -180..180. Positive means turn right.
  double get remaining => shortestTurn(bearing - heading);

  static double shortestTurn(double degrees) {
    final d = degrees % 360;
    return d > 180 ? d - 360 : d;
  }

  /// The compass name of [degrees], such as «جنوب شرق».
  static String directionName(double degrees) => const [
    'شمال',
    'شمال شرق',
    'شرق',
    'جنوب شرق',
    'جنوب',
    'جنوب غرب',
    'غرب',
    'شمال غرب',
  ][((degrees % 360) / 45).round() % 8];

  @override
  bool operator ==(Object other) =>
      other is QiblaReading &&
      other.status == status &&
      other.heading == heading &&
      other.bearing == bearing &&
      other.place == place &&
      other.distanceKm == distanceKm;

  @override
  int get hashCode => Object.hash(status, heading, bearing, place, distanceKm);
}

/// The seam between this page and the device. The page only reads it; location,
/// compass and calibration belong to the implementation.
abstract interface class QiblaSource {
  ValueListenable<QiblaReading> get reading;

  /// The user pressed «السماح بالموقع».
  void requestLocation();

  /// The user pressed «اختيار المدينة يدويًا».
  void chooseCity();
}
