import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/app/audio/presentation/application_player.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/application/mushaf/mushaf_page_index_mapper.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_live_highlight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_annotation_sheet.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_image.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_sheet.dart';
import 'package:tasbeh/features/quran/presentation/quran_listening_sheets.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_settings_sheet.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_ribbon_theme.dart';
import 'package:tasbeh/features/quran/presentation/quran_word_meaning_popup.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';
import 'package:tasbeh/features/quran/debug/tasmee_debug_screen.dart';

enum _AyahShareType { image, text }

/// RESEARCH ONLY — renders the unapproved QPC V4 content pack in debug builds.
final class QpcV4TajweedReader extends StatefulWidget {
  const QpcV4TajweedReader({
    required this.source,
    required this.manifest,
    required this.initialPageNumber,
    this.initialAyahKey,
    this.activeReferenceId,
    this.repository,
    this.copyTextProvider,
    this.tafsirProvider,
    this.translationController,
    this.annotationStore,
    this.audioAction,
    this.playbackHighlightListenable,
    this.trackReadingProgress = true,
    this.onOpenIndex,
    this.onOpenSearch,
    this.onRequestQuickJump,
    super.key,
  });

  final QpcV4TajweedPackSource source;
  final QpcV4TajweedManifest manifest;
  final int initialPageNumber;
  final AyahKey? initialAyahKey;
  final String? activeReferenceId;
  final QuranRepository? repository;
  final QuranCopyTextProvider? copyTextProvider;
  final QuranTafsirProvider? tafsirProvider;
  final QuranTranslationController? translationController;
  final QuranAnnotationStore? annotationStore;
  final QuranAyahAudioAction? audioAction;
  final ValueListenable<QuranLiveHighlight?>? playbackHighlightListenable;
  final bool trackReadingProgress;
  final VoidCallback? onOpenIndex;
  final VoidCallback? onOpenSearch;
  final Future<QuranNavigationTarget?> Function()? onRequestQuickJump;

  @override
  State<QpcV4TajweedReader> createState() => _QpcV4TajweedReaderState();
}

enum _SelectionEndpoint { anchor, extent }

enum _ReaderControlMode { normalVisible, immersiveHidden, ayahContextVisible }

Color _quranReaderChromeColor(BuildContext context) {
  final colors = context.appColors;
  final dark = Theme.of(context).brightness == Brightness.dark;
  return colors.primary.withValues(alpha: dark ? .91 : .85);
}

class _QpcV4TajweedReaderState extends State<QpcV4TajweedReader> {
  static const _darkShaderAsset = 'assets/shaders/qpc_tajweed_dark.frag';
  static const _decodedPageRadius = 2;
  late final MushafPageIndexMapper _mapper;
  late final PageController _controller;
  Map<int, _QpcPageSlot> _window = const {};
  final Map<int, ValueNotifier<_QpcPageSlot?>> _pageSlotNotifiers = {};
  AyahKey? _anchorAyahKey;
  AyahKey? _extentAyahKey;
  AyahKey? _navigationFocusAyahKey;
  Timer? _navigationFocusTimer;
  WordKey? _wordAnchorKey;
  WordKey? _wordExtentKey;
  late final QuranAnnotationStore _annotationStore;
  List<QuranAnnotation> _annotations = const [];
  Object? _initialError;
  ui.FragmentProgram? _darkShaderProgram;
  late int _pageNumber;
  var _generation = 0;
  var _annotationRefreshGeneration = 0;
  var _initializing = true;
  var _controlMode = _ReaderControlMode.normalVisible;
  var _wordHighlightMode = false;
  var _savingAnnotation = false;
  var _copyingAyahs = false;
  var _loadingTafsir = false;
  var _loadingTranslation = false;
  var _requestingAudio = false;
  var _activeSelectionHandlePointers = 0;
  var _pageScrollActive = false;
  bool _manualPageGestureActive = false;
  bool _followSuspended = false;
  bool _autoFollowEnabled = true;
  bool _liveTranslationVisible = false;
  bool _wordMeaningsEnabled = false;
  bool _pageBookmarked = false;
  QuranRibbonReference? _activeRibbonReference;
  List<QuranRibbonReference> _visibleRibbonReferences = const [];
  int? _automaticNavigationPage;
  int _followGeneration = 0;
  AyahKey? _liveTranslationAyah;
  QuranTranslationEntry? _liveTranslation;
  bool _liveTranslationLoading = false;
  bool _openingFullPlayer = false;
  QuranLiveHighlight? _readerPlaybackSnapshot;
  int? _pendingWindowPage;
  int? _preparingWindowPage;
  int? _transitionFromPage;
  var _pageChangeDirection = 1;
  double _topSafeInset = 0;
  int _meaningLookupGeneration = 0;
  final Map<int, Map<WordKey, _ResolvedWordMeaning>> _pageMeaningCache = {};
  Map<WordKey, _ResolvedWordMeaning> _visibleWordMeanings = const {};
  final QuranMeaningSelectionController _meaningSelection =
      QuranMeaningSelectionController();
  final GlobalKey _toolsButtonKey = GlobalKey();
  final GlobalKey _toolsMenuKey = GlobalKey();
  bool _toolsMenuOpen = false;
  bool _tajweedGuideOpen = false;
  bool _suppressReaderTapForPointer = false;

  ValueListenable<QuranLiveHighlight?>? get _playbackHighlightListenable {
    final explicit = widget.playbackHighlightListenable;
    if (explicit != null) return explicit;
    final action = widget.audioAction;
    if (action is QuranLiveHighlightSource) {
      return (action as QuranLiveHighlightSource).liveHighlightListenable;
    }
    return null;
  }

  void _setSelectionHandlePointerActive(bool active) {
    if (!mounted) return;
    final nextCount = active
        ? _activeSelectionHandlePointers + 1
        : _activeSelectionHandlePointers > 0
        ? _activeSelectionHandlePointers - 1
        : 0;
    if (nextCount == _activeSelectionHandlePointers) return;
    setState(() => _activeSelectionHandlePointers = nextCount);
  }

  @override
  void initState() {
    super.initState();
    QuranPerformanceTrace.reader(
      'reader-route-initialized',
      pageNumber: widget.initialPageNumber,
    );
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(
        SystemChrome.setEnabledSystemUIMode(
          SystemUiMode.manual,
          overlays: const [SystemUiOverlay.bottom],
        ),
      );
    }
    _mapper = MushafPageIndexMapper(
      editionId: qpcV4TajweedEditionId,
      pageCount: widget.manifest.pageCount,
    );
    _annotationStore = widget.annotationStore ?? QuranAnnotationStore();
    final valid =
        widget.initialPageNumber >= 1 &&
        widget.initialPageNumber <= widget.manifest.pageCount;
    _pageNumber = valid ? widget.initialPageNumber : 1;
    _navigationFocusAyahKey = widget.initialAyahKey;
    _scheduleNavigationFocusDismissal();
    _controller = PageController(
      initialPage: _mapper.viewIndexFor(
        MushafPageKey(qpcV4TajweedEditionId, _pageNumber),
      ),
    );
    final preferences = AppPreferencesRepository.instance;
    _autoFollowEnabled = preferences.value.quranAutoFollowEnabled;
    _liveTranslationVisible = preferences.value.quranLiveTranslationVisible;
    _wordMeaningsEnabled = preferences.value.quranWordMeaningsEnabled;
    _playbackHighlightListenable?.addListener(_handlePlaybackChanged);
    unawaited(_initializeReaderPreferences());
    _initialize(valid);
  }

  @override
  void didUpdateWidget(covariant QpcV4TajweedReader oldWidget) {
    super.didUpdateWidget(oldWidget);
    final oldListenable =
        oldWidget.playbackHighlightListenable ??
        (oldWidget.audioAction is QuranLiveHighlightSource
            ? (oldWidget.audioAction as QuranLiveHighlightSource)
                  .liveHighlightListenable
            : null);
    final nextListenable = _playbackHighlightListenable;
    if (!identical(oldListenable, nextListenable)) {
      oldListenable?.removeListener(_handlePlaybackChanged);
      nextListenable?.addListener(_handlePlaybackChanged);
      _handlePlaybackChanged();
    }
    if (oldWidget.initialAyahKey != widget.initialAyahKey) {
      setState(() => _navigationFocusAyahKey = widget.initialAyahKey);
      _scheduleNavigationFocusDismissal();
    }
    if (oldWidget.activeReferenceId != widget.activeReferenceId) {
      unawaited(_refreshRibbonReferences());
    }
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _topSafeInset = math.max(
      _topSafeInset,
      MediaQuery.viewPaddingOf(context).top,
    );
  }

  void _scheduleNavigationFocusDismissal() {
    _navigationFocusTimer?.cancel();
    if (_navigationFocusAyahKey == null) return;
    _navigationFocusTimer = Timer(const Duration(milliseconds: 2600), () {
      if (mounted) setState(() => _navigationFocusAyahKey = null);
    });
  }

  Future<void> _initializeReaderPreferences() async {
    final preferences = AppPreferencesRepository.instance;
    await preferences.initialize();
    if (!mounted) return;
    setState(() {
      _autoFollowEnabled = preferences.value.quranAutoFollowEnabled;
      _liveTranslationVisible = preferences.value.quranLiveTranslationVisible;
      _wordMeaningsEnabled = preferences.value.quranWordMeaningsEnabled;
    });
    if (_wordMeaningsEnabled) unawaited(_resolveVisibleWordMeanings());
    _handlePlaybackChanged();
    QuranPerformanceTrace.reader('reader-preferences-ready');
  }

  void _setWordMeaningsEnabled(bool enabled) {
    if (_wordMeaningsEnabled == enabled) return;
    _meaningLookupGeneration++;
    setState(() {
      _wordMeaningsEnabled = enabled;
      if (!enabled) _visibleWordMeanings = const {};
    });
    _meaningSelection.dismiss();
    unawaited(
      AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(enabled),
    );
    if (enabled) unawaited(_resolveVisibleWordMeanings());
  }

  Future<void> _resolveVisibleWordMeanings() async {
    final repository = widget.repository;
    final page = _window[_pageNumber]?.page;
    if (!_wordMeaningsEnabled || repository == null || page == null) return;
    final pageNumber = page.geometry.pageNumber;
    final cached = _pageMeaningCache.remove(pageNumber);
    if (cached != null) {
      _pageMeaningCache[pageNumber] = cached;
      if (mounted && pageNumber == _pageNumber && _wordMeaningsEnabled) {
        setState(() => _visibleWordMeanings = cached);
      }
      return;
    }

    final generation = ++_meaningLookupGeneration;
    try {
      final ayahKeys = <AyahKey>{
        for (final region in page.geometry.wordRegions) region.key.ayahKey,
      }.toList(growable: false);
      final ayahs = await Future.wait([
        for (final key in ayahKeys) repository.getAyah(key),
      ]);
      final matchesByAyah = await Future.wait([
        for (final ayah in ayahs)
          if (ayah != null)
            OfflineSerajMeaningsRepository.instance.resolveAyah(ayah),
      ]);
      final resolved = <WordKey, _ResolvedWordMeaning>{};
      final ambiguous = <WordKey>{};
      var matchListIndex = 0;
      for (final ayah in ayahs) {
        if (ayah == null) continue;
        final matches = matchesByAyah[matchListIndex++];
        for (final match in matches) {
          final underlineYs = resolveSafeMeaningUnderlineYs(
            page.geometry,
            ayah.key,
            match,
          );
          for (final entry in underlineYs.entries) {
            final key = entry.key;
            if (ambiguous.contains(key)) continue;
            if (resolved.containsKey(key)) {
              resolved.remove(key);
              ambiguous.add(key);
              continue;
            }
            resolved[key] = _ResolvedWordMeaning(
              match: match,
              underlineY: entry.value,
            );
          }
        }
      }
      final immutable = Map<WordKey, _ResolvedWordMeaning>.unmodifiable(
        resolved,
      );
      _pageMeaningCache[pageNumber] = immutable;
      while (_pageMeaningCache.length > 5) {
        _pageMeaningCache.remove(_pageMeaningCache.keys.first);
      }
      if (!mounted ||
          generation != _meaningLookupGeneration ||
          pageNumber != _pageNumber ||
          !_wordMeaningsEnabled) {
        return;
      }
      setState(() => _visibleWordMeanings = immutable);
    } on Object catch (error) {
      debugPrint('Quran word meanings unavailable: $error');
      if (!mounted || generation != _meaningLookupGeneration) return;
      setState(() => _visibleWordMeanings = const {});
    }
  }

  Future<void> _refreshVisibleAnnotations() async {
    final generation = ++_annotationRefreshGeneration;
    final keys = <AyahKey>[
      for (final slot in _window.values)
        if (slot.page != null)
          for (final region in slot.page!.geometry.ayahRegions) region.key,
    ];
    if (keys.isEmpty) return;
    keys.sort();
    try {
      final annotations = await _annotationStore.loadForAyahRange(
        keys.first,
        keys.last,
      );
      if (!mounted || generation != _annotationRefreshGeneration) return;
      setState(() => _annotations = annotations);
      QuranPerformanceTrace.reader('visible-annotations-ready');
    } on Object catch (error) {
      debugPrint('Quran annotations unavailable: $error');
    }
  }

  @override
  void dispose() {
    if (_initializing) {
      QuranPerformanceTrace.finishReader('disposed-before-useful-frame');
    }
    _generation++;
    _meaningLookupGeneration++;
    _followGeneration++;
    _playbackHighlightListenable?.removeListener(_handlePlaybackChanged);
    _navigationFocusTimer?.cancel();
    if (defaultTargetPlatform == TargetPlatform.android) {
      unawaited(SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge));
    }
    for (final slot in _window.values) {
      slot.page?.image.dispose();
    }
    for (final notifier in _pageSlotNotifiers.values) {
      notifier.dispose();
    }
    _meaningSelection.dispose();
    _controller.dispose();
    super.dispose();
  }

  bool _containsGlobalPosition(GlobalKey key, Offset position) {
    final renderObject = key.currentContext?.findRenderObject();
    if (renderObject is! RenderBox || !renderObject.attached) return false;
    return (Offset.zero & renderObject.size).contains(
      renderObject.globalToLocal(position),
    );
  }

  void _handleReaderPointerDown(PointerDownEvent event) {
    if (!_toolsMenuOpen ||
        _containsGlobalPosition(_toolsButtonKey, event.position) ||
        _containsGlobalPosition(_toolsMenuKey, event.position)) {
      return;
    }
    _suppressReaderTapForPointer = true;
    setState(() => _toolsMenuOpen = false);
  }

  void _handleReaderPointerEnd(PointerEvent event) {
    if (!_suppressReaderTapForPointer) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _suppressReaderTapForPointer = false;
    });
  }

  void _toggleToolsMenu() {
    _meaningSelection.dismiss();
    setState(() => _toolsMenuOpen = !_toolsMenuOpen);
  }

  void _closeToolsMenu() {
    if (_toolsMenuOpen && mounted) setState(() => _toolsMenuOpen = false);
  }

  void _invokeToolsAction(VoidCallback action) {
    _closeToolsMenu();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) action();
    });
  }

  Future<void> _showTajweedGuide() async {
    if (_tajweedGuideOpen || !mounted) return;
    _tajweedGuideOpen = true;
    try {
      await showDialog<void>(
        context: context,
        barrierDismissible: true,
        barrierColor: Colors.black.withValues(alpha: .28),
        builder: (_) => const _TajweedColorGuideDialog(),
      );
    } finally {
      _tajweedGuideOpen = false;
    }
  }

  void _handlePlaybackChanged() {
    final highlight = _playbackHighlightListenable?.value;
    if (mounted && highlight != _readerPlaybackSnapshot) {
      setState(() => _readerPlaybackSnapshot = highlight);
    }
    final key = highlight?.ayahKey;
    if (_liveTranslationVisible && key != null && key != _liveTranslationAyah) {
      unawaited(_loadLiveTranslation(key));
    }
    if (key == null || !_autoFollowEnabled || _followSuspended) {
      return;
    }
    unawaited(_followPlaybackAyah(key));
  }

  Future<int?> _pageForAyah(AyahKey key) async {
    final visible = _window[_pageNumber]?.page?.geometry;
    if (visible != null &&
        key.compareTo(visible.firstAyah) >= 0 &&
        key.compareTo(visible.lastAyah) <= 0) {
      return _pageNumber;
    }
    final source = widget.source;
    if (source is! QpcV4TajweedGeometrySource) return null;
    var low = 1;
    var high = widget.manifest.pageCount;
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

  Future<void> _followPlaybackAyah(AyahKey key, {bool force = false}) async {
    final generation = ++_followGeneration;
    final page = await _pageForAyah(key);
    if (!mounted || generation != _followGeneration || page == null) return;
    if (!force && (!_autoFollowEnabled || _followSuspended)) return;
    if (_playbackHighlightListenable?.value?.ayahKey != key) return;
    if (page == _pageNumber) {
      if (force && mounted) setState(() => _followSuspended = false);
      return;
    }
    _automaticNavigationPage = page;
    if (force) setState(() => _followSuspended = false);
    await _controller.animateToPage(
      _mapper.viewIndexFor(MushafPageKey(qpcV4TajweedEditionId, page)),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
    if (mounted && _automaticNavigationPage == page) {
      _automaticNavigationPage = null;
    }
  }

  Future<void> _resumeFollowing() async {
    final key = _playbackHighlightListenable?.value?.ayahKey;
    if (key == null) return;
    await _followPlaybackAyah(key, force: true);
  }

  Future<void> _setAutoFollow(bool enabled) async {
    setState(() {
      _autoFollowEnabled = enabled;
      if (!enabled) _automaticNavigationPage = null;
      if (enabled) _followSuspended = false;
    });
    await AppPreferencesRepository.instance.setQuranAutoFollow(enabled);
    if (enabled) _handlePlaybackChanged();
  }

  Future<void> _toggleLiveTranslation() async {
    final visible = !_liveTranslationVisible;
    setState(() => _liveTranslationVisible = visible);
    await AppPreferencesRepository.instance.setQuranLiveTranslationVisible(
      visible,
    );
    final key = _playbackHighlightListenable?.value?.ayahKey;
    if (visible && key != null) unawaited(_loadLiveTranslation(key));
  }

  Future<void> _showReaderSettings() => showQuranReaderSettingsSheet(
    context,
    autoFollowEnabled: _autoFollowEnabled,
    translationVisible: _liveTranslationVisible,
    translationController: widget.translationController,
    audioRuntime: widget.audioAction is QuranAudioRuntime
        ? widget.audioAction! as QuranAudioRuntime
        : null,
    onAutoFollowChanged: (value) => unawaited(_setAutoFollow(value)),
    onTranslationVisibilityChanged: (value) {
      if (value != _liveTranslationVisible) unawaited(_toggleLiveTranslation());
    },
  );

  QuranAudioRuntime? get _audioRuntime =>
      widget.audioAction is QuranAudioRuntime
      ? widget.audioAction! as QuranAudioRuntime
      : null;

  Future<void> _togglePrimaryPlayback() async {
    final action = widget.audioAction;
    if (action?.loadingAyah != null) {
      action!.cancelDownload();
      return;
    }
    final runtime = _audioRuntime;
    if (runtime?.controller.isActive ?? false) {
      if (runtime!.controller.isPlaying) {
        await runtime.controller.pause();
      } else {
        await runtime.controller.play();
      }
      return;
    }
    await _listenToAyahSelection();
  }

  Future<void> _showReciterSelector() async {
    final runtime = _audioRuntime;
    if (runtime == null) return;
    await showQuranReciterSelectionSheet(
      context,
      runtime,
      onOpenReaderSettings: _showReaderSettings,
    );
  }

  Future<void> _openPrimaryAudioInfo() async {
    final runtime = _audioRuntime;
    if (runtime == null) return;
    if (!runtime.hasActiveSharedMediaSession) {
      await _showReciterSelector();
      return;
    }
    if (_openingFullPlayer || !mounted) return;
    _openingFullPlayer = true;
    try {
      await showApplicationFullPlayer(
        context: context,
        controller: runtime.sharedMediaController,
      );
    } finally {
      _openingFullPlayer = false;
    }
  }

  Future<void> _stopPrimaryPlayback() async {
    final runtime = _audioRuntime;
    if (runtime == null) return;
    await runtime.stopPlayback();
  }

  (AyahKey, AyahKey)? _selectionOrVisiblePageRange() {
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    if (anchor != null && extent != null) {
      return anchor.compareTo(extent) <= 0
          ? (anchor, extent)
          : (extent, anchor);
    }
    final page = _window[_pageNumber]?.page;
    if (page == null) return null;
    final ayahs = _canonicalPageAyahs(page.geometry);
    return ayahs.isEmpty ? null : (ayahs.first, ayahs.first);
  }

  void _clearAyahSelection() {
    setState(() {
      _anchorAyahKey = null;
      _extentAyahKey = null;
      _controlMode = _ReaderControlMode.normalVisible;
    });
  }

  Future<void> _openQuickJump() async {
    final request = widget.onRequestQuickJump;
    if (request == null) return;
    final target = await request();
    if (!mounted || target == null) return;
    final page = target.pageKey.pageNumber;
    setState(() => _navigationFocusAyahKey = target.ayahKey);
    _scheduleNavigationFocusDismissal();
    await _controller.animateToPage(
      _mapper.viewIndexFor(MushafPageKey(qpcV4TajweedEditionId, page)),
      duration: const Duration(milliseconds: 240),
      curve: Curves.easeOutCubic,
    );
    if (widget.trackReadingProgress) {
      await _persistManualReadingPosition(page);
    }
  }

  Future<void> _loadLiveTranslation(AyahKey key) async {
    final controller = widget.translationController;
    setState(() {
      _liveTranslationAyah = key;
      _liveTranslationLoading = true;
      _liveTranslation = null;
    });
    final entry = controller == null ? null : await controller.getEntry(key);
    if (!mounted || _liveTranslationAyah != key) return;
    setState(() {
      _liveTranslation = entry;
      _liveTranslationLoading = false;
    });
  }

  Future<void> _loadDarkShader() async {
    try {
      final program = await ui.FragmentProgram.fromAsset(_darkShaderAsset);
      if (!mounted) return;
      setState(() => _darkShaderProgram = program);
    } on Object catch (error) {
      debugPrint('QPC dark-palette shader unavailable: $error');
    }
  }

  Future<void> _initialize(bool valid) async {
    final generation = ++_generation;
    if (!valid) {
      setState(() {
        _initializing = false;
        _initialError = RangeError.range(
          widget.initialPageNumber,
          1,
          widget.manifest.pageCount,
          'initialPageNumber',
        );
      });
      QuranPerformanceTrace.finishReader('invalid-requested-page');
      return;
    }
    try {
      widget.manifest.validateResearchPack();
      // Decode only the requested page on the critical path. Adjacent pages
      // are bounded and prepared after the first useful Mushaf frame.
      final window = await _prepareWindowMap(
        _pageNumber,
        requiredPageOnly: true,
      );
      if (!mounted || generation != _generation) {
        _disposePreparedPages(window, const {});
        return;
      }
      final requestedSlot = window[_pageNumber];
      if (requestedSlot?.page == null) {
        Error.throwWithStackTrace(
          requestedSlot?.error ??
              StateError('Requested Mushaf page was not prepared'),
          requestedSlot?.stackTrace ?? StackTrace.current,
        );
      }
      setState(() {
        _window = window;
        _initializing = false;
      });
      QuranPerformanceTrace.reader(
        'requested-page-published',
        pageNumber: _pageNumber,
      );
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        QuranPerformanceTrace.finishReader(
          'first-useful-mushaf-frame',
          pageNumber: _pageNumber,
        );
        _pendingWindowPage = _pageNumber;
        unawaited(_prepareWindow(_pageNumber));
        unawaited(_loadDarkShader());
        if (widget.trackReadingProgress) {
          unawaited(_persistManualReadingPosition(_pageNumber));
        }
        unawaited(_refreshVisibleAnnotations());
        unawaited(_refreshPageBookmark());
        unawaited(_refreshRibbonReferences());
        if (_wordMeaningsEnabled) {
          unawaited(_resolveVisibleWordMeanings());
        }
      });
    } on Object catch (error) {
      if (!mounted || generation != _generation) return;
      setState(() {
        _initialError = error;
        _initializing = false;
      });
      QuranPerformanceTrace.finishReader(
        'requested-page-failed',
        pageNumber: _pageNumber,
      );
    }
  }

  Future<Map<int, _QpcPageSlot>> _prepareWindowMap(
    int current, {
    Map<int, _QpcPageSlot> reuse = const {},
    bool requiredPageOnly = false,
    Set<int>? loadedPageNumbers,
  }) async {
    final numbers = requiredPageOnly
        ? <int>[current]
        : _windowPageNumbers(current);
    final prepared = requiredPageOnly
        ? Map<int, _QpcPageSlot>.of(reuse)
        : <int, _QpcPageSlot>{};
    Future<void> loadNumber(int number) async {
      final existing = reuse[number];
      if (existing?.page != null) {
        prepared[number] = existing!;
        return;
      }
      try {
        final page = await widget.source.loadPage(number);
        prepared[number] = _QpcPageSlot(page: page);
        loadedPageNumbers?.add(number);
      } on Object catch (error, stackTrace) {
        prepared[number] = _QpcPageSlot(error: error, stackTrace: stackTrace);
      }
    }

    if (reuse.isEmpty && !requiredPageOnly) {
      await Future.wait([for (final number in numbers) loadNumber(number)]);
    } else {
      for (final number in numbers) {
        if (_pendingWindowPage != null && _pendingWindowPage != current) break;
        await loadNumber(number);
      }
    }
    return Map.unmodifiable(prepared);
  }

  List<int> _windowPageNumbers(int current) {
    final direction = _pageChangeDirection;
    final offsets = <int>[0, direction, -direction];
    for (var distance = 2; distance <= _decodedPageRadius; distance++) {
      offsets
        ..add(distance * direction)
        ..add(-distance * direction);
    }
    return [
      for (final offset in offsets)
        if (current + offset >= 1 &&
            current + offset <= widget.manifest.pageCount)
          current + offset,
    ];
  }

  Future<void> _prepareWindow(
    int current, {
    bool requiredPageOnly = false,
  }) async {
    if (_preparingWindowPage != null) return;
    final generation = ++_generation;
    _preparingWindowPage = current;
    final loadedPageNumbers = <int>{};
    final prepared = await _prepareWindowMap(
      current,
      reuse: _window,
      requiredPageOnly: requiredPageOnly,
      loadedPageNumbers: loadedPageNumbers,
    );
    if (!mounted || generation != _generation) {
      _disposePreparedPages(
        prepared,
        _window,
        onlyPageNumbers: loadedPageNumbers,
      );
      if (generation == _generation) _preparingWindowPage = null;
      return;
    }
    _preparingWindowPage = null;

    final latestTarget = _pendingWindowPage;
    if (latestTarget != current) {
      if (latestTarget != null) {
        _mergeUsefulPreparedPages(prepared, loadedPageNumbers, latestTarget);
      } else {
        _disposePreparedPages(
          prepared,
          _window,
          onlyPageNumbers: loadedPageNumbers,
        );
      }
      _resumePendingPreparation();
      return;
    }

    final retained = _retainedWindowFor(current, prepared);
    _disposePreparedPages(
      prepared,
      retained,
      onlyPageNumbers: loadedPageNumbers,
    );
    _publishPreparedWindow(retained);
    if (!requiredPageOnly) {
      if (_pendingWindowPage == current) _pendingWindowPage = null;
      return;
    }

    if (!_pageScrollActive && _pendingWindowPage == current) {
      unawaited(_prepareWindow(current));
    }
  }

  Map<int, _QpcPageSlot> _retainedWindowFor(
    int target,
    Map<int, _QpcPageSlot> candidates,
  ) {
    final retainedPages = _windowPageNumbers(target).toSet();
    final transitionFrom = _transitionFromPage;
    if (_pageScrollActive && transitionFrom != null) {
      retainedPages.add(transitionFrom);
    }
    final retained = <int, _QpcPageSlot>{};
    for (final pageNumber in retainedPages) {
      final slot = candidates[pageNumber];
      if (slot != null) retained[pageNumber] = slot;
    }
    return Map.unmodifiable(retained);
  }

  void _mergeUsefulPreparedPages(
    Map<int, _QpcPageSlot> prepared,
    Set<int> loadedPageNumbers,
    int target,
  ) {
    final candidates = Map<int, _QpcPageSlot>.of(_window);
    for (final pageNumber in loadedPageNumbers) {
      final slot = prepared[pageNumber];
      if (slot != null) candidates[pageNumber] = slot;
    }
    final retained = _retainedWindowFor(target, candidates);
    _disposePreparedPages(
      prepared,
      retained,
      onlyPageNumbers: loadedPageNumbers,
    );
    _publishPreparedWindow(retained);
  }

  void _publishPreparedWindow(Map<int, _QpcPageSlot> prepared) {
    final previous = _window;
    _window = prepared;
    unawaited(_refreshVisibleAnnotations());
    if (_wordMeaningsEnabled && prepared[_pageNumber]?.page != null) {
      unawaited(_resolveVisibleWordMeanings());
    }
    final changedPages = <int>{...previous.keys, ...prepared.keys};
    for (final pageNumber in changedPages) {
      final previousSlot = previous[pageNumber];
      final preparedSlot = prepared[pageNumber];
      if (identical(previousSlot, preparedSlot)) continue;
      final notifier = _pageSlotNotifiers[pageNumber];
      if (notifier != null) notifier.value = preparedSlot;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _disposePreparedPages(previous, prepared);
    });
  }

  void _preparePendingWindowAtIdle() {
    if (!mounted || _pageScrollActive) return;
    final target = _pendingWindowPage;
    if (target == null) return;
    final retained = _retainedWindowFor(target, _window);
    if (retained.length != _window.length) {
      _publishPreparedWindow(retained);
    }
    unawaited(_prepareWindow(target));
  }

  void _resumePendingPreparation() {
    if (!mounted || _preparingWindowPage != null) return;
    final target = _pendingWindowPage;
    if (target == null) return;
    if (_window[target]?.page == null) {
      unawaited(_prepareWindow(target, requiredPageOnly: true));
    } else if (!_pageScrollActive) {
      _preparePendingWindowAtIdle();
    }
  }

  void _disposePreparedPages(
    Map<int, _QpcPageSlot> candidates,
    Map<int, _QpcPageSlot> retained, {
    Set<int>? onlyPageNumbers,
  }) {
    for (final entry in candidates.entries) {
      if (onlyPageNumbers != null && !onlyPageNumbers.contains(entry.key)) {
        continue;
      }
      final page = entry.value.page;
      if (page != null && !identical(retained[entry.key]?.page, page)) {
        page.image.dispose();
      }
    }
  }

  void _onPageChanged(int index) {
    final key = _mapper.pageKeyForViewIndex(index);
    if (key.pageNumber == _pageNumber) return;
    final hadSelection =
        _anchorAyahKey != null ||
        _extentAyahKey != null ||
        _wordAnchorKey != null ||
        _wordExtentKey != null;
    final previousPage = _pageNumber;
    _pageNumber = key.pageNumber;
    _meaningLookupGeneration++;
    _meaningSelection.dismiss();
    if (_toolsMenuOpen) _toolsMenuOpen = false;
    _visibleWordMeanings = _pageMeaningCache[key.pageNumber] ?? const {};
    if (_wordMeaningsEnabled) setState(() {});
    unawaited(_refreshPageBookmark());
    unawaited(_refreshRibbonReferences());
    if (widget.trackReadingProgress &&
        _manualPageGestureActive &&
        _automaticNavigationPage != key.pageNumber) {
      unawaited(_persistManualReadingPosition(key.pageNumber));
    }
    if (_manualPageGestureActive &&
        _autoFollowEnabled &&
        _automaticNavigationPage != key.pageNumber) {
      _followSuspended = true;
      _followGeneration++;
    }
    _transitionFromPage = previousPage;
    _pageChangeDirection = key.pageNumber > previousPage ? 1 : -1;
    _pendingWindowPage = key.pageNumber;
    if (hadSelection) {
      setState(() {
        _anchorAyahKey = null;
        _extentAyahKey = null;
        _wordAnchorKey = null;
        _wordExtentKey = null;
        _wordHighlightMode = false;
        _controlMode = _ReaderControlMode.normalVisible;
      });
    }
    if (_window[key.pageNumber]?.page == null) {
      unawaited(_prepareWindow(key.pageNumber, requiredPageOnly: true));
    } else if (!_pageScrollActive) {
      _preparePendingWindowAtIdle();
    }
    if (_wordMeaningsEnabled) unawaited(_resolveVisibleWordMeanings());
  }

  Future<void> _refreshPageBookmark() async {
    final saved = await _annotationStore.isPageSaved(_pageNumber);
    if (mounted) setState(() => _pageBookmarked = saved);
  }

  Future<void> _refreshRibbonReferences() async {
    final references = await _annotationStore.loadRibbonReferences();
    QuranRibbonReference? active;
    final activeId = widget.activeReferenceId ?? _activeRibbonReference?.id;
    if (activeId != null) {
      for (final reference in references) {
        if (reference.id == activeId) {
          active = reference;
          break;
        }
      }
    }
    if (!mounted) return;
    setState(() {
      _activeRibbonReference = active;
      _visibleRibbonReferences = references
          .where((reference) => reference.pageNumber == _pageNumber)
          .toList(growable: false);
    });
  }

  Future<void> _commitRibbonDrop(QuranRibbonDropTarget target) async {
    var active = _activeRibbonReference;
    final requestedActiveId = widget.activeReferenceId;
    if (active == null && requestedActiveId != null) {
      active = await _annotationStore.loadRibbonReference(requestedActiveId);
      if (!mounted) return;
      if (active == null) {
        await _refreshRibbonReferences();
        if (mounted) _showMessage('هذا المرجع لم يعد متاحًا.');
        return;
      }
      setState(() => _activeRibbonReference = active);
    }
    if (active == null) {
      final draft = await _requestRibbonDetails(target);
      if (!mounted || draft == null) return;
      final created = await _annotationStore.createRibbonReference(
        name: draft.name,
        colorId: draft.colorId,
        pageNumber: target.pageNumber,
        ayahKey: target.ayahKey,
      );
      if (!mounted) return;
      setState(() => _activeRibbonReference = created);
      await _refreshRibbonReferences();
      if (mounted) _showMessage('تم إنشاء المرجع.');
      return;
    }
    final previous = active;

    final moved = await _annotationStore.updateRibbonReferenceLocation(
      id: previous.id,
      expectedRevision: previous.revision,
      pageNumber: target.pageNumber,
      ayahKey: target.ayahKey,
    );
    if (!mounted) return;
    if (moved == null) {
      await _refreshRibbonReferences();
      if (mounted) _showMessage('تغيّر المرجع في موضع آخر. أعد المحاولة.');
      return;
    }
    setState(() => _activeRibbonReference = moved);
    await _refreshRibbonReferences();
    if (!mounted) return;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        duration: const Duration(seconds: 5),
        content: const Text('تم نقل المرجع'),
        action: SnackBarAction(
          label: 'تراجع',
          onPressed: () => unawaited(_undoRibbonMove(previous, moved)),
        ),
      ),
    );
  }

  Future<void> _undoRibbonMove(
    QuranRibbonReference previous,
    QuranRibbonReference moved,
  ) async {
    final restored = await _annotationStore.updateRibbonReferenceLocation(
      id: moved.id,
      expectedRevision: moved.revision,
      pageNumber: previous.pageNumber,
      ayahKey: previous.ayahKey,
    );
    if (!mounted || restored == null) return;
    setState(() => _activeRibbonReference = restored);
    await _refreshRibbonReferences();
  }

  Future<_RibbonReferenceDraft?> _requestRibbonDetails(
    QuranRibbonDropTarget target,
  ) => showModalBottomSheet<_RibbonReferenceDraft>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    showDragHandle: true,
    builder: (_) => const _RibbonCreationSheet(),
  );

  Future<void> _showRibbonPlacementAlternatives(QpcPreparedPage page) async {
    final target = await showModalBottomSheet<QuranRibbonDropTarget>(
      context: context,
      showDragHandle: true,
      useSafeArea: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.menu_book_rounded),
              title: const Text('مرجع للصفحة الحالية'),
              onTap: () => Navigator.pop(
                context,
                QuranRibbonDropTarget.page(page.geometry.pageNumber),
              ),
            ),
            ListTile(
              leading: const Icon(Icons.format_quote_rounded),
              title: const Text('مرجع لأول آية في الصفحة'),
              onTap: () => Navigator.pop(
                context,
                QuranRibbonDropTarget.ayah(
                  page.geometry.pageNumber,
                  page.geometry.firstAyah,
                ),
              ),
            ),
          ],
        ),
      ),
    );
    if (target != null) await _commitRibbonDrop(target);
  }

  Future<void> _persistManualReadingPosition(int pageNumber) async {
    final page = _window[pageNumber]?.page;
    await _annotationStore.saveReadingPosition(
      pageNumber,
      ayahKey: page?.geometry.firstAyah,
      surahName: page?.primarySurah.nameArabic,
    );
  }

  Future<void> _togglePageBookmark() async {
    final firstAyah = _window[_pageNumber]?.page?.geometry.firstAyah;
    if (_pageBookmarked) {
      await _annotationStore.removeSavedPage(_pageNumber);
    } else {
      final title = await _requestBookmarkTitle();
      if (!mounted || title == _bookmarkDialogCancelled) return;
      await _annotationStore.savePage(
        _pageNumber,
        ayahKey: firstAyah,
        title: title,
      );
    }
    await _refreshPageBookmark();
    if (mounted) {
      _showMessage(_pageBookmarked ? 'حُفظت الصفحة.' : 'أزيلت علامة الصفحة.');
    }
  }

  Future<void> _toggleAyahBookmarks() async {
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    final repository = widget.repository;
    if (anchor == null || extent == null || repository == null) return;
    final first = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final last = anchor.compareTo(extent) <= 0 ? extent : anchor;
    if (first == last) {
      final saved = await _annotationStore.isAyahSaved(first);
      if (saved) {
        await _annotationStore.removeSavedAyah(first);
      } else {
        final title = await _requestBookmarkTitle();
        if (!mounted || title == _bookmarkDialogCancelled) return;
        await _annotationStore.saveAyah(first, title: title);
      }
      if (mounted) _showMessage(saved ? 'أزيل الحفظ.' : 'حُفظت الآية.');
      return;
    }
    final id = '${first.serialize()}-${last.serialize()}';
    final existing = (await _annotationStore.loadRangeBookmarks()).any(
      (bookmark) => bookmark.id == id,
    );
    if (existing) {
      await _annotationStore.removeRangeBookmark(id);
    } else {
      final title = await _requestBookmarkTitle();
      if (!mounted || title == _bookmarkDialogCancelled) return;
      await _annotationStore.saveRangeBookmark(first, last, title: title);
    }
    if (mounted) {
      _showMessage(existing ? 'أزيل حفظ النطاق.' : 'حُفظ نطاق الآيات.');
    }
  }

  static const _bookmarkDialogCancelled = '\u0000';

  Future<String?> _requestBookmarkTitle() async {
    final value = await showDialog<String?>(
      context: context,
      builder: (context) =>
          const _BookmarkTitleDialog(cancelValue: _bookmarkDialogCancelled),
    );
    return value ?? _bookmarkDialogCancelled;
  }

  bool _handlePageScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _closeToolsMenu();
      _pageScrollActive = true;
      _meaningSelection.dismiss();
      _manualPageGestureActive = notification.dragDetails != null;
      if (_manualPageGestureActive && _autoFollowEnabled) {
        setState(() {
          _followSuspended = true;
          _automaticNavigationPage = null;
        });
        _followGeneration++;
      }
    } else if (notification is ScrollEndNotification) {
      _pageScrollActive = false;
      _manualPageGestureActive = false;
      _transitionFromPage = null;
      _preparePendingWindowAtIdle();
    }
    return false;
  }

  ValueNotifier<_QpcPageSlot?> _pageSlotNotifier(int pageNumber) =>
      _pageSlotNotifiers.putIfAbsent(
        pageNumber,
        () => ValueNotifier(_window[pageNumber]),
      );

  void _handleAyahTap(AyahKey? tappedAyah) {
    if (_suppressReaderTapForPointer) return;
    setState(() {
      if (_anchorAyahKey != null && tappedAyah != null) {
        _extentAyahKey = tappedAyah;
        _controlMode = _ReaderControlMode.ayahContextVisible;
        return;
      }
      if (_anchorAyahKey != null || _extentAyahKey != null) {
        _anchorAyahKey = null;
        _extentAyahKey = null;
        _controlMode = _ReaderControlMode.normalVisible;
      } else {
        _controlMode = _controlMode == _ReaderControlMode.normalVisible
            ? _ReaderControlMode.immersiveHidden
            : _ReaderControlMode.normalVisible;
      }
    });
  }

  void _handleWordTap(WordKey? tappedWord) {
    if (_suppressReaderTapForPointer) return;
    if (_wordMeaningsEnabled && !_wordHighlightMode) {
      final meaning = tappedWord == null
          ? null
          : _visibleWordMeanings[tappedWord];
      if (_meaningSelection.handleTap(
        tappedWord,
        isEligible: meaning != null,
      )) {
        return;
      }
    }
    if (_wordHighlightMode) {
      setState(() {
        if (tappedWord == null) {
          _wordAnchorKey = null;
          _wordExtentKey = null;
        } else if (_wordAnchorKey == null) {
          _wordAnchorKey = tappedWord;
          _wordExtentKey = tappedWord;
        } else {
          _wordExtentKey = tappedWord;
        }
      });
      return;
    }
    if (tappedWord != null) {
      final matches = _annotations
          .where(
            (annotation) =>
                annotation.granularity == QuranAnnotationGranularity.word &&
                annotation.containsWord(tappedWord),
          )
          .toList(growable: false);
      if (matches.isNotEmpty) {
        unawaited(_showAnnotationDetails(matches));
        return;
      }
    }
    _handleAyahTap(tappedWord?.ayahKey);
  }

  void _restartWordSelection(WordKey word) {
    if (!_wordHighlightMode) return;
    setState(() {
      _wordAnchorKey = word;
      _wordExtentKey = word;
    });
  }

  void _enterWordHighlightMode() {
    _meaningSelection.dismiss();
    setState(() {
      _wordHighlightMode = true;
      _wordAnchorKey = null;
      _wordExtentKey = null;
      _anchorAyahKey = null;
      _extentAyahKey = null;
      _controlMode = _ReaderControlMode.ayahContextVisible;
    });
  }

  void _cancelWordHighlightMode() {
    setState(() {
      _wordHighlightMode = false;
      _wordAnchorKey = null;
      _wordExtentKey = null;
      _controlMode = _ReaderControlMode.normalVisible;
    });
  }

  void _startSelection(AyahKey ayah) {
    setState(() {
      _wordHighlightMode = false;
      _wordAnchorKey = null;
      _wordExtentKey = null;
      _anchorAyahKey = ayah;
      _extentAyahKey = ayah;
      _controlMode = _ReaderControlMode.ayahContextVisible;
    });
  }

  void _moveWordSelectionEndpoint(_SelectionEndpoint endpoint, WordKey word) {
    if (_wordAnchorKey == null || _wordExtentKey == null) return;
    final current = endpoint == _SelectionEndpoint.anchor
        ? _wordAnchorKey
        : _wordExtentKey;
    if (current == word) return;
    setState(() {
      if (endpoint == _SelectionEndpoint.anchor) {
        _wordAnchorKey = word;
      } else {
        _wordExtentKey = word;
      }
    });
  }

  void _moveSelectionEndpoint(_SelectionEndpoint endpoint, AyahKey ayah) {
    if (_anchorAyahKey == null || _extentAyahKey == null) return;
    final current = endpoint == _SelectionEndpoint.anchor
        ? _anchorAyahKey
        : _extentAyahKey;
    if (current == ayah) return;
    setState(() {
      if (endpoint == _SelectionEndpoint.anchor) {
        _anchorAyahKey = ayah;
      } else {
        _extentAyahKey = ayah;
      }
    });
  }

  int? _boundaryPageFor(AyahKey ayah, {required bool start}) {
    final pages = <int>[
      for (final entry in _window.entries)
        if (entry.value.page?.geometry.ayahRegions.any(
              (region) => region.key == ayah,
            ) ??
            false)
          entry.key,
    ]..sort();
    if (pages.isEmpty) return null;
    return start ? pages.first : pages.last;
  }

  int? _wordBoundaryPageFor(WordKey word, {required bool start}) {
    final pages = <int>[
      for (final entry in _window.entries)
        if (entry.value.page?.geometry.wordRegions.any(
              (region) => region.key == word,
            ) ??
            false)
          entry.key,
    ]..sort();
    if (pages.isEmpty) return null;
    return start ? pages.first : pages.last;
  }

  Future<void> _saveAyahSelection() async {
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    if (anchor == null || extent == null) return;
    final repository = widget.repository;
    if (repository == null) {
      _showMessage('تعذر تحميل نص الآية. حاول مرة أخرى.');
      return;
    }
    final first = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final last = anchor.compareTo(extent) <= 0 ? extent : anchor;
    setState(() => _savingAnnotation = true);
    bool saved;
    try {
      final ayahs = await repository.getAyahRange(first, last);
      if (ayahs.isEmpty) throw StateError('Selected Ayah range is empty');
      final existing = <AyahKey, QuranAnnotation?>{};
      for (final ayah in ayahs) {
        existing[ayah.key] = await _annotationStore.loadExactAyah(ayah.key);
      }
      final surahNames = <int, String>{};
      for (final surahNumber
          in ayahs.map((value) => value.key.surahNumber).toSet()) {
        final surah = await repository.getSurah(surahNumber);
        if (surah != null) surahNames[surahNumber] = surah.nameArabic;
      }
      if (!mounted) return;
      final colors = existing.values.map((value) => value?.colorId).toSet();
      final mixedColors = colors.length > 1;
      final opacities = existing.values
          .map((value) => value?.highlightOpacity ?? .32)
          .toSet();
      final edit = await showQuranAyahAnnotationSheet(
        context,
        ayahs: ayahs,
        surahNames: surahNames,
        initialColor: mixedColors ? null : colors.singleOrNull,
        mixedInitialColors: mixedColors,
        initialOpacity: opacities.length == 1 ? opacities.single : .32,
        initialNote: ayahs.length == 1
            ? existing[ayahs.single.key]?.comment
            : null,
      );
      if (edit == null || !mounted) return;
      final now = DateTime.now().toUtc();
      final upserts = <QuranAnnotation>[];
      final deletions = <String>[];
      for (final ayah in ayahs) {
        final current = existing[ayah.key];
        final color = edit.colorChanged ? edit.colorId : current?.colorId;
        final note = ayahs.length == 1 ? edit.note : current?.comment;
        if (color == null && (note?.trim().isEmpty ?? true)) {
          if (current != null) deletions.add(current.id);
          continue;
        }
        upserts.add(
          QuranAnnotation(
            id: current?.id ?? 'qra-ayah-${ayah.key.serialize()}',
            editionId: qpcV4ResearchAnnotationEditionId,
            granularity: QuranAnnotationGranularity.ayah,
            startIdentity: ayah.key.serialize(),
            endIdentity: ayah.key.serialize(),
            colorId: color,
            highlightOpacity: edit.highlightOpacity,
            comment: note,
            createdAt: current?.createdAt ?? now,
            lastModifiedAt: now,
          ),
        );
      }
      await _annotationStore.applyChanges(
        upserts: upserts,
        deleteIds: deletions,
      );
      await _refreshVisibleAnnotations();
      if (mounted) _showMessage('حُفظت الملاحظة والتمييز على هذا الجهاز.');
      saved = true;
    } on Object catch (error) {
      debugPrint('Unable to save Ayah annotations: $error');
      if (mounted) _showMessage('تعذر حفظ الملاحظة والتمييز. حاول مرة أخرى.');
      saved = false;
    } finally {
      if (mounted) setState(() => _savingAnnotation = false);
    }
    if (!saved || !mounted) return;
    setState(() {
      _anchorAyahKey = null;
      _extentAyahKey = null;
      _controlMode = _ReaderControlMode.normalVisible;
    });
  }

  Future<void> _saveWordSelection() async {
    final anchor = _wordAnchorKey;
    final extent = _wordExtentKey;
    if (anchor == null || extent == null) return;
    final saved = await _createAnnotation(
      granularity: QuranAnnotationGranularity.word,
      startIdentity: anchor.serialize(),
      endIdentity: extent.serialize(),
    );
    if (!saved || !mounted) return;
    _cancelWordHighlightMode();
  }

  Future<bool> _createAnnotation({
    required QuranAnnotationGranularity granularity,
    required String startIdentity,
    required String endIdentity,
  }) async {
    final edit = await _showAnnotationEditor(context);
    if (edit == null || !mounted) return false;
    final now = DateTime.now().toUtc();
    var id = 'qra-${now.microsecondsSinceEpoch.toRadixString(36)}';
    var suffix = 1;
    while (_annotations.any((annotation) => annotation.id == id)) {
      id = 'qra-${now.microsecondsSinceEpoch.toRadixString(36)}-${suffix++}';
    }
    final annotation = QuranAnnotation(
      id: id,
      editionId: qpcV4ResearchAnnotationEditionId,
      granularity: granularity,
      startIdentity: startIdentity,
      endIdentity: endIdentity,
      colorId: edit.colorId,
      highlightOpacity: edit.highlightOpacity,
      comment: edit.comment,
      createdAt: now,
      lastModifiedAt: now,
    );
    return _persistAnnotation(annotation);
  }

  Future<void> _editAnnotation(QuranAnnotation annotation) async {
    final edit = await _showAnnotationEditor(
      context,
      initialColor: annotation.colorId ?? QuranHighlightColorId.yellow,
      initialOpacity: annotation.highlightOpacity,
      initialComment: annotation.comment,
    );
    if (edit == null || !mounted) return;
    final replacement = annotation.copyWith(
      colorId: edit.colorId,
      highlightOpacity: edit.highlightOpacity,
      comment: edit.comment,
      clearComment: edit.comment == null,
      lastModifiedAt: DateTime.now().toUtc(),
    );
    await _persistAnnotation(replacement);
  }

  Future<void> _deleteAnnotation(QuranAnnotation annotation) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('حذف التمييز؟'),
        content: const Text('سيُحذف اللون والتعليق المحفوظان من هذا الجهاز.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('إلغاء'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _savingAnnotation = true);
    try {
      await _annotationStore.delete(annotation.id);
      await _refreshVisibleAnnotations();
      if (mounted) _showMessage('حُذف التمييز.');
    } on Object catch (error) {
      debugPrint('Unable to delete Quran annotation: $error');
      if (mounted) _showMessage('تعذر حذف التمييز. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _savingAnnotation = false);
    }
  }

  Future<bool> _persistAnnotation(
    QuranAnnotation annotation, {
    String successMessage = 'حُفظ التمييز على هذا الجهاز.',
  }) async {
    if (_savingAnnotation) return false;
    setState(() => _savingAnnotation = true);
    try {
      await _annotationStore.upsert(annotation);
      await _refreshVisibleAnnotations();
      if (!mounted) return true;
      _showMessage(successMessage);
      return true;
    } on Object catch (error) {
      debugPrint('Unable to save Quran annotation: $error');
      if (mounted) _showMessage('تعذر حفظ التمييز. حاول مرة أخرى.');
      return false;
    } finally {
      if (mounted) setState(() => _savingAnnotation = false);
    }
  }

  Future<void> _showAnnotationDetails(List<QuranAnnotation> annotations) async {
    final selected = await showModalBottomSheet<_AnnotationAction>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
          children: [
            Text(
              annotations.length == 1
                  ? 'تفاصيل التمييز'
                  : 'التمييزات المتداخلة (${annotations.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            for (final annotation in annotations)
              Card(
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: annotation.colorId == null
                        ? Theme.of(context).colorScheme.surfaceContainerHighest
                        : _highlightColor(annotation.colorId!),
                    child: Icon(
                      annotation.colorId == null
                          ? Icons.edit_note_rounded
                          : Icons.format_color_fill_rounded,
                    ),
                  ),
                  title: Text(
                    annotation.granularity == QuranAnnotationGranularity.ayah
                        ? 'تمييز آيات'
                        : 'تمييز كلمات',
                  ),
                  subtitle: Text(
                    annotation.comment?.isNotEmpty == true
                        ? annotation.comment!
                        : 'بلا تعليق',
                  ),
                  trailing: Wrap(
                    spacing: 4,
                    children: [
                      IconButton(
                        tooltip: 'تعديل',
                        onPressed: () => Navigator.pop(
                          context,
                          _AnnotationAction(annotation, delete: false),
                        ),
                        icon: const Icon(Icons.edit_outlined),
                      ),
                      IconButton(
                        tooltip: 'حذف',
                        onPressed: () => Navigator.pop(
                          context,
                          _AnnotationAction(annotation, delete: true),
                        ),
                        icon: const Icon(Icons.delete_outline_rounded),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
      ),
    );
    if (selected == null || !mounted) return;
    if (selected.delete) {
      await _deleteAnnotation(selected.annotation);
    } else {
      await _editAnnotation(selected.annotation);
    }
  }

  Future<void> _copyAyahSelection() => _copyOrShareAyahSelection(share: false);

  Future<void> _shareAyahSelection() async {
    final choice = await showModalBottomSheet<_AyahShareType>(
      context: context,
      showDragHandle: true,
      builder: (context) => Directionality(
        textDirection: TextDirection.rtl,
        child: SafeArea(
          top: false,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                leading: const Icon(Icons.image_outlined),
                title: const Text('مشاركة كصورة'),
                onTap: () => Navigator.of(context).pop(_AyahShareType.image),
              ),
              ListTile(
                leading: const Icon(Icons.notes_rounded),
                title: const Text('مشاركة كنص'),
                onTap: () => Navigator.of(context).pop(_AyahShareType.text),
              ),
            ],
          ),
        ),
      ),
    );
    if (!mounted) return;
    switch (choice) {
      case _AyahShareType.image:
        await _shareAyahSelectionAsImage();
      case _AyahShareType.text:
        await _copyOrShareAyahSelection(share: true);
      case null:
        return;
    }
  }

  Future<void> _shareAyahSelectionAsImage() async {
    final repository = widget.repository;
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    if (_copyingAyahs ||
        repository == null ||
        anchor == null ||
        extent == null) {
      return;
    }
    final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
    setState(() => _copyingAyahs = true);
    try {
      final ayahs = await _loadCompleteAyahRange(repository, start, end);
      final surahs = <int, QuranSurah>{};
      for (final number in ayahs.map((ayah) => ayah.key.surahNumber).toSet()) {
        final surah = await repository.getSurah(number);
        if (surah == null) {
          throw StateError('Missing Surah metadata for $number');
        }
        surahs[number] = surah;
      }
      await KfgqpcUthmanicHafsFont.load();
      if (!mounted) return;
      final selection = QuranAyahShareSelection(ayahs, surahs);
      final controller = widget.translationController;
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        useSafeArea: true,
        isScrollControlled: true,
        builder: (_) => QuranAyahShareSheet(
          selection: selection,
          loadTranslations: () async => controller == null
              ? []
              : loadInstalledShareTranslations(selection, controller),
        ),
      );
    } on Object catch (error) {
      debugPrint('Unable to prepare Quran share image: $error');
      if (mounted) _showMessage('تعذر إنشاء صورة الآيات. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _copyingAyahs = false);
    }
  }

  Future<void> _copyOrShareAyahSelection({required bool share}) async {
    if (_copyingAyahs) return;
    final repository = widget.repository;
    final copyTextProvider = widget.copyTextProvider;
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    if (repository == null ||
        copyTextProvider == null ||
        anchor == null ||
        extent == null) {
      _showMessage('تعذر نسخ الآيات كاملة. حاول مرة أخرى.');
      return;
    }
    final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
    setState(() => _copyingAyahs = true);
    try {
      final ayahs = await _loadCompleteAyahRange(repository, start, end);
      final copyTexts = await copyTextProvider.getAyahTexts(
        ayahs.map((ayah) => ayah.key).toList(growable: false),
      );
      if (copyTexts == null || copyTexts.length != ayahs.length) {
        throw StateError('Tanzil copy text is incomplete for selection');
      }
      final surahNumbers = ayahs.map((ayah) => ayah.key.surahNumber).toSet();
      final surahEntries = await Future.wait(
        surahNumbers.map(
          (number) async => MapEntry(number, await repository.getSurah(number)),
        ),
      );
      final surahs = <int, QuranSurah>{};
      for (final entry in surahEntries) {
        final surah = entry.value;
        if (surah == null) {
          throw StateError('Missing Surah metadata for ${entry.key}');
        }
        surahs[entry.key] = surah;
      }
      final clipboardText = formatQuranAyahsForCopy(ayahs, copyTexts, surahs);
      if (share) {
        await const MethodChannel(
          'maab/share',
        ).invokeMethod<void>('shareText', {'text': clipboardText});
      } else {
        await Clipboard.setData(ClipboardData(text: clipboardText));
        if (mounted) _showMessage('تم نسخ الآيات');
      }
    } on Object catch (error) {
      debugPrint('Unable to copy selected Ayahs: $error');
      if (mounted) {
        _showMessage('تعذر نسخ الآيات كاملة. حاول مرة أخرى.');
      }
    } finally {
      if (mounted) setState(() => _copyingAyahs = false);
    }
  }

  Future<void> _showTafsirSelection() async {
    if (_loadingTafsir) return;
    final repository = widget.repository;
    final tafsirProvider = widget.tafsirProvider;
    final range = _selectionOrVisiblePageRange();
    if (repository == null || tafsirProvider == null || range == null) {
      _showMessage('تعذر تحميل التفسير. حاول مرة أخرى.');
      return;
    }
    final (start, end) = range;
    setState(() => _loadingTafsir = true);
    AyahKey? initialAyah;
    try {
      final indexes = await Future.wait<int?>([
        repository.resolveGlobalAyahIndex(start),
        repository.resolveGlobalAyahIndex(end),
      ]);
      final firstAyah = await repository.getAyah(start);
      if (indexes[0] == null ||
          indexes[1] == null ||
          indexes[0]! > indexes[1]! ||
          firstAyah?.key != start ||
          firstAyah?.globalIndex != indexes[0]) {
        throw StateError('Selected Ayah boundaries are unavailable');
      }
      initialAyah = start;
    } on Object catch (error) {
      debugPrint('Unable to show selected Ayah tafsir: $error');
      if (mounted) _showMessage('تعذر تحميل التفسير كاملًا. حاول مرة أخرى.');
    } finally {
      if (mounted) setState(() => _loadingTafsir = false);
    }
    if (!mounted || initialAyah == null) return;
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) =>
            TafsirDetailsScreen(
              initialAyah: initialAyah!,
              repository: repository,
              tafsirProvider: tafsirProvider,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final progress = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return AnimatedBuilder(
            animation: progress,
            child: FadeTransition(opacity: progress, child: child),
            builder: (context, child) => Transform.translate(
              offset: Offset(
                0,
                (animation.status == AnimationStatus.reverse ? 8 : 12) *
                    (1 - progress.value),
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Future<void> _showTranslationSelection() async {
    if (_loadingTranslation) return;
    final repository = widget.repository;
    final translationController = widget.translationController;
    final range = _selectionOrVisiblePageRange();
    if (repository == null || translationController == null || range == null) {
      _showMessage('تعذر تحميل الترجمة. حاول مرة أخرى.');
      return;
    }
    final (start, end) = range;
    setState(() => _loadingTranslation = true);
    try {
      final indexes = await Future.wait<int?>([
        repository.resolveGlobalAyahIndex(start),
        repository.resolveGlobalAyahIndex(end),
      ]);
      final firstAyah = await repository.getAyah(start);
      if (indexes[0] == null ||
          indexes[1] == null ||
          indexes[0]! > indexes[1]! ||
          firstAyah?.key != start ||
          firstAyah?.globalIndex != indexes[0]) {
        throw StateError('Selected Ayah boundaries are unavailable');
      }
      if (!mounted) return;
    } on Object catch (error) {
      debugPrint('Unable to show selected Ayah translation: $error');
      if (mounted) {
        _showMessage('تعذر تحميل الترجمة كاملة. حاول مرة أخرى.');
      }
      return;
    } finally {
      if (mounted) setState(() => _loadingTranslation = false);
    }
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      PageRouteBuilder<void>(
        transitionDuration: const Duration(milliseconds: 280),
        reverseTransitionDuration: const Duration(milliseconds: 240),
        pageBuilder: (context, animation, secondaryAnimation) =>
            QuranTranslationDetailsScreen(
              initialAyah: start,
              repository: repository,
              translationController: translationController,
            ),
        transitionsBuilder: (context, animation, secondaryAnimation, child) {
          final progress = CurvedAnimation(
            parent: animation,
            curve: Curves.easeOutCubic,
            reverseCurve: Curves.easeInCubic,
          );
          return AnimatedBuilder(
            animation: progress,
            child: FadeTransition(opacity: progress, child: child),
            builder: (context, child) => Transform.translate(
              offset: Offset(
                0,
                (animation.status == AnimationStatus.reverse ? 8 : 12) *
                    (1 - progress.value),
              ),
              child: child,
            ),
          );
        },
      ),
    );
  }

  Future<void> _listenToAyahSelection() async {
    final action = widget.audioAction;
    final repository = widget.repository;
    final anchor = _anchorAyahKey;
    final extent = _extentAyahKey;
    if (_requestingAudio || action?.loadingAyah != null) return;
    if (action == null || repository == null) return;
    final page = _window[_pageNumber]?.page;
    if (page == null) return;
    final pageAyahs = _canonicalPageAyahs(page.geometry);
    if (pageAyahs.isEmpty) {
      _showMessage('تعذر تحديد آيات الصفحة الحالية.');
      return;
    }
    final selectionStart = anchor != null && extent != null
        ? (anchor.compareTo(extent) <= 0 ? anchor : extent)
        : null;
    final selectionEnd = anchor != null && extent != null
        ? (anchor.compareTo(extent) <= 0 ? extent : anchor)
        : null;
    final contextAnchor = selectionStart ?? pageAyahs.first;
    late final List<Object?> contextValues;
    try {
      contextValues = await Future.wait<Object?>([
        repository.getSurah(contextAnchor.surahNumber),
        _resolveJuzNumber(repository, contextAnchor),
        _resolveRubNumber(repository, contextAnchor),
      ]);
    } on Object {
      if (mounted) {
        _showMessage('تعذر تجهيز خيارات الاستماع. حاول مرة أخرى.');
      }
      return;
    }
    if (!mounted) return;
    final contextSurah = contextValues[0] as QuranSurah?;
    final contextJuz = contextValues[1] as int?;
    final contextRub = contextValues[2] as int?;
    final pageLabel = ArabicNumerals.integer(
      _pageNumber,
      groupThousands: false,
    );
    final options = <QuranListeningScopeOption>[
      if (selectionStart != null && selectionEnd != null)
        QuranListeningScopeOption(
          label: selectionStart == selectionEnd
              ? 'الآية المحددة'
              : 'الآيات المحددة',
          subtitle: selectionStart == selectionEnd
              ? '${contextSurah?.nameArabic ?? ''}، الآية ${ArabicNumerals.integer(selectionStart.ayahNumber, groupThousands: false)}'
              : 'من ${selectionStart.serialize()} إلى ${selectionEnd.serialize()}',
          icon: Icons.format_quote_rounded,
          request: selectionStart == selectionEnd
              ? QuranPlaybackRequest.singleAyah(selectionStart)
              : QuranPlaybackRequest.selectedRange(
                  selectionStart,
                  selectionEnd,
                ),
        ),
      QuranListeningScopeOption(
        label: 'الصفحة الحالية',
        subtitle: 'صفحة $pageLabel',
        icon: Icons.article_outlined,
        request: QuranPlaybackRequest.currentPage(
          pageNumber: _pageNumber,
          ayahs: pageAyahs,
        ),
      ),
      QuranListeningScopeOption(
        label: 'السورة كاملة',
        subtitle: contextSurah?.nameArabic ?? 'سورة السياق الحالي',
        icon: Icons.menu_book_rounded,
        request: QuranPlaybackRequest.fullSurah(contextAnchor),
      ),
      if (selectionStart != null)
        QuranListeningScopeOption(
          label: 'السورة من الآية المحددة',
          subtitle:
              'بدءًا من الآية ${ArabicNumerals.integer(selectionStart.ayahNumber, groupThousands: false)}',
          icon: Icons.last_page_rounded,
          request: QuranPlaybackRequest.fromAyahToSurahEnd(selectionStart),
        ),
      QuranListeningScopeOption(
        label: 'الجزء الحالي',
        subtitle: contextJuz == null
            ? 'سيتم تحديده من الحدود القرآنية'
            : 'الجزء ${ArabicNumerals.integer(contextJuz, groupThousands: false)}',
        icon: Icons.library_books_outlined,
        request: QuranPlaybackRequest.currentJuz(contextAnchor),
      ),
      if (contextRub != null)
        QuranListeningScopeOption(
          label: 'الربع الحالي',
          subtitle:
              'الربع ${ArabicNumerals.integer(contextRub, groupThousands: false)}',
          icon: Icons.grid_view_rounded,
          request: QuranPlaybackRequest.currentRubElHizb(contextAnchor),
        ),
      QuranListeningScopeOption(
        label: 'القرآن كاملًا من هنا',
        subtitle: 'من ${contextAnchor.serialize()} إلى ١١٤:٦',
        icon: Icons.auto_stories_outlined,
        request: QuranPlaybackRequest.quranFromHere(contextAnchor),
      ),
      const QuranListeningScopeOption(
        label: 'مخصص',
        subtitle: 'اختر سورة وآية البداية والنهاية',
        icon: Icons.tune_rounded,
        custom: true,
      ),
    ];
    final choice = await showQuranListeningScopeSheet(
      context,
      options: options,
      repository: repository,
      customStart: selectionStart ?? contextAnchor,
      customEnd: selectionEnd ?? contextAnchor,
    );
    if (!mounted || choice == null) return;
    setState(() => _requestingAudio = true);
    try {
      final played = await prepareConsentAndPlayQuran(
        context,
        action: action,
        repository: repository,
        choice: choice,
      );
      if (!played && mounted) {
        final message = action.errorMessage;
        if (message?.trim().isNotEmpty == true) _showMessage(message!);
      }
    } finally {
      if (mounted) setState(() => _requestingAudio = false);
    }
  }

  void _showMessage(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final brightness = Theme.of(context).brightness;
    final dark = brightness == Brightness.dark;
    final overlay = SystemUiOverlayStyle(
      statusBarColor: Colors.transparent,
      statusBarIconBrightness: dark ? Brightness.light : Brightness.dark,
      statusBarBrightness: brightness,
      systemNavigationBarColor: colors.background,
      systemNavigationBarIconBrightness: dark
          ? Brightness.light
          : Brightness.dark,
    );
    late final Widget content;
    if (_initializing) {
      content = const Center(child: CircularProgressIndicator());
    } else if (_initialError != null) {
      content = const _QpcMessage('تعذر فتح حزمة QPC البحثية المحلية.');
    } else {
      final anchor = _anchorAyahKey;
      final extent = _extentAyahKey;
      final anchorStarts =
          anchor != null && extent != null && anchor.compareTo(extent) <= 0;
      final selectionStart = anchorStarts ? anchor : extent;
      final selectionEnd = anchorStarts ? extent : anchor;
      final startHandleEndpoint = anchorStarts
          ? _SelectionEndpoint.anchor
          : _SelectionEndpoint.extent;
      final endHandleEndpoint = anchorStarts
          ? _SelectionEndpoint.extent
          : _SelectionEndpoint.anchor;
      final startBoundaryPage = selectionStart == null
          ? null
          : _boundaryPageFor(selectionStart, start: true);
      final endBoundaryPage = selectionEnd == null
          ? null
          : _boundaryPageFor(selectionEnd, start: false);
      final wordAnchor = _wordAnchorKey;
      final wordExtent = _wordExtentKey;
      final wordAnchorStarts =
          wordAnchor != null &&
          wordExtent != null &&
          wordAnchor.compareTo(wordExtent) <= 0;
      final wordSelectionStart = wordAnchorStarts ? wordAnchor : wordExtent;
      final wordSelectionEnd = wordAnchorStarts ? wordExtent : wordAnchor;
      final wordStartHandleEndpoint = wordAnchorStarts
          ? _SelectionEndpoint.anchor
          : _SelectionEndpoint.extent;
      final wordEndHandleEndpoint = wordAnchorStarts
          ? _SelectionEndpoint.extent
          : _SelectionEndpoint.anchor;
      final wordStartBoundaryPage = wordSelectionStart == null
          ? null
          : _wordBoundaryPageFor(wordSelectionStart, start: true);
      final wordEndBoundaryPage = wordSelectionEnd == null
          ? null
          : _wordBoundaryPageFor(wordSelectionEnd, start: false);
      final ayahSelectionActive = anchor != null && extent != null;
      final toolbarMode = _wordHighlightMode
          ? _MushafToolbarMode.wordHighlight
          : ayahSelectionActive
          ? _MushafToolbarMode.ayahSelection
          : _MushafToolbarMode.reading;
      final toolbarVisible = _wordHighlightMode || ayahSelectionActive;
      final normalControlsVisible =
          _controlMode == _ReaderControlMode.normalVisible && !toolbarVisible;
      content = Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _handleReaderPointerDown,
        onPointerUp: _handleReaderPointerEnd,
        onPointerCancel: _handleReaderPointerEnd,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: MediaQuery.paddingOf(context).copyWith(
                  top: math.max(
                    MediaQuery.paddingOf(context).top,
                    _topSafeInset,
                  ),
                ),
              ),
              child: Directionality(
                textDirection: TextDirection.ltr,
                child: NotificationListener<ScrollNotification>(
                  onNotification: _handlePageScrollNotification,
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _mapper.pageCount,
                    allowImplicitScrolling: true,
                    physics: _activeSelectionHandlePointers > 0
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    onPageChanged: _onPageChanged,
                    itemBuilder: (context, index) {
                      final key = _mapper.pageKeyForViewIndex(index);
                      return ValueListenableBuilder<_QpcPageSlot?>(
                        valueListenable: _pageSlotNotifier(key.pageNumber),
                        builder: (context, slot, _) {
                          if (slot == null) {
                            return const Center(
                              child: CircularProgressIndicator(),
                            );
                          }
                          if (slot.page == null || slot.error != null) {
                            return const _QpcMessage(
                              'تعذر تجهيز صفحة المصحف البحثية.',
                            );
                          }
                          return _FullScreenMushafLayout(
                            page: slot.page!,
                            darkShaderProgram: _darkShaderProgram,
                            anchorAyahKey: _anchorAyahKey,
                            extentAyahKey: _extentAyahKey,
                            wordAnchorKey: _wordAnchorKey,
                            wordExtentKey: _wordExtentKey,
                            wordHighlightMode: _wordHighlightMode,
                            wordMeanings: _wordMeaningsEnabled
                                ? _visibleWordMeanings
                                : const {},
                            meaningSelection: _meaningSelection,
                            annotations: _annotations,
                            navigationFocusAyahKey: _navigationFocusAyahKey,
                            playbackHighlightListenable:
                                _playbackHighlightListenable,
                            ribbonReferences: key.pageNumber == _pageNumber
                                ? quranSecondaryRibbonReferences(
                                    _visibleRibbonReferences,
                                    activeReferenceId:
                                        _activeRibbonReference?.id,
                                  )
                                : const [],
                            onTapAyah: _handleAyahTap,
                            onTapWord: _handleWordTap,
                            onMeaningTapOutside: _dismissMeaningAfterOutsideTap,
                            onLongPressWord: _restartWordSelection,
                            onLongPressAyah: _startSelection,
                            startHandleEndpoint:
                                key.pageNumber == startBoundaryPage
                                ? startHandleEndpoint
                                : null,
                            endHandleEndpoint: key.pageNumber == endBoundaryPage
                                ? endHandleEndpoint
                                : null,
                            onMoveSelectionEndpoint: _moveSelectionEndpoint,
                            wordStartHandleEndpoint:
                                key.pageNumber == wordStartBoundaryPage
                                ? wordStartHandleEndpoint
                                : null,
                            wordEndHandleEndpoint:
                                key.pageNumber == wordEndBoundaryPage
                                ? wordEndHandleEndpoint
                                : null,
                            onMoveWordSelectionEndpoint:
                                _moveWordSelectionEndpoint,
                            onHandlePointerActiveChanged:
                                _setSelectionHandlePointerActive,
                          );
                        },
                      );
                    },
                  ),
                ),
              ),
            ),
            PositionedDirectional(
              top: _topSafeInset + (normalControlsVisible ? 72 : 8),
              start: 12,
              end: 12,
              child: IgnorePointer(
                key: const ValueKey('quran-live-controls-visibility'),
                ignoring: !normalControlsVisible,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: normalControlsVisible ? 1 : 0,
                  child: _QuranLiveReaderControls(
                    playbackActive: _readerPlaybackSnapshot != null,
                    autoFollowEnabled: _autoFollowEnabled,
                    followSuspended: _followSuspended,
                    translationVisible: _liveTranslationVisible,
                    onResumeFollow: _resumeFollowing,
                    onAutoFollowChanged: _setAutoFollow,
                    onToggleTranslation: _toggleLiveTranslation,
                  ),
                ),
              ),
            ),
            if (_liveTranslationVisible && normalControlsVisible)
              PositionedDirectional(
                start: 12,
                end: 12,
                bottom: toolbarVisible
                    ? 112
                    : normalControlsVisible && widget.audioAction != null
                    ? 96
                    : 16,
                child: _QuranLiveTranslationCard(
                  keyValue: _liveTranslationAyah,
                  entry: _liveTranslation,
                  loading: _liveTranslationLoading,
                  responsePhase:
                      _readerPlaybackSnapshot?.isUserResponse ?? false,
                  sourceTitle:
                      widget.translationController?.spec.title ?? 'الترجمة',
                  onClose: _toggleLiveTranslation,
                ),
              ),
            PositionedDirectional(
              start: 0,
              end: 0,
              bottom: 0,
              child: IgnorePointer(
                key: const ValueKey('quran-context-toolbar-visibility'),
                ignoring: !toolbarVisible,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOutCubic,
                  offset: toolbarVisible ? Offset.zero : const Offset(0, .18),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 160),
                    opacity: toolbarVisible ? 1 : 0,
                    child: AnimatedBuilder(
                      animation: Listenable.merge([widget.audioAction]),
                      builder: (context, _) => _MushafBottomToolbar(
                        mode: toolbarMode,
                        surahName:
                            _window[_pageNumber]?.page?.primarySurah.nameArabic,
                        pageNumber: _pageNumber,
                        juzNumber: _window[_pageNumber]?.page?.juzNumber,
                        saving: _savingAnnotation,
                        copying: _copyingAyahs,
                        loadingTafsir: _loadingTafsir,
                        loadingTranslation: _loadingTranslation,
                        audioAvailable: widget.audioAction != null,
                        canListen:
                            widget.repository != null &&
                            (ayahSelectionActive ||
                                _window[_pageNumber]?.page != null),
                        listening:
                            _requestingAudio ||
                            widget.audioAction?.loadingAyah != null,
                        canCancelListening:
                            widget.audioAction?.loadingAyah != null,
                        canSaveWordSelection:
                            _wordAnchorKey != null && _wordExtentKey != null,
                        onEnterWordHighlightMode: _enterWordHighlightMode,
                        onCopyAyahSelection: _copyAyahSelection,
                        onShareAyahSelection: _shareAyahSelection,
                        onShowTafsirSelection: _showTafsirSelection,
                        onShowTranslationSelection: _showTranslationSelection,
                        onListenToAyahSelection: _listenToAyahSelection,
                        onCancelListening: () =>
                            widget.audioAction?.cancelDownload(),
                        onSaveAyahSelection: _saveAyahSelection,
                        onCancelWordHighlightMode: _cancelWordHighlightMode,
                        onSaveWordSelection: _saveWordSelection,
                        pageBookmarked: _pageBookmarked,
                        onTogglePageBookmark: _togglePageBookmark,
                        onToggleAyahBookmarks: _toggleAyahBookmarks,
                        onClearAyahSelection: _clearAyahSelection,
                        onShowReaderSettings: _showReaderSettings,
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (widget.audioAction != null)
              PositionedDirectional(
                start: 0,
                end: 0,
                bottom: 0,
                child: IgnorePointer(
                  key: const ValueKey('quran-normal-bottom-visibility'),
                  ignoring: !normalControlsVisible,
                  child: AnimatedSlide(
                    duration: const Duration(milliseconds: 170),
                    curve: Curves.easeOutCubic,
                    offset: normalControlsVisible
                        ? Offset.zero
                        : const Offset(0, .18),
                    child: AnimatedOpacity(
                      duration: const Duration(milliseconds: 150),
                      opacity: normalControlsVisible ? 1 : 0,
                      child: AnimatedBuilder(
                        animation: widget.audioAction!,
                        builder: (context, _) {
                          final runtime = _audioRuntime;
                          final controller = runtime?.controller;
                          final metadata = controller?.metadata;
                          final playbackActive =
                              runtime?.hasActiveSharedMediaSession == true &&
                              metadata != null;
                          return QuranReaderPrimaryAudioBar(
                            reciterName:
                                runtime?.selectedReciter.nameArabic ??
                                'اختيار القارئ',
                            reciterEnabled: runtime != null,
                            loading:
                                _requestingAudio ||
                                widget.audioAction?.loadingAyah != null,
                            playing: runtime?.controller.isPlaying ?? false,
                            playbackActive: playbackActive,
                            currentTitle: metadata?.title,
                            currentSubtitle: playbackActive
                                ? '${metadata.album} · ${metadata.artist ?? runtime?.selectedReciter.nameArabic ?? ''}'
                                : null,
                            canPrevious:
                                controller?.capabilities.canSkipToPrevious ??
                                false,
                            canNext:
                                controller?.capabilities.canSkipToNext ?? false,
                            onMediaInfo: _openPrimaryAudioInfo,
                            onPlay: _togglePrimaryPlayback,
                            onStop: _stopPrimaryPlayback,
                            onPrevious: () =>
                                unawaited(controller!.skipToPrevious()),
                            onNext: () => unawaited(controller!.skipToNext()),
                          );
                        },
                      ),
                    ),
                  ),
                ),
              ),
            if (_window[_pageNumber]?.page case final ribbonPage?)
              IgnorePointer(
                key: const ValueKey('quran-ribbon-visibility'),
                ignoring: !normalControlsVisible,
                child: AnimatedOpacity(
                  duration: const Duration(milliseconds: 150),
                  opacity: normalControlsVisible ? 1 : 0,
                  child: LayoutBuilder(
                    builder: (overlayContext, constraints) {
                      final mediaPadding = MediaQuery.paddingOf(context);
                      final safeInsets = mediaPadding.copyWith(
                        top: math.max(mediaPadding.top, _topSafeInset),
                      );
                      final viewportRect = _MinimalMushafLayout.calculate(
                        Size(constraints.maxWidth, constraints.maxHeight),
                        safeInsets,
                      ).quranViewportRect;
                      final transform = QpcPageTransform.fit(
                        sourceRect: _QpcPageViewport.displaySourceRectFor(
                          ribbonPage,
                        ),
                        viewportRect: viewportRect,
                        nonUniform: true,
                      );
                      QuranRibbonDropTarget? resolveTarget(
                        Offset globalPosition,
                      ) {
                        final renderObject = overlayContext.findRenderObject();
                        if (renderObject is! RenderBox) return null;
                        return resolveQuranRibbonDropTarget(
                          geometry: ribbonPage.geometry,
                          transform: transform,
                          viewportRect: viewportRect,
                          localPosition: renderObject.globalToLocal(
                            globalPosition,
                          ),
                        );
                      }

                      return _QuranRibbonInteractionLayer(
                        geometry: ribbonPage.geometry,
                        transform: transform,
                        viewportRect: viewportRect,
                        color: _quranReaderChromeColor(context),
                        active: _activeRibbonReference != null,
                        controlsHidden:
                            _controlMode == _ReaderControlMode.immersiveHidden,
                        resolveTarget: resolveTarget,
                        onDrop: _commitRibbonDrop,
                        onActivate: () {
                          if (_controlMode ==
                              _ReaderControlMode.immersiveHidden) {
                            setState(
                              () => _controlMode =
                                  _ReaderControlMode.normalVisible,
                            );
                            return;
                          }
                          _showRibbonPlacementAlternatives(ribbonPage);
                        },
                        onPointerActiveChanged:
                            _setSelectionHandlePointerActive,
                      );
                    },
                  ),
                ),
              ),
            Positioned(
              top: _topSafeInset + 8,
              left: 12,
              bottom: widget.audioAction == null ? 12 : 88,
              child: IgnorePointer(
                key: const ValueKey('quran-tools-visibility'),
                ignoring: !normalControlsVisible,
                child: AnimatedSlide(
                  duration: const Duration(milliseconds: 170),
                  curve: Curves.easeOutCubic,
                  offset: normalControlsVisible
                      ? Offset.zero
                      : const Offset(0, -.16),
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 150),
                    opacity: normalControlsVisible ? 1 : 0,
                    child: _QuranFloatingToolsMenu(
                      buttonKey: _toolsButtonKey,
                      menuKey: _toolsMenuKey,
                      open: _toolsMenuOpen,
                      wordMeaningsEnabled: _wordMeaningsEnabled,
                      tafsirAvailable:
                          widget.repository != null &&
                          widget.tafsirProvider != null,
                      translationAvailable:
                          widget.repository != null &&
                          widget.translationController != null,
                      wordMeaningsAvailable: widget.repository != null,
                      searchAvailable: widget.onOpenSearch != null,
                      quickJumpAvailable: widget.onRequestQuickJump != null,
                      onTasmee: tasmeeDebugEnabled && widget.repository != null
                          ? () => _invokeToolsAction(
                              () => unawaited(
                                Navigator.of(context).push<void>(
                                  MaterialPageRoute(
                                    builder: (_) => TasmeeDebugScreen(
                                      repository: widget.repository!,
                                      start:
                                          _anchorAyahKey ??
                                          widget.initialAyahKey ??
                                          const AyahKey(1, 1),
                                      end: _extentAyahKey,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          : null,
                      onToggle: _toggleToolsMenu,
                      pageBookmarked: _pageBookmarked,
                      onOpenIndex: () => _invokeToolsAction(
                        widget.onOpenIndex ??
                            () => Navigator.of(context).maybePop(),
                      ),
                      onTogglePageBookmark: () =>
                          _invokeToolsAction(_togglePageBookmark),
                      onHighlight: () =>
                          _invokeToolsAction(_enterWordHighlightMode),
                      onTafsir: () => _invokeToolsAction(
                        () => unawaited(_showTafsirSelection()),
                      ),
                      onTranslation: () => _invokeToolsAction(
                        () => unawaited(_showTranslationSelection()),
                      ),
                      onWordMeanings: () => _invokeToolsAction(
                        () => _setWordMeaningsEnabled(!_wordMeaningsEnabled),
                      ),
                      onTajweed: () => _invokeToolsAction(
                        () => unawaited(_showTajweedGuide()),
                      ),
                      onSearch: () => _invokeToolsAction(widget.onOpenSearch!),
                      onQuickJump: () =>
                          _invokeToolsAction(() => unawaited(_openQuickJump())),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      );
    }
    return ValueListenableBuilder<WordKey?>(
      valueListenable: _meaningSelection,
      child: AnnotatedRegion<SystemUiOverlayStyle>(
        value: overlay,
        child: ColoredBox(color: colors.background, child: content),
      ),
      builder: (context, selectedMeaningWord, child) => PopScope(
        canPop: selectedMeaningWord == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) _meaningSelection.dismiss();
        },
        child: child!,
      ),
    );
  }

  void _dismissMeaningAfterOutsideTap(WordKey selectedWord) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _meaningSelection.value != selectedWord) return;
      _meaningSelection.dismiss();
    });
  }
}

final class _QuranLiveReaderControls extends StatelessWidget {
  const _QuranLiveReaderControls({
    required this.playbackActive,
    required this.autoFollowEnabled,
    required this.followSuspended,
    required this.translationVisible,
    required this.onResumeFollow,
    required this.onAutoFollowChanged,
    required this.onToggleTranslation,
  });

  final bool playbackActive;
  final bool autoFollowEnabled;
  final bool followSuspended;
  final bool translationVisible;
  final VoidCallback onResumeFollow;
  final ValueChanged<bool> onAutoFollowChanged;
  final VoidCallback onToggleTranslation;

  @override
  Widget build(BuildContext context) {
    if (!playbackActive && !translationVisible) return const SizedBox.shrink();
    final colors = context.appColors;
    return Align(
      alignment: AlignmentDirectional.centerEnd,
      child: Material(
        color: colors.background.withValues(alpha: .94),
        elevation: 2,
        borderRadius: BorderRadius.circular(18),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (playbackActive && followSuspended && autoFollowEnabled)
              TextButton.icon(
                key: const ValueKey('quran-resume-follow'),
                onPressed: onResumeFollow,
                icon: const Icon(Icons.my_location_rounded, size: 20),
                label: const Text('متابعة التلاوة'),
              ),
            IconButton(
              key: const ValueKey('quran-auto-follow-toggle'),
              tooltip: autoFollowEnabled
                  ? 'إيقاف متابعة التلاوة تلقائيًا'
                  : 'متابعة التلاوة تلقائيًا',
              onPressed: () => onAutoFollowChanged(!autoFollowEnabled),
              icon: Icon(
                autoFollowEnabled
                    ? Icons.sync_lock_rounded
                    : Icons.sync_disabled_rounded,
              ),
              color: autoFollowEnabled ? colors.primary : colors.textSecondary,
            ),
            IconButton(
              key: const ValueKey('quran-live-translation-toggle'),
              tooltip: translationVisible
                  ? 'إخفاء الترجمة المباشرة'
                  : 'إظهار الترجمة المباشرة',
              onPressed: onToggleTranslation,
              icon: Icon(
                translationVisible
                    ? Icons.translate_rounded
                    : Icons.translate_outlined,
              ),
              color: translationVisible ? colors.primary : colors.textSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

final class _QuranLiveTranslationCard extends StatelessWidget {
  const _QuranLiveTranslationCard({
    required this.keyValue,
    required this.entry,
    required this.loading,
    required this.responsePhase,
    required this.sourceTitle,
    required this.onClose,
  });

  final AyahKey? keyValue;
  final QuranTranslationEntry? entry;
  final bool loading;
  final bool responsePhase;
  final String sourceTitle;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final key = keyValue;
    return Material(
      key: const ValueKey('quran-live-translation-card'),
      color: colors.background.withValues(alpha: .96),
      elevation: 5,
      borderRadius: BorderRadius.circular(20),
      child: Padding(
        padding: const EdgeInsetsDirectional.fromSTEB(16, 10, 8, 12),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    key == null
                        ? 'الترجمة المباشرة'
                        : '${key.surahNumber}:${key.ayahNumber}'
                              '${responsePhase ? '  •  دورك في الترديد' : ''}',
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontWeight: FontWeight.w700,
                      color: colors.primary,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'إخفاء الترجمة',
                  onPressed: onClose,
                  icon: const Icon(Icons.close_rounded),
                  visualDensity: VisualDensity.compact,
                ),
              ],
            ),
            if (loading)
              const LinearProgressIndicator(minHeight: 2)
            else
              Text(
                entry?.translation ??
                    (key == null
                        ? 'ابدأ تشغيل تلاوة لعرض ترجمتها هنا.'
                        : 'الترجمة المحلية غير متاحة لهذه الآية.'),
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                textDirection: entry == null
                    ? TextDirection.rtl
                    : TextDirection.ltr,
                style: TextStyle(
                  fontFamily: entry == null
                      ? AppFonts.thmanyahSans
                      : AppFonts.secondary,
                  height: 1.45,
                  color: colors.textPrimary,
                ),
              ),
            const SizedBox(height: 4),
            Text(
              sourceTitle,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              textDirection: TextDirection.ltr,
              style: TextStyle(
                fontFamily: AppFonts.secondary,
                fontSize: 11,
                color: colors.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<List<QuranAyah>> _loadCompleteAyahRange(
  QuranRepository repository,
  AyahKey start,
  AyahKey end,
) async {
  final indexes = await Future.wait<int?>([
    repository.resolveGlobalAyahIndex(start),
    repository.resolveGlobalAyahIndex(end),
  ]);
  final startIndex = indexes[0];
  final endIndex = indexes[1];
  if (startIndex == null || endIndex == null || startIndex > endIndex) {
    throw StateError('Selected Ayah boundaries are unavailable');
  }
  final ayahs = await repository.getAyahRange(start, end);
  if (ayahs.length != endIndex - startIndex + 1 ||
      ayahs.isEmpty ||
      ayahs.first.key != start ||
      ayahs.last.key != end) {
    throw StateError('Selected Ayah range is incomplete');
  }
  for (var index = 0; index < ayahs.length; index++) {
    final ayah = ayahs[index];
    if (ayah.globalIndex != startIndex + index || ayah.textUthmani.isEmpty) {
      throw StateError('Selected Ayah range is incomplete or unordered');
    }
    if (index > 0 && ayahs[index - 1].key.compareTo(ayah.key) >= 0) {
      throw StateError('Selected Ayah range is not in Quran order');
    }
  }
  return ayahs;
}

@visibleForTesting
String formatQuranAyahsForCopy(
  List<QuranAyah> ayahs,
  List<String> copyTexts,
  Map<int, QuranSurah> surahs,
) {
  if (ayahs.length != copyTexts.length) {
    throw ArgumentError('Ayah identities and copy text must have equal length');
  }
  final blocks = <String>[];
  var offset = 0;
  while (offset < ayahs.length) {
    final groupStart = offset;
    final surahNumber = ayahs[offset].key.surahNumber;
    while (offset < ayahs.length &&
        ayahs[offset].key.surahNumber == surahNumber) {
      offset++;
    }
    final group = ayahs.sublist(groupStart, offset);
    final surah = surahs[surahNumber];
    if (surah == null) throw StateError('Missing Surah metadata');
    final first = ArabicNumerals.integer(
      group.first.key.ayahNumber,
      groupThousands: false,
    );
    final last = ArabicNumerals.integer(
      group.last.key.ayahNumber,
      groupThousands: false,
    );
    final reference = first == last ? first : '$first إلى $last';
    final passage = <String>[
      for (var index = groupStart; index < offset; index++)
        '${copyTexts[index]} '
            '(${ArabicNumerals.integer(ayahs[index].key.ayahNumber, groupThousands: false)})',
    ].join(' ');
    blocks.add(
      '﴿$passage﴾\n'
      '[سورة ${surah.nameArabic}: $reference]',
    );
  }
  return blocks.join('\n\n');
}

final class _QpcPageSlot {
  const _QpcPageSlot({this.page, this.error, this.stackTrace});
  final QpcPreparedPage? page;
  final Object? error;
  final StackTrace? stackTrace;
}

final class _FullScreenMushafLayout extends StatelessWidget {
  const _FullScreenMushafLayout({
    required this.page,
    required this.darkShaderProgram,
    required this.anchorAyahKey,
    required this.extentAyahKey,
    required this.wordAnchorKey,
    required this.wordExtentKey,
    required this.wordHighlightMode,
    required this.wordMeanings,
    required this.meaningSelection,
    required this.annotations,
    required this.navigationFocusAyahKey,
    required this.playbackHighlightListenable,
    required this.ribbonReferences,
    required this.onTapAyah,
    required this.onTapWord,
    required this.onMeaningTapOutside,
    required this.onLongPressWord,
    required this.onLongPressAyah,
    required this.startHandleEndpoint,
    required this.endHandleEndpoint,
    required this.onMoveSelectionEndpoint,
    required this.wordStartHandleEndpoint,
    required this.wordEndHandleEndpoint,
    required this.onMoveWordSelectionEndpoint,
    required this.onHandlePointerActiveChanged,
  });

  final QpcPreparedPage page;
  final ui.FragmentProgram? darkShaderProgram;
  final AyahKey? anchorAyahKey;
  final AyahKey? extentAyahKey;
  final WordKey? wordAnchorKey;
  final WordKey? wordExtentKey;
  final bool wordHighlightMode;
  final Map<WordKey, _ResolvedWordMeaning> wordMeanings;
  final QuranMeaningSelectionController meaningSelection;
  final List<QuranAnnotation> annotations;
  final AyahKey? navigationFocusAyahKey;
  final ValueListenable<QuranLiveHighlight?>? playbackHighlightListenable;
  final List<QuranRibbonReference> ribbonReferences;
  final ValueChanged<AyahKey?> onTapAyah;
  final ValueChanged<WordKey?> onTapWord;
  final ValueChanged<WordKey> onMeaningTapOutside;
  final ValueChanged<WordKey> onLongPressWord;
  final ValueChanged<AyahKey> onLongPressAyah;
  final _SelectionEndpoint? startHandleEndpoint;
  final _SelectionEndpoint? endHandleEndpoint;
  final void Function(_SelectionEndpoint endpoint, AyahKey ayah)
  onMoveSelectionEndpoint;
  final _SelectionEndpoint? wordStartHandleEndpoint;
  final _SelectionEndpoint? wordEndHandleEndpoint;
  final void Function(_SelectionEndpoint endpoint, WordKey word)
  onMoveWordSelectionEndpoint;
  final ValueChanged<bool> onHandlePointerActiveChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final requestedDark = Theme.of(context).brightness == Brightness.dark;
    final dark = requestedDark && darkShaderProgram != null;
    final paperColor = dark
        ? colors.surface
        : requestedDark
        ? AppPalette.rafiqiLightCardSurface
        : colors.surface;
    final inkColor = requestedDark && !dark
        ? AppPalette.rafiqiLightPrimary
        : colors.textPrimary;
    final highlightColor = requestedDark && !dark
        ? AppPalette.rafiqiLightPrimary
        : colors.primary;
    return LayoutBuilder(
      builder: (context, box) {
        final size = Size(box.maxWidth, box.maxHeight);
        final safeInsets = MediaQuery.paddingOf(context);
        final mushafLayout = _MinimalMushafLayout.calculate(size, safeInsets);
        final qpcTransform = QpcPageTransform.fit(
          sourceRect: _QpcPageViewport.displaySourceRectFor(page),
          viewportRect: mushafLayout.quranViewportRect,
          nonUniform: true,
        );
        AyahKey? ayahAtPosition(Offset position) =>
            page.geometry.ayahAt(qpcTransform.toCanonical(position));
        WordKey? wordAtPosition(Offset position) {
          final point = qpcTransform.toCanonical(position);
          for (final word in page.geometry.wordRegions) {
            if (word.bounds.rect.contains(point)) return word.key;
          }
          return null;
        }

        return Semantics(
          label:
              'صفحة ${ArabicNumerals.integer(page.geometry.pageNumber, groupThousands: false)}، '
              'سورة ${page.primarySurah.nameArabic}',
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapUp: (details) {
              final word = wordAtPosition(details.localPosition);
              if (word != null ||
                  wordHighlightMode ||
                  meaningSelection.value != null) {
                onTapWord(word);
              } else {
                onTapAyah(ayahAtPosition(details.localPosition));
              }
            },
            onLongPressStart: (details) {
              if (wordHighlightMode) {
                final word = wordAtPosition(details.localPosition);
                if (word != null) onLongPressWord(word);
                return;
              }
              final ayah = ayahAtPosition(details.localPosition);
              if (ayah != null) onLongPressAyah(ayah);
            },
            child: Stack(
              fit: StackFit.expand,
              children: [
                ColoredBox(color: paperColor),
                ExcludeSemantics(
                  child: RepaintBoundary(
                    child: _QpcPageViewport(
                      image: page.image,
                      imageRect: page.geometry.imageRect,
                      transform: qpcTransform,
                      darkShaderProgram: dark ? darkShaderProgram : null,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: _SavedAnnotationPainter(
                      annotations: annotations,
                      geometry: page.geometry,
                      transform: qpcTransform,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('quran-word-meaning-underlines'),
                    painter: _WordMeaningUnderlinePainter(
                      meanings: wordMeanings,
                      regions: page.geometry.wordRegions,
                      transform: qpcTransform,
                      color: Theme.of(context).brightness == Brightness.dark
                          ? const Color(0xFFD1B878)
                          : const Color(0xFFB39A62),
                    ),
                  ),
                ),
                _LivePlaybackHighlightOverlay(
                  listenable: playbackHighlightListenable,
                  geometry: page.geometry,
                  transform: qpcTransform,
                ),
                IgnorePointer(
                  child: CustomPaint(
                    key: const ValueKey('quran-navigation-focus'),
                    painter: AyahHighlightPainter(
                      ayahRegions: page.geometry.ayahRegions,
                      anchorAyahKey: navigationFocusAyahKey,
                      extentAyahKey: navigationFocusAyahKey,
                      color: colors.accent.withValues(alpha: .8),
                      transform: qpcTransform,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: AyahHighlightPainter(
                      ayahRegions: page.geometry.ayahRegions,
                      anchorAyahKey: anchorAyahKey,
                      extentAyahKey: extentAyahKey,
                      color: highlightColor,
                      transform: qpcTransform,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: CustomPaint(
                    painter: _WordSelectionPainter(
                      wordRegions: page.geometry.wordRegions,
                      anchorWordKey: wordAnchorKey,
                      extentWordKey: wordExtentKey,
                      color: highlightColor,
                      transform: qpcTransform,
                    ),
                  ),
                ),
                IgnorePointer(
                  child: _MushafSemanticOverlay(
                    words: page.geometry.wordRegions,
                    markers: page.geometry.ayahMarkerRegions,
                    transform: qpcTransform,
                    onTapAyah: onTapAyah,
                    onTapWord: onTapWord,
                    onLongPressWord: onLongPressWord,
                    onLongPressAyah: onLongPressAyah,
                    wordHighlightMode: wordHighlightMode,
                  ),
                ),
                _SelectionHandlesOverlay(
                  geometry: page.geometry,
                  anchorAyahKey: anchorAyahKey,
                  extentAyahKey: extentAyahKey,
                  startHandleEndpoint: startHandleEndpoint,
                  endHandleEndpoint: endHandleEndpoint,
                  color: highlightColor,
                  transform: qpcTransform,
                  onMoveSelectionEndpoint: onMoveSelectionEndpoint,
                  onHandlePointerActiveChanged: onHandlePointerActiveChanged,
                ),
                _WordSelectionHandlesOverlay(
                  geometry: page.geometry,
                  anchorWordKey: wordAnchorKey,
                  extentWordKey: wordExtentKey,
                  startHandleEndpoint: wordStartHandleEndpoint,
                  endHandleEndpoint: wordEndHandleEndpoint,
                  color: highlightColor,
                  transform: qpcTransform,
                  onMoveSelectionEndpoint: onMoveWordSelectionEndpoint,
                  onHandlePointerActiveChanged: onHandlePointerActiveChanged,
                ),
                _SavedRibbonIndicators(
                  references: ribbonReferences,
                  geometry: page.geometry,
                  transform: qpcTransform,
                ),
                ValueListenableBuilder<WordKey?>(
                  valueListenable: meaningSelection,
                  builder: (context, selectedMeaningWord, _) {
                    final selectedMeaning = selectedMeaningWord == null
                        ? null
                        : wordMeanings[selectedMeaningWord];
                    if (selectedMeaning == null ||
                        selectedMeaningWord == null) {
                      return const SizedBox.shrink();
                    }
                    return QuranAnchoredMeaningPopup(
                      anchorRect: _meaningAnchorRect(
                        page.geometry,
                        selectedMeaningWord,
                        selectedMeaning.match,
                        qpcTransform,
                      ),
                      match: selectedMeaning.match,
                      onTapOutside: () =>
                          onMeaningTapOutside(selectedMeaningWord),
                    );
                  },
                ),
                _MinimalMushafFooter(
                  surahName: page.primarySurah.nameArabic,
                  pageNumber: page.geometry.pageNumber,
                  juzNumber: page.juzNumber,
                  backgroundColor: paperColor,
                  textColor: inkColor,
                  safeInsets: safeInsets,
                  playbackHighlightListenable: playbackHighlightListenable,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

@immutable
final class _MinimalMushafLayout {
  const _MinimalMushafLayout({required this.quranViewportRect});

  factory _MinimalMushafLayout.calculate(Size size, EdgeInsets safeInsets) {
    return _MinimalMushafLayout(
      quranViewportRect: Rect.fromLTRB(
        safeInsets.left,
        safeInsets.top,
        size.width - safeInsets.right,
        size.height - safeInsets.bottom,
      ),
    );
  }

  final Rect quranViewportRect;
}

final class _MinimalMushafFooter extends StatelessWidget {
  const _MinimalMushafFooter({
    required this.surahName,
    required this.pageNumber,
    required this.juzNumber,
    required this.backgroundColor,
    required this.textColor,
    required this.safeInsets,
    required this.playbackHighlightListenable,
  });

  static const height = 22.0;

  final String surahName;
  final int pageNumber;
  final int juzNumber;
  final Color backgroundColor;
  final Color textColor;
  final EdgeInsets safeInsets;
  final ValueListenable<QuranLiveHighlight?>? playbackHighlightListenable;

  @override
  Widget build(BuildContext context) => Positioned(
    left: 0,
    right: 0,
    bottom: safeInsets.bottom,
    height: height,
    child: IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: backgroundColor.withValues(alpha: .92),
          border: Border(
            top: BorderSide(
              color: AppPalette.rafiqiLightPrimary.withValues(alpha: .55),
              width: .75,
            ),
          ),
        ),
        child: DefaultTextStyle(
          style: TextStyle(
            color: textColor.withValues(alpha: .82),
            fontFamily: AppFonts.thmanyahSans,
            fontSize: 11.5,
            fontWeight: FontWeight.w500,
            height: 1,
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Padding(
                padding: EdgeInsets.only(
                  left: safeInsets.left + 8,
                  right: safeInsets.right + 8,
                ),
                child: Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    Expanded(
                      child: Text(
                        'الجزء ${ArabicNumerals.integer(juzNumber, groupThousands: false)}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.left,
                        textScaler: TextScaler.noScaling,
                      ),
                    ),
                    const SizedBox(width: 56),
                    Expanded(
                      child: Text(
                        'سورة $surahName',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.right,
                        textScaler: TextScaler.noScaling,
                      ),
                    ),
                  ],
                ),
              ),
              Center(child: _buildCenter()),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _buildCenter() {
    final listenable = playbackHighlightListenable;
    if (listenable == null) return _pageNumber();
    return ValueListenableBuilder<QuranLiveHighlight?>(
      valueListenable: listenable,
      builder: (context, highlight, _) {
        if (highlight == null || !highlight.isUserResponse) {
          return _pageNumber();
        }
        final label = highlight.paused
            ? 'دورك الآن — متوقف مؤقتًا'
            : 'دورك الآن — ردّد الآية';
        return Semantics(
          liveRegion: true,
          label: label,
          child: DecoratedBox(
            key: const ValueKey('quran-user-response-status'),
            decoration: BoxDecoration(
              color: const Color(0xFFD8A93A).withValues(alpha: .18),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: const Color(0xFF9B6B12).withValues(alpha: .55),
              ),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              child: Text(
                label,
                style: const TextStyle(fontWeight: FontWeight.w700),
                textScaler: TextScaler.noScaling,
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _pageNumber() => Text(
    ArabicNumerals.integer(pageNumber, groupThousands: false),
    textScaler: TextScaler.noScaling,
  );
}

@immutable
final class QpcPageTransform {
  const QpcPageTransform({
    required this.sourceRect,
    required this.destinationRect,
    required this.scaleX,
    required this.scaleY,
  });

  factory QpcPageTransform.fit({
    required Rect sourceRect,
    required Rect viewportRect,
    required bool nonUniform,
  }) {
    if (nonUniform) {
      return QpcPageTransform(
        sourceRect: sourceRect,
        destinationRect: viewportRect,
        scaleX: viewportRect.width / sourceRect.width,
        scaleY: viewportRect.height / sourceRect.height,
      );
    }
    final scale = math.min(
      viewportRect.width / sourceRect.width,
      viewportRect.height / sourceRect.height,
    );
    final size = Size(sourceRect.width * scale, sourceRect.height * scale);
    final destination = Rect.fromCenter(
      center: viewportRect.center,
      width: size.width,
      height: size.height,
    );
    return QpcPageTransform(
      sourceRect: sourceRect,
      destinationRect: destination,
      scaleX: scale,
      scaleY: scale,
    );
  }

  final Rect sourceRect;
  final Rect destinationRect;
  final double scaleX;
  final double scaleY;
  Offset toScreen(Offset point) => Offset(
    destinationRect.left + (point.dx - sourceRect.left) * scaleX,
    destinationRect.top + (point.dy - sourceRect.top) * scaleY,
  );

  Offset toCanonical(Offset point) => Offset(
    sourceRect.left + (point.dx - destinationRect.left) / scaleX,
    sourceRect.top + (point.dy - destinationRect.top) / scaleY,
  );

  Rect rectToScreen(Rect rect) =>
      Rect.fromPoints(toScreen(rect.topLeft), toScreen(rect.bottomRight));
}

enum QuranRibbonDropKind { ayah, page }

@immutable
final class QuranRibbonDropTarget {
  const QuranRibbonDropTarget.page(this.pageNumber)
    : kind = QuranRibbonDropKind.page,
      ayahKey = null;

  const QuranRibbonDropTarget.ayah(this.pageNumber, this.ayahKey)
    : kind = QuranRibbonDropKind.ayah;

  final QuranRibbonDropKind kind;
  final int pageNumber;
  final AyahKey? ayahKey;
}

QuranRibbonDropTarget? resolveQuranRibbonDropTarget({
  required QpcPageGeometry geometry,
  required QpcPageTransform transform,
  required Rect viewportRect,
  required Offset localPosition,
  double marginWidth = 32,
}) {
  if (!viewportRect.contains(localPosition)) return null;
  final inVerticalTarget =
      localPosition.dy >= viewportRect.top + 48 &&
      localPosition.dy <= viewportRect.bottom - 28;
  final inMargin =
      localPosition.dx <= viewportRect.left + marginWidth ||
      localPosition.dx >= viewportRect.right - marginWidth;
  if (inVerticalTarget && inMargin) {
    return QuranRibbonDropTarget.page(geometry.pageNumber);
  }
  final ayah = geometry.ayahAt(transform.toCanonical(localPosition));
  return ayah == null
      ? null
      : QuranRibbonDropTarget.ayah(geometry.pageNumber, ayah);
}

final class _RibbonReferenceDraft {
  const _RibbonReferenceDraft(this.name, this.colorId);
  final String name;
  final String colorId;
}

final class _RibbonCreationSheet extends StatefulWidget {
  const _RibbonCreationSheet();

  @override
  State<_RibbonCreationSheet> createState() => _RibbonCreationSheetState();
}

class _RibbonCreationSheetState extends State<_RibbonCreationSheet> {
  final TextEditingController _controller = TextEditingController(
    text: 'موضع القراءة',
  );
  String _colorId = quranRibbonColors.first.id;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'إنشاء مرجع جديد',
              style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('quran-ribbon-name-field'),
              controller: _controller,
              autofocus: true,
              maxLength: 80,
              decoration: const InputDecoration(labelText: 'اسم المرجع'),
            ),
            const SizedBox(height: 8),
            const Text('لون المرجع'),
            const SizedBox(height: 8),
            Wrap(
              spacing: 10,
              runSpacing: 8,
              children: [
                for (final choice in quranRibbonColors)
                  ChoiceChip(
                    key: ValueKey('quran-ribbon-color-${choice.id}'),
                    selected: _colorId == choice.id,
                    avatar: CircleAvatar(backgroundColor: choice.color),
                    label: Text(choice.label),
                    onSelected: (_) => setState(() => _colorId = choice.id),
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                TextButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text('إلغاء'),
                ),
                const SizedBox(width: 8),
                FilledButton(
                  key: const ValueKey('quran-ribbon-save'),
                  onPressed: () {
                    final name = _controller.text.trim();
                    if (name.isEmpty) return;
                    Navigator.pop(
                      context,
                      _RibbonReferenceDraft(name, _colorId),
                    );
                  },
                  child: const Text('حفظ'),
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );
}

@visibleForTesting
@immutable
final class QuranRibbonVisualLayout {
  const QuranRibbonVisualLayout({
    required this.pageRect,
    required this.handleRect,
    required this.visibleRibbonRect,
    required this.firstAyahTop,
  });

  final Rect pageRect;
  final Rect handleRect;
  final Rect visibleRibbonRect;
  final double firstAyahTop;
}

@visibleForTesting
List<QuranRibbonReference> quranSecondaryRibbonReferences(
  List<QuranRibbonReference> references, {
  required String? activeReferenceId,
}) => activeReferenceId == null
    ? List<QuranRibbonReference>.unmodifiable(references)
    : List<QuranRibbonReference>.unmodifiable(
        references.where((reference) => reference.id != activeReferenceId),
      );

@visibleForTesting
const quranRibbonIdleOpacity = .30;

@visibleForTesting
const quranRibbonActiveOpacity = .36;

@visibleForTesting
const quranRibbonHiddenControlsOpacity = .34;

@visibleForTesting
const quranRibbonDraggingOpacity = .28;

@visibleForTesting
QuranRibbonVisualLayout resolveQuranRibbonVisualLayout({
  required QpcPageGeometry geometry,
  required QpcPageTransform transform,
  required Rect viewportRect,
  bool controlsHidden = false,
}) {
  final pageRect = transform.destinationRect.intersect(viewportRect);
  var firstAyahTop = pageRect.top + 56;
  final lineTops = <double>[
    for (final region in geometry.ayahRegions)
      for (final line in region.lineBounds)
        transform.rectToScreen(line.rect).top,
  ];
  if (lineTops.isNotEmpty) firstAyahTop = lineTops.reduce(math.min);
  final expandedHeight = (pageRect.height * .072).clamp(48.0, 56.0);
  final visibleHeight = controlsHidden
      ? expandedHeight
      : (expandedHeight - 6).clamp(42.0, 50.0);
  final visibleWidth = (pageRect.width * .055).clamp(18.0, 22.0);
  final visibleRect = Rect.fromLTWH(
    pageRect.right - visibleWidth - 4,
    pageRect.top,
    visibleWidth,
    visibleHeight,
  );
  final handleRect = Rect.fromLTWH(
    pageRect.right - 48,
    pageRect.top,
    48,
    math.max(visibleHeight, 56),
  );
  return QuranRibbonVisualLayout(
    pageRect: pageRect,
    handleRect: handleRect,
    visibleRibbonRect: visibleRect,
    firstAyahTop: firstAyahTop,
  );
}

@immutable
final class _RibbonDragVisual {
  const _RibbonDragVisual({required this.globalPosition, this.target});

  final Offset globalPosition;
  final QuranRibbonDropTarget? target;
}

final class _QuranRibbonInteractionLayer extends StatefulWidget {
  const _QuranRibbonInteractionLayer({
    required this.geometry,
    required this.transform,
    required this.viewportRect,
    required this.color,
    required this.active,
    required this.controlsHidden,
    required this.resolveTarget,
    required this.onDrop,
    required this.onActivate,
    required this.onPointerActiveChanged,
  });

  final QpcPageGeometry geometry;
  final QpcPageTransform transform;
  final Rect viewportRect;
  final Color color;
  final bool active;
  final bool controlsHidden;
  final QuranRibbonDropTarget? Function(Offset globalPosition) resolveTarget;
  final ValueChanged<QuranRibbonDropTarget> onDrop;
  final VoidCallback onActivate;
  final ValueChanged<bool> onPointerActiveChanged;

  @override
  State<_QuranRibbonInteractionLayer> createState() =>
      _QuranRibbonInteractionLayerState();
}

final class _QuranRibbonInteractionLayerState
    extends State<_QuranRibbonInteractionLayer> {
  Offset? _dragPosition;
  QuranRibbonDropTarget? _target;

  void _updateDragVisual(_RibbonDragVisual? visual) {
    if (visual == null) {
      if (_dragPosition != null || _target != null) {
        setState(() {
          _dragPosition = null;
          _target = null;
        });
      }
      return;
    }
    final renderObject = context.findRenderObject();
    if (renderObject is! RenderBox) return;
    setState(() {
      _dragPosition = renderObject.globalToLocal(visual.globalPosition);
      _target = visual.target;
    });
  }

  @override
  Widget build(BuildContext context) {
    final layout = resolveQuranRibbonVisualLayout(
      geometry: widget.geometry,
      transform: widget.transform,
      viewportRect: widget.viewportRect,
      controlsHidden: widget.controlsHidden,
    );
    final dragPosition = _dragPosition;
    final target = _target;
    final labelWidth = math.min(112.0, layout.pageRect.width - 16);
    return Stack(
      clipBehavior: Clip.hardEdge,
      children: [
        if (dragPosition != null)
          Positioned.fill(
            child: IgnorePointer(
              child: CustomPaint(
                key: const ValueKey('quran-ribbon-drag-preview'),
                painter: QuranRibbonDragPreviewPainter(
                  geometry: widget.geometry,
                  transform: widget.transform,
                  pageRect: layout.pageRect,
                  anchor: layout.visibleRibbonRect.topCenter,
                  endpoint: dragPosition,
                  target: target,
                  color: widget.color,
                ),
              ),
            ),
          ),
        if (dragPosition != null && target != null)
          Positioned(
            left: (dragPosition.dx - labelWidth / 2).clamp(
              layout.pageRect.left + 8,
              layout.pageRect.right - labelWidth - 8,
            ),
            top: (dragPosition.dy - 44).clamp(
              layout.pageRect.top + 8,
              layout.pageRect.bottom - 40,
            ),
            width: labelWidth,
            child: IgnorePointer(
              child: Material(
                color: Theme.of(
                  context,
                ).colorScheme.surface.withValues(alpha: .92),
                elevation: 1,
                borderRadius: BorderRadius.circular(10),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 3,
                  ),
                  child: Text(
                    target.kind == QuranRibbonDropKind.page
                        ? 'مرجع الصفحة ${ArabicNumerals.integer(target.pageNumber)}'
                        : 'مرجع الآية ${ArabicNumerals.integer(target.ayahKey!.ayahNumber)}',
                    textAlign: TextAlign.center,
                    textScaler: TextScaler.noScaling,
                    style: Theme.of(context).textTheme.labelSmall,
                  ),
                ),
              ),
            ),
          ),
        Positioned.fromRect(
          key: const ValueKey('quran-ribbon-handle-position'),
          rect: layout.handleRect,
          child: _InteractiveRibbonHandle(
            color: widget.color,
            active: widget.active,
            revealsControls: widget.controlsHidden,
            visibleRibbonRect: layout.visibleRibbonRect.shift(
              -layout.handleRect.topLeft,
            ),
            resolveTarget: widget.resolveTarget,
            onDrop: widget.onDrop,
            onActivate: widget.onActivate,
            onPointerActiveChanged: widget.onPointerActiveChanged,
            onDragVisualChanged: _updateDragVisual,
          ),
        ),
      ],
    );
  }
}

@visibleForTesting
final class QuranRibbonDragPreviewPainter extends CustomPainter {
  const QuranRibbonDragPreviewPainter({
    required this.geometry,
    required this.transform,
    required this.pageRect,
    required this.anchor,
    required this.endpoint,
    required this.target,
    required this.color,
  });

  final QpcPageGeometry geometry;
  final QpcPageTransform transform;
  final Rect pageRect;
  final Offset anchor;
  final Offset endpoint;
  final QuranRibbonDropTarget? target;
  final Color color;

  List<Rect> get ayahPreviewRects {
    final key = target?.ayahKey;
    if (key == null) return const [];
    return <Rect>[
      for (final region in geometry.ayahRegions)
        if (region.key == key)
          for (final line in region.lineBounds)
            transform.rectToScreen(line.rect).inflate(3),
    ];
  }

  Path get ribbonPath {
    final safeEndpoint = Offset(
      endpoint.dx.clamp(pageRect.left, pageRect.right),
      endpoint.dy.clamp(pageRect.top + 8, pageRect.bottom),
    );
    final delta = safeEndpoint - anchor;
    final distance = math.max(delta.distance, 1.0);
    final direction = delta / distance;
    final normal = Offset(-direction.dy, direction.dx);
    const startHalfWidth = 6.0;
    const endHalfWidth = 8.0;
    final notch = safeEndpoint - direction * 7;
    return Path()
      ..moveTo(
        anchor.dx + normal.dx * startHalfWidth,
        anchor.dy + normal.dy * startHalfWidth,
      )
      ..lineTo(
        safeEndpoint.dx + normal.dx * endHalfWidth,
        safeEndpoint.dy + normal.dy * endHalfWidth,
      )
      ..lineTo(notch.dx, notch.dy)
      ..lineTo(
        safeEndpoint.dx - normal.dx * endHalfWidth,
        safeEndpoint.dy - normal.dy * endHalfWidth,
      )
      ..lineTo(
        anchor.dx - normal.dx * startHalfWidth,
        anchor.dy - normal.dy * startHalfWidth,
      )
      ..close();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final target = this.target;
    if (target?.kind == QuranRibbonDropKind.ayah) {
      final fill = Paint()..color = color.withValues(alpha: .12);
      final outline = Paint()
        ..color = color.withValues(alpha: .42)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1;
      for (final rect in ayahPreviewRects) {
        final shape = RRect.fromRectAndRadius(rect, const Radius.circular(7));
        canvas.drawRRect(shape, fill);
        canvas.drawRRect(shape, outline);
      }
    } else if (target?.kind == QuranRibbonDropKind.page) {
      final outline = Paint()
        ..color = color.withValues(alpha: .55)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5;
      canvas.drawRRect(
        RRect.fromRectAndRadius(pageRect.deflate(4), const Radius.circular(8)),
        outline,
      );
    }

    canvas.drawPath(ribbonPath, Paint()..color = color.withValues(alpha: .46));
    canvas.drawPath(
      ribbonPath,
      Paint()
        ..color = Colors.white.withValues(alpha: .25)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .7,
    );
  }

  @override
  bool shouldRepaint(QuranRibbonDragPreviewPainter oldDelegate) =>
      oldDelegate.geometry != geometry ||
      oldDelegate.transform != transform ||
      oldDelegate.pageRect != pageRect ||
      oldDelegate.anchor != anchor ||
      oldDelegate.endpoint != endpoint ||
      oldDelegate.target?.kind != target?.kind ||
      oldDelegate.target?.pageNumber != target?.pageNumber ||
      oldDelegate.target?.ayahKey != target?.ayahKey ||
      oldDelegate.color != color;
}

final class _FabricRibbonPainter extends CustomPainter {
  const _FabricRibbonPainter({
    required this.color,
    required this.ribbonRect,
    required this.active,
    required this.dragging,
    required this.revealsControls,
  });

  final Color color;
  final Rect ribbonRect;
  final bool active;
  final bool dragging;
  final bool revealsControls;

  @override
  void paint(Canvas canvas, Size size) {
    final rect = ribbonRect;
    final notchDepth = math.min(7.0, rect.height * .24);
    final path = Path()
      ..moveTo(rect.left, rect.top)
      ..lineTo(rect.right, rect.top)
      ..lineTo(rect.right, rect.bottom)
      ..lineTo(rect.center.dx, rect.bottom - notchDepth)
      ..lineTo(rect.left, rect.bottom)
      ..close();
    final opacity = color.a;
    final fill = Paint()
      ..shader = ui.Gradient.linear(
        rect.topLeft,
        rect.topRight,
        [
          color.withValues(alpha: opacity),
          color.withValues(alpha: opacity),
          color.withValues(alpha: opacity),
        ],
        const [0, .48, 1],
      );
    canvas.drawShadow(path, Colors.black.withValues(alpha: .08), .8, false);
    canvas.drawPath(path, fill);
    canvas.drawPath(
      path,
      Paint()
        ..color = Color.lerp(color, Colors.white, .38)!.withValues(alpha: .46)
        ..style = PaintingStyle.stroke
        ..strokeWidth = .8,
    );
    canvas.drawLine(
      Offset(rect.left + 2.5, rect.top + 2),
      Offset(rect.left + 2.5, rect.bottom - 3),
      Paint()
        ..color = Colors.white.withValues(alpha: .28)
        ..strokeWidth = .7,
    );
    if (revealsControls && rect.height >= 44) {
      final grip = Paint()
        ..color = Colors.white.withValues(alpha: .38)
        ..strokeCap = StrokeCap.round
        ..strokeWidth = 1.1;
      for (final offset in const [-2.5, 2.5]) {
        canvas.drawLine(
          Offset(rect.center.dx - 4, rect.center.dy + offset),
          Offset(rect.center.dx + 4, rect.center.dy + offset),
          grip,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_FabricRibbonPainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.ribbonRect != ribbonRect ||
      oldDelegate.active != active ||
      oldDelegate.dragging != dragging ||
      oldDelegate.revealsControls != revealsControls;
}

final class _InteractiveRibbonHandle extends StatefulWidget {
  const _InteractiveRibbonHandle({
    required this.color,
    required this.active,
    required this.revealsControls,
    required this.visibleRibbonRect,
    required this.resolveTarget,
    required this.onDrop,
    required this.onActivate,
    required this.onPointerActiveChanged,
    required this.onDragVisualChanged,
  });

  final Color color;
  final bool active;
  final bool revealsControls;
  final Rect visibleRibbonRect;
  final QuranRibbonDropTarget? Function(Offset globalPosition) resolveTarget;
  final ValueChanged<QuranRibbonDropTarget> onDrop;
  final VoidCallback onActivate;
  final ValueChanged<bool> onPointerActiveChanged;
  final ValueChanged<_RibbonDragVisual?> onDragVisualChanged;

  @override
  State<_InteractiveRibbonHandle> createState() =>
      _InteractiveRibbonHandleState();
}

class _InteractiveRibbonHandleState extends State<_InteractiveRibbonHandle> {
  QuranRibbonDropTarget? _target;
  bool _dragging = false;
  int? _pointer;
  Offset? _downPosition;

  void _finishDrag({required bool commit, required bool activate}) {
    final target = commit && _dragging ? _target : null;
    widget.onPointerActiveChanged(false);
    setState(() {
      _dragging = false;
      _target = null;
      _pointer = null;
      _downPosition = null;
    });
    widget.onDragVisualChanged(null);
    if (target != null) widget.onDrop(target);
    if (activate) widget.onActivate();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    onTap: widget.onActivate,
    label: widget.revealsControls
        ? 'مقبض إظهار أدوات قارئ القرآن. اضغط لإظهار الأدوات أو اسحب لوضع مرجع.'
        : widget.active
        ? 'شريط المرجع النشط. اسحب لنقل المرجع أو اضغط لخيارات الموضع.'
        : 'شريط إنشاء مرجع. اسحب إلى آية أو هامش الصفحة أو اضغط لخيارات الموضع.',
    child: RawGestureDetector(
      key: const ValueKey('quran-ribbon-handle'),
      behavior: HitTestBehavior.opaque,
      gestures: <Type, GestureRecognizerFactory>{
        EagerGestureRecognizer:
            GestureRecognizerFactoryWithHandlers<EagerGestureRecognizer>(
              EagerGestureRecognizer.new,
              (_) {},
            ),
      },
      child: Listener(
        behavior: HitTestBehavior.opaque,
        onPointerDown: (event) {
          if (_pointer != null) return;
          _pointer = event.pointer;
          _downPosition = event.position;
          widget.onPointerActiveChanged(true);
        },
        onPointerMove: (event) {
          if (event.pointer != _pointer) return;
          final down = _downPosition;
          final dragging =
              down != null && (event.position - down).distance >= 6;
          final target = dragging ? widget.resolveTarget(event.position) : null;
          setState(() {
            _dragging = dragging;
            _target = target;
          });
          if (dragging) {
            widget.onDragVisualChanged(
              _RibbonDragVisual(globalPosition: event.position, target: target),
            );
          }
        },
        onPointerUp: (event) {
          if (event.pointer != _pointer) return;
          _finishDrag(commit: true, activate: !_dragging);
        },
        onPointerCancel: (event) {
          if (event.pointer != _pointer) return;
          _finishDrag(commit: false, activate: false);
        },
        child: SizedBox.expand(
          child: CustomPaint(
            key: ValueKey(
              widget.revealsControls
                  ? 'quran-ribbon-fabric-hidden-controls'
                  : 'quran-ribbon-fabric-visible-controls',
            ),
            painter: _FabricRibbonPainter(
              color: widget.color,
              ribbonRect: widget.visibleRibbonRect,
              active: widget.active,
              dragging: _dragging,
              revealsControls: widget.revealsControls,
            ),
          ),
        ),
      ),
    ),
  );
}

@visibleForTesting
final class QuranSavedReferenceDot extends StatelessWidget {
  const QuranSavedReferenceDot({required this.reference, super.key});

  final QuranRibbonReference reference;

  @override
  Widget build(BuildContext context) => Semantics(
    label: 'مرجع محفوظ: ${reference.name}',
    child: SizedBox.square(
      dimension: 14,
      child: Center(
        child: DecoratedBox(
          key: ValueKey('quran-saved-reference-dot-${reference.id}'),
          decoration: BoxDecoration(
            color: quranRibbonColor(reference.colorId).withValues(alpha: .68),
            shape: BoxShape.circle,
            border: Border.all(
              color: Theme.of(
                context,
              ).colorScheme.surface.withValues(alpha: .9),
              width: 1.25,
            ),
            boxShadow: const [
              BoxShadow(color: Color(0x16000000), blurRadius: 1),
            ],
          ),
          child: const SizedBox.square(dimension: 9),
        ),
      ),
    ),
  );
}

final class _SavedRibbonIndicators extends StatelessWidget {
  const _SavedRibbonIndicators({
    required this.references,
    required this.geometry,
    required this.transform,
  });

  final List<QuranRibbonReference> references;
  final QpcPageGeometry geometry;
  final QpcPageTransform transform;

  double _topFor(QuranRibbonReference reference, int index) {
    final key = reference.ayahKey;
    if (key != null) {
      for (final region in geometry.ayahRegions) {
        if (region.key == key && region.lineBounds.isNotEmpty) {
          return transform.toScreen(region.lineBounds.first.rect.center).dy -
              12;
        }
      }
    }
    return 184 + index * 30;
  }

  @override
  Widget build(BuildContext context) => IgnorePointer(
    child: Stack(
      children: [
        for (final entry in references.take(4).indexed)
          PositionedDirectional(
            top: _topFor(entry.$2, entry.$1).clamp(
              transform.destinationRect.top + 64,
              transform.destinationRect.bottom - 48,
            ),
            end: 0,
            child: QuranSavedReferenceDot(reference: entry.$2),
          ),
        if (references.length > 4)
          PositionedDirectional(
            top: transform.destinationRect.top + 68,
            end: 10,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Theme.of(context).colorScheme.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 2),
                child: Text(
                  '+${references.length - 4}',
                  textScaler: TextScaler.noScaling,
                ),
              ),
            ),
          ),
      ],
    ),
  );
}

final class _MushafSemanticOverlay extends StatelessWidget {
  const _MushafSemanticOverlay({
    required this.words,
    required this.markers,
    required this.transform,
    required this.onTapAyah,
    required this.onTapWord,
    required this.onLongPressWord,
    required this.onLongPressAyah,
    required this.wordHighlightMode,
  });

  final List<QpcWordRegion> words;
  final List<QpcAyahMarkerRegion> markers;
  final QpcPageTransform transform;
  final ValueChanged<AyahKey?> onTapAyah;
  final ValueChanged<WordKey?> onTapWord;
  final ValueChanged<WordKey> onLongPressWord;
  final ValueChanged<AyahKey> onLongPressAyah;
  final bool wordHighlightMode;

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      for (final word in words)
        Positioned.fromRect(
          rect: transform.rectToScreen(word.bounds.rect),
          child: Semantics(
            button: true,
            label:
                'الكلمة ${word.key.wordNumber} من الآية '
                '${word.key.ayahNumber}',
            onLongPress: wordHighlightMode
                ? () => onLongPressWord(word.key)
                : () => onLongPressAyah(word.key.ayahKey),
            onTap: () => onTapWord(word.key),
            child: const SizedBox.expand(),
          ),
        ),
      for (final marker in markers)
        Positioned.fromRect(
          rect: transform.rectToScreen(marker.bounds.rect),
          child: Semantics(
            button: true,
            label: 'علامة الآية ${marker.key.ayahNumber}',
            onLongPress: wordHighlightMode
                ? null
                : () => onLongPressAyah(marker.key),
            onTap: wordHighlightMode ? null : () => onTapAyah(marker.key),
            child: const SizedBox.expand(),
          ),
        ),
    ],
  );
}

enum _SelectionHandleRole { start, end }

final class _SelectionHandlesOverlay extends StatelessWidget {
  const _SelectionHandlesOverlay({
    required this.geometry,
    required this.anchorAyahKey,
    required this.extentAyahKey,
    required this.startHandleEndpoint,
    required this.endHandleEndpoint,
    required this.color,
    required this.transform,
    required this.onMoveSelectionEndpoint,
    required this.onHandlePointerActiveChanged,
  });

  final QpcPageGeometry geometry;
  final AyahKey? anchorAyahKey;
  final AyahKey? extentAyahKey;
  final _SelectionEndpoint? startHandleEndpoint;
  final _SelectionEndpoint? endHandleEndpoint;
  final Color color;
  final QpcPageTransform transform;
  final void Function(_SelectionEndpoint endpoint, AyahKey ayah)
  onMoveSelectionEndpoint;
  final ValueChanged<bool> onHandlePointerActiveChanged;

  @override
  Widget build(BuildContext context) {
    final anchor = anchorAyahKey;
    final extent = extentAyahKey;
    if (anchor == null || extent == null) return const SizedBox.shrink();
    final anchorStarts = anchor.compareTo(extent) <= 0;
    final startKey = anchorStarts ? anchor : extent;
    final endKey = anchorStarts ? extent : anchor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (startHandleEndpoint case final endpoint?)
          if (_regionFor(startKey) case final region?)
            if (region.lineBounds.isNotEmpty)
              _buildHandle(
                role: _SelectionHandleRole.start,
                endpoint: endpoint,
                segment: transform.rectToScreen(region.lineBounds.first.rect),
              ),
        if (endHandleEndpoint case final endpoint?)
          if (_regionFor(endKey) case final region?)
            if (region.lineBounds.isNotEmpty)
              _buildHandle(
                role: _SelectionHandleRole.end,
                endpoint: endpoint,
                segment: transform.rectToScreen(region.lineBounds.last.rect),
              ),
      ],
    );
  }

  QpcAyahRegion? _regionFor(AyahKey key) {
    for (final region in geometry.ayahRegions) {
      if (region.key == key) return region;
    }
    return null;
  }

  Widget _buildHandle({
    required _SelectionHandleRole role,
    required _SelectionEndpoint endpoint,
    required Rect segment,
  }) {
    final handle = _SelectionHandleGeometry.fromSegment(segment, role);
    return Positioned.fromRect(
      key: ValueKey(endpoint),
      rect: handle.hitRect,
      child: _SelectionDragHandle(
        handle: handle,
        role: role,
        color: color,
        semanticsLabel: role == _SelectionHandleRole.start
            ? 'مقبض بداية التحديد'
            : 'مقبض نهاية التحديد',
        onPointerActiveChanged: onHandlePointerActiveChanged,
        onDragPagePosition: (pagePoint) {
          final ayah = _nearestAyah(geometry, transform.toCanonical(pagePoint));
          if (ayah != null) onMoveSelectionEndpoint(endpoint, ayah);
        },
      ),
    );
  }
}

@immutable
final class _SelectionHandleGeometry {
  const _SelectionHandleGeometry({
    required this.hitRect,
    required this.stemTop,
    required this.stemBottom,
  });

  factory _SelectionHandleGeometry.fromSegment(
    Rect segment,
    _SelectionHandleRole role,
  ) {
    const knobRadius = 6.0;
    const minimumTouchTarget = 48.0;
    final x = role == _SelectionHandleRole.start ? segment.right : segment.left;
    final stemTop = Offset(x, segment.top);
    final stemBottom = Offset(x, segment.bottom);
    final visualBounds = Rect.fromLTRB(
      x - knobRadius,
      segment.top - knobRadius,
      x + knobRadius,
      segment.bottom + knobRadius,
    );
    return _SelectionHandleGeometry(
      hitRect: Rect.fromCenter(
        center: visualBounds.center,
        width: math.max(minimumTouchTarget, visualBounds.width),
        height: math.max(minimumTouchTarget, visualBounds.height),
      ),
      stemTop: stemTop,
      stemBottom: stemBottom,
    );
  }

  final Rect hitRect;
  final Offset stemTop;
  final Offset stemBottom;
}

final class _SelectionDragHandle extends StatefulWidget {
  const _SelectionDragHandle({
    required this.handle,
    required this.role,
    required this.color,
    required this.semanticsLabel,
    required this.onPointerActiveChanged,
    required this.onDragPagePosition,
  });

  final _SelectionHandleGeometry handle;
  final _SelectionHandleRole role;
  final Color color;
  final String semanticsLabel;
  final ValueChanged<bool> onPointerActiveChanged;
  final ValueChanged<Offset> onDragPagePosition;

  @override
  State<_SelectionDragHandle> createState() => _SelectionDragHandleState();
}

final class _SelectionDragHandleState extends State<_SelectionDragHandle> {
  Offset? _dragStartPointer;
  Offset? _dragStartHandlePosition;
  Offset _accumulatedPointerDelta = Offset.zero;
  var _pointerActive = false;

  void _capturePointer(PointerDownEvent event) {
    if (_pointerActive) return;
    _pointerActive = true;
    widget.onPointerActiveChanged(true);
  }

  void _releasePointer() {
    if (!_pointerActive) return;
    _pointerActive = false;
    widget.onPointerActiveChanged(false);
  }

  void _startDrag(DragStartDetails details) {
    _dragStartPointer = details.localPosition;
    _dragStartHandlePosition = widget.role == _SelectionHandleRole.start
        ? widget.handle.stemTop
        : widget.handle.stemBottom;
    _accumulatedPointerDelta = Offset.zero;
  }

  void _updateDrag(DragUpdateDetails details) {
    final startPointer = _dragStartPointer;
    final startHandlePosition = _dragStartHandlePosition;
    if (startPointer == null || startHandlePosition == null) return;
    _accumulatedPointerDelta += details.delta;
    final currentPointer = startPointer + _accumulatedPointerDelta;
    final movement = currentPointer - startPointer;
    if (movement == Offset.zero) return;
    widget.onDragPagePosition(startHandlePosition + movement);
  }

  void _finishDrag() {
    _dragStartPointer = null;
    _dragStartHandlePosition = null;
    _accumulatedPointerDelta = Offset.zero;
    _releasePointer();
  }

  @override
  void dispose() {
    if (_pointerActive) {
      _pointerActive = false;
      final releasePointer = widget.onPointerActiveChanged;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => releasePointer(false),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticsLabel,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _capturePointer,
      onPointerUp: (_) => _releasePointer(),
      onPointerCancel: (_) => _releasePointer(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        onLongPress: () {},
        onPanStart: _startDrag,
        onPanUpdate: _updateDrag,
        onPanEnd: (_) => _finishDrag(),
        onPanCancel: _finishDrag,
        child: CustomPaint(
          painter: _SelectionHandlePainter(
            role: widget.role,
            color: widget.color,
            stemTop: widget.handle.stemTop - widget.handle.hitRect.topLeft,
            stemBottom:
                widget.handle.stemBottom - widget.handle.hitRect.topLeft,
          ),
        ),
      ),
    ),
  );
}

final class _SelectionHandlePainter extends CustomPainter {
  const _SelectionHandlePainter({
    required this.role,
    required this.color,
    required this.stemTop,
    required this.stemBottom,
  });

  final _SelectionHandleRole role;
  final Color color;
  final Offset stemTop;
  final Offset stemBottom;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(stemTop, stemBottom, paint);
    canvas.drawCircle(
      role == _SelectionHandleRole.start ? stemTop : stemBottom,
      6,
      paint,
    );
  }

  @override
  bool shouldRepaint(_SelectionHandlePainter old) =>
      old.role != role ||
      old.color != color ||
      old.stemTop != stemTop ||
      old.stemBottom != stemBottom;
}

AyahKey? _nearestAyah(QpcPageGeometry geometry, Offset point) {
  AyahKey? nearest;
  var nearestDistance = double.infinity;
  for (final ayah in geometry.ayahRegions) {
    for (final line in ayah.lineBounds) {
      final distance = _squaredDistanceToRect(point, line.rect);
      if (distance < nearestDistance) {
        nearestDistance = distance;
        nearest = ayah.key;
      }
    }
  }
  return nearest;
}

double _squaredDistanceToRect(Offset point, Rect bounds) {
  final dx = point.dx < bounds.left
      ? bounds.left - point.dx
      : point.dx > bounds.right
      ? point.dx - bounds.right
      : 0.0;
  final dy = point.dy < bounds.top
      ? bounds.top - point.dy
      : point.dy > bounds.bottom
      ? point.dy - bounds.bottom
      : 0.0;
  return dx * dx + dy * dy;
}

final class _QpcPageViewport extends StatelessWidget {
  const _QpcPageViewport({
    required this.image,
    required this.imageRect,
    required this.transform,
    this.darkShaderProgram,
  });

  static const _stableDisplaySourceRect = Rect.fromLTRB(90, 70, 1110, 1660);
  static const _phoneNativeTopTrim = 72.0;

  static Rect displaySourceRectFor(QpcPreparedPage page) {
    if (!page.geometry.phoneNativeLayout) return _stableDisplaySourceRect;
    final canonicalRect = page.geometry.canonicalRect;
    final displayTop = math.min(
      page.geometry.imageRect.top,
      canonicalRect.top + _phoneNativeTopTrim,
    );
    return Rect.fromLTRB(
      canonicalRect.left,
      math.max(canonicalRect.top, displayTop),
      canonicalRect.right,
      canonicalRect.bottom,
    );
  }

  final ui.Image image;
  final Rect imageRect;
  final QpcPageTransform transform;
  final ui.FragmentProgram? darkShaderProgram;

  @override
  Widget build(BuildContext context) {
    final program = darkShaderProgram;
    if (program == null) {
      return CustomPaint(
        painter: _QpcLightPagePainter(
          image: image,
          imageRect: imageRect,
          transform: transform,
        ),
      );
    }
    return _DarkQpcPageImage(
      image: image,
      imageRect: imageRect,
      program: program,
      transform: transform,
    );
  }
}

final class _QpcLightPagePainter extends CustomPainter {
  const _QpcLightPagePainter({
    required this.image,
    required this.imageRect,
    required this.transform,
  });

  final ui.Image image;
  final Rect imageRect;
  final QpcPageTransform transform;

  @override
  void paint(Canvas canvas, Size size) {
    final visibleImageRect = imageRect.intersect(transform.sourceRect);
    if (visibleImageRect.isEmpty) return;
    final source = Rect.fromLTWH(
      visibleImageRect.left - imageRect.left,
      visibleImageRect.top - imageRect.top,
      visibleImageRect.width,
      visibleImageRect.height,
    );
    canvas.drawImageRect(
      image,
      source,
      transform.rectToScreen(visibleImageRect),
      Paint()..filterQuality = FilterQuality.high,
    );
  }

  @override
  bool shouldRepaint(_QpcLightPagePainter old) =>
      !identical(old.image, image) ||
      old.imageRect != imageRect ||
      old.transform != transform;
}

final class _DarkQpcPageImage extends StatefulWidget {
  const _DarkQpcPageImage({
    required this.image,
    required this.imageRect,
    required this.program,
    required this.transform,
  });

  final ui.Image image;
  final Rect imageRect;
  final ui.FragmentProgram program;
  final QpcPageTransform transform;

  @override
  State<_DarkQpcPageImage> createState() => _DarkQpcPageImageState();
}

class _DarkQpcPageImageState extends State<_DarkQpcPageImage> {
  late ui.FragmentShader _shader = widget.program.fragmentShader();

  @override
  void didUpdateWidget(_DarkQpcPageImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.program, widget.program)) {
      _shader.dispose();
      _shader = widget.program.fragmentShader();
    }
  }

  @override
  void dispose() {
    _shader.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CustomPaint(
    painter: _QpcDarkPalettePainter(
      image: widget.image,
      imageRect: widget.imageRect,
      shader: _shader,
      transform: widget.transform,
    ),
  );
}

final class _QpcDarkPalettePainter extends CustomPainter {
  const _QpcDarkPalettePainter({
    required this.image,
    required this.imageRect,
    required this.shader,
    required this.transform,
  });

  final ui.Image image;
  final Rect imageRect;
  final ui.FragmentShader shader;
  final QpcPageTransform transform;

  @override
  void paint(Canvas canvas, Size size) {
    shader
      ..setFloat(0, image.width.toDouble())
      ..setFloat(1, image.height.toDouble())
      ..setImageSampler(0, image);
    canvas
      ..save()
      ..clipRect(transform.destinationRect)
      ..translate(
        transform.destinationRect.left -
            transform.sourceRect.left * transform.scaleX,
        transform.destinationRect.top -
            transform.sourceRect.top * transform.scaleY,
      )
      ..scale(transform.scaleX, transform.scaleY)
      ..translate(imageRect.left, imageRect.top)
      ..drawRect(
        Offset.zero & Size(image.width.toDouble(), image.height.toDouble()),
        Paint()..shader = shader,
      )
      ..restore();
  }

  @override
  bool shouldRepaint(_QpcDarkPalettePainter oldDelegate) =>
      !identical(oldDelegate.image, image) ||
      oldDelegate.imageRect != imageRect ||
      !identical(oldDelegate.shader, shader) ||
      oldDelegate.transform != transform;
}

final class _LivePlaybackHighlightOverlay extends StatelessWidget {
  const _LivePlaybackHighlightOverlay({
    required this.listenable,
    required this.geometry,
    required this.transform,
  });

  final ValueListenable<QuranLiveHighlight?>? listenable;
  final QpcPageGeometry geometry;
  final QpcPageTransform transform;

  @override
  Widget build(BuildContext context) {
    final state = listenable;
    if (state == null) return const SizedBox.shrink();
    return IgnorePointer(
      child: ValueListenableBuilder<QuranLiveHighlight?>(
        valueListenable: state,
        builder: (context, highlight, _) {
          final visible =
              highlight != null &&
              geometry.ayahRegions.any(
                (region) => region.key == highlight.ayahKey,
              );
          final label = highlight == null
              ? null
              : highlight.paused
              ? 'الآية الحالية متوقفة مؤقتًا'
              : highlight.isUserResponse
              ? 'دورك الآن، ردّد الآية'
              : 'الآية التي تُتلى الآن';
          return Semantics(
            container: visible,
            label: visible ? label : null,
            child: CustomPaint(
              key: const ValueKey('quran-live-playback-highlight'),
              painter: QuranLiveHighlightPainter(
                ayahRegions: geometry.ayahRegions,
                highlight: highlight,
                transform: transform,
              ),
            ),
          );
        },
      ),
    );
  }
}

/// Temporary, non-persisted playback overlay painted from authored QPC
/// semantic geometry.
final class QuranLiveHighlightPainter extends CustomPainter {
  const QuranLiveHighlightPainter({
    required this.ayahRegions,
    required this.highlight,
    required this.transform,
  });

  final List<QpcAyahRegion> ayahRegions;
  final QuranLiveHighlight? highlight;
  final QpcPageTransform transform;

  List<Rect> get highlightRects {
    final key = highlight?.ayahKey;
    if (key == null) return const [];
    return <Rect>[
      for (final region in ayahRegions)
        if (region.key == key)
          for (final bounds in region.lineBounds)
            transform.rectToScreen(bounds.rect.inflate(5)),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    final value = highlight;
    if (value == null) return;
    final response = value.isUserResponse;
    final color = response ? const Color(0xFFD2A23A) : const Color(0xFF4B8F68);
    final fill = Paint()
      ..color = color.withValues(alpha: value.paused ? .065 : .145)
      ..style = PaintingStyle.fill;
    final outline = Paint()
      ..color = color.withValues(alpha: value.paused ? .3 : .62)
      ..style = PaintingStyle.stroke
      ..strokeWidth = response ? 1.25 : .65;
    for (final rect in highlightRects) {
      final shape = RRect.fromRectAndRadius(
        rect,
        Radius.elliptical(8 * transform.scaleX, 8 * transform.scaleY),
      );
      canvas.drawRRect(shape, fill);
      if (response || value.paused) canvas.drawRRect(shape, outline);
    }
  }

  @override
  bool shouldRepaint(QuranLiveHighlightPainter oldDelegate) =>
      oldDelegate.highlight != highlight ||
      oldDelegate.ayahRegions != ayahRegions ||
      oldDelegate.transform != transform;
}

final class AyahHighlightPainter extends CustomPainter {
  const AyahHighlightPainter({
    required this.ayahRegions,
    required this.anchorAyahKey,
    required this.extentAyahKey,
    required this.color,
    required this.transform,
  });

  final List<QpcAyahRegion> ayahRegions;
  final AyahKey? anchorAyahKey;
  final AyahKey? extentAyahKey;
  final Color color;
  final QpcPageTransform transform;

  AyahKey? get selected => extentAyahKey;

  List<Rect> get highlightRects {
    final anchor = anchorAyahKey;
    final extent = extentAyahKey;
    if (anchor == null || extent == null) return const [];
    final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
    return [
      for (final region in ayahRegions)
        if (region.key.compareTo(start) >= 0 && region.key.compareTo(end) <= 0)
          for (final bounds in region.lineBounds)
            transform.rectToScreen(bounds.rect.inflate(5)),
    ];
  }

  @override
  void paint(Canvas canvas, Size size) {
    if (anchorAyahKey == null || extentAyahKey == null) return;
    final paint = Paint()..color = color.withValues(alpha: .16);
    for (final rect in highlightRects) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(
          rect,
          Radius.elliptical(8 * transform.scaleX, 8 * transform.scaleY),
        ),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(AyahHighlightPainter old) =>
      old.anchorAyahKey != anchorAyahKey ||
      old.extentAyahKey != extentAyahKey ||
      old.color != color ||
      old.ayahRegions != ayahRegions ||
      old.transform != transform;
}

final class _WordSelectionPainter extends CustomPainter {
  const _WordSelectionPainter({
    required this.wordRegions,
    required this.anchorWordKey,
    required this.extentWordKey,
    required this.color,
    required this.transform,
  });

  final List<QpcWordRegion> wordRegions;
  final WordKey? anchorWordKey;
  final WordKey? extentWordKey;
  final Color color;
  final QpcPageTransform transform;

  @override
  void paint(Canvas canvas, Size size) {
    final anchor = anchorWordKey;
    final extent = extentWordKey;
    if (anchor == null || extent == null) return;
    final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
    final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
    final rects = <Rect>[
      for (final region in wordRegions)
        if (region.key.compareTo(start) >= 0 && region.key.compareTo(end) <= 0)
          transform.rectToScreen(region.bounds.rect.inflate(2)),
    ];
    final paint = Paint()..color = color.withValues(alpha: .2);
    for (final rect in _mergeAdjacentWordRects(rects)) {
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(4)),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(_WordSelectionPainter old) =>
      old.wordRegions != wordRegions ||
      old.anchorWordKey != anchorWordKey ||
      old.extentWordKey != extentWordKey ||
      old.color != color ||
      old.transform != transform;
}

@immutable
final class _ResolvedWordMeaning {
  const _ResolvedWordMeaning({required this.match, required this.underlineY});

  final QuranWordMeaningMatch match;
  final double underlineY;
}

QpcWordRegion? _wordRegionFor(QpcPageGeometry geometry, WordKey key) {
  for (final region in geometry.wordRegions) {
    if (region.key == key) return region;
  }
  return null;
}

Map<WordKey, double> resolveSafeMeaningUnderlineYs(
  QpcPageGeometry geometry,
  AyahKey ayahKey,
  QuranWordMeaningMatch match,
) {
  final resolved = <WordKey, double>{};
  for (
    var wordNumber = match.startWord;
    wordNumber <= match.endWord;
    wordNumber++
  ) {
    final key = WordKey.fromAyah(ayahKey, wordNumber);
    final region = _wordRegionFor(geometry, key);
    final underlineY = region == null
        ? null
        : _safeMeaningUnderlineY(geometry, region);
    if (underlineY == null) return const {};
    resolved[key] = underlineY;
  }
  return Map.unmodifiable(resolved);
}

double? _safeMeaningUnderlineY(QpcPageGeometry geometry, QpcWordRegion region) {
  final rect = region.bounds.rect;
  const gap = 2.5;
  const clearance = 1.75;
  final candidate = rect.bottom + gap;
  var lowerLimit = geometry.imageRect.bottom - clearance;
  for (final other in geometry.wordRegions) {
    if (identical(other, region)) continue;
    final otherRect = other.bounds.rect;
    final horizontallyOverlaps =
        math.min(rect.right, otherRect.right) -
            math.max(rect.left, otherRect.left) >
        1;
    if (!horizontallyOverlaps || otherRect.center.dy <= rect.center.dy) {
      continue;
    }
    if (otherRect.top >= rect.bottom - .5) {
      lowerLimit = math.min(lowerLimit, otherRect.top - clearance);
    }
  }
  return candidate <= lowerLimit ? candidate : null;
}

Rect _meaningAnchorRect(
  QpcPageGeometry geometry,
  WordKey selectedWord,
  QuranWordMeaningMatch match,
  QpcPageTransform transform,
) {
  Rect? bounds;
  for (final region in geometry.wordRegions) {
    if (region.key.ayahKey != selectedWord.ayahKey ||
        region.key.wordNumber < match.startWord ||
        region.key.wordNumber > match.endWord) {
      continue;
    }
    bounds = bounds == null
        ? region.bounds.rect
        : bounds.expandToInclude(region.bounds.rect);
  }
  return transform.rectToScreen(bounds ?? Rect.zero);
}

final class _WordMeaningUnderlinePainter extends CustomPainter {
  const _WordMeaningUnderlinePainter({
    required this.meanings,
    required this.regions,
    required this.transform,
    required this.color,
  });

  final Map<WordKey, _ResolvedWordMeaning> meanings;
  final List<QpcWordRegion> regions;
  final QpcPageTransform transform;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    if (meanings.isEmpty) return;
    final scale = (transform.scaleX + transform.scaleY) / 2;
    final paint = Paint()
      ..color = color.withValues(alpha: .9)
      ..strokeWidth = (1.5 * scale).clamp(1.0, 1.8)
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final region in regions) {
      final meaning = meanings[region.key];
      if (meaning == null) continue;
      final rect = region.bounds.rect;
      final start = transform.toScreen(
        Offset(rect.left + 1.5, meaning.underlineY),
      );
      final end = transform.toScreen(
        Offset(rect.right - 1.5, meaning.underlineY),
      );
      if (end.dx > start.dx) canvas.drawLine(start, end, paint);
    }
  }

  @override
  bool shouldRepaint(_WordMeaningUnderlinePainter oldDelegate) =>
      !mapEquals(oldDelegate.meanings, meanings) ||
      oldDelegate.regions != regions ||
      oldDelegate.transform != transform ||
      oldDelegate.color != color;
}

final class _SavedAnnotationPainter extends CustomPainter {
  const _SavedAnnotationPainter({
    required this.annotations,
    required this.geometry,
    required this.transform,
  });

  final List<QuranAnnotation> annotations;
  final QpcPageGeometry geometry;
  final QpcPageTransform transform;

  @override
  void paint(Canvas canvas, Size size) {
    for (final annotation in annotations) {
      final colorId = annotation.colorId;
      if (colorId == null) continue;
      final paint = Paint()
        ..color = _highlightColor(
          colorId,
        ).withValues(alpha: annotation.highlightOpacity.clamp(.12, .65));
      late final List<Rect> rects;
      if (annotation.granularity == QuranAnnotationGranularity.ayah) {
        rects = qpcSavedAyahHighlightRects(
          annotation: annotation,
          geometry: geometry,
          transform: transform,
        );
      } else {
        final anchor = annotation.wordStart!;
        final extent = annotation.wordEnd!;
        final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
        final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
        rects = <Rect>[
          for (final region in geometry.wordRegions)
            if (region.key.compareTo(start) >= 0 &&
                region.key.compareTo(end) <= 0)
              transform.rectToScreen(region.bounds.rect),
        ];
      }
      final drawable = annotation.granularity == QuranAnnotationGranularity.word
          ? _mergeAdjacentWordRects(rects)
          : rects;
      for (final rect in drawable) {
        canvas.drawRRect(
          RRect.fromRectAndRadius(rect, const Radius.circular(4)),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_SavedAnnotationPainter old) =>
      old.annotations != annotations ||
      old.geometry != geometry ||
      old.transform != transform;
}

@visibleForTesting
List<Rect> qpcSavedAyahHighlightRects({
  required QuranAnnotation annotation,
  required QpcPageGeometry geometry,
  required QpcPageTransform transform,
}) {
  if (annotation.granularity != QuranAnnotationGranularity.ayah ||
      annotation.colorId == null) {
    return const [];
  }
  final anchor = annotation.ayahStart!;
  final extent = annotation.ayahEnd!;
  final start = anchor.compareTo(extent) <= 0 ? anchor : extent;
  final end = anchor.compareTo(extent) <= 0 ? extent : anchor;
  return <Rect>[
    for (final region in geometry.ayahRegions)
      if (region.key.compareTo(start) >= 0 && region.key.compareTo(end) <= 0)
        for (final line in region.lineBounds) transform.rectToScreen(line.rect),
  ];
}

List<Rect> _mergeAdjacentWordRects(List<Rect> source) {
  if (source.length < 2) return source;
  final merged = <Rect>[];
  for (final rect in source) {
    if (merged.isEmpty) {
      merged.add(rect);
      continue;
    }
    final previous = merged.last;
    final verticalOverlap = math.max(
      0,
      math.min(previous.bottom, rect.bottom) - math.max(previous.top, rect.top),
    );
    final sameLine =
        verticalOverlap >= math.min(previous.height, rect.height) * .7;
    final horizontalGap = math.max(
      0,
      math.max(previous.left, rect.left) - math.min(previous.right, rect.right),
    );
    if (sameLine && horizontalGap <= 3) {
      merged[merged.length - 1] = previous.expandToInclude(rect);
    } else {
      merged.add(rect);
    }
  }
  return merged;
}

final class _WordSelectionHandlesOverlay extends StatelessWidget {
  const _WordSelectionHandlesOverlay({
    required this.geometry,
    required this.anchorWordKey,
    required this.extentWordKey,
    required this.startHandleEndpoint,
    required this.endHandleEndpoint,
    required this.color,
    required this.transform,
    required this.onMoveSelectionEndpoint,
    required this.onHandlePointerActiveChanged,
  });

  final QpcPageGeometry geometry;
  final WordKey? anchorWordKey;
  final WordKey? extentWordKey;
  final _SelectionEndpoint? startHandleEndpoint;
  final _SelectionEndpoint? endHandleEndpoint;
  final Color color;
  final QpcPageTransform transform;
  final void Function(_SelectionEndpoint endpoint, WordKey word)
  onMoveSelectionEndpoint;
  final ValueChanged<bool> onHandlePointerActiveChanged;

  @override
  Widget build(BuildContext context) {
    final anchor = anchorWordKey;
    final extent = extentWordKey;
    if (anchor == null || extent == null) return const SizedBox.shrink();
    final anchorStarts = anchor.compareTo(extent) <= 0;
    final start = anchorStarts ? anchor : extent;
    final end = anchorStarts ? extent : anchor;
    return Stack(
      clipBehavior: Clip.none,
      children: [
        if (startHandleEndpoint case final endpoint?)
          if (_regionFor(start) case final region?)
            _buildHandle(
              role: _SelectionHandleRole.start,
              endpoint: endpoint,
              segment: transform.rectToScreen(region.bounds.rect),
            ),
        if (endHandleEndpoint case final endpoint?)
          if (_regionFor(end) case final region?)
            _buildHandle(
              role: _SelectionHandleRole.end,
              endpoint: endpoint,
              segment: transform.rectToScreen(region.bounds.rect),
            ),
      ],
    );
  }

  QpcWordRegion? _regionFor(WordKey key) {
    for (final region in geometry.wordRegions) {
      if (region.key == key) return region;
    }
    return null;
  }

  Widget _buildHandle({
    required _SelectionHandleRole role,
    required _SelectionEndpoint endpoint,
    required Rect segment,
  }) {
    final handle = _SelectionHandleGeometry.fromSegment(segment, role);
    return Positioned.fromRect(
      key: ValueKey('word-$endpoint'),
      rect: handle.hitRect,
      child: _WordSelectionDragHandle(
        handle: handle,
        role: role,
        color: color,
        selectedWord: endpoint == _SelectionEndpoint.anchor
            ? anchorWordKey!
            : extentWordKey!,
        wordRect: segment,
        geometry: geometry,
        transform: transform,
        semanticsLabel: role == _SelectionHandleRole.start
            ? 'مقبض بداية تحديد الكلمات'
            : 'مقبض نهاية تحديد الكلمات',
        onPointerActiveChanged: onHandlePointerActiveChanged,
        onWordChanged: (word) => onMoveSelectionEndpoint(endpoint, word),
      ),
    );
  }
}

final class _WordSelectionDragHandle extends StatefulWidget {
  const _WordSelectionDragHandle({
    required this.handle,
    required this.role,
    required this.color,
    required this.selectedWord,
    required this.wordRect,
    required this.geometry,
    required this.transform,
    required this.semanticsLabel,
    required this.onPointerActiveChanged,
    required this.onWordChanged,
  });

  final _SelectionHandleGeometry handle;
  final _SelectionHandleRole role;
  final Color color;
  final WordKey selectedWord;
  final Rect wordRect;
  final QpcPageGeometry geometry;
  final QpcPageTransform transform;
  final String semanticsLabel;
  final ValueChanged<bool> onPointerActiveChanged;
  final ValueChanged<WordKey> onWordChanged;

  @override
  State<_WordSelectionDragHandle> createState() =>
      _WordSelectionDragHandleState();
}

final class _WordSelectionDragHandleState
    extends State<_WordSelectionDragHandle> {
  Offset? _dragStartPointer;
  Offset? _dragStartWordCenter;
  QpcPageTransform? _dragTransform;
  List<_WordGeometryLine>? _dragWordLines;
  WordKey? _lastWord;
  Offset _accumulatedPointerDelta = Offset.zero;
  var _pointerActive = false;

  void _capturePointer(PointerDownEvent event) {
    if (_pointerActive) return;
    _pointerActive = true;
    widget.onPointerActiveChanged(true);
  }

  void _releasePointer() {
    if (!_pointerActive) return;
    _pointerActive = false;
    widget.onPointerActiveChanged(false);
  }

  void _startDrag(DragStartDetails details) {
    _dragStartPointer = details.localPosition;
    _dragStartWordCenter = widget.wordRect.center;
    _dragTransform = widget.transform;
    _dragWordLines = _wordGeometryLines(widget.geometry);
    _lastWord = widget.selectedWord;
    _accumulatedPointerDelta = Offset.zero;
  }

  void _updateDrag(DragUpdateDetails details) {
    final startPointer = _dragStartPointer;
    final startWordCenter = _dragStartWordCenter;
    final transform = _dragTransform;
    final wordLines = _dragWordLines;
    final lastWord = _lastWord;
    if (startPointer == null ||
        startWordCenter == null ||
        transform == null ||
        wordLines == null ||
        lastWord == null) {
      return;
    }
    _accumulatedPointerDelta += details.delta;
    final currentPointer = startPointer + _accumulatedPointerDelta;
    final movement = currentPointer - startPointer;
    if (movement == Offset.zero) return;

    final probePagePosition = startWordCenter + movement;
    final canonicalPoint = transform.toCanonical(probePagePosition);
    final candidate = _resolveWordAtCanonicalPoint(wordLines, canonicalPoint);
    if (candidate == null || candidate == lastWord) return;
    _lastWord = candidate;
    widget.onWordChanged(candidate);
  }

  void _finishDrag() {
    _dragStartPointer = null;
    _dragStartWordCenter = null;
    _dragTransform = null;
    _dragWordLines = null;
    _lastWord = null;
    _accumulatedPointerDelta = Offset.zero;
    _releasePointer();
  }

  @override
  void dispose() {
    if (_pointerActive) {
      _pointerActive = false;
      final releasePointer = widget.onPointerActiveChanged;
      WidgetsBinding.instance.addPostFrameCallback(
        (_) => releasePointer(false),
      );
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Semantics(
    label: widget.semanticsLabel,
    child: Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: _capturePointer,
      onPointerUp: (_) => _releasePointer(),
      onPointerCancel: (_) => _releasePointer(),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () {},
        onLongPress: () {},
        onPanStart: _startDrag,
        onPanUpdate: _updateDrag,
        onPanEnd: (_) => _finishDrag(),
        onPanCancel: _finishDrag,
        child: CustomPaint(
          painter: _SelectionHandlePainter(
            role: widget.role,
            color: widget.color,
            stemTop: widget.handle.stemTop - widget.handle.hitRect.topLeft,
            stemBottom:
                widget.handle.stemBottom - widget.handle.hitRect.topLeft,
          ),
        ),
      ),
    ),
  );
}

@immutable
final class _WordGeometryLine {
  const _WordGeometryLine({required this.words, required this.bounds});

  final List<QpcWordRegion> words;
  final Rect bounds;
}

List<_WordGeometryLine> _wordGeometryLines(QpcPageGeometry geometry) {
  final regions = [...geometry.wordRegions]
    ..sort((a, b) {
      final vertical = a.bounds.rect.center.dy.compareTo(
        b.bounds.rect.center.dy,
      );
      return vertical != 0 ? vertical : a.key.compareTo(b.key);
    });
  final grouped = <List<QpcWordRegion>>[];
  final bounds = <Rect>[];
  for (final region in regions) {
    final rect = region.bounds.rect;
    var bestLineIndex = -1;
    var bestOverlapRatio = 0.0;
    for (var index = 0; index < bounds.length; index++) {
      final lineBounds = bounds[index];
      final overlap = math.max(
        0.0,
        math.min(rect.bottom, lineBounds.bottom) -
            math.max(rect.top, lineBounds.top),
      );
      final overlapRatio = overlap / math.min(rect.height, lineBounds.height);
      if (overlapRatio > bestOverlapRatio) {
        bestOverlapRatio = overlapRatio;
        bestLineIndex = index;
      }
    }
    if (bestLineIndex < 0) {
      grouped.add([region]);
      bounds.add(rect);
    } else {
      grouped[bestLineIndex].add(region);
      bounds[bestLineIndex] = bounds[bestLineIndex].expandToInclude(rect);
    }
  }
  final lines = <_WordGeometryLine>[
    for (var index = 0; index < grouped.length; index++)
      _WordGeometryLine(words: grouped[index], bounds: bounds[index]),
  ];
  lines.sort((a, b) => a.bounds.center.dy.compareTo(b.bounds.center.dy));
  return lines;
}

WordKey? _resolveWordAtCanonicalPoint(
  List<_WordGeometryLine> lines,
  Offset point,
) {
  for (final line in lines) {
    for (final word in line.words) {
      if (word.bounds.rect.contains(point)) return word.key;
    }
  }
  if (lines.isEmpty) return null;

  _WordGeometryLine? closestLine;
  var closestVerticalDistance = double.infinity;
  var closestCenterDistance = double.infinity;
  for (final line in lines) {
    final verticalDistance = _distanceToSpan(
      point.dy,
      line.bounds.top,
      line.bounds.bottom,
    );
    final centerDistance = (point.dy - line.bounds.center.dy).abs();
    if (verticalDistance < closestVerticalDistance ||
        (verticalDistance == closestVerticalDistance &&
            centerDistance < closestCenterDistance)) {
      closestLine = line;
      closestVerticalDistance = verticalDistance;
      closestCenterDistance = centerDistance;
    }
  }

  WordKey? closestWord;
  var closestHorizontalDistance = double.infinity;
  var closestWordCenterDistance = double.infinity;
  for (final word in closestLine!.words) {
    final rect = word.bounds.rect;
    final horizontalDistance = _distanceToSpan(point.dx, rect.left, rect.right);
    final centerDistance = (point.dx - rect.center.dx).abs();
    if (horizontalDistance < closestHorizontalDistance ||
        (horizontalDistance == closestHorizontalDistance &&
            centerDistance < closestWordCenterDistance)) {
      closestWord = word.key;
      closestHorizontalDistance = horizontalDistance;
      closestWordCenterDistance = centerDistance;
    }
  }
  return closestWord;
}

double _distanceToSpan(double value, double start, double end) {
  if (value < start) return start - value;
  if (value > end) return value - end;
  return 0;
}

List<AyahKey> _canonicalPageAyahs(QpcPageGeometry geometry) {
  final ayahs = <AyahKey>{
    for (final region in geometry.ayahRegions) region.key,
    for (final region in geometry.wordRegions) region.key.ayahKey,
    for (final region in geometry.ayahMarkerRegions) region.key,
  }.toList()..sort();
  return List<AyahKey>.unmodifiable(ayahs);
}

Future<int?> _resolveJuzNumber(
  QuranRepository repository,
  AyahKey anchor,
) async {
  final juzs = await repository.getJuzs();
  QuranJuz? current;
  for (final juz in juzs) {
    if (juz.startsAt.compareTo(anchor) <= 0 &&
        (current == null || juz.startsAt.compareTo(current.startsAt) > 0)) {
      current = juz;
    }
  }
  return current?.number;
}

Future<int?> _resolveRubNumber(
  QuranRepository repository,
  AyahKey anchor,
) async {
  final rubs = await repository.getRubElHizbs();
  QuranRubElHizb? current;
  for (final rub in rubs) {
    if (rub.startsAt.compareTo(anchor) <= 0 &&
        (current == null || rub.startsAt.compareTo(current.startsAt) > 0)) {
      current = rub;
    }
  }
  return current?.number;
}

final class _QuranFloatingToolsMenu extends StatelessWidget {
  const _QuranFloatingToolsMenu({
    required this.buttonKey,
    required this.menuKey,
    required this.open,
    required this.wordMeaningsEnabled,
    required this.tafsirAvailable,
    required this.translationAvailable,
    required this.wordMeaningsAvailable,
    required this.searchAvailable,
    required this.quickJumpAvailable,
    required this.onToggle,
    required this.pageBookmarked,
    required this.onOpenIndex,
    required this.onTogglePageBookmark,
    required this.onHighlight,
    required this.onTafsir,
    required this.onTranslation,
    required this.onWordMeanings,
    required this.onTajweed,
    required this.onSearch,
    required this.onQuickJump,
    this.onTasmee,
  });

  final GlobalKey buttonKey;
  final GlobalKey menuKey;
  final bool open;
  final bool wordMeaningsEnabled;
  final bool tafsirAvailable;
  final bool translationAvailable;
  final bool wordMeaningsAvailable;
  final bool searchAvailable;
  final bool quickJumpAvailable;
  final VoidCallback onToggle;
  final bool pageBookmarked;
  final VoidCallback onOpenIndex;
  final VoidCallback onTogglePageBookmark;
  final VoidCallback onHighlight;
  final VoidCallback onTafsir;
  final VoidCallback onTranslation;
  final VoidCallback onWordMeanings;
  final VoidCallback onTajweed;
  final VoidCallback onSearch;
  final VoidCallback onQuickJump;
  final VoidCallback? onTasmee;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final chromeColor = _quranReaderChromeColor(context);
    final railColor = Color.alphaBlend(
      colors.primary.withValues(alpha: dark ? .18 : .09),
      colors.surfaceElevated.withValues(alpha: dark ? .94 : .92),
    );
    final duration = MediaQuery.of(context).disableAnimations
        ? Duration.zero
        : const Duration(milliseconds: 170);
    Widget reveal(Widget child) => AnimatedSwitcher(
      duration: duration,
      switchInCurve: Curves.easeOutCubic,
      switchOutCurve: Curves.easeInCubic,
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: .96, end: 1).animate(animation),
          alignment: Alignment.topLeft,
          child: child,
        ),
      ),
      child: child,
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: SizedBox(
        width: 56,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final maxRailHeight = math.max(0.0, constraints.maxHeight - 56);
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned(
                  top: 0,
                  left: 0,
                  child: SizedBox.square(
                    key: buttonKey,
                    dimension: 48,
                    child: Semantics(
                      button: true,
                      toggled: open,
                      label: open ? 'إغلاق أدوات المصحف' : 'فتح أدوات المصحف',
                      child: Material(
                        key: const ValueKey('quran-floating-tools-button'),
                        color: chromeColor,
                        elevation: 2,
                        shadowColor: Colors.black26,
                        shape: const CircleBorder(),
                        child: IconButton(
                          tooltip: open ? 'إغلاق الأدوات' : 'أدوات المصحف',
                          onPressed: onToggle,
                          icon: AnimatedSwitcher(
                            duration: duration,
                            child: Icon(
                              open ? Icons.close_rounded : Icons.tune_rounded,
                              key: ValueKey(open),
                              color: colors.onPrimary,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  top: 56,
                  left: 0,
                  width: 56,
                  child: reveal(
                    open
                        ? ConstrainedBox(
                            key: const ValueKey('quran-floating-tools-rail'),
                            constraints: BoxConstraints(
                              maxHeight: maxRailHeight,
                            ),
                            child: Material(
                              key: menuKey,
                              color: railColor,
                              elevation: 2,
                              shadowColor: Colors.black12,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(28),
                                side: BorderSide(
                                  color: colors.outline.withValues(alpha: .55),
                                ),
                              ),
                              clipBehavior: Clip.antiAlias,
                              child: ListView(
                                key: const ValueKey(
                                  'quran-floating-tools-list',
                                ),
                                shrinkWrap: true,
                                padding: const EdgeInsets.symmetric(
                                  vertical: 5,
                                ),
                                children: [
                                  _FloatingToolsItem(
                                    icon: Icons.menu_book_outlined,
                                    label: 'فهرس القرآن',
                                    onTap: onOpenIndex,
                                  ),
                                  _FloatingToolsItem(
                                    icon: pageBookmarked
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    label: 'حفظ علامة',
                                    toggled: pageBookmarked,
                                    onTap: onTogglePageBookmark,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.edit_outlined,
                                    label: 'تمييز',
                                    onTap: onHighlight,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.auto_stories_outlined,
                                    label: 'تفسير',
                                    onTap: tafsirAvailable ? onTafsir : null,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.translate_rounded,
                                    label: 'ترجمة',
                                    onTap: translationAvailable
                                        ? onTranslation
                                        : null,
                                  ),
                                  _FloatingToolsItem(
                                    key: const ValueKey(
                                      'quran-word-meanings-toggle',
                                    ),
                                    icon: wordMeaningsEnabled
                                        ? Icons.library_books_rounded
                                        : Icons.library_books_outlined,
                                    label: 'معاني الكلمات',
                                    state: wordMeaningsAvailable
                                        ? wordMeaningsEnabled
                                              ? 'مفعّلة'
                                              : 'غير مفعّلة'
                                        : 'قريبًا',
                                    toggled: wordMeaningsEnabled,
                                    onTap: wordMeaningsAvailable
                                        ? onWordMeanings
                                        : null,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.text_fields_rounded,
                                    label: 'أحكام التجويد',
                                    onTap: onTajweed,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.search_rounded,
                                    label: 'البحث',
                                    state: searchAvailable ? null : 'قريبًا',
                                    onTap: searchAvailable ? onSearch : null,
                                  ),
                                  _FloatingToolsItem(
                                    icon: Icons.near_me_outlined,
                                    label: 'الانتقال السريع',
                                    state: quickJumpAvailable ? null : 'قريبًا',
                                    onTap: quickJumpAvailable
                                        ? onQuickJump
                                        : null,
                                  ),
                                  const _FloatingToolsItem(
                                    icon: Icons.volunteer_activism_outlined,
                                    label: 'دعاء ختم القرآن',
                                    state: 'قريبًا',
                                  ),
                                  if (onTasmee != null)
                                    _FloatingToolsItem(
                                      icon: Icons.mic_none,
                                      label: 'التسميع التجريبي',
                                      onTap: onTasmee,
                                    ),
                                ],
                              ),
                            ),
                          )
                        : const SizedBox.shrink(
                            key: ValueKey('quran-floating-tools-closed'),
                          ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

final class _TajweedColorGuideDialog extends StatelessWidget {
  const _TajweedColorGuideDialog();

  // QCF V4 Light Color Key:
  // https://api-docs.quran.foundation/docs/tutorials/fonts/font-rendering/#color-key
  static const _entries = <_TajweedColorGuideEntry>[
    _TajweedColorGuideEntry(
      color: Color(0xFFB50000),
      name: 'المد اللازم',
      description: 'يُمد ست حركات.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFFF40000),
      name: 'المد الواجب المتصل',
      description: 'حرف مد وبعده همزة في نفس الكلمة؛ يُمد 4–5 حركات.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFFFF7B00),
      name: 'المد الجائز المنفصل',
      description:
          'حرف مد وبعده همزة في كلمة أخرى؛ يُمد 2 أو 4 أو 6 حركات '
          'بحسب قواعد القراءة المطبقة.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFFCE9E00),
      name: 'المد الطبيعي',
      description: 'يُمد حركتين دون سبب إضافي.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFF09B000),
      name: 'الغنة والإخفاء',
      description: 'صوت أنفي يُراعى عند مواضع الغنة والإخفاء.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFF2FADFF),
      name: 'القلقلة',
      description: 'اهتزاز صوت أحد حروف «قطب جد» عند سكونه.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFF3F48E6),
      name: 'التفخيم',
      description: 'تغليظ صوت الحرف عند النطق به.',
    ),
    _TajweedColorGuideEntry(
      color: Color(0xFFA5A5A5),
      name: 'الحروف غير المنطوقة',
      description: 'حروف تظهر في الرسم ولا تُنطق في الموضع المحدد.',
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final screenSize = MediaQuery.sizeOf(context);
    final textTheme = Theme.of(context).textTheme;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Dialog(
        key: const ValueKey('quran-tajweed-guide-dialog'),
        insetPadding: EdgeInsets.symmetric(
          horizontal: screenSize.width * .05,
          vertical: 24,
        ),
        elevation: 10,
        shadowColor: Colors.black38,
        backgroundColor: colors.surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(24),
          side: BorderSide(color: colors.outline.withValues(alpha: .55)),
        ),
        clipBehavior: Clip.antiAlias,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: 520,
            maxHeight: screenSize.height * .82,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.fromSTEB(20, 12, 8, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'دليل ألوان التجويد',
                        key: const ValueKey('quran-tajweed-guide-title'),
                        style: textTheme.titleLarge?.copyWith(
                          color: colors.textPrimary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    IconButton(
                      key: const ValueKey('quran-tajweed-guide-close'),
                      tooltip: 'إغلاق',
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close_rounded),
                      color: colors.textPrimary,
                    ),
                  ],
                ),
              ),
              Divider(height: 1, color: colors.outline.withValues(alpha: .4)),
              Flexible(
                child: ListView.separated(
                  key: const ValueKey('quran-tajweed-guide-list'),
                  shrinkWrap: true,
                  padding: const EdgeInsets.fromLTRB(18, 12, 18, 16),
                  itemCount: _entries.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) {
                    final entry = _entries[index];
                    return Semantics(
                      label: '${entry.name}، ${entry.description}',
                      child: Row(
                        key: ValueKey('quran-tajweed-guide-entry-$index'),
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            key: ValueKey('quran-tajweed-guide-color-$index'),
                            width: 20,
                            height: 20,
                            margin: const EdgeInsets.only(top: 2),
                            decoration: BoxDecoration(
                              color: entry.color,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: Colors.black.withValues(alpha: .12),
                              ),
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  entry.name,
                                  style: textTheme.titleSmall?.copyWith(
                                    color: colors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  entry.description,
                                  style: textTheme.bodySmall?.copyWith(
                                    color: colors.textSecondary,
                                    height: 1.45,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

final class _TajweedColorGuideEntry {
  const _TajweedColorGuideEntry({
    required this.color,
    required this.name,
    required this.description,
  });

  final Color color;
  final String name;
  final String description;
}

final class _FloatingToolsItem extends StatelessWidget {
  const _FloatingToolsItem({
    required this.icon,
    required this.label,
    this.state,
    this.toggled = false,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final String? state;
  final bool toggled;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final enabled = onTap != null;
    final semanticLabel = state == null ? label : '$label، $state';
    return Tooltip(
      message: semanticLabel,
      triggerMode: TooltipTriggerMode.longPress,
      child: Semantics(
        button: true,
        enabled: enabled,
        toggled: toggled,
        label: semanticLabel,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
          child: Material(
            color: colors.surface.withValues(alpha: enabled ? .94 : .72),
            elevation: enabled ? 1 : 0,
            shadowColor: Colors.black12,
            shape: CircleBorder(
              side: BorderSide(
                color: colors.outline.withValues(alpha: enabled ? .7 : .4),
              ),
            ),
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              child: SizedBox.square(
                dimension: 42,
                child: Icon(
                  icon,
                  size: 21,
                  color: enabled
                      ? colors.primary
                      : colors.textSecondary.withValues(alpha: .62),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

@visibleForTesting
final class QuranReaderPrimaryAudioBar extends StatelessWidget {
  const QuranReaderPrimaryAudioBar({
    required this.reciterName,
    required this.reciterEnabled,
    required this.loading,
    required this.playing,
    required this.playbackActive,
    required this.currentTitle,
    required this.currentSubtitle,
    required this.canPrevious,
    required this.canNext,
    required this.onMediaInfo,
    required this.onPlay,
    required this.onStop,
    required this.onPrevious,
    required this.onNext,
  });

  final String reciterName;
  final bool reciterEnabled;
  final bool loading;
  final bool playing;
  final bool playbackActive;
  final String? currentTitle;
  final String? currentSubtitle;
  final bool canPrevious;
  final bool canNext;
  final Future<void> Function() onMediaInfo;
  final VoidCallback onPlay;
  final VoidCallback onStop;
  final VoidCallback onPrevious;
  final VoidCallback onNext;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.fromLTRB(12, 0, 12, 10),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Material(
            key: const ValueKey('quran-bottom-surface'),
            color: _quranReaderChromeColor(context),
            elevation: 7,
            shadowColor: Colors.black38,
            borderRadius: BorderRadius.circular(24),
            child: Container(
              key: const ValueKey('quran-reader-unified-audio-bar'),
              height: 66,
              padding: const EdgeInsets.symmetric(horizontal: 8),
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(24),
                border: Border.all(
                  color: colors.accent.withValues(alpha: dark ? .54 : .4),
                ),
              ),
              child: Row(
                children: [
                  Expanded(
                    child: _GuardedPrimaryMediaInfo(
                      key: const ValueKey('quran-primary-reciter'),
                      enabled: reciterEnabled,
                      onTap: onMediaInfo,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        child: Row(
                          children: [
                            if (!playbackActive) ...[
                              CircleAvatar(
                                radius: 17,
                                backgroundColor: colors.onPrimary.withValues(
                                  alpha: .14,
                                ),
                                child: Icon(
                                  Icons.record_voice_over_rounded,
                                  size: 19,
                                  color: colors.onPrimary,
                                ),
                              ),
                              const SizedBox(width: 7),
                            ],
                            Expanded(
                              child: playbackActive
                                  ? Column(
                                      mainAxisAlignment:
                                          MainAxisAlignment.center,
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          currentTitle ?? reciterName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.onPrimary,
                                            fontFamily: AppFonts.thmanyahSans,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        Text(
                                          currentSubtitle ?? reciterName,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            color: colors.onPrimary.withValues(
                                              alpha: .82,
                                            ),
                                            fontFamily: AppFonts.thmanyahSans,
                                            fontSize: 10.5,
                                          ),
                                        ),
                                      ],
                                    )
                                  : Text(
                                      reciterName,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: colors.onPrimary,
                                        fontFamily: AppFonts.thmanyahSans,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                            ),
                            if (!playbackActive)
                              Icon(
                                Icons.expand_more_rounded,
                                size: 19,
                                color: colors.onPrimary,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ),
                  if (playbackActive)
                    _CompactAudioIcon(
                      key: const ValueKey('quran-primary-previous'),
                      label: 'السابق',
                      icon: Icons.skip_previous_rounded,
                      onPressed: canPrevious ? onPrevious : null,
                    ),
                  SizedBox(width: playbackActive ? 2 : 8),
                  Semantics(
                    button: true,
                    label: loading
                        ? 'إلغاء التجهيز'
                        : playing
                        ? 'إيقاف مؤقت'
                        : 'تشغيل',
                    child: IconButton.filled(
                      key: const ValueKey('quran-primary-play'),
                      onPressed: onPlay,
                      style: IconButton.styleFrom(
                        minimumSize: Size.square(playbackActive ? 48 : 54),
                        backgroundColor: colors.surface,
                        foregroundColor: colors.primary,
                      ),
                      icon: loading
                          ? SizedBox.square(
                              dimension: 21,
                              child: CircularProgressIndicator(
                                strokeWidth: 2.4,
                                color: colors.primary,
                              ),
                            )
                          : Icon(
                              playing
                                  ? Icons.pause_rounded
                                  : Icons.play_arrow_rounded,
                              size: 31,
                            ),
                    ),
                  ),
                  if (playbackActive)
                    _CompactAudioIcon(
                      key: const ValueKey('quran-primary-next'),
                      label: 'التالي',
                      icon: Icons.skip_next_rounded,
                      onPressed: canNext ? onNext : null,
                    ),
                  if (playbackActive)
                    _CompactAudioIcon(
                      key: const ValueKey('quran-primary-stop'),
                      label: 'إيقاف',
                      icon: Icons.stop_rounded,
                      onPressed: onStop,
                    ),
                  const SizedBox(width: 4),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _GuardedPrimaryMediaInfo extends StatefulWidget {
  const _GuardedPrimaryMediaInfo({
    required this.enabled,
    required this.onTap,
    required this.child,
    super.key,
  });

  final bool enabled;
  final Future<void> Function() onTap;
  final Widget child;

  @override
  State<_GuardedPrimaryMediaInfo> createState() =>
      _GuardedPrimaryMediaInfoState();
}

final class _GuardedPrimaryMediaInfoState
    extends State<_GuardedPrimaryMediaInfo> {
  bool _opening = false;

  Future<void> _handleTap() async {
    if (_opening || !widget.enabled) return;
    _opening = true;
    try {
      await widget.onTap();
    } finally {
      _opening = false;
    }
  }

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: widget.enabled ? _handleTap : null,
    borderRadius: BorderRadius.circular(18),
    child: widget.child,
  );
}

final class _CompactAudioIcon extends StatelessWidget {
  const _CompactAudioIcon({
    required this.label,
    required this.icon,
    required this.onPressed,
    super.key,
  });
  final String label;
  final IconData icon;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    enabled: onPressed != null,
    label: label,
    child: IconButton(
      onPressed: onPressed,
      constraints: const BoxConstraints.tightFor(width: 40, height: 48),
      padding: EdgeInsets.zero,
      icon: Icon(icon, color: context.appColors.onPrimary, size: 23),
    ),
  );
}

// Kept as a migration reference until the legacy reader chrome is removed.
// ignore: unused_element
final class _MushafTopToolbar extends StatelessWidget {
  const _MushafTopToolbar({
    required this.surahName,
    required this.pageNumber,
    required this.pageBookmarked,
    required this.ribbonPage,
    required this.audioAvailable,
    required this.listening,
    required this.onOpenIndex,
    required this.onTogglePageBookmark,
    required this.onPlaceRibbon,
    required this.onOpenRibbon,
    required this.onListen,
    required this.onEnterWordHighlightMode,
    required this.onShowReaderSettings,
  });

  final String? surahName;
  final int pageNumber;
  final bool pageBookmarked;
  final int? ribbonPage;
  final bool audioAvailable;
  final bool listening;
  final VoidCallback onOpenIndex;
  final VoidCallback onTogglePageBookmark;
  final VoidCallback onPlaceRibbon;
  final VoidCallback onOpenRibbon;
  final VoidCallback onListen;
  final VoidCallback onEnterWordHighlightMode;
  final VoidCallback onShowReaderSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Material(
          color: colors.surface.withValues(alpha: .95),
          elevation: 3,
          borderRadius: BorderRadius.circular(18),
          child: SizedBox(
            height: 58,
            child: Row(
              children: [
                IconButton(
                  tooltip: 'فهرس القرآن',
                  onPressed: onOpenIndex,
                  icon: const Icon(Icons.list_alt_rounded),
                ),
                if (audioAvailable)
                  IconButton(
                    key: const ValueKey('mushaf-top-listen-action'),
                    tooltip: listening ? 'إلغاء التنزيل' : 'استماع',
                    onPressed: onListen,
                    icon: listening
                        ? const SizedBox.square(
                            dimension: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.play_arrow_rounded),
                  ),
                PopupMenuButton<String>(
                  tooltip: 'شريط المصحف',
                  icon: Icon(
                    ribbonPage == pageNumber
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_outline_rounded,
                    color: colors.accent,
                  ),
                  onSelected: (value) {
                    if (value == 'place') onPlaceRibbon();
                    if (value == 'open') onOpenRibbon();
                  },
                  itemBuilder: (_) => [
                    const PopupMenuItem(
                      value: 'place',
                      child: ListTile(
                        leading: Icon(Icons.bookmark_added_outlined),
                        title: Text('ضع الشريط هنا'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'open',
                      enabled: ribbonPage != null,
                      child: const ListTile(
                        leading: Icon(Icons.open_in_new_rounded),
                        title: Text('انتقل إلى الشريط'),
                      ),
                    ),
                  ],
                ),
                Expanded(
                  child: Text(
                    '${surahName == null ? 'المصحف' : 'سورة $surahName'} · صفحة ${ArabicNumerals.integer(pageNumber, groupThousands: false)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: pageBookmarked ? 'إزالة علامة الصفحة' : 'حفظ الصفحة',
                  onPressed: onTogglePageBookmark,
                  icon: Icon(
                    pageBookmarked
                        ? Icons.bookmark_rounded
                        : Icons.bookmark_border_rounded,
                  ),
                ),
                PopupMenuButton<String>(
                  tooltip: 'المزيد',
                  onSelected: (value) {
                    if (value == 'highlight') onEnterWordHighlightMode();
                    if (value == 'settings') onShowReaderSettings();
                  },
                  itemBuilder: (_) => const [
                    PopupMenuItem(
                      value: 'highlight',
                      child: ListTile(
                        leading: Icon(Icons.format_color_fill_outlined),
                        title: Text('تمييز الكلمات'),
                      ),
                    ),
                    PopupMenuItem(
                      value: 'settings',
                      child: ListTile(
                        leading: Icon(Icons.settings_outlined),
                        title: Text('إعدادات القراءة'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

enum _MushafToolbarMode { reading, ayahSelection, wordHighlight }

final class _MushafBottomToolbar extends StatelessWidget {
  const _MushafBottomToolbar({
    required this.mode,
    required this.surahName,
    required this.pageNumber,
    required this.juzNumber,
    required this.saving,
    required this.copying,
    required this.loadingTafsir,
    required this.loadingTranslation,
    required this.audioAvailable,
    required this.canListen,
    required this.listening,
    required this.canCancelListening,
    required this.canSaveWordSelection,
    required this.onEnterWordHighlightMode,
    required this.onCopyAyahSelection,
    required this.onShareAyahSelection,
    required this.onShowTafsirSelection,
    required this.onShowTranslationSelection,
    required this.onListenToAyahSelection,
    required this.onCancelListening,
    required this.onSaveAyahSelection,
    required this.onCancelWordHighlightMode,
    required this.onSaveWordSelection,
    required this.pageBookmarked,
    required this.onTogglePageBookmark,
    required this.onToggleAyahBookmarks,
    required this.onClearAyahSelection,
    required this.onShowReaderSettings,
  });

  final _MushafToolbarMode mode;
  final String? surahName;
  final int pageNumber;
  final int? juzNumber;
  final bool saving;
  final bool copying;
  final bool loadingTafsir;
  final bool loadingTranslation;
  final bool audioAvailable;
  final bool canListen;
  final bool listening;
  final bool canCancelListening;
  final bool canSaveWordSelection;
  final VoidCallback onEnterWordHighlightMode;
  final VoidCallback onCopyAyahSelection;
  final VoidCallback onShareAyahSelection;
  final VoidCallback onShowTafsirSelection;
  final VoidCallback onShowTranslationSelection;
  final VoidCallback onListenToAyahSelection;
  final VoidCallback onCancelListening;
  final VoidCallback onSaveAyahSelection;
  final VoidCallback onCancelWordHighlightMode;
  final VoidCallback onSaveWordSelection;
  final bool pageBookmarked;
  final VoidCallback onTogglePageBookmark;
  final VoidCallback onToggleAyahBookmarks;
  final VoidCallback onClearAyahSelection;
  final VoidCallback onShowReaderSettings;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? colors.surfaceElevated : colors.primary;
    final foreground = dark ? colors.primary : colors.onPrimary;
    final mutedForeground = dark ? colors.textSecondary : colors.onPrimaryMuted;
    final border = dark ? colors.outline : colors.accent;
    return SafeArea(
      top: false,
      minimum: const EdgeInsets.only(bottom: 12),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 520),
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {},
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: surface.withValues(alpha: dark ? .94 : .91),
                  borderRadius: BorderRadius.circular(22),
                  border: Border.all(
                    color: border.withValues(alpha: dark ? .58 : .46),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: dark ? .3 : .18),
                      blurRadius: 18,
                      offset: const Offset(0, 7),
                    ),
                  ],
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(21),
                  child: Material(
                    type: MaterialType.transparency,
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 160),
                      child: Padding(
                        key: ValueKey(mode),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: switch (mode) {
                          _MushafToolbarMode.reading => Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Padding(
                                padding: const EdgeInsets.fromLTRB(
                                  10,
                                  4,
                                  10,
                                  0,
                                ),
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        surahName == null
                                            ? 'المصحف'
                                            : 'سورة $surahName',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          color: foreground,
                                          fontFamily: AppFonts.thmanyahSans,
                                          fontSize: 12,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      'صفحة ${ArabicNumerals.integer(pageNumber, groupThousands: false)}'
                                      '${juzNumber == null ? '' : '  •  الجزء ${ArabicNumerals.integer(juzNumber!, groupThousands: false)}'}',
                                      style: TextStyle(
                                        color: mutedForeground,
                                        fontFamily: AppFonts.thmanyahSans,
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              Wrap(
                                alignment: WrapAlignment.center,
                                children: [
                                  if (audioAvailable)
                                    _MushafToolbarIconAction(
                                      key: const ValueKey(
                                        'mushaf-listen-action',
                                      ),
                                      icon: Icons.play_arrow_rounded,
                                      tooltip: listening
                                          ? canCancelListening
                                                ? 'إلغاء التنزيل'
                                                : 'جارٍ التجهيز…'
                                          : 'استماع',
                                      foreground: foreground,
                                      loading: listening,
                                      onPressed: canCancelListening
                                          ? onCancelListening
                                          : canListen && !listening
                                          ? onListenToAyahSelection
                                          : null,
                                    ),
                                  _MushafToolbarModeLabel(
                                    icon: Icons.person_outline_rounded,
                                    label: 'مشاري العفاسي',
                                    color: foreground,
                                  ),
                                  _MushafToolbarAction(
                                    icon: pageBookmarked
                                        ? Icons.bookmark_rounded
                                        : Icons.bookmark_border_rounded,
                                    label: pageBookmarked
                                        ? 'إزالة العلامة'
                                        : 'حفظ الصفحة',
                                    foreground: foreground,
                                    mutedForeground: mutedForeground,
                                    onPressed: onTogglePageBookmark,
                                  ),
                                  _MushafToolbarAction(
                                    icon: Icons.format_color_fill_outlined,
                                    label: 'تمييز',
                                    foreground: foreground,
                                    mutedForeground: mutedForeground,
                                    onPressed: onEnterWordHighlightMode,
                                  ),
                                  _MushafToolbarAction(
                                    icon: Icons.settings_outlined,
                                    label: 'إعدادات',
                                    foreground: foreground,
                                    mutedForeground: mutedForeground,
                                    onPressed: onShowReaderSettings,
                                  ),
                                ],
                              ),
                            ],
                          ),
                          _MushafToolbarMode.ayahSelection => LayoutBuilder(
                            builder: (context, constraints) {
                              final busy =
                                  saving ||
                                  copying ||
                                  loadingTafsir ||
                                  loadingTranslation;
                              final interactionBusy = busy || listening;
                              return Wrap(
                                alignment: WrapAlignment.center,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _MushafToolbarIconAction(
                                    key: const ValueKey(
                                      'mushaf-selection-save',
                                    ),
                                    icon: Icons.bookmark_add_outlined,
                                    tooltip: 'حفظ الآيات',
                                    foreground: foreground,
                                    onPressed: interactionBusy
                                        ? null
                                        : onToggleAyahBookmarks,
                                  ),
                                  _MushafToolbarIconAction(
                                    icon: Icons.copy_rounded,
                                    tooltip: 'نسخ',
                                    foreground: foreground,
                                    loading: copying,
                                    onPressed: interactionBusy
                                        ? null
                                        : onCopyAyahSelection,
                                  ),
                                  _MushafToolbarIconAction(
                                    key: const ValueKey(
                                      'mushaf-selection-share',
                                    ),
                                    icon: Icons.share_rounded,
                                    tooltip: 'مشاركة',
                                    foreground: foreground,
                                    onPressed: interactionBusy
                                        ? null
                                        : onShareAyahSelection,
                                  ),
                                  _MushafToolbarIconAction(
                                    key: const ValueKey(
                                      'mushaf-selection-highlight',
                                    ),
                                    icon: Icons.edit_note_rounded,
                                    tooltip: 'تمييز وملاحظة',
                                    foreground: foreground,
                                    loading: saving,
                                    onPressed: interactionBusy
                                        ? null
                                        : onSaveAyahSelection,
                                  ),
                                  PopupMenuButton<String>(
                                    key: const ValueKey(
                                      'mushaf-selection-more',
                                    ),
                                    tooltip: 'مزيد من إجراءات التحديد',
                                    enabled: !interactionBusy,
                                    icon: Icon(
                                      Icons.more_horiz_rounded,
                                      color: foreground,
                                    ),
                                    onSelected: (value) {
                                      if (value == 'tafsir') {
                                        onShowTafsirSelection();
                                      } else if (value == 'translation') {
                                        onShowTranslationSelection();
                                      } else if (value == 'listen') {
                                        onListenToAyahSelection();
                                      }
                                    },
                                    itemBuilder: (_) => const [
                                      PopupMenuItem(
                                        value: 'tafsir',
                                        child: ListTile(
                                          leading: Icon(
                                            Icons.auto_stories_outlined,
                                          ),
                                          title: Text('تفسير'),
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'translation',
                                        child: ListTile(
                                          leading: Icon(
                                            Icons.translate_rounded,
                                          ),
                                          title: Text('ترجمة'),
                                        ),
                                      ),
                                      PopupMenuItem(
                                        value: 'listen',
                                        child: ListTile(
                                          leading: Icon(
                                            Icons.play_arrow_rounded,
                                          ),
                                          title: Text('استماع'),
                                        ),
                                      ),
                                    ],
                                  ),
                                  _MushafToolbarIconAction(
                                    key: const ValueKey(
                                      'mushaf-selection-close',
                                    ),
                                    icon: Icons.close_rounded,
                                    tooltip: 'إغلاق شريط التحديد',
                                    foreground: foreground,
                                    onPressed: interactionBusy
                                        ? null
                                        : onClearAyahSelection,
                                  ),
                                ],
                              );
                            },
                          ),
                          _MushafToolbarMode.wordHighlight => Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              _MushafToolbarAction(
                                icon: Icons.close_rounded,
                                label: 'إلغاء',
                                foreground: foreground,
                                mutedForeground: mutedForeground,
                                onPressed: onCancelWordHighlightMode,
                              ),
                              _MushafToolbarModeLabel(
                                icon: Icons.title_rounded,
                                label: 'تمييز الكلمات',
                                color: mutedForeground,
                              ),
                              _MushafToolbarAction(
                                icon: Icons.check_rounded,
                                label: 'حفظ',
                                foreground: foreground,
                                mutedForeground: mutedForeground,
                                loading: saving,
                                onPressed: canSaveWordSelection && !saving
                                    ? onSaveWordSelection
                                    : null,
                              ),
                            ],
                          ),
                        },
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _MushafToolbarIconAction extends StatelessWidget {
  const _MushafToolbarIconAction({
    required this.icon,
    required this.tooltip,
    required this.foreground,
    required this.onPressed,
    this.loading = false,
    super.key,
  });

  final IconData icon;
  final String tooltip;
  final Color foreground;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => IconButton(
    tooltip: tooltip,
    onPressed: onPressed,
    constraints: const BoxConstraints.tightFor(width: 52, height: 48),
    icon: loading
        ? SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Icon(icon, color: foreground),
  );
}

final class _MushafToolbarAction extends StatelessWidget {
  const _MushafToolbarAction({
    required this.icon,
    required this.label,
    required this.foreground,
    required this.mutedForeground,
    required this.onPressed,
    this.loading = false,
  });

  final IconData icon;
  final String label;
  final Color foreground;
  final Color mutedForeground;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) => TextButton.icon(
    style: TextButton.styleFrom(
      foregroundColor: foreground,
      disabledForegroundColor: mutedForeground.withValues(alpha: .55),
      minimumSize: const Size(64, 48),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      textStyle: const TextStyle(
        fontFamily: AppFonts.thmanyahSans,
        fontSize: 12,
        fontWeight: FontWeight.w700,
      ),
    ),
    onPressed: onPressed,
    icon: loading
        ? SizedBox.square(
            dimension: 18,
            child: CircularProgressIndicator(strokeWidth: 2, color: foreground),
          )
        : Icon(icon, size: 20),
    label: Text(label, maxLines: 1, overflow: TextOverflow.fade),
  );
}

final class _MushafToolbarModeLabel extends StatelessWidget {
  const _MushafToolbarModeLabel({
    required this.icon,
    required this.label,
    required this.color,
  });

  final IconData icon;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 8),
    child: Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(icon, size: 18, color: color),
        const SizedBox(width: 5),
        Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.fade,
          style: TextStyle(
            fontFamily: AppFonts.thmanyahSans,
            fontSize: 12,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ],
    ),
  );
}

@immutable
final class _AnnotationEdit {
  const _AnnotationEdit(this.colorId, this.highlightOpacity, this.comment);
  final QuranHighlightColorId colorId;
  final double highlightOpacity;
  final String? comment;
}

@immutable
final class _AnnotationAction {
  const _AnnotationAction(this.annotation, {required this.delete});
  final QuranAnnotation annotation;
  final bool delete;
}

Future<_AnnotationEdit?> _showAnnotationEditor(
  BuildContext context, {
  QuranHighlightColorId initialColor = QuranHighlightColorId.yellow,
  double initialOpacity = .32,
  String? initialComment,
}) => showModalBottomSheet<_AnnotationEdit>(
  context: context,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => _AnnotationEditorSheet(
    initialColor: initialColor,
    initialOpacity: initialOpacity,
    initialComment: initialComment,
  ),
);

final class _AnnotationEditorSheet extends StatefulWidget {
  const _AnnotationEditorSheet({
    required this.initialColor,
    required this.initialOpacity,
    required this.initialComment,
  });

  final QuranHighlightColorId initialColor;
  final double initialOpacity;
  final String? initialComment;

  @override
  State<_AnnotationEditorSheet> createState() => _AnnotationEditorSheetState();
}

final class _AnnotationEditorSheetState extends State<_AnnotationEditorSheet> {
  late final TextEditingController _commentController;
  late QuranHighlightColorId _selectedColor;
  late double _highlightOpacity;

  @override
  void initState() {
    super.initState();
    _commentController = TextEditingController(text: widget.initialComment);
    _selectedColor = widget.initialColor;
    _highlightOpacity = widget.initialOpacity.clamp(.12, .65);
  }

  @override
  void dispose() {
    _commentController.dispose();
    super.dispose();
  }

  void _submit() {
    final comment = _commentController.text.trim();
    final edit = _AnnotationEdit(
      _selectedColor,
      _highlightOpacity,
      comment.isEmpty ? null : comment,
    );
    Navigator.pop(context, edit);
  }

  @override
  Widget build(BuildContext context) => SafeArea(
    top: false,
    child: SingleChildScrollView(
      padding: EdgeInsets.fromLTRB(
        20,
        0,
        20,
        MediaQuery.viewInsetsOf(context).bottom + 20,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('حفظ التمييز', style: Theme.of(context).textTheme.titleMedium),
          const SizedBox(height: 16),
          const Text('اللون'),
          const SizedBox(height: 8),
          Wrap(
            spacing: 12,
            runSpacing: 8,
            children: [
              for (final color in QuranHighlightColorId.values)
                Semantics(
                  button: true,
                  selected: _selectedColor == color,
                  label: _highlightColorLabel(color),
                  child: InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => setState(() => _selectedColor = color),
                    child: SizedBox.square(
                      dimension: 48,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          shape: BoxShape.circle,
                          color: _highlightColor(color),
                          border: Border.all(
                            color: _selectedColor == color
                                ? Theme.of(context).colorScheme.onSurface
                                : Colors.transparent,
                            width: 2,
                          ),
                        ),
                        child: _selectedColor == color
                            ? const Icon(Icons.check_rounded)
                            : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          Text('شدة التمييز: ${(_highlightOpacity * 100).round()}٪'),
          Slider(
            value: _highlightOpacity,
            min: .12,
            max: .65,
            divisions: 53,
            label: '${(_highlightOpacity * 100).round()}٪',
            onChanged: (value) => setState(() => _highlightOpacity = value),
          ),
          const SizedBox(height: 8),
          TextField(
            controller: _commentController,
            maxLength: 500,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'تعليق خاص (اختياري)',
              helperText: 'يُحفظ محليًا على هذا الجهاز فقط.',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 8),
          FilledButton(onPressed: _submit, child: const Text('حفظ')),
        ],
      ),
    ),
  );
}

Color _highlightColor(QuranHighlightColorId color) => switch (color) {
  QuranHighlightColorId.yellow => const Color(0xFFF5E59B),
  QuranHighlightColorId.green => const Color(0xFFBBDDC2),
  QuranHighlightColorId.pink => const Color(0xFFEFC6D4),
  QuranHighlightColorId.blue => const Color(0xFFC9DDF2),
  QuranHighlightColorId.purple => const Color(0xFFDDD0F1),
};

String _highlightColorLabel(QuranHighlightColorId color) => switch (color) {
  QuranHighlightColorId.yellow => 'أصفر',
  QuranHighlightColorId.green => 'أخضر',
  QuranHighlightColorId.pink => 'وردي',
  QuranHighlightColorId.blue => 'أزرق',
  QuranHighlightColorId.purple => 'بنفسجي',
};

final class _QpcMessage extends StatelessWidget {
  const _QpcMessage(this.message);
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(24),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );
}

/// Owns its [TextEditingController] so it is disposed with the dialog
/// route (after the exit animation), not when the dialog future resolves.
class _BookmarkTitleDialog extends StatefulWidget {
  const _BookmarkTitleDialog({required this.cancelValue});

  final String cancelValue;

  @override
  State<_BookmarkTitleDialog> createState() => _BookmarkTitleDialogState();
}

class _BookmarkTitleDialogState extends State<_BookmarkTitleDialog> {
  final TextEditingController _controller = TextEditingController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: const Text('اسم الحفظ'),
    content: TextField(
      key: const ValueKey('quran-bookmark-title'),
      controller: _controller,
      maxLength: 80,
      autofocus: true,
      decoration: const InputDecoration(
        hintText: 'اختياري — يُعرض المرجع إن تُرك فارغًا',
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context, widget.cancelValue),
        child: const Text('إلغاء'),
      ),
      FilledButton(
        onPressed: () => Navigator.pop(context, _controller.text.trim()),
        child: const Text('حفظ'),
      ),
    ],
  );
}
