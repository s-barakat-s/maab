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
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_reflections_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';
import 'package:tasbeh/features/quran/presentation/quran_search_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_saved_items_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_khatmah_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_audio_downloads_screen.dart';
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

enum _QuranIndexKind { surahs, juzs, hizbs, rubs }

enum _QuranHubTab { surahs, divisions, references, khatmahs, notes }

Future<QuranNavigationTarget?> showQuranQuickJumpSheet(
  BuildContext context,
  QuranNavigation navigation,
) => showModalBottomSheet<QuranNavigationTarget>(
  context: context,
  isScrollControlled: true,
  useSafeArea: true,
  builder: (_) => _QuranJumpSheet(navigation: navigation),
);

class _QuranIndexScreenState extends State<QuranIndexScreen> {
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
          return const Scaffold(
            backgroundColor: Colors.transparent,
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snapshot.hasError || !snapshot.hasData) {
          return Scaffold(
            backgroundColor: Colors.transparent,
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
        return DefaultTabController(
          length: _QuranHubTab.values.length,
          initialIndex: _hubTab.index,
          child: Scaffold(
            backgroundColor: Colors.transparent,
            appBar: AppBar(
              backgroundColor: Colors.transparent,
              systemOverlayStyle: SystemUiOverlayStyle(
                statusBarColor: Colors.transparent,
                statusBarIconBrightness:
                    Theme.of(context).brightness == Brightness.dark
                    ? Brightness.light
                    : Brightness.dark,
                statusBarBrightness:
                    Theme.of(context).brightness == Brightness.dark
                    ? Brightness.dark
                    : Brightness.light,
              ),
              title: const Text(
                'القرآن الكريم',
                style: TextStyle(
                  fontFamily: AppFonts.primary,
                  fontSize: 28,
                  fontWeight: FontWeight.w700,
                ),
              ),
              actions: [
                IconButton(
                  tooltip: 'انتقال إلى صفحة أو آية',
                  onPressed: _openJump,
                  icon: Icon(
                    Icons.my_location_rounded,
                    color: context.appColors.primary,
                  ),
                ),
                if (widget.searchRepository != null)
                  IconButton(
                    tooltip: 'البحث في القرآن',
                    onPressed: _openSearch,
                    icon: Icon(
                      Icons.search_rounded,
                      color: context.appColors.primary,
                    ),
                  ),
                if (widget.audioRuntime != null)
                  IconButton(
                    tooltip: 'التلاوات المحفوظة',
                    onPressed: _openDownloads,
                    icon: Icon(
                      Icons.download_for_offline_outlined,
                      color: context.appColors.primary,
                    ),
                  ),
                const SizedBox(width: 8),
              ],
            ),
            body: Column(
              children: [
                FutureBuilder<QuranReadingPosition?>(
                  future: _readingPosition,
                  builder: (context, positionSnapshot) =>
                      _ReadingContinuationHeader(
                        position: positionSnapshot.data,
                        loading:
                            positionSnapshot.connectionState !=
                            ConnectionState.done,
                        onContinue: () =>
                            _continueReading(positionSnapshot.data),
                      ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      return Directionality(
                        textDirection: TextDirection.rtl,
                        child: TabBar(
                          key: const ValueKey('quran-hub-tabs'),
                          isScrollable: true,
                          tabAlignment: TabAlignment.start,
                          labelPadding: const EdgeInsets.symmetric(
                            horizontal: 13,
                          ),
                          labelStyle: const TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                          unselectedLabelStyle: const TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 14,
                            fontWeight: FontWeight.w500,
                          ),
                          indicator: BoxDecoration(
                            color: context.appColors.primaryContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          indicatorSize: TabBarIndicatorSize.tab,
                          dividerColor: Colors.transparent,
                          onTap: (index) {
                            final tab = _QuranHubTab.values[index];
                            setState(() {
                              _hubTab = tab;
                              _visitedTabs.add(tab);
                              // Re-selecting an already-active personal tab
                              // is also a request for current data.
                              if (tab != _QuranHubTab.surahs &&
                                  tab != _QuranHubTab.divisions) {
                                _bumpPersonalActivation(tab);
                              }
                            });
                          },
                          tabs: const [
                            Tab(text: 'السور'),
                            Tab(text: 'الأجزاء'),
                            Tab(text: 'المرجعيات'),
                            Tab(text: 'الختمات'),
                            Tab(text: 'الملاحظات'),
                          ],
                        ),
                      );
                    },
                  ),
                ),
                Expanded(
                  child: IndexedStack(
                    index: _hubTab.index,
                    children: [
                      for (final tab in _QuranHubTab.values)
                        _visitedTabs.contains(tab)
                            ? _buildHubTab(tab, data)
                            : const SizedBox.shrink(),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildHubTab(_QuranHubTab tab, _QuranIndexData data) => switch (tab) {
    _QuranHubTab.surahs => _buildIndexList(data),
    _QuranHubTab.divisions => _LazyQuranDivisionsTab(
      load: _loadDivisions,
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
    ),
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
  };

  Widget _buildIndexList(_QuranIndexData data) => _SurahList(
    surahs: data.surahs,
    pageForSurah: (surah) => data.pageByAyah[AyahKey(surah.number, 1)],
    onSelected: (surah) => _resolveAndOpen(
      'surah-selected-${surah.number}',
      () => widget.navigation!.resolveSurahStart(surah.number),
    ),
  );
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

final class _ReadingContinuationHeader extends StatelessWidget {
  const _ReadingContinuationHeader({
    required this.position,
    required this.loading,
    required this.onContinue,
  });

  final QuranReadingPosition? position;
  final bool loading;
  final VoidCallback onContinue;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final hasHistory = position != null;
    final surah =
        position?.surahName ??
        (position?.ayahKey == null
            ? null
            : 'السورة ${ArabicNumerals.integer(position!.ayahKey!.surahNumber)}');
    final fg = dark ? colors.textPrimary : Colors.white;
    final fgSoft = dark ? colors.textSecondary : Colors.white70;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 14),
      child: Semantics(
        container: true,
        label: hasHistory
            ? 'آخر موضع قراءة، سورة $surah، صفحة ${position!.pageNumber}'
            : 'لا يوجد موضع قراءة سابق',
        child: Container(
          decoration: BoxDecoration(
            color: dark ? colors.primaryContainer : colors.primary,
            borderRadius: BorderRadius.circular(26),
          ),
          padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
          child: Row(
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: dark
                      ? colors.primary.withValues(alpha: 0.18)
                      : Colors.white.withValues(alpha: 0.16),
                  borderRadius: BorderRadius.circular(17),
                ),
                child: Icon(
                  Icons.menu_book_rounded,
                  color: dark ? colors.primary : Colors.white,
                  size: 28,
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'آخر موضع قراءة',
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 12.5,
                        color: fgSoft,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      loading
                          ? 'جارٍ تحميل موضع القراءة…'
                          : hasHistory
                          ? 'سورة $surah'
                          : 'سورة الفاتحة',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 21,
                        fontWeight: FontWeight.w700,
                        color: fg,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      hasHistory
                          ? 'صفحة ${ArabicNumerals.integer(position!.pageNumber)}'
                          : 'صفحة ١ · بداية المصحف',
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 13,
                        color: fgSoft,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              FilledButton(
                onPressed: loading ? null : onContinue,
                style: FilledButton.styleFrom(
                  backgroundColor: dark ? colors.primary : Colors.white,
                  foregroundColor: dark
                      ? colors.primaryContainer
                      : colors.primary,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  textStyle: const TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                child: Text(hasHistory ? 'متابعة' : 'ابدأ'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _LazyQuranDivisionsTab extends StatefulWidget {
  const _LazyQuranDivisionsTab({
    required this.load,
    required this.onJuzSelected,
    required this.onHizbSelected,
    required this.onRubSelected,
  });

  final Future<_QuranIndexData> Function() load;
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
    required this.onJuzSelected,
    required this.onHizbSelected,
    required this.onRubSelected,
  });

  final _QuranIndexData data;
  final ValueChanged<QuranBoundary> onJuzSelected;
  final ValueChanged<QuranBoundary> onHizbSelected;
  final ValueChanged<QuranBoundary> onRubSelected;

  @override
  State<_QuranDivisionsTab> createState() => _QuranDivisionsTabState();
}

final class _QuranDivisionsTabState extends State<_QuranDivisionsTab> {
  _QuranIndexKind _kind = _QuranIndexKind.juzs;

  @override
  Widget build(BuildContext context) {
    final (label, boundaries, onSelected) = switch (_kind) {
      _QuranIndexKind.juzs => (
        'الجزء',
        widget.data.juzs.cast<QuranBoundary>(),
        widget.onJuzSelected,
      ),
      _QuranIndexKind.hizbs => (
        'الحزب',
        widget.data.hizbs.cast<QuranBoundary>(),
        widget.onHizbSelected,
      ),
      _QuranIndexKind.rubs => (
        'الربع',
        widget.data.rubs.cast<QuranBoundary>(),
        widget.onRubSelected,
      ),
      _QuranIndexKind.surahs => throw StateError('Unsupported division kind'),
    };
    final colors = context.appColors;
    final summary = switch (_kind) {
      _QuranIndexKind.juzs =>
        '${ArabicNumerals.integer(widget.data.juzs.length)} جزءًا في المصحف',
      _QuranIndexKind.hizbs =>
        '${ArabicNumerals.integer(widget.data.hizbs.length)} حزبًا في المصحف',
      _QuranIndexKind.rubs =>
        '${ArabicNumerals.integer(widget.data.rubs.length)} ربعًا في المصحف',
      _QuranIndexKind.surahs => '',
    };
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                key: const ValueKey('quran-index-kind-picker'),
                padding: const EdgeInsets.all(5),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.38),
                  borderRadius: BorderRadius.circular(999),
                  border: Border.all(
                    color: colors.outline.withValues(alpha: 0.35),
                  ),
                ),
                child: Row(
                  children: [
                    for (final (kind, title, count) in [
                      (
                        _QuranIndexKind.juzs,
                        'الأجزاء',
                        widget.data.juzs.length,
                      ),
                      (
                        _QuranIndexKind.hizbs,
                        'الأحزاب',
                        widget.data.hizbs.length,
                      ),
                      (
                        _QuranIndexKind.rubs,
                        'الأرباع',
                        widget.data.rubs.length,
                      ),
                    ])
                      Expanded(
                        child: _DivisionKindButton(
                          title: title,
                          count: count,
                          selected: _kind == kind,
                          onTap: () => setState(() => _kind = kind),
                        ),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 0),
                child: Text(
                  summary,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: colors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
        ),
        Expanded(
          child: _BoundaryList(
            key: PageStorageKey<String>('quran-${_kind.name}-list'),
            label: label,
            boundaries: boundaries,
            pageForBoundary: (boundary) =>
                widget.data.pageByAyah[boundary.startsAt],
            onSelected: onSelected,
          ),
        ),
      ],
    );
  }
}

final class _SurahList extends StatefulWidget {
  const _SurahList({
    required this.surahs,
    required this.onSelected,
    required this.pageForSurah,
  });

  final List<QuranSurah> surahs;
  final ValueChanged<QuranSurah> onSelected;
  final int? Function(QuranSurah) pageForSurah;

  @override
  State<_SurahList> createState() => _SurahListState();
}

final class _SurahListState extends State<_SurahList> {
  String _query = '';

  @override
  Widget build(BuildContext context) {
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
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
          child: TextField(
            key: const ValueKey('quran-surah-filter'),
            onChanged: (value) => setState(() => _query = value),
            style: const TextStyle(fontFamily: AppFonts.thmanyahSans),
            decoration: InputDecoration(
              hintText: 'ابحث باسم السورة أو رقمها',
              hintStyle: const TextStyle(fontFamily: AppFonts.thmanyahSans),
              prefixIcon: const Icon(Icons.search_rounded),
              filled: true,
              fillColor: context.appColors.primaryContainer.withValues(
                alpha: 0.35,
              ),
              contentPadding: const EdgeInsets.symmetric(vertical: 14),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              enabledBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide.none,
              ),
              focusedBorder: OutlineInputBorder(
                borderRadius: BorderRadius.circular(18),
                borderSide: BorderSide(color: context.appColors.primary),
              ),
            ),
          ),
        ),
        Expanded(
          child: visible.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.search_off_rounded,
                          size: 44,
                          color: context.appColors.textSecondary,
                        ),
                        const SizedBox(height: 12),
                        Text(
                          'لا توجد سورة مطابقة',
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 17,
                            fontWeight: FontWeight.w700,
                            color: context.appColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'جرّب اسمًا آخر أو رقم السورة',
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            color: context.appColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 128),
                  itemCount: visible.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final surah = visible[index];
                    return _IndexTile(
                      title: surah.nameArabic,
                      subtitle:
                          '${ArabicNumerals.integer(surah.ayahCount, groupThousands: false)} آية',
                      number: surah.number,
                      semanticsLabel: 'سورة ${surah.nameArabic}',
                      startPage: widget.pageForSurah(surah),
                      onTap: () => widget.onSelected(surah),
                    );
                  },
                ),
        ),
      ],
    );
  }
}

final class _BoundaryList extends StatelessWidget {
  const _BoundaryList({
    required this.label,
    required this.boundaries,
    required this.onSelected,
    required this.pageForBoundary,
    super.key,
  });

  final String label;
  final List<QuranBoundary> boundaries;
  final ValueChanged<QuranBoundary> onSelected;
  final int? Function(QuranBoundary) pageForBoundary;

  @override
  Widget build(BuildContext context) => ListView.separated(
    padding: const EdgeInsets.fromLTRB(16, 16, 16, 128),
    itemCount: boundaries.length,
    separatorBuilder: (_, _) => const SizedBox(height: 10),
    itemBuilder: (context, index) {
      final boundary = boundaries[index];
      return _DivisionTile(
        title:
            '$label ${ArabicNumerals.integer(boundary.number, groupThousands: false)}',
        subtitle:
            'يبدأ من ${ArabicNumerals.integer(boundary.startsAt.surahNumber, groupThousands: false)}:${ArabicNumerals.integer(boundary.startsAt.ayahNumber, groupThousands: false)}',
        total: boundaries.length,
        number: boundary.number,
        semanticsLabel: '$label ${boundary.number}',
        startPage: pageForBoundary(boundary),
        onTap: () => onSelected(boundary),
      );
    },
  );
}

final class _DivisionKindButton extends StatelessWidget {
  const _DivisionKindButton({
    required this.title,
    required this.count,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final int count;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: '$title، ${ArabicNumerals.integer(count)}',
      child: Material(
        color: selected
            ? (dark ? colors.primaryContainer : colors.primary)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 9),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title,
                  maxLines: 1,
                  softWrap: false,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 15,
                    fontWeight: FontWeight.w700,
                    color: selected
                        ? (dark ? colors.textPrimary : colors.onPrimary)
                        : colors.textPrimary,
                  ),
                ),
                Text(
                  ArabicNumerals.integer(count, groupThousands: false),
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? (dark ? colors.textSecondary : colors.onPrimaryMuted)
                        : colors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _DivisionTile extends StatelessWidget {
  const _DivisionTile({
    required this.title,
    required this.subtitle,
    required this.number,
    required this.total,
    required this.semanticsLabel,
    required this.onTap,
    this.startPage,
  });

  final String title;
  final String subtitle;
  final int number;
  final int total;
  final String semanticsLabel;
  final VoidCallback onTap;
  final int? startPage;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final fraction = total <= 0 ? 0.0 : (number / total).clamp(0.0, 1.0);
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: AppGlassSurface(
        borderRadius: BorderRadius.circular(22),
        level: AppGlassSurfaceLevel.reader,
        child: Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: onTap,
            borderRadius: BorderRadius.circular(22),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 13, 14, 13),
              child: Row(
                children: [
                  Container(
                    width: 52,
                    height: 52,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(17),
                    ),
                    child: Text(
                      ArabicNumerals.integer(number, groupThousands: false),
                      style: TextStyle(
                        fontFamily: AppFonts.secondary,
                        fontSize: 17,
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 13),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          startPage == null
                              ? subtitle
                              : '$subtitle  •  صفحة ${ArabicNumerals.integer(startPage!, groupThousands: false)}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 13,
                            color: colors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 8),
                        ClipRRect(
                          borderRadius: BorderRadius.circular(999),
                          child: LinearProgressIndicator(
                            value: fraction,
                            minHeight: 3.5,
                            backgroundColor: colors.primaryContainer.withValues(
                              alpha: 0.55,
                            ),
                            valueColor: AlwaysStoppedAnimation<Color>(
                              colors.progress,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    width: 34,
                    height: 34,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.45),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      Icons.chevron_left_rounded,
                      size: 20,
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

final class _IndexTile extends StatelessWidget {
  const _IndexTile({
    required this.title,
    required this.subtitle,
    required this.number,
    required this.semanticsLabel,
    required this.onTap,
    this.startPage,
  });

  final String title;
  final String subtitle;
  final int number;
  final String semanticsLabel;
  final VoidCallback onTap;
  final int? startPage;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: semanticsLabel,
      child: AppGlassSurface(
        borderRadius: BorderRadius.circular(22),
        level: AppGlassSurfaceLevel.reader,
        child: ListTile(
          minTileHeight: 78,
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 14,
            vertical: 6,
          ),
          leading: SizedBox.square(
            dimension: 48,
            child: Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                shape: BoxShape.circle,
              ),
              child: Text(
                ArabicNumerals.integer(number, groupThousands: false),
                style: TextStyle(
                  fontFamily: AppFonts.secondary,
                  color: colors.onPrimaryContainer ?? colors.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
          title: Text(
            title,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 18,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
          subtitle: Text(
            startPage == null
                ? subtitle
                : '$subtitle  •  صفحة ${ArabicNumerals.integer(startPage!, groupThousands: false)}',
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 13,
              color: colors.textSecondary,
            ),
          ),
          trailing: Icon(
            Icons.chevron_left_rounded,
            color: colors.textSecondary,
          ),
          onTap: onTap,
        ),
      ),
    );
  }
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
      16,
      20,
      MediaQuery.viewInsetsOf(context).bottom + 20,
    ),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          'انتقال مباشر',
          style: Theme.of(context).textTheme.titleLarge?.copyWith(
            fontFamily: AppFonts.thmanyahSans,
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            for (final (kind, title) in const [
              (_JumpKind.page, 'صفحة'),
              (_JumpKind.ayah, 'آية'),
              (_JumpKind.juz, 'جزء'),
              (_JumpKind.hizb, 'حزب'),
              (_JumpKind.rub, 'ربع'),
            ]) ...[
              if (kind != _JumpKind.page) const SizedBox(width: 6),
              Expanded(
                child: _JumpKindChip(
                  title: title,
                  selected: _kind == kind,
                  onTap: () => _selectKind(kind),
                ),
              ),
            ],
          ],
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
        FilledButton(
          onPressed: _resolving ? null : _resolve,
          style: const ButtonStyle(
            minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
          ),
          child: _resolving
              ? const SizedBox.square(
                  dimension: 22,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Text('انتقال'),
        ),
      ],
    ),
  );
}

final class _JumpKindChip extends StatelessWidget {
  const _JumpKindChip({
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return Semantics(
      button: true,
      selected: selected,
      label: title,
      child: Material(
        color: selected
            ? (dark ? colors.primaryContainer : colors.primary)
            : colors.primaryContainer.withValues(alpha: 0.38),
        borderRadius: BorderRadius.circular(999),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(999),
          child: Container(
            height: 44,
            alignment: Alignment.center,
            padding: const EdgeInsets.symmetric(horizontal: 2),
            child: Text(
              title,
              maxLines: 1,
              softWrap: false,
              style: TextStyle(
                fontFamily: AppFonts.thmanyahSans,
                fontSize: 14.5,
                fontWeight: FontWeight.w700,
                color: selected
                    ? (dark ? colors.textPrimary : colors.onPrimary)
                    : colors.textPrimary,
              ),
            ),
          ),
        ),
      ),
    );
  }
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
