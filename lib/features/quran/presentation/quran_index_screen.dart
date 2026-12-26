import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/search/arabic_search_normalizer.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/search/quran_search.dart';
import 'package:tasbeh/features/quran/presentation/quran_index_widgets.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';
import 'package:tasbeh/features/quran/presentation/quran_reflections_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';
import 'package:tasbeh/features/quran/presentation/quran_search_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_saved_items_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_khatmah_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_audio_downloads_screen.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

final class QuranIndexScreen extends StatefulWidget {
  const QuranIndexScreen({
    this.navigation,
    this.searchRepository,
    this.quranRepository,
    this.copyTextProvider,
    this.tafsirProvider,
    this.translationController,
    this.qpcPackSource,
    this.qpcPackManifest,
    this.annotationStore,
    this.initialPosition,
    this.audioRuntime,
    @visibleForTesting this.readingPositionLoader,
    super.key,
  }) : assert(navigation == null || quranRepository != null);

  final QuranNavigation? navigation;
  final QuranSearchRepository? searchRepository;
  final QuranRepository? quranRepository;
  final QuranCopyTextProvider? copyTextProvider;
  final QuranTafsirProvider? tafsirProvider;
  final QuranTranslationController? translationController;
  final QpcV4TajweedPackSource? qpcPackSource;
  final QpcV4TajweedManifest? qpcPackManifest;
  final QuranAnnotationStore? annotationStore;
  final QuranReadingPosition? initialPosition;
  final QuranAudioRuntime? audioRuntime;
  final Future<QuranReadingPosition?> Function()? readingPositionLoader;

  bool get hasCanonicalIndex => navigation != null;
  bool get hasPaperMushaf => qpcPackSource != null && qpcPackManifest != null;

  @override
  State<QuranIndexScreen> createState() => _QuranIndexScreenState();
}

enum _QuranHubTab { surahs, divisions, references, khatmahs, notes }

/// What the index shows at its top level. The reader's own things — ribbons,
/// khatmahs and notes — live together under one name.
enum _QuranHubSection { surahs, divisions, personal }

const _hubTabsExtent = 68.0;

Future<QuranNavigationTarget?> showQuranQuickJumpSheet(
  BuildContext context,
  QuranNavigation navigation,
) => showQuranSheet<QuranNavigationTarget>(
  context: context,
  builder: (_) => _QuranJumpSheet(navigation: navigation),
);

class _QuranIndexScreenState extends State<QuranIndexScreen>
    with TickerProviderStateMixin {
  Future<_QuranIndexData>? _data;
  late final QuranAnnotationStore _annotationStore;
  _QuranHubTab _hubTab = _QuranHubTab.surahs;
  final Set<_QuranHubTab> _visitedTabs = {_QuranHubTab.surahs};

  /// Activation tokens for the personal-data tabs. Bumped when a personal
  /// tab is (re)selected or when the Hub regains focus after a pushed route
  /// (reader, search, reflections), so each mounted personal screen reloads
  /// exactly once with current data. Surah/division index data is never
  /// reloaded by this mechanism.
  final Map<_QuranHubTab, int> _personalActivations = {};
  late Future<QuranReadingPosition?> _readingPosition;
  bool _firstUsefulFrameReported = false;

  _QuranHubTab _personalTab = _QuranHubTab.references;
  final ScrollController _surahScroll = ScrollController();
  final Map<AyahKey, Future<String?>> _ayahTexts = {};
  final Map<AyahKey, Future<List<QuranAyah>>> _heroTexts = {};

  /// 1 while the tabs stand under the reading position, 0 at the top.
  late final AnimationController _heroPresence = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 320),
  );
  late final AnimationController _contentFade = AnimationController(
    vsync: this,
    value: 1,
    duration: const Duration(milliseconds: 260),
  );

  _QuranHubSection get _section => switch (_hubTab) {
    _QuranHubTab.surahs => _QuranHubSection.surahs,
    _QuranHubTab.divisions => _QuranHubSection.divisions,
    _ => _QuranHubSection.personal,
  };

  @override
  void initState() {
    super.initState();
    _annotationStore = widget.annotationStore ?? QuranAnnotationStore();
    _readingPosition = _loadReadingPosition();
    if (widget.hasCanonicalIndex) _data = _loadIndex();
    if (widget.initialPosition != null) {
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => _openInitialPosition(),
      );
    }
  }

  @override
  void dispose() {
    _surahScroll.dispose();
    _heroPresence.dispose();
    _contentFade.dispose();
    super.dispose();
  }

  void _selectTab(_QuranHubTab tab) {
    final before = _section;
    setState(() {
      _hubTab = tab;
      _visitedTabs.add(tab);
      // Re-selecting an already-active personal tab is also a request for
      // current data.
      if (tab != _QuranHubTab.surahs && tab != _QuranHubTab.divisions) {
        _personalTab = tab;
        _bumpPersonalActivation(tab);
      }
    });
    if (before == _section) return;
    final hero = _section == _QuranHubSection.surahs ? 1.0 : 0.0;
    if (MediaQuery.disableAnimationsOf(context)) {
      _heroPresence.value = hero;
      return;
    }
    _heroPresence.animateTo(hero, curve: Curves.easeOutCubic);
    _contentFade.forward(from: 0);
  }

  void _selectSection(_QuranHubSection section) => _selectTab(switch (section) {
    _QuranHubSection.surahs => _QuranHubTab.surahs,
    _QuranHubSection.divisions => _QuranHubTab.divisions,
    _QuranHubSection.personal => _personalTab,
  });

  /// Opening words shown in the index. Null when this build has no approved
  /// script font or text; the rows then fall back to plain titles.
  Future<String?> _openingWords(AyahKey key) =>
      _ayahTexts[key] ??= _loadOpeningWords(key);

  Future<String?> _loadOpeningWords(AyahKey key) async {
    try {
      await KfgqpcUthmanicHafsFont.load();
      final ayah = await widget.quranRepository?.getAyah(key);
      return ayah?.textUthmani
          .split(' ')
          .where((word) => word != '\u06DE') // the printed quarter mark
          .take(8)
          .join(' ');
    } catch (_) {
      return null;
    }
  }

  /// The ayah of the reading position with enough of what follows to fill the
  /// lines above the button.
  Future<List<QuranAyah>> _heroAyahs(QuranSurah surah, int ayahNumber) =>
      _heroTexts[AyahKey(surah.number, ayahNumber)] ??= _loadHeroAyahs(
        surah,
        ayahNumber,
      );

  Future<List<QuranAyah>> _loadHeroAyahs(
    QuranSurah surah,
    int ayahNumber,
  ) async {
    try {
      await KfgqpcUthmanicHafsFont.load();
      return await widget.quranRepository!.getAyahRange(
        AyahKey(surah.number, ayahNumber),
        AyahKey(surah.number, math.min(surah.ayahCount, ayahNumber + 11)),
      );
    } catch (_) {
      return const [];
    }
  }

  Future<QuranReadingPosition?> _loadReadingPosition() async {
    if (widget.readingPositionLoader case final loader?) return loader();
    final position = await _annotationStore.loadReadingPosition();
    if (position == null || position.surahName != null) return position;
    AyahKey? key = position.ayahKey;
    if (key == null && widget.navigation != null) {
      key = (await widget.navigation!.resolvePage(
        MushafPageKey(widget.navigation!.edition.id, position.pageNumber),
      ))?.ayahKey;
    }
    if (key == null || widget.quranRepository == null) return position;
    final surah = await widget.quranRepository!.getSurah(key.surahNumber);
    return QuranReadingPosition(
      pageNumber: position.pageNumber,
      ayahKey: position.ayahKey ?? key,
      surahName: surah?.nameArabic,
      updatedAt: position.updatedAt,
    );
  }

  void _refreshReadingPosition() {
    if (!mounted) return;
    final nextPosition = _loadReadingPosition();
    setState(() {
      _readingPosition = nextPosition;
    });
  }

  void _bumpPersonalActivation(_QuranHubTab tab) {
    _personalActivations[tab] = (_personalActivations[tab] ?? 0) + 1;
  }

  /// Reloads every mounted personal-data tab after control returns from a
  /// pushed route. Edits made inside that route (bookmarks, notes, khatmah
  /// progress, reading position) become visible without a restart.
  void _refreshPersonalTabsAfterReturn() {
    if (!mounted) return;
    setState(() {
      _bumpPersonalActivation(_QuranHubTab.references);
      _bumpPersonalActivation(_QuranHubTab.khatmahs);
      _bumpPersonalActivation(_QuranHubTab.notes);
    });
  }

  void _retryIndex() {
    if (!mounted) return;
    QuranPerformanceTrace.beginIndex('hub-retry');
    final nextData = _loadIndex();
    setState(() {
      _data = nextData;
    });
  }

  Future<void> _continueReading(QuranReadingPosition? position) async {
    final navigation = widget.navigation!;
    final target = position == null
        ? await navigation.resolveSurahStart(1)
        : position.ayahKey != null
        ? await navigation.resolveAyah(position.ayahKey!)
        : await navigation.resolvePage(
            MushafPageKey(navigation.edition.id, position.pageNumber),
          );
    await _openTarget(target);
  }

  Future<void> _openInitialPosition() async {
    final position = widget.initialPosition;
    if (position == null || !mounted) return;
    final target = position.ayahKey != null
        ? await widget.navigation!.resolveAyah(position.ayahKey!)
        : await widget.navigation!.resolvePage(
            MushafPageKey(widget.navigation!.edition.id, position.pageNumber),
          );
    await _openTarget(target);
  }

  Future<_QuranIndexData> _loadIndex() async {
    QuranPerformanceTrace.index('index-metadata-requested');
    final navigation = widget.navigation!;
    final surahs = await navigation.getSurahs();
    final starts = <AyahKey>{
      for (final surah in surahs) AyahKey(surah.number, 1),
    };
    final pageByAyah = await _loadPageMap(starts);
    final data = _QuranIndexData(
      surahs: surahs,
      juzs: const [],
      hizbs: const [],
      rubs: const [],
      pageByAyah: pageByAyah,
    );
    QuranPerformanceTrace.index('surah-index-ready');
    return data;
  }

  Future<_QuranIndexData> _loadDivisions() async {
    final navigation = widget.navigation!;
    QuranPerformanceTrace.index('division-index-requested');
    final values = await Future.wait<Object>([
      navigation.getJuzs(),
      navigation.getHizbs(),
      navigation.getRubs(),
    ]);
    final juzs = values[0] as List<QuranJuz>;
    final hizbs = values[1] as List<QuranHizb>;
    final rubs = values[2] as List<QuranRubElHizb>;
    final starts = <AyahKey>{
      for (final boundary in [...juzs, ...hizbs, ...rubs]) boundary.startsAt,
    };
    final pageByAyah = await _loadPageMap(starts);
    QuranPerformanceTrace.index('division-index-ready');
    return _QuranIndexData(
      surahs: const [],
      juzs: juzs,
      hizbs: hizbs,
      rubs: rubs,
      pageByAyah: pageByAyah,
    );
  }

  Future<Map<AyahKey, int>> _loadPageMap(Set<AyahKey> starts) async {
    final navigation = widget.navigation!;
    final allPages = navigation is QuranPageIndexProvider
        ? await (navigation as QuranPageIndexProvider).loadAyahPageIndex()
        : <AyahKey, int>{
            for (final entry in await Future.wait([
              for (final key in starts) navigation.resolveAyah(key),
            ]))
              if (entry != null) entry.ayahKey: entry.pageKey.pageNumber,
          };
    final missingStarts = starts.where((key) => allPages[key] == null).toList();
    if (missingStarts.isNotEmpty) {
      throw StateError(
        'Quran index page map is missing ${missingStarts.length} starts',
      );
    }
    return {for (final key in starts) key: allPages[key]!};
  }

  Future<void> _resolveAndOpen(
    String trigger,
    Future<QuranNavigationTarget?> Function() resolve,
  ) async {
    QuranPerformanceTrace.beginReader(trigger: trigger);
    QuranPerformanceTrace.reader('selection-received');
    final target = await resolve();
    QuranPerformanceTrace.reader(
      'target-page-resolved',
      pageNumber: target?.pageKey.pageNumber,
    );
    await _openTarget(target);
  }

  Future<void> _openSearch() async {
    if (widget.searchRepository == null) return;
    await Navigator.of(context).push<void>(
      quranFadeRoute(
        (_) => QuranSearchScreen(
          searchRepository: widget.searchRepository!,
          navigation: widget.navigation!,
          quranRepository: widget.quranRepository!,
          qpcPackSource: widget.qpcPackSource,
          qpcPackManifest: widget.qpcPackManifest,
          copyTextProvider: widget.copyTextProvider,
          tafsirProvider: widget.tafsirProvider,
          translationController: widget.translationController,
          annotationStore: _annotationStore,
          onRequestQuickJump: () =>
              showQuranQuickJumpSheet(context, widget.navigation!),
        ),
      ),
    );
    _refreshPersonalTabsAfterReturn();
  }

  Future<void> _openDownloads() async {
    final runtime = widget.audioRuntime;
    if (runtime == null) return;
    await Navigator.of(context).push<void>(
      quranFadeRoute(
        (_) => QuranAudioDownloadsScreen(
          repository: widget.quranRepository!,
          runtime: runtime,
        ),
      ),
    );
  }

  Future<void> _openTarget(
    QuranNavigationTarget? target, {
    String? activeReferenceId,
  }) async {
    if (!mounted) return;
    if (target == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحديد موضع القراءة محليًا.')),
      );
      return;
    }
    QuranPerformanceTrace.ensureReader(
      pageNumber: target.pageKey.pageNumber,
      trigger: activeReferenceId == null ? 'resolved-target' : 'reference',
    );
    QuranPerformanceTrace.reader(
      'reader-route-requested',
      pageNumber: target.pageKey.pageNumber,
    );
    await Navigator.of(context).push<void>(
      quranFadeRoute(
        (_) => QuranReaderScreen(
          repository: widget.quranRepository!,
          target: target,
          qpcPackSource: widget.qpcPackSource,
          qpcPackManifest: widget.qpcPackManifest,
          copyTextProvider: widget.copyTextProvider,
          tafsirProvider: widget.tafsirProvider,
          translationController: widget.translationController,
          annotationStore: _annotationStore,
          activeReferenceId: activeReferenceId,
          initialMode: !widget.hasPaperMushaf
              ? QuranReadingMode.text
              : QuranReadingMode.paper,
          onOpenSearch: _openSearch,
          onRequestQuickJump: () =>
              showQuranQuickJumpSheet(context, widget.navigation!),
        ),
        readerSurface: true,
      ),
    );
    _refreshReadingPosition();
    _refreshPersonalTabsAfterReturn();
  }

  Future<void> _openJump() async {
    final target = await showQuranQuickJumpSheet(context, widget.navigation!);
    if (target != null) await _openTarget(target);
  }

  Future<void> _openPaperPage(int pageNumber, {AyahKey? selectedAyah}) async {
    if (widget.qpcPackSource != null && widget.qpcPackManifest != null) {
      await Navigator.of(context).push<void>(
        quranFadeRoute(
          (_) => QpcV4QuranPaperReaderScreen(
            source: widget.qpcPackSource!,
            manifest: widget.qpcPackManifest!,
            initialPageNumber: pageNumber,
            initialAyahKey: selectedAyah,
            repository: widget.quranRepository,
            copyTextProvider: widget.copyTextProvider,
            tafsirProvider: widget.tafsirProvider,
            translationController: widget.translationController,
            annotationStore: _annotationStore,
            onOpenSearch: _openSearch,
            onRequestQuickJump: () =>
                showQuranQuickJumpSheet(context, widget.navigation!),
          ),
          readerSurface: true,
        ),
      );
      return;
    }
    throw StateError('QPC V4 Tajweed pack is unavailable');
  }

  Future<void> _openReflections() async {
    final repository = widget.quranRepository;
    if (repository == null) return;
    final key = await Navigator.of(context).push<AyahKey>(
      quranFadeRoute(
        (_) => QuranReflectionsScreen(
          repository: repository,
          store: _annotationStore,
        ),
      ),
    );
    _refreshPersonalTabsAfterReturn();
    if (key == null || !mounted) return;
    final navigation = widget.navigation;
    if (navigation != null) {
      await _openTarget(await navigation.resolveAyah(key));
      return;
    }
    final page = await _findPaperPage(key);
    if (!mounted) return;
    if (page == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('تعذر تحديد موضع الآية في المصحف.')),
      );
      return;
    }
    await _openPaperPage(page, selectedAyah: key);
  }

  Future<int?> _findPaperPage(AyahKey key) async {
    final source = widget.qpcPackSource;
    final manifest = widget.qpcPackManifest;
    if (source is! QpcV4TajweedGeometrySource || manifest == null) return null;
    var low = 1;
    var high = manifest.pageCount;
    while (low <= high) {
      final middle = (low + high) ~/ 2;
      final geometry = await source.loadPageGeometry(middle);
      if (key.compareTo(geometry.firstAyah) < 0) {
        high = middle - 1;
      } else if (key.compareTo(geometry.lastAyah) > 0) {
        low = middle + 1;
      } else {
        return middle;
      }
    }
    return null;
  }

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: SystemUiOverlayStyle(
        statusBarColor: Colors.transparent,
        statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
        statusBarBrightness: dark ? Brightness.dark : Brightness.light,
        systemNavigationBarColor: Colors.transparent,
        systemNavigationBarIconBrightness: dark
            ? Brightness.light
            : Brightness.dark,
      ),
      child: _buildIndex(context),
    );
  }

  Widget _buildIndex(BuildContext context) {
    if (!widget.hasCanonicalIndex) {
      if (widget.hasPaperMushaf) {
        return _PaperOnlyQuranView(
          pageCount: widget.qpcPackManifest!.pageCount,
          onOpenPage: _openPaperPage,
          onOpenReflections: widget.quranRepository == null
              ? null
              : _openReflections,
        );
      }
      return const _QuranUnavailableView();
    }
    return FutureBuilder<_QuranIndexData>(
      future: _data,
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return Scaffold(
            backgroundColor: QuranReadingStyle.of(context).page,
            body: const Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            backgroundColor: QuranReadingStyle.of(context).page,
            body: _IndexError(onRetry: _retryIndex),
          );
        }
        final data = snapshot.requireData;
        if (!_firstUsefulFrameReported) {
          _firstUsefulFrameReported = true;
          QuranPerformanceTrace.index('index-widget-built');
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted) return;
            QuranPerformanceTrace.finishIndex('first-useful-index-frame');
          });
        }
        return Theme(
          data: quranSheetTheme(context),
          child: Builder(builder: (context) => _buildHub(context, data)),
        );
      },
    );
  }

  Widget _buildHub(BuildContext context, _QuranIndexData data) {
    final style = QuranReadingStyle.of(context);
    final heroExtent = QuranContinueHero.heightFor(context);
    // Where the row of tabs stands: under the reading position, carried up by
    // the scroll until it rests under the title.
    double scrolled() => _surahScroll.hasClients ? _surahScroll.offset : 0;
    double tabsTop() =>
        math.max(0, heroExtent - scrolled()) * _heroPresence.value;
    final glowExtent = 460 + MediaQuery.paddingOf(context).top;
    final motion = Listenable.merge([_surahScroll, _heroPresence]);
    return Scaffold(
      backgroundColor: style.page,
      body: Stack(
        children: [
          Positioned(
            top: 0,
            left: 0,
            right: 0,
            height: glowExtent,
            child: IgnorePointer(
              child: AnimatedBuilder(
                animation: motion,
                builder: (context, child) => Opacity(
                  opacity: (tabsTop() / heroExtent).clamp(0, 1),
                  child: child,
                ),
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: const Alignment(0, -.2),
                      // Gone before the edge of the box, at any width.
                      radius:
                          glowExtent *
                          .59 /
                          math.min(
                            glowExtent,
                            MediaQuery.sizeOf(context).width,
                          ),
                      colors: [style.glow, style.glow.withValues(alpha: 0)],
                    ),
                  ),
                ),
              ),
            ),
          ),
          SafeArea(
            bottom: false,
            child: Column(
              children: [
                QuranIndexHeader(
                  actions: [
                    if (widget.searchRepository != null)
                      (
                        glyph: QuranGlyph.search,
                        label: 'البحث في القرآن',
                        onPressed: _openSearch,
                      ),
                    (
                      glyph: QuranGlyph.jump,
                      label: 'انتقال إلى صفحة أو آية',
                      onPressed: _openJump,
                    ),
                    if (widget.audioRuntime != null)
                      (
                        glyph: QuranGlyph.download,
                        label: 'التلاوات المحفوظة',
                        onPressed: _openDownloads,
                      ),
                  ],
                ),
                Expanded(
                  child: FutureBuilder<QuranReadingPosition?>(
                    future: _readingPosition,
                    builder: (context, position) => Stack(
                      children: [
                        Positioned.fill(
                          child: FadeTransition(
                            opacity: _contentFade,
                            child: _buildSections(data, position, heroExtent),
                          ),
                        ),
                        AnimatedBuilder(
                          animation: motion,
                          builder: (context, child) {
                            final top = tabsTop();
                            final solid = style.page.withValues(
                              alpha: (1 - top / 28).clamp(0, 1),
                            );
                            final clear = style.page.withValues(alpha: 0);
                            return Positioned(
                              top: top,
                              left: 0,
                              right: 0,
                              height: _hubTabsExtent,
                              child: DecoratedBox(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topCenter,
                                    end: Alignment.bottomCenter,
                                    colors: [solid, solid, clear],
                                    stops: const [0, .8, 1],
                                  ),
                                ),
                                child: child,
                              ),
                            );
                          },
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(20, 10, 20, 10),
                            child: QuranSegments<_QuranHubSection>(
                              key: const ValueKey('quran-hub-tabs'),
                              values: const [
                                (_QuranHubSection.surahs, 'السور'),
                                (_QuranHubSection.divisions, 'الأجزاء'),
                                (_QuranHubSection.personal, 'علاماتي'),
                              ],
                              selected: _section,
                              onSelected: _selectSection,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSections(
    _QuranIndexData data,
    AsyncSnapshot<QuranReadingPosition?> position,
    double heroExtent,
  ) => IndexedStack(
    index: _section.index,
    sizing: StackFit.expand,
    children: [
      _buildSurahs(data, position, heroExtent),
      Padding(
        padding: const EdgeInsets.only(top: _hubTabsExtent),
        child: _visitedTabs.contains(_QuranHubTab.divisions)
            ? _buildDivisions(data, position.data)
            : const SizedBox.shrink(),
      ),
      Padding(
        padding: const EdgeInsets.only(top: _hubTabsExtent),
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: QuranSegments<_QuranHubTab>(
                key: const ValueKey('quran-personal-tabs'),
                quiet: true,
                height: 44,
                values: const [
                  (_QuranHubTab.references, 'المرجعيات'),
                  (_QuranHubTab.khatmahs, 'الختمات'),
                  (_QuranHubTab.notes, 'الملاحظات'),
                ],
                selected: _personalTab,
                onSelected: _selectTab,
              ),
            ),
            Expanded(
              child: IndexedStack(
                index: _personalTab.index - _QuranHubTab.references.index,
                children: [
                  for (final tab in const [
                    _QuranHubTab.references,
                    _QuranHubTab.khatmahs,
                    _QuranHubTab.notes,
                  ])
                    _visitedTabs.contains(tab)
                        ? _buildPersonalTab(tab)
                        : const SizedBox.shrink(),
                ],
              ),
            ),
          ],
        ),
      ),
    ],
  );

  Widget _buildSurahs(
    _QuranIndexData data,
    AsyncSnapshot<QuranReadingPosition?> snapshot,
    double heroExtent,
  ) {
    final position = snapshot.data;
    final loading = snapshot.connectionState != ConnectionState.done;
    final key = position == null ? const AyahKey(1, 1) : position.ayahKey;
    final named = key == null
        ? null
        : data.surahs
              .where((surah) => surah.number == key.surahNumber)
              .firstOrNull;
    return _SurahList(
      controller: _surahScroll,
      heroExtent: heroExtent,
      hero: FutureBuilder<List<QuranAyah>>(
        future: loading || key == null || named == null
            ? null
            : _heroAyahs(named, key.ayahNumber),
        builder: (context, ayah) => QuranContinueHero(
          surahNumber: loading ? null : key?.surahNumber,
          surahName: loading
              ? ''
              : position?.surahName ?? named?.nameArabic ?? 'القرآن الكريم',
          pageNumber: position?.pageNumber ?? 1,
          ayahNumber: key?.ayahNumber,
          ayahs: ayah.data ?? const [],
          loading: loading,
          started: position != null,
          onContinue: () => _continueReading(position),
        ),
      ),
      surahs: data.surahs,
      pageForSurah: (surah) => data.pageByAyah[AyahKey(surah.number, 1)],
      onSelected: (surah) => _resolveAndOpen(
        'surah-selected-${surah.number}',
        () => widget.navigation!.resolveSurahStart(surah.number),
      ),
    );
  }

  Widget _buildDivisions(
    _QuranIndexData index,
    QuranReadingPosition? position,
  ) => _LazyQuranDivisionsTab(
    load: _loadDivisions,
    position: position,
    textFor: _openingWords,
    surahNameFor: (key) => index.surahs
        .where((surah) => surah.number == key.surahNumber)
        .firstOrNull
        ?.nameArabic,
    onJuzSelected: (boundary) => _resolveAndOpen(
      'juz-selected-${boundary.number}',
      () => widget.navigation!.resolveJuzStart(boundary.number),
    ),
    onHizbSelected: (boundary) => _resolveAndOpen(
      'hizb-selected-${boundary.number}',
      () => widget.navigation!.resolveHizbStart(boundary.number),
    ),
    onRubSelected: (boundary) => _resolveAndOpen(
      'rub-selected-${boundary.number}',
      () => widget.navigation!.resolveRubStart(boundary.number),
    ),
  );

  Widget _buildPersonalTab(_QuranHubTab tab) => switch (tab) {
    _QuranHubTab.references => QuranSavedItemsScreen(
      key: const PageStorageKey<String>('quran-references-tab'),
      activation: _personalActivations[tab] ?? 0,
      store: _annotationStore,
      repository: widget.quranRepository!,
      navigation: widget.navigation!,
      embedded: true,
      onOpenRequest: (request) => _openTarget(
        request.target,
        activeReferenceId: request.activeReferenceId,
      ),
    ),
    _QuranHubTab.khatmahs => QuranKhatmahScreen(
      key: const PageStorageKey<String>('quran-khatmah-tab'),
      activation: _personalActivations[tab] ?? 0,
      store: _annotationStore,
      embedded: true,
      onOpenPage: (page) async {
        await _openTarget(
          await widget.navigation!.resolvePage(
            MushafPageKey(widget.navigation!.edition.id, page),
          ),
        );
      },
    ),
    _QuranHubTab.notes => QuranReflectionsScreen(
      key: const PageStorageKey<String>('quran-notes-tab'),
      activation: _personalActivations[tab] ?? 0,
      repository: widget.quranRepository!,
      store: _annotationStore,
      embedded: true,
      notesOnly: true,
      pageForAyah: (key) async =>
          (await widget.navigation!.resolveAyah(key))?.pageKey.pageNumber,
      onOpenAyah: (key) async =>
          _openTarget(await widget.navigation!.resolveAyah(key)),
    ),
    _ => throw StateError('Not a personal tab: $tab'),
  };
}

final class _PaperOnlyQuranView extends StatefulWidget {
  const _PaperOnlyQuranView({
    required this.pageCount,
    required this.onOpenPage,
    required this.onOpenReflections,
  });

  final int pageCount;
  final ValueChanged<int> onOpenPage;
  final VoidCallback? onOpenReflections;

  @override
  State<_PaperOnlyQuranView> createState() => _PaperOnlyQuranViewState();
}

class _PaperOnlyQuranViewState extends State<_PaperOnlyQuranView> {
  final _pageController = TextEditingController();
  String? _error;

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _openRequestedPage() {
    final page = _parseLocalizedInt(_pageController.text);
    if (page == null || page < 1 || page > widget.pageCount) {
      setState(() => _error = 'أدخل رقم صفحة من ١ إلى ${widget.pageCount}.');
      return;
    }
    setState(() => _error = null);
    widget.onOpenPage(page);
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'القرآن الكريم',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          if (widget.onOpenReflections != null)
            IconButton(
              tooltip: 'تأملاتي',
              onPressed: widget.onOpenReflections,
              icon: const Icon(Icons.edit_note_rounded),
            ),
          const SizedBox(width: 8),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: AppGlassSurface(
            borderRadius: BorderRadius.circular(24),
            level: AppGlassSurfaceLevel.reader,
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Icon(
                    Icons.menu_book_rounded,
                    size: 52,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 16),
                  Text(
                    'المصحف الشريف',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 24,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'نسخة بحثية محلية · ${widget.pageCount} صفحة',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => widget.onOpenPage(1),
                    icon: const Icon(Icons.menu_book_outlined),
                    label: const Text('فتح المصحف'),
                    style: const ButtonStyle(
                      minimumSize: WidgetStatePropertyAll(Size.fromHeight(52)),
                    ),
                  ),
                  const SizedBox(height: 20),
                  TextField(
                    controller: _pageController,
                    keyboardType: TextInputType.number,
                    inputFormatters: [
                      FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
                    ],
                    onSubmitted: (_) => _openRequestedPage(),
                    decoration: InputDecoration(
                      labelText: 'الانتقال إلى صفحة',
                      errorText: _error,
                      suffixIcon: IconButton(
                        tooltip: 'انتقال',
                        onPressed: _openRequestedPage,
                        icon: const Icon(Icons.arrow_back_rounded),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'البحث ووضع النص غير متاحين حتى تُضاف بيانات القرآن الأساسية المعتمدة.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      height: 1.5,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _QuranIndexData {
  const _QuranIndexData({
    required this.surahs,
    required this.juzs,
    required this.hizbs,
    required this.rubs,
    required this.pageByAyah,
  });

  final List<QuranSurah> surahs;
  final List<QuranJuz> juzs;
  final List<QuranHizb> hizbs;
  final List<QuranRubElHizb> rubs;
  final Map<AyahKey, int> pageByAyah;
}

final class _LazyQuranDivisionsTab extends StatefulWidget {
  const _LazyQuranDivisionsTab({
    required this.load,
    required this.position,
    required this.textFor,
    required this.surahNameFor,
    required this.onJuzSelected,
    required this.onHizbSelected,
    required this.onRubSelected,
  });

  final Future<_QuranIndexData> Function() load;
  final QuranReadingPosition? position;
  final Future<String?> Function(AyahKey key) textFor;
  final String? Function(AyahKey key) surahNameFor;
  final ValueChanged<QuranBoundary> onJuzSelected;
  final ValueChanged<QuranBoundary> onHizbSelected;
  final ValueChanged<QuranBoundary> onRubSelected;

  @override
  State<_LazyQuranDivisionsTab> createState() => _LazyQuranDivisionsTabState();
}

class _LazyQuranDivisionsTabState extends State<_LazyQuranDivisionsTab> {
  late Future<_QuranIndexData> _data;

  @override
  void initState() {
    super.initState();
    _data = widget.load();
  }

  void _retry() => setState(() {
    // Let FutureBuilder subscribe during this rebuild before retry execution,
    // including providers which fail before their first await.
    _data = Future<_QuranIndexData>(widget.load);
  });

  @override
  Widget build(BuildContext context) => FutureBuilder<_QuranIndexData>(
    future: _data,
    builder: (context, snapshot) {
      if (snapshot.connectionState != ConnectionState.done) {
        return const Center(child: CircularProgressIndicator());
      }
      if (snapshot.hasError || !snapshot.hasData) {
        return _IndexError(onRetry: _retry);
      }
      return _QuranDivisionsTab(
        data: snapshot.requireData,
        position: widget.position,
        textFor: widget.textFor,
        surahNameFor: widget.surahNameFor,
        onJuzSelected: widget.onJuzSelected,
        onHizbSelected: widget.onHizbSelected,
        onRubSelected: widget.onRubSelected,
      );
    },
  );
}

final class _QuranDivisionsTab extends StatefulWidget {
  const _QuranDivisionsTab({
    required this.data,
    required this.position,
    required this.textFor,
    required this.surahNameFor,
    required this.onJuzSelected,
    required this.onHizbSelected,
    required this.onRubSelected,
  });

  final _QuranIndexData data;
  final QuranReadingPosition? position;
  final Future<String?> Function(AyahKey key) textFor;
  final String? Function(AyahKey key) surahNameFor;
  final ValueChanged<QuranBoundary> onJuzSelected;
  final ValueChanged<QuranBoundary> onHizbSelected;
  final ValueChanged<QuranBoundary> onRubSelected;

  @override
  State<_QuranDivisionsTab> createState() => _QuranDivisionsTabState();
}

final class _QuranDivisionsTabState extends State<_QuranDivisionsTab> {
  late int? _expanded = _reached(widget.data.juzs);
  late final ScrollController _scroll = ScrollController(
    // Open near the juz being read instead of at the first one.
    initialScrollOffset: math.max(0, ((_expanded ?? 1) - 2) * 73),
  );

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  /// The number of the last boundary at or before the reading position.
  int? _reached(List<QuranBoundary> boundaries) {
    final position = widget.position;
    if (position == null) return null;
    int? number;
    for (final boundary in boundaries) {
      final reached = switch (position.ayahKey) {
        final key? => boundary.startsAt.compareTo(key) <= 0,
        null =>
          (widget.data.pageByAyah[boundary.startsAt] ?? 1 << 20) <=
              position.pageNumber,
      };
      if (!reached) break;
      number = boundary.number;
    }
    return number;
  }

  List<({QuranBoundary rub, QuranBoundary? hizb, int quarter})> _quarters(
    int index,
  ) {
    final data = widget.data;
    final start = data.juzs[index].startsAt;
    final end = index + 1 < data.juzs.length
        ? data.juzs[index + 1].startsAt
        : null;
    return [
      for (final rub in data.rubs)
        if (rub.startsAt.compareTo(start) >= 0 &&
            (end == null || rub.startsAt.compareTo(end) < 0))
          (
            rub: rub,
            hizb: data.hizbs
                .where((hizb) => hizb.startsAt == rub.startsAt)
                .firstOrNull,
            quarter: (rub.number - 1) % 4,
          ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final juzs = widget.data.juzs;
    final current = _reached(juzs);
    final currentQuarter = _reached(widget.data.rubs);
    return ListView.builder(
      key: const PageStorageKey<String>('quran-juz-list'),
      controller: _scroll,
      padding: const EdgeInsets.only(bottom: 128),
      itemCount: juzs.length,
      itemBuilder: (context, index) {
        final juz = juzs[index];
        return QuranJuzRow(
          key: ValueKey('quran-juz-${juz.number}'),
          juz: juz,
          quarters: _quarters(index),
          expanded: _expanded == juz.number,
          current: current == juz.number,
          currentQuarter: currentQuarter,
          textFor: widget.textFor,
          pageFor: (key) => widget.data.pageByAyah[key],
          surahNameFor: widget.surahNameFor,
          onOpen: () => widget.onJuzSelected(juz),
          onToggle: () => setState(
            () => _expanded = _expanded == juz.number ? null : juz.number,
          ),
          onQuarter: (rub, hizb) => hizb == null
              ? widget.onRubSelected(rub)
              : widget.onHizbSelected(hizb),
        );
      },
    );
  }
}

final class _SurahList extends StatefulWidget {
  const _SurahList({
    required this.controller,
    required this.hero,
    required this.heroExtent,
    required this.surahs,
    required this.onSelected,
    required this.pageForSurah,
  });

  final ScrollController controller;
  final Widget hero;
  final double heroExtent;
  final List<QuranSurah> surahs;
  final ValueChanged<QuranSurah> onSelected;
  final int? Function(QuranSurah) pageForSurah;

  @override
  State<_SurahList> createState() => _SurahListState();
}

final class _SurahListState extends State<_SurahList> {
  final FocusNode _filterFocus = FocusNode();
  String _query = '';

  @override
  void initState() {
    super.initState();
    _filterFocus.addListener(_liftFilter);
  }

  @override
  void dispose() {
    _filterFocus.dispose();
    super.dispose();
  }

  /// Typing needs the room: bring the field right under the tabs.
  void _liftFilter() {
    if (!_filterFocus.hasFocus || !widget.controller.hasClients) return;
    if (widget.controller.offset >= widget.heroExtent) return;
    widget.controller.animateTo(
      widget.heroExtent,
      duration: const Duration(milliseconds: 320),
      curve: Curves.easeOutCubic,
    );
  }

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final normalized = ArabicSearchNormalizer.normalize(_query);
    final westernNumber = _parseLocalizedInt(_query);
    final visible = widget.surahs
        .where((surah) {
          if (normalized.isEmpty) return true;
          return ArabicSearchNormalizer.normalize(
                surah.nameArabic,
              ).contains(normalized) ||
              surah.number == westernNumber;
        })
        .toList(growable: false);
    return LayoutBuilder(
      builder: (context, constraints) => CustomScrollView(
        controller: widget.controller,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          SliverToBoxAdapter(child: widget.hero),
          const SliverToBoxAdapter(child: SizedBox(height: _hubTabsExtent)),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 6),
              child: TextField(
                key: const ValueKey('quran-surah-filter'),
                focusNode: _filterFocus,
                onChanged: (value) => setState(() => _query = value),
                scrollPadding: EdgeInsets.zero,
                style: style.sans(15),
                decoration: InputDecoration(
                  hintText: 'ابحث باسم السورة أو رقمها',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(vertical: 11),
                  prefixIcon: Padding(
                    padding: const EdgeInsetsDirectional.only(
                      start: 16,
                      end: 10,
                    ),
                    child: QuranIcon(
                      QuranGlyph.search,
                      size: 18,
                      color: style.faint,
                    ),
                  ),
                  prefixIconConstraints: const BoxConstraints(minHeight: 44),
                  border: _filterBorder(Colors.transparent),
                  enabledBorder: _filterBorder(style.line),
                  focusedBorder: _filterBorder(style.accent),
                  fillColor: Colors.transparent,
                ),
              ),
            ),
          ),
          if (visible.isEmpty)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(32, 44, 32, 32),
                child: Column(
                  children: [
                    QuranIcon(QuranGlyph.search, size: 34, color: style.faint),
                    const SizedBox(height: 14),
                    Text('لا توجد سورة مطابقة', style: style.title(18)),
                    const SizedBox(height: 4),
                    Text(
                      'جرّب اسمًا آخر أو رقم السورة',
                      style: style.sans(14, color: style.soft),
                    ),
                  ],
                ),
              ),
            )
          else
            SliverList.builder(
              itemCount: visible.length,
              itemBuilder: (context, index) {
                final surah = visible[index];
                return QuranSurahRow(
                  key: ValueKey('quran-surah-${surah.number}'),
                  surah: surah,
                  page: widget.pageForSurah(surah),
                  onTap: () => widget.onSelected(surah),
                );
              },
            ),
          SliverToBoxAdapter(
            // Room for a short result list to stay up under the field.
            child: SizedBox(
              height: normalized.isEmpty ? 128 : constraints.maxHeight,
            ),
          ),
        ],
      ),
    );
  }

  InputBorder _filterBorder(Color color) => OutlineInputBorder(
    borderRadius: BorderRadius.circular(22),
    borderSide: BorderSide(color: color),
  );
}

final class _QuranUnavailableView extends StatelessWidget {
  const _QuranUnavailableView();

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text(
          'القرآن الكريم',
          style: TextStyle(
            fontFamily: AppFonts.primary,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: AppGlassSurface(
            borderRadius: BorderRadius.circular(24),
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.menu_book_outlined,
                    size: 52,
                    color: colors.primary,
                  ),
                  const SizedBox(height: 18),
                  Text(
                    'البنية المحلية جاهزة',
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 23,
                      fontWeight: FontWeight.w700,
                      color: colors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'لم تُضف بيانات القرآن الإنتاجية المعتمدة بعد. ستظهر هنا '
                    'الفهارس والبحث ووضع النص فور اعتماد المصدر والتحقق من سلامته.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      height: 1.7,
                      color: colors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.offline_bolt_outlined,
                          color: colors.onPrimaryContainer ?? colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'القراءة والبحث سيعملان دون إنترنت',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              color:
                                  colors.onPrimaryContainer ?? colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _IndexError extends StatelessWidget {
  const _IndexError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(Icons.error_outline_rounded, size: 48),
          const SizedBox(height: 12),
          const Text(
            'تعذر تحميل الفهرس المحلي.',
            style: TextStyle(fontFamily: AppFonts.thmanyahSans),
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    ),
  );
}

enum _JumpKind { page, ayah, juz, hizb, rub }

final class _QuranJumpSheet extends StatefulWidget {
  const _QuranJumpSheet({required this.navigation});

  final QuranNavigation navigation;

  @override
  State<_QuranJumpSheet> createState() => _QuranJumpSheetState();
}

class _QuranJumpSheetState extends State<_QuranJumpSheet> {
  static const _lastKindKey = 'quran.jump.last_kind';
  static _JumpKind? _cachedKind;

  final _page = TextEditingController();
  _JumpKind _kind = _cachedKind ?? _JumpKind.page;
  late final Future<_QuranIndexData> _data;
  int _surahNumber = 1;
  int _ayahNumber = 1;
  int _boundaryNumber = 1;
  String? _error;
  bool _resolving = false;

  @override
  void initState() {
    super.initState();
    _restoreKind();
    _data =
        Future.wait<Object>([
          widget.navigation.getSurahs(),
          widget.navigation.getJuzs(),
          widget.navigation.getHizbs(),
          widget.navigation.getRubs(),
        ]).then(
          (values) => _QuranIndexData(
            surahs: values[0] as List<QuranSurah>,
            juzs: values[1] as List<QuranJuz>,
            hizbs: values[2] as List<QuranHizb>,
            rubs: values[3] as List<QuranRubElHizb>,
            pageByAyah: const {},
          ),
        );
  }

  Future<void> _restoreKind() async {
    if (_cachedKind != null) return;
    final prefs = await SharedPreferences.getInstance();
    final name = prefs.getString(_lastKindKey);
    final restored = _JumpKind.values
        .where((kind) => kind.name == name)
        .firstOrNull;
    if (!mounted || restored == null) return;
    _cachedKind = restored;
    setState(() => _kind = restored);
  }

  Future<void> _selectKind(_JumpKind kind) async {
    setState(() {
      _kind = kind;
      _boundaryNumber = 1;
      _error = null;
    });
    _cachedKind = kind;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastKindKey, kind.name);
  }

  @override
  void dispose() {
    _page.dispose();
    super.dispose();
  }

  Future<void> _resolve() async {
    setState(() {
      _resolving = true;
      _error = null;
    });
    QuranNavigationTarget? target;
    if (_kind == _JumpKind.page) {
      final page = _parseLocalizedInt(_page.text);
      if (page != null && page > 0) {
        target = await widget.navigation.resolvePage(
          MushafPageKey(widget.navigation.edition.id, page),
        );
      }
    } else if (_kind == _JumpKind.ayah) {
      target = await widget.navigation.resolveAyah(
        AyahKey(_surahNumber, _ayahNumber),
      );
    } else if (_kind == _JumpKind.juz) {
      target = await widget.navigation.resolveJuzStart(_boundaryNumber);
    } else if (_kind == _JumpKind.hizb) {
      target = await widget.navigation.resolveHizbStart(_boundaryNumber);
    } else {
      target = await widget.navigation.resolveRubStart(_boundaryNumber);
    }
    if (!mounted) return;
    if (target == null) {
      setState(() {
        _resolving = false;
        _error = 'الموضع غير موجود في البيانات المحلية المحددة.';
      });
      return;
    }
    Navigator.of(context).pop(target);
  }

  @override
  Widget build(BuildContext context) => Padding(
    padding: EdgeInsets.fromLTRB(
      20,
      8,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 18,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        QuranSheetHeader(
          title: 'انتقال مباشر',
          onClose: () => Navigator.of(context).pop(),
        ),
        const SizedBox(height: 14),
        QuranSegments<_JumpKind>(
          values: const [
            (_JumpKind.page, 'صفحة'),
            (_JumpKind.ayah, 'آية'),
            (_JumpKind.juz, 'جزء'),
            (_JumpKind.hizb, 'حزب'),
            (_JumpKind.rub, 'ربع'),
          ],
          selected: _kind,
          onSelected: _selectKind,
        ),
        const SizedBox(height: 16),
        if (_kind == _JumpKind.page)
          TextField(
            controller: _page,
            autofocus: true,
            keyboardType: TextInputType.number,
            inputFormatters: [
              FilteringTextInputFormatter.allow(RegExp('[0-9٠-٩۰-۹]')),
            ],
            decoration: InputDecoration(
              labelText:
                  'رقم الصفحة (١–${ArabicNumerals.integer(widget.navigation.edition.pageCount)})',
            ),
          )
        else
          FutureBuilder<_QuranIndexData>(
            future: _data,
            builder: (context, snapshot) {
              if (!snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              final data = snapshot.requireData;
              if (_kind == _JumpKind.ayah) {
                final selected = data.surahs.firstWhere(
                  (surah) => surah.number == _surahNumber,
                );
                return Row(
                  children: [
                    Expanded(
                      flex: 2,
                      child: DropdownButtonFormField<int>(
                        key: const ValueKey('quran-jump-surah'),
                        isExpanded: true,
                        initialValue: _surahNumber,
                        decoration: const InputDecoration(labelText: 'السورة'),
                        items: [
                          for (final surah in data.surahs)
                            DropdownMenuItem(
                              value: surah.number,
                              child: Text(surah.nameArabic),
                            ),
                        ],
                        onChanged: (value) => setState(() {
                          _surahNumber = value ?? 1;
                          _ayahNumber = 1;
                        }),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: DropdownButtonFormField<int>(
                        key: ValueKey('quran-jump-ayah-$_surahNumber'),
                        isExpanded: true,
                        initialValue: _ayahNumber,
                        decoration: const InputDecoration(labelText: 'الآية'),
                        items: [
                          for (var ayah = 1; ayah <= selected.ayahCount; ayah++)
                            DropdownMenuItem(
                              value: ayah,
                              child: Text(ArabicNumerals.integer(ayah)),
                            ),
                        ],
                        onChanged: (value) =>
                            setState(() => _ayahNumber = value ?? 1),
                      ),
                    ),
                  ],
                );
              }
              final boundaries = switch (_kind) {
                _JumpKind.juz => data.juzs,
                _JumpKind.hizb => data.hizbs,
                _JumpKind.rub => data.rubs,
                _ => const <QuranBoundary>[],
              };
              if (boundaries.isEmpty) {
                return const Text(
                  'لا تتوفر حدود موثقة لهذا التقسيم في البيانات المحلية.',
                );
              }
              return DropdownButtonFormField<int>(
                isExpanded: true,
                initialValue: _boundaryNumber,
                decoration: const InputDecoration(labelText: 'الرقم'),
                items: [
                  for (final boundary in boundaries)
                    DropdownMenuItem(
                      value: boundary.number,
                      child: Text(ArabicNumerals.integer(boundary.number)),
                    ),
                ],
                onChanged: (value) =>
                    setState(() => _boundaryNumber = value ?? 1),
              );
            },
          ),
        if (_error != null) ...[
          const SizedBox(height: 10),
          Text(
            _error!,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              color: Theme.of(context).colorScheme.error,
            ),
          ),
        ],
        const SizedBox(height: 20),
        QuranPrimaryButton(
          label: 'انتقال',
          busy: _resolving,
          onPressed: _resolving ? null : _resolve,
        ),
      ],
    ),
  );
}

int? _parseLocalizedInt(String value) {
  const arabicIndic = '٠١٢٣٤٥٦٧٨٩';
  const easternArabicIndic = '۰۱۲۳۴۵۶۷۸۹';
  final normalized = StringBuffer();
  for (final rune in value.trim().runes) {
    final character = String.fromCharCode(rune);
    final arabicIndex = arabicIndic.indexOf(character);
    final easternIndex = easternArabicIndic.indexOf(character);
    if (arabicIndex >= 0) {
      normalized.write(arabicIndex);
    } else if (easternIndex >= 0) {
      normalized.write(easternIndex);
    } else {
      normalized.write(character);
    }
  }
  return int.tryParse(normalized.toString());
}
