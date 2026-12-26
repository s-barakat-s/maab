import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/radio/data/radio_listening_stats_store.dart';
import 'package:tasbeh/features/radio/data/radio_search.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

extension RadioCategoryTitle on RadioCategory {
  /// The catalogue's label, without a second «الكريم» on a narrow line.
  String get radioTitle => switch (this) {
    RadioCategory.quranTranslations => 'ترجمة معاني القرآن',
    _ => arabicLabel,
  };
}

/// Every station the radio can play, behind the search button.
RadioShelf radioEverything(RadioFeatureScope scope, {bool searching = true}) =>
    RadioShelf(
      title: 'كل الإذاعات',
      stations: () => scope.repository.eligibleStations,
      searching: searching,
    );

/// What the radio offers before anything was ever played.
RadioStation? radioFirstStation(RadioFeatureScope scope) {
  final stations = scope.repository.eligibleStations;
  return stations
          .where((s) => s.reciterCode == 'mahmoud-husary' && !_mujawwad(s))
          .firstOrNull ??
      stations.firstOrNull;
}

RadioShelf radioCategoryShelf(RadioFeatureScope scope, RadioCategory category) {
  final reciters = category == RadioCategory.reciters;
  return RadioShelf(
    title: category.radioTitle,
    byReciter: reciters,
    hint: reciters ? 'ابحث باسم القارئ' : 'ابحث باسم الإذاعة',
    stations: () => [
      for (final station in scope.repository.eligibleStations)
        if (station.category == category) station,
    ],
  );
}

final _marks = RegExp('[\u0610-\u061A\u064B-\u065F\u0670]');

/// «حَفْص عَن عَاصِم» as it is written in a quiet second line.
String? radioRiwayah(RadioStation station) {
  final name = station.riwayahName?.replaceAll(_marks, '').trim();
  return name == null || name.isEmpty ? null : name;
}

/// The mujawwad recordings carry it only in their stream's name.
bool _mujawwad(RadioStation station) =>
    station.streamUri.path.contains('mojawwad');

/// What sets this recording apart from the usual one by the same reciter;
/// null for a plain recitation, which most stations are.
String? radioRecording(RadioStation station) {
  if (_mujawwad(station)) return 'مجود';
  final riwayah = radioRiwayah(station);
  return riwayah == null || station.riwayahCode == 'hafs_an_asim'
      ? null
      : riwayah;
}

/// One row of a list: a reciter with every recording of theirs, or a station.
@immutable
class RadioListing {
  const RadioListing({
    required this.name,
    required this.note,
    required this.stations,
  });

  final String name;
  final String? note;
  final List<RadioStation> stations;

  RadioStation get first => stations.first;
  String get id => first.stationId;

  /// What tells one recording from another inside this row.
  String variant(RadioStation station) {
    if (_mujawwad(station)) return 'مجود';
    final sameRiwayah =
        stations.map(radioRiwayah).whereType<String>().toSet().length < 2;
    if (!sameRiwayah) return radioRiwayah(station) ?? 'مرتل';
    if (stations.any(_mujawwad)) return 'مرتل';
    return station == first ? 'التلاوة الأولى' : 'التلاوة الثانية';
  }

  String get letter {
    final folded = RadioSearch.normalize(name);
    return folded.isEmpty ? '' : folded[0];
  }
}

List<RadioListing> radioListings(
  List<RadioStation> stations, {
  required bool byReciter,
}) {
  if (!byReciter) {
    // In a list of one section, its name on every row would say nothing.
    final mixed = stations.map((s) => s.category).toSet().length > 1;
    return [
      for (final station in stations)
        RadioListing(
          name: radioStationDisplayName(station),
          note:
              radioRiwayah(station) ??
              (mixed ? station.category.radioTitle : null),
          stations: [station],
        ),
    ];
  }
  final groups = <String, List<RadioStation>>{};
  for (final station in stations) {
    final code = station.reciterCode?.trim() ?? '';
    (groups[code.isEmpty ? station.stationId : code] ??= []).add(station);
  }
  final listings = <RadioListing>[];
  for (final group in groups.values) {
    // The measured recitation first, the mujawwad after it.
    final ordered = [
      ...group.where((station) => !_mujawwad(station)),
      ...group.where(_mujawwad),
    ];
    final reciter = ordered.first.reciterName?.trim() ?? '';
    final riwayat = ordered.map(radioRiwayah).whereType<String>().toSet();
    listings.add(
      RadioListing(
        name: reciter.isEmpty
            ? radioStationDisplayName(ordered.first)
            : radioCleanDisplayText(reciter),
        note: [if (ordered.any(_mujawwad)) 'مرتل ومجود', ...riwayat].join('، '),
        stations: ordered,
      ),
    );
  }
  final keys = {
    for (final listing in listings)
      listing: RadioSearch.normalize(listing.name),
  };
  listings.sort((a, b) => keys[a]!.compareTo(keys[b]!));
  return listings;
}

/// The last seven days of listening, oldest first.
@immutable
class RadioWeek {
  const RadioWeek._(this.dates, this.days);

  factory RadioWeek.of(RadioListeningStatsRecord record, DateTime now) {
    final dates = [
      for (var back = 6; back >= 0; back--)
        DateTime(now.year, now.month, now.day - back),
    ];
    String two(int value) => value.toString().padLeft(2, '0');
    return RadioWeek._(dates, [
      for (final date in dates)
        Duration(
          milliseconds:
              record.dayMs['${date.year.toString().padLeft(4, '0')}-'
                  '${two(date.month)}-${two(date.day)}'] ??
              0,
        ),
    ]);
  }

  final List<DateTime> dates;
  final List<Duration> days;

  Duration get total => days.fold(Duration.zero, (sum, day) => sum + day);

  static const _names = [
    'الإثنين',
    'الثلاثاء',
    'الأربعاء',
    'الخميس',
    'الجمعة',
    'السبت',
    'الأحد',
  ];
  static const _letters = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  String name(int index) => _names[dates[index].weekday - 1];
  String letter(int index) => _letters[dates[index].weekday - 1];
}

/// «7:26» hours and minutes.
String radioHours(Duration time) =>
    '${time.inHours}:${(time.inMinutes % 60).toString().padLeft(2, '0')}';
