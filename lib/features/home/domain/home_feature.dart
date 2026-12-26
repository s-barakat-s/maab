enum HomeFeature {
  adhkar,
  quran,
  prayerTimes,
  tasbeeh,
  dailyWird,
  dailyDhikr,
  radio,
  journey,
  calendar,
  qibla,
  tasbeehStatistics,
  appearance,
}

extension HomeFeaturePersistence on HomeFeature {
  String get persistenceId => name;

  static HomeFeature? fromPersistenceId(String id) {
    for (final feature in HomeFeature.values) {
      if (feature.persistenceId == id) return feature;
    }
    return null;
  }
}
