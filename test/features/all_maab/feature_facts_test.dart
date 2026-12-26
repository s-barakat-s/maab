import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/all_maab/domain/feature_facts.dart';
import 'package:tasbeh/features/all_maab/domain/feature_order.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';

void main() {
  FeatureFacts facts({
    int hour = 15,
    bool dark = false,
    int today = 0,
    int total = 0,
    int done = 0,
    int count = 0,
    int streak = 0,
  }) => FeatureFacts(
    now: DateTime(2026, 12, 25, hour),
    dark: dark,
    tasbeehToday: today,
    tasbeehTotal: total,
    wirdDone: done,
    wirdCount: count,
    streak: streak,
  );

  test('a card stays quiet when there is nothing true to say', () {
    final empty = facts();
    for (final feature in [
      HomeFeature.tasbeeh,
      HomeFeature.dailyWird,
      HomeFeature.journey,
      HomeFeature.tasbeehStatistics,
      HomeFeature.prayerTimes,
    ]) {
      expect(empty.of(feature), isNull, reason: feature.name);
    }
  });

  test('facts follow the day', () {
    expect(facts(hour: 6).of(HomeFeature.adhkar), 'الصباح');
    expect(facts(hour: 15).of(HomeFeature.adhkar), 'المساء');
    expect(facts().of(HomeFeature.calendar), '16 رجب');
    expect(facts(dark: true).of(HomeFeature.appearance), 'داكن');
    expect(facts(today: 1233).of(HomeFeature.tasbeeh), '1,233');
    expect(
      facts(total: 1204500).of(HomeFeature.tasbeehStatistics),
      'المجموع 1,204,500',
    );
    expect(facts(done: 1, count: 3).of(HomeFeature.dailyWird), '1 من 3');
    expect(facts(done: 3, count: 3).of(HomeFeature.dailyWird), 'اكتمل');
  });

  test('days are counted in correct Arabic', () {
    expect(FeatureFacts.days(1), 'يوم واحد');
    expect(FeatureFacts.days(2), 'يومان');
    expect(FeatureFacts.days(5), '5 أيام');
    expect(FeatureFacts.days(11), '11 يومًا');
    expect(FeatureFacts.days(100), '100 يوم');
    expect(FeatureFacts.days(105), '105 أيام');
  });

  test('every feature has a card except the Quran, settings come last', () {
    final items = [
      for (final feature in HomeFeature.values)
        HomeFeatureItem(
          feature: feature,
          label: feature.name,
          icon: null,
          onTap: () {},
        ),
    ];
    final cards = orderedCards(items).map((item) => item.feature).toList();
    expect(cards, hasLength(HomeFeature.values.length - 1));
    expect(cards, isNot(contains(HomeFeature.quran)));
    expect(cards.first, HomeFeature.radio);
    expect(cards.last, HomeFeature.appearance);
  });
}
