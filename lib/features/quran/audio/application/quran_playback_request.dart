import 'package:meta/meta.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

enum QuranPlaybackRequestType {
  singleAyah,
  selectedRange,
  fullSurah,
  currentPage,
  currentJuz,
  currentRubElHizb,
  quranFromHere,
  customRange,
  fromAyahToSurahEnd,
}

@immutable
final class QuranPlaybackRequest {
  const QuranPlaybackRequest._({
    required this.type,
    required this.start,
    this.end,
    this.pageNumber,
    this.pageAyahs = const <AyahKey>[],
  });

  const QuranPlaybackRequest.singleAyah(AyahKey ayah)
    : this._(type: QuranPlaybackRequestType.singleAyah, start: ayah);

  const QuranPlaybackRequest.selectedRange(AyahKey start, AyahKey end)
    : this._(
        type: QuranPlaybackRequestType.selectedRange,
        start: start,
        end: end,
      );

  const QuranPlaybackRequest.fullSurah(AyahKey anchor)
    : this._(type: QuranPlaybackRequestType.fullSurah, start: anchor);

  QuranPlaybackRequest.currentPage({
    required int pageNumber,
    required List<AyahKey> ayahs,
  }) : this._(
         type: QuranPlaybackRequestType.currentPage,
         start: _firstPageAyah(ayahs),
         pageNumber: pageNumber,
         pageAyahs: List<AyahKey>.unmodifiable(ayahs),
       );

  const QuranPlaybackRequest.currentJuz(AyahKey visiblePageAnchor)
    : this._(
        type: QuranPlaybackRequestType.currentJuz,
        start: visiblePageAnchor,
      );

  const QuranPlaybackRequest.currentRubElHizb(AyahKey contextAnchor)
    : this._(
        type: QuranPlaybackRequestType.currentRubElHizb,
        start: contextAnchor,
      );

  const QuranPlaybackRequest.quranFromHere(AyahKey start)
    : this._(type: QuranPlaybackRequestType.quranFromHere, start: start);

  const QuranPlaybackRequest.customRange(AyahKey start, AyahKey end)
    : this._(
        type: QuranPlaybackRequestType.customRange,
        start: start,
        end: end,
      );

  const QuranPlaybackRequest.fromAyahToSurahEnd(AyahKey ayah)
    : this._(type: QuranPlaybackRequestType.fromAyahToSurahEnd, start: ayah);

  final QuranPlaybackRequestType type;
  final AyahKey start;
  final AyahKey? end;
  final int? pageNumber;
  final List<AyahKey> pageAyahs;

  static AyahKey _firstPageAyah(List<AyahKey> ayahs) {
    if (ayahs.isEmpty) {
      throw ArgumentError.value(ayahs, 'ayahs', 'Page has no canonical Ayahs');
    }
    return (List<AyahKey>.of(ayahs)..sort()).first;
  }
}

@immutable
final class QuranPlaybackItem {
  const QuranPlaybackItem({
    required this.ayahKey,
    required this.globalAyahNumber,
    required this.surahName,
  });

  final AyahKey ayahKey;
  final int globalAyahNumber;
  final String surahName;
}

@immutable
final class QuranPlaybackSequence {
  const QuranPlaybackSequence({required this.request, required this.items})
    : assert(items.length > 0);

  final QuranPlaybackRequest request;
  final List<QuranPlaybackItem> items;
}

final class QuranPlaybackRequestResolver {
  const QuranPlaybackRequestResolver();

  Future<QuranPlaybackSequence> resolve(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    final ayahs = switch (request.type) {
      QuranPlaybackRequestType.singleAyah => _resolveRange(
        repository,
        request.start,
        request.start,
      ),
      QuranPlaybackRequestType.selectedRange => _resolveRange(
        repository,
        request.start,
        request.end!,
      ),
      QuranPlaybackRequestType.fullSurah => _resolveSurah(
        repository,
        request.start.surahNumber,
      ),
      QuranPlaybackRequestType.currentPage => _resolvePage(repository, request),
      QuranPlaybackRequestType.currentJuz => _resolveJuz(
        repository,
        request.start,
      ),
      QuranPlaybackRequestType.currentRubElHizb => _resolveRubElHizb(
        repository,
        request.start,
      ),
      QuranPlaybackRequestType.quranFromHere => _resolveQuranFromHere(
        repository,
        request.start,
      ),
      QuranPlaybackRequestType.customRange => _resolveCustomRange(
        repository,
        request.start,
        request.end!,
      ),
      QuranPlaybackRequestType.fromAyahToSurahEnd => _resolveToSurahEnd(
        repository,
        request.start,
      ),
    };
    final canonicalAyahs = await ayahs;
    if (canonicalAyahs.isEmpty) {
      throw StateError('The requested Quran playback sequence is empty');
    }
    _validateCanonicalOrder(canonicalAyahs);

    final surahNumbers = canonicalAyahs
        .map((ayah) => ayah.key.surahNumber)
        .toSet();
    final surahs = await Future.wait(surahNumbers.map(repository.getSurah));
    final names = <int, String>{};
    for (final surah in surahs) {
      if (surah == null) throw StateError('Canonical Surah is unavailable');
      names[surah.number] = surah.nameArabic;
    }
    return QuranPlaybackSequence(
      request: request,
      items: List<QuranPlaybackItem>.unmodifiable(
        canonicalAyahs.map(
          (ayah) => QuranPlaybackItem(
            ayahKey: ayah.key,
            globalAyahNumber: ayah.globalIndex,
            surahName: names[ayah.key.surahNumber]!,
          ),
        ),
      ),
    );
  }

  Future<List<QuranAyah>> _resolveRange(
    QuranRepository repository,
    AyahKey first,
    AyahKey second,
  ) async {
    final start = first.compareTo(second) <= 0 ? first : second;
    final end = first.compareTo(second) <= 0 ? second : first;
    final ayahs = await repository.getAyahRange(start, end);
    _requireEndpoints(ayahs, start, end);
    return ayahs;
  }

  Future<List<QuranAyah>> _resolveToSurahEnd(
    QuranRepository repository,
    AyahKey start,
  ) async {
    final surah = await repository.getSurah(start.surahNumber);
    if (surah == null || start.ayahNumber > surah.ayahCount) {
      throw StateError('Canonical Surah boundary is unavailable');
    }
    return _resolveRange(
      repository,
      start,
      AyahKey(start.surahNumber, surah.ayahCount),
    );
  }

  Future<List<QuranAyah>> _resolveSurah(
    QuranRepository repository,
    int surahNumber,
  ) async {
    final results = await Future.wait<Object?>([
      repository.getSurah(surahNumber),
      repository.getSurahAyahs(surahNumber),
    ]);
    final surah = results[0] as QuranSurah?;
    final ayahs = results[1] as List<QuranAyah>;
    if (surah == null ||
        ayahs.length != surah.ayahCount ||
        ayahs.isEmpty ||
        ayahs.first.key != AyahKey(surahNumber, 1) ||
        ayahs.last.key != AyahKey(surahNumber, surah.ayahCount)) {
      throw StateError('Canonical Surah range is unavailable');
    }
    return ayahs;
  }

  Future<List<QuranAyah>> _resolvePage(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    final expected = request.pageAyahs.toSet().toList()..sort();
    if (expected.isEmpty) throw StateError('Page has no canonical Ayahs');
    final ayahs = await _resolveRange(
      repository,
      expected.first,
      expected.last,
    );
    if (ayahs.length != expected.length) {
      throw StateError('Page Ayah identities are not a canonical sequence');
    }
    for (var index = 0; index < expected.length; index++) {
      if (ayahs[index].key != expected[index]) {
        throw StateError('Page Ayah identities are not a canonical sequence');
      }
    }
    return ayahs;
  }

  Future<List<QuranAyah>> _resolveJuz(
    QuranRepository repository,
    AyahKey anchor,
  ) async {
    final juzs = List<QuranJuz>.of(await repository.getJuzs())
      ..sort((left, right) => left.number.compareTo(right.number));
    if (juzs.isEmpty) {
      throw StateError('Canonical Juz boundaries are unavailable');
    }
    var index = -1;
    for (var candidate = 0; candidate < juzs.length; candidate++) {
      if (juzs[candidate].startsAt.compareTo(anchor) <= 0) index = candidate;
    }
    if (index < 0) throw StateError('Canonical Juz boundary is unavailable');
    final start = juzs[index].startsAt;
    late final AyahKey end;
    if (index + 1 < juzs.length) {
      final next = juzs[index + 1].startsAt;
      final throughNext = await repository.getAyahRange(start, next);
      _requireEndpoints(throughNext, start, next);
      return throughNext.sublist(0, throughNext.length - 1);
    }
    final surahs = await repository.getSurahs();
    if (surahs.isEmpty) {
      throw StateError('Canonical Quran boundary is unavailable');
    }
    final last = surahs.reduce(
      (left, right) => left.number > right.number ? left : right,
    );
    end = AyahKey(last.number, last.ayahCount);
    return _resolveRange(repository, start, end);
  }

  Future<List<QuranAyah>> _resolveRubElHizb(
    QuranRepository repository,
    AyahKey anchor,
  ) async {
    final rubs = List<QuranRubElHizb>.of(await repository.getRubElHizbs())
      ..sort((left, right) => left.number.compareTo(right.number));
    if (rubs.isEmpty) {
      throw StateError('Canonical Rub al-Hizb boundaries are unavailable');
    }
    var index = -1;
    for (var candidate = 0; candidate < rubs.length; candidate++) {
      if (rubs[candidate].startsAt.compareTo(anchor) <= 0) index = candidate;
    }
    if (index < 0) {
      throw StateError('Canonical Rub al-Hizb boundary is unavailable');
    }
    final start = rubs[index].startsAt;
    if (index + 1 < rubs.length) {
      final next = rubs[index + 1].startsAt;
      final throughNext = await repository.getAyahRange(start, next);
      _requireEndpoints(throughNext, start, next);
      return throughNext.sublist(0, throughNext.length - 1);
    }
    return _resolveQuranFromHere(repository, start);
  }

  Future<List<QuranAyah>> _resolveQuranFromHere(
    QuranRepository repository,
    AyahKey start,
  ) async {
    final finalSurah = await repository.getSurah(114);
    if (finalSurah == null || finalSurah.ayahCount != 6) {
      throw StateError('Canonical Quran final boundary is unavailable');
    }
    return _resolveRange(repository, start, const AyahKey(114, 6));
  }

  Future<List<QuranAyah>> _resolveCustomRange(
    QuranRepository repository,
    AyahKey start,
    AyahKey end,
  ) {
    if (start.compareTo(end) > 0) {
      throw StateError('Custom Quran range is reversed');
    }
    return _resolveRange(repository, start, end);
  }

  static void _requireEndpoints(
    List<QuranAyah> ayahs,
    AyahKey start,
    AyahKey end,
  ) {
    if (ayahs.isEmpty || ayahs.first.key != start || ayahs.last.key != end) {
      throw StateError('Canonical Ayah range is unavailable');
    }
  }

  static void _validateCanonicalOrder(List<QuranAyah> ayahs) {
    for (var index = 0; index < ayahs.length; index++) {
      final ayah = ayahs[index];
      if (ayah.globalIndex < 1 || ayah.globalIndex > 6236) {
        throw StateError('Canonical global Ayah number is unavailable');
      }
      if (index > 0 && ayah.globalIndex != ayahs[index - 1].globalIndex + 1) {
        throw StateError('Canonical Ayah sequence is not contiguous');
      }
    }
  }
}
