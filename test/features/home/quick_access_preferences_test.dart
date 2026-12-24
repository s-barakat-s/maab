import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('a new repository restores the saved shortcut order', () async {
    final first = QuickAccessPreferencesRepository();
    await first.initialize();
    await first.setFeatures(const [
      HomeFeature.radio,
      HomeFeature.dailyWird,
      HomeFeature.tasbeeh,
    ]);

    final reopened = QuickAccessPreferencesRepository();
    await reopened.initialize();

    expect(reopened.features, const [
      HomeFeature.radio,
      HomeFeature.dailyWird,
      HomeFeature.tasbeeh,
    ]);
  });

  test('invalid and duplicate stored shortcut ids are discarded', () async {
    SharedPreferences.setMockInitialValues({
      'home_quick_access_features_v1': [
        'journey',
        'removed_feature',
        'journey',
        'calendar',
      ],
    });

    final repository = QuickAccessPreferencesRepository();
    await repository.initialize();

    expect(repository.features, const [
      HomeFeature.journey,
      HomeFeature.calendar,
    ]);
  });

  test('empty persisted selection remains empty', () async {
    final repository = QuickAccessPreferencesRepository();
    await repository.initialize();
    await repository.setFeatures(const []);

    final reopened = QuickAccessPreferencesRepository();
    await reopened.initialize();

    expect(reopened.features, isEmpty);
  });
}
