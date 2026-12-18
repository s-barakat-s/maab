import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// An immutable, fully validated MP3Quran V4 radios catalog.
class RadioCatalog {
  RadioCatalog({
    required List<RadioStation> stations,
    required this.catalogueVersion,
  }) : stations = List.unmodifiable(stations);

  /// All station records in provider catalog order.
  final List<RadioStation> stations;

  /// The provider `meta.catalogue_version` of this catalog.
  final int catalogueVersion;

  int get stationCount => stations.length;

  /// Lookup by stable station identity.
  ///
  /// Includes ineligible records; discovery surfaces must filter on
  /// [RadioStation.isEligible] instead.
  RadioStation? stationById(String stationId) {
    for (final station in stations) {
      if (station.stationId == stationId) return station;
    }
    return null;
  }

  /// Lookup by the provider's numeric station ID.
  RadioStation? stationByProviderId(int providerStationId) {
    for (final station in stations) {
      if (station.providerStationId == providerStationId) return station;
    }
    return null;
  }

  /// Stations admitted to eligible discovery, in catalog order.
  List<RadioStation> get eligibleStations => List.unmodifiable(
        stations.where((station) => station.isEligible),
      );

  /// Eligible station counts per internal category.
  Map<RadioCategory, int> get eligibleCategoryCounts {
    final counts = <RadioCategory, int>{};
    for (final station in stations) {
      if (!station.isEligible) continue;
      counts[station.category] = (counts[station.category] ?? 0) + 1;
    }
    return Map.unmodifiable(counts);
  }
}
