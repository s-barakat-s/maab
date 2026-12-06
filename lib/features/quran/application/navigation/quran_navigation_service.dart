import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/mushaf_layout_repository.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/navigation/qpc_v4_index_page_map.g.dart';

final class QuranNavigationService implements QuranNavigation {
  const QuranNavigationService({
    required QuranRepository quranRepository,
    required MushafLayoutRepository layoutRepository,
    required this.edition,
  }) : _quranRepository = quranRepository,
       _layoutRepository = layoutRepository;

  final QuranRepository _quranRepository;
  final MushafLayoutRepository _layoutRepository;

  @override
  final MushafEdition edition;

  @override
  Future<List<QuranSurah>> getSurahs() => _quranRepository.getSurahs();

  @override
  Future<List<QuranJuz>> getJuzs() => _quranRepository.getJuzs();

  @override
  Future<List<QuranHizb>> getHizbs() => _quranRepository.getHizbs();

  @override
  Future<List<QuranRubElHizb>> getRubs() => _quranRepository.getRubElHizbs();

  @override
  Future<QuranNavigationTarget?> resolveSurahStart(int surahNumber) async {
    final surah = await _quranRepository.getSurah(surahNumber);
    return surah == null ? null : resolveAyah(AyahKey(surah.number, 1));
  }

  @override
  Future<QuranNavigationTarget?> resolveJuzStart(int juzNumber) async {
    final boundary = await _quranRepository.getJuz(juzNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveHizbStart(int hizbNumber) async {
    final boundary = await _quranRepository.getHizb(hizbNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveRubStart(int rubNumber) async {
    final boundary = await _quranRepository.getRubElHizb(rubNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveAyah(AyahKey key) async {
    if (!await _quranRepository.containsAyah(key)) return null;
    final page = await _layoutRepository.getPageForAyah(key);
    if (page == null || page.mushafId != edition.id) return null;
    return QuranNavigationTarget(ayahKey: key, pageKey: page);
  }

  @override
  Future<QuranNavigationTarget?> resolvePage(MushafPageKey key) async {
    if (key.mushafId != edition.id || key.pageNumber > edition.pageCount) {
      return null;
    }
    if (await _layoutRepository.getPage(key) == null) return null;
    final placements = await _layoutRepository.getWordPlacements(key);
    final anchor = placements.firstOrNull?.ayahKey;
    if (anchor == null || !await _quranRepository.containsAyah(anchor)) {
      return null;
    }
    return QuranNavigationTarget(ayahKey: anchor, pageKey: key);
  }
}

/// Canonical navigation over the authenticated QPC geometry already bundled
/// with the paper Mushaf. Index starts use the build-time verified compact
/// map; arbitrary Ayahs retain the logarithmic geometry lookup.
final class QpcV4QuranNavigationService
    implements QuranNavigation, QuranPageIndexProvider {
  QpcV4QuranNavigationService({
    required QuranRepository quranRepository,
    required QpcV4TajweedGeometrySource geometrySource,
    required this.edition,
  }) : _quranRepository = quranRepository,
       _geometrySource = geometrySource;

  final QuranRepository _quranRepository;
  final QpcV4TajweedGeometrySource _geometrySource;
  final Map<AyahKey, QuranNavigationTarget> _resolvedAyahs = {};

  @override
  Future<Map<AyahKey, int>> loadAyahPageIndex() {
    if (edition.editionVersion != qpcV4IndexRenderFingerprint) {
      throw StateError(
        'QPC index map does not match the active render fingerprint',
      );
    }
    return Future.value(qpcV4IndexPageByAyah);
  }

  @override
  final MushafEdition edition;

  @override
  Future<List<QuranSurah>> getSurahs() => _quranRepository.getSurahs();
  @override
  Future<List<QuranJuz>> getJuzs() => _quranRepository.getJuzs();
  @override
  Future<List<QuranHizb>> getHizbs() => _quranRepository.getHizbs();
  @override
  Future<List<QuranRubElHizb>> getRubs() => _quranRepository.getRubElHizbs();

  @override
  Future<QuranNavigationTarget?> resolveSurahStart(int surahNumber) {
    if (surahNumber < 1 || surahNumber > qpcV4IndexBoundaryCounts.surahs) {
      return Future.value(null);
    }
    final key = AyahKey(surahNumber, 1);
    final page = qpcV4IndexPageByAyah[key];
    if (page == null || edition.editionVersion != qpcV4IndexRenderFingerprint) {
      return Future.value(null);
    }
    final target = QuranNavigationTarget(
      ayahKey: key,
      pageKey: MushafPageKey(edition.id, page),
    );
    _resolvedAyahs[key] = target;
    return Future.value(target);
  }

  @override
  Future<QuranNavigationTarget?> resolveJuzStart(int juzNumber) async {
    final boundary = await _quranRepository.getJuz(juzNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveHizbStart(int hizbNumber) async {
    final boundary = await _quranRepository.getHizb(hizbNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveRubStart(int rubNumber) async {
    final boundary = await _quranRepository.getRubElHizb(rubNumber);
    return boundary == null ? null : resolveAyah(boundary.startsAt);
  }

  @override
  Future<QuranNavigationTarget?> resolveAyah(AyahKey key) async {
    final cached = _resolvedAyahs[key];
    if (cached != null) return cached;
    if (!await _quranRepository.containsAyah(key)) return null;
    final indexedPage = qpcV4IndexPageByAyah[key];
    if (indexedPage != null &&
        edition.editionVersion == qpcV4IndexRenderFingerprint) {
      final target = QuranNavigationTarget(
        ayahKey: key,
        pageKey: MushafPageKey(edition.id, indexedPage),
      );
      _resolvedAyahs[key] = target;
      return target;
    }
    var low = 1;
    var high = edition.pageCount;
    while (low <= high) {
      final page = (low + high) ~/ 2;
      final geometry = await _geometrySource.loadPageGeometry(page);
      if (key.compareTo(geometry.firstAyah) < 0) {
        high = page - 1;
      } else if (key.compareTo(geometry.lastAyah) > 0) {
        low = page + 1;
      } else {
        final target = QuranNavigationTarget(
          ayahKey: key,
          pageKey: MushafPageKey(edition.id, page),
        );
        _resolvedAyahs[key] = target;
        return target;
      }
    }
    return null;
  }

  @override
  Future<QuranNavigationTarget?> resolvePage(MushafPageKey key) async {
    if (key.mushafId != edition.id || key.pageNumber > edition.pageCount) {
      return null;
    }
    final geometry = await _geometrySource.loadPageGeometry(key.pageNumber);
    return QuranNavigationTarget(ayahKey: geometry.firstAyah, pageKey: key);
  }
}
