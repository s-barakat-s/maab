import 'prayer_calculation_models.dart';

abstract interface class PrayerCalculationEngine {
  PrayerCalculationResult calculate(PrayerCalculationRequest request);
}
