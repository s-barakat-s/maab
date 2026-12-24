import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';

class QuickAccessPreferencesRepository extends ChangeNotifier {
  static const storageKey = 'home_quick_access_features_v1';

  static const defaultFeatures = <HomeFeature>[
    HomeFeature.tasbeeh,
    HomeFeature.dailyWird,
    HomeFeature.radio,
    HomeFeature.journey,
    HomeFeature.calendar,
    HomeFeature.adhkar,
  ];

  List<HomeFeature> _features = defaultFeatures;
  bool _initialized = false;
  bool _disposed = false;
  List<String> _unknownIds = [];

  List<HomeFeature> get features => List.unmodifiable(_features);
  bool get initialized => _initialized;

  Future<void> initialize() async {
    if (_initialized) return;
    final storage = await SharedPreferences.getInstance();
    if (_disposed || _initialized) return;
    final stored = storage.getStringList(storageKey);
    if (stored != null) {
      _unknownIds = stored
          .where((id) => HomeFeaturePersistence.fromPersistenceId(id) == null)
          .toList();
      final seen = <HomeFeature>{};
      _features = [
        for (final id in stored)
          if (HomeFeaturePersistence.fromPersistenceId(id) case final feature?
              when seen.add(feature))
            feature,
      ];
    }
    _initialized = true;
    notifyListeners();
  }

  Future<void> setFeatures(List<HomeFeature> features) async {
    if (!_initialized) await initialize();
    if (_disposed) return;
    final seen = <HomeFeature>{};
    _features = [
      for (final feature in features)
        if (seen.add(feature)) feature,
    ];
    _initialized = true;
    notifyListeners();
    final storage = await SharedPreferences.getInstance();
    await storage.setStringList(storageKey, [
      ..._features.map((feature) => feature.persistenceId),
      ..._unknownIds,
    ]);
  }

  Future<void> toggle(HomeFeature feature) async {
    await initialize();
    await setFeatures(
      _features.contains(feature)
          ? _features.where((item) => item != feature).toList()
          : [..._features, feature],
    );
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
