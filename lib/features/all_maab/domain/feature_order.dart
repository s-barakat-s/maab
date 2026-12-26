import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';

/// The order of the cards. The Quran is not here: it is the large card on top.
const _order = [
  HomeFeature.radio,
  HomeFeature.tasbeeh,
  HomeFeature.adhkar,
  HomeFeature.prayerTimes,
  HomeFeature.calendar,
  HomeFeature.dailyWird,
  HomeFeature.journey,
  HomeFeature.dailyDhikr,
];

/// Always at the end, in this order.
const _last = [HomeFeature.tasbeehStatistics, HomeFeature.appearance];

/// [items] in card order. A feature added to the app later shows up by itself,
/// just before the last two.
List<HomeFeatureItem> orderedCards(List<HomeFeatureItem> items) {
  int rank(HomeFeatureItem item) {
    final first = _order.indexOf(item.feature);
    if (first >= 0) return first;
    final last = _last.indexOf(item.feature);
    return last < 0 ? _order.length : _order.length + 1 + last;
  }

  final cards = [
    for (final item in items)
      if (item.feature != HomeFeature.quran) item,
  ];
  final position = {for (final (i, item) in cards.indexed) item: i};
  return cards..sort((a, b) {
    final byRank = rank(a).compareTo(rank(b));
    return byRank != 0 ? byRank : position[a]!.compareTo(position[b]!);
  });
}
