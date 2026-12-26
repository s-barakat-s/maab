import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_tajweed_pack_source.dart';
import 'package:tasbeh/features/quran/application/quran_build_mode.dart';
import 'package:tasbeh/features/quran/application/text/quran_copy_text_provider.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/application/text/quran_text_mode_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/qpc_v4_tajweed_pack.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_tajweed_reader.dart';
import 'package:tasbeh/features/quran/presentation/quran_listening_sheets.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_word_meaning_popup.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';
import 'package:tasbeh/features/quran/debug/tasmee_debug_screen.dart';

enum QuranReadingMode { paper, text }

bool quranPrototypeAudioEnabled({
  required bool isReleaseMode,
  bool privateQuranQa = false,
}) => !isReleaseMode || privateQuranQa;

final class QpcV4QuranPaperReaderScreen extends StatelessWidget {
  const QpcV4QuranPaperReaderScreen({
    required this.source,
    required this.manifest,
    required this.initialPageNumber,
    this.initialAyahKey,
    this.activeReferenceId,
    this.repository,
    this.copyTextProvider,
    this.tafsirProvider,
    this.translationController,
    this.audioAction,
    this.annotationStore,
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
  final QuranAyahAudioAction? audioAction;
  final QuranAnnotationStore? annotationStore;
  final bool trackReadingProgress;
  final VoidCallback? onOpenIndex;
  final VoidCallback? onOpenSearch;
  final Future<QuranNavigationTarget?> Function()? onRequestQuickJump;

  @override
  Widget build(BuildContext context) {
    final resolvedAudioAction =
        quranPrototypeAudioEnabled(
          isReleaseMode: kReleaseMode,
          privateQuranQa: isPrivateQuranQaBuild,
        )
        ? audioAction ?? QuranAudioRuntime.instance
        : null;
    return Scaffold(
      body: QpcV4TajweedReader(
        source: source,
        manifest: manifest,
        initialPageNumber: initialPageNumber,
        initialAyahKey: initialAyahKey,
        activeReferenceId: activeReferenceId,
        repository: repository,
        copyTextProvider: copyTextProvider,
        tafsirProvider: tafsirProvider,
        translationController: translationController,
        audioAction: resolvedAudioAction,
        annotationStore: annotationStore,
        trackReadingProgress: trackReadingProgress,
        onOpenIndex: onOpenIndex,
        onOpenSearch: onOpenSearch,
        onRequestQuickJump: onRequestQuickJump,
      ),
    );
  }
}

final class QuranReaderScreen extends StatefulWidget {
  const QuranReaderScreen({
    required this.repository,
    required this.target,
    this.qpcPackSource,
    this.qpcPackManifest,
    this.copyTextProvider,
    this.tafsirProvider,
    this.translationController,
    this.audioAction,
    this.annotationStore,
    this.activeReferenceId,
    this.trackReadingProgress = true,
    this.initialMode = QuranReadingMode.paper,
    this.onOpenIndex,
    this.onOpenSearch,
    this.onRequestQuickJump,
    super.key,
  });

  final QuranRepository repository;
  final QuranNavigationTarget target;
  final QpcV4TajweedPackSource? qpcPackSource;
  final QpcV4TajweedManifest? qpcPackManifest;
  final QuranCopyTextProvider? copyTextProvider;
  final QuranTafsirProvider? tafsirProvider;
  final QuranTranslationController? translationController;
  final QuranAyahAudioAction? audioAction;
  final QuranAnnotationStore? annotationStore;
  final String? activeReferenceId;
  final bool trackReadingProgress;
  final QuranReadingMode initialMode;
  final VoidCallback? onOpenIndex;
  final VoidCallback? onOpenSearch;
  final Future<QuranNavigationTarget?> Function()? onRequestQuickJump;

  @override
  State<QuranReaderScreen> createState() => _QuranReaderScreenState();
}

class _QuranReaderScreenState extends State<QuranReaderScreen> {
  late final QuranTextModeController _textMode;
  late final QuranAyahAudioAction? _audioAction;
  late QuranReadingMode _mode;
  bool _wordMeaningsEnabled = false;

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
    _wordMeaningsEnabled =
        AppPreferencesRepository.instance.value.quranWordMeaningsEnabled;
    _audioAction =
        quranPrototypeAudioEnabled(
          isReleaseMode: kReleaseMode,
          privateQuranQa: isPrivateQuranQaBuild,
        )
        ? widget.audioAction ?? QuranAudioRuntime.instance
        : null;
    _textMode = QuranTextModeController(widget.repository)
      ..loadSurah(
        widget.target.ayahKey.surahNumber,
        target: widget.target.ayahKey,
      ).ignore();
    unawaited(_initializeReaderPreferences());
  }

  Future<void> _initializeReaderPreferences() async {
    final preferences = AppPreferencesRepository.instance;
    await preferences.initialize();
    if (!mounted) return;
    setState(() {
      _wordMeaningsEnabled = preferences.value.quranWordMeaningsEnabled;
    });
  }

  void _setWordMeaningsEnabled(bool enabled) {
    if (_wordMeaningsEnabled == enabled) return;
    setState(() => _wordMeaningsEnabled = enabled);
    unawaited(
      AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(enabled),
    );
  }

  @override
  void dispose() {
    _textMode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_mode == QuranReadingMode.paper &&
        widget.qpcPackSource != null &&
        widget.qpcPackManifest != null) {
      return Scaffold(
        body: QpcV4TajweedReader(
          source: widget.qpcPackSource!,
          manifest: widget.qpcPackManifest!,
          initialPageNumber: widget.target.pageKey.pageNumber,
          initialAyahKey: widget.target.ayahKey,
          repository: widget.repository,
          copyTextProvider: widget.copyTextProvider,
          tafsirProvider: widget.tafsirProvider,
          translationController: widget.translationController,
          audioAction: _audioAction,
          annotationStore: widget.annotationStore,
          activeReferenceId: widget.activeReferenceId,
          trackReadingProgress: widget.trackReadingProgress,
          onOpenIndex: widget.onOpenIndex,
          onOpenSearch: widget.onOpenSearch,
          onRequestQuickJump: widget.onRequestQuickJump,
        ),
      );
    }
    return Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        systemOverlayStyle: Theme.of(context).brightness == Brightness.dark
            ? SystemUiOverlayStyle.light
            : SystemUiOverlayStyle.dark,
        title: AnimatedBuilder(
          animation: _textMode,
          builder: (context, _) => Text(
            _textMode.surah?.nameArabic ?? 'القرآن الكريم',
            style: const TextStyle(fontFamily: AppFonts.thmanyahSans),
          ),
        ),
        actions: [
          if (tasmeeDebugEnabled)
            IconButton(
              tooltip: 'التسميع التجريبي',
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => TasmeeDebugScreen(
                    repository: widget.repository,
                    start: widget.target.ayahKey,
                  ),
                ),
              ),
              icon: const Icon(Icons.mic_none_rounded),
            ),
          _WordMeaningsAppBarAction(
            enabled: _wordMeaningsEnabled,
            onChanged: _setWordMeaningsEnabled,
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _mode == QuranReadingMode.paper
            ? _PaperPendingView(target: widget.target)
            : _TextModeView(
                controller: _textMode,
                repository: widget.repository,
                audioAction: _audioAction,
                tafsirProvider: widget.tafsirProvider,
                wordMeaningsEnabled: _wordMeaningsEnabled,
              ),
      ),
    );
  }
}

final class _PaperPendingView extends StatelessWidget {
  const _PaperPendingView({required this.target});

  final QuranNavigationTarget target;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Center(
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
              children: [
                Icon(Icons.menu_book_outlined, size: 48, color: colors.primary),
                const SizedBox(height: 16),
                Text(
                  'المصحف الدلالي محدد تقنيًا',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                    color: colors.textPrimary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  'الصفحة ${ArabicNumerals.integer(target.pageKey.pageNumber)} · '
                  'الآية ${ArabicNumerals.integer(target.ayahKey.ayahNumber)}',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'لم تُضمَّن صفحات المصحف في نسخة الإنتاج بعد. يلزم أولًا '
                  'اعتماد المصدر ومراجعة المطابقة والمراجعة المتخصصة. وضع النص '
                  'متاح من البيانات الدلالية المحلية عند اعتمادها.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    height: 1.6,
                    color: colors.textSecondary,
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

/// TASK 13 — unified ayah actions in text mode: tap selects one ayah
/// (copy / share / start a consecutive range), long-press starts the
/// range directly, tapping another ayah extends it. Copy and share use
/// the same ﴿…﴾ + [سورة …] format as the paper mushaf, with the
/// Uthmani text and tashkeel untouched and no tafsir or meaning added.
/// Sharing goes through the existing native Android share sheet
/// (MethodChannel 'maab/share', ACTION_SEND) — no new dependency.
final class _TextModeView extends StatefulWidget {
  const _TextModeView({
    required this.controller,
    required this.repository,
    required this.audioAction,
    required this.tafsirProvider,
    required this.wordMeaningsEnabled,
  });

  final QuranTextModeController controller;
  final QuranRepository repository;
  final QuranAyahAudioAction? audioAction;
  final QuranTafsirProvider? tafsirProvider;
  final bool wordMeaningsEnabled;

  @override
  State<_TextModeView> createState() => _TextModeViewState();
}

class _TextModeViewState extends State<_TextModeView> {
  static const _shareChannel = MethodChannel('maab/share');

  int? _rangeAnchor;
  int? _rangeExtent;
  bool _busy = false;

  _AyahWordsTextState? _activeMeaningPopup;

  void _activateMeaningPopup(_AyahWordsTextState state) {
    if (identical(_activeMeaningPopup, state)) return;
    final previous = _activeMeaningPopup;
    _activeMeaningPopup = state;
    previous?.dismissPopup();
  }

  void _releaseMeaningPopup(_AyahWordsTextState state) {
    if (identical(_activeMeaningPopup, state)) {
      _activeMeaningPopup = null;
    }
  }

  void _dismissMeaningPopups() {
    final active = _activeMeaningPopup;
    _activeMeaningPopup = null;
    active?.dismissPopup();
  }

  @override
  void didUpdateWidget(covariant _TextModeView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.wordMeaningsEnabled && !widget.wordMeaningsEnabled) {
      _dismissMeaningPopups();
    }
  }

  @override
  void dispose() {
    _dismissMeaningPopups();
    super.dispose();
  }

  QuranTextModeController get controller => widget.controller;
  QuranRepository get repository => widget.repository;
  QuranAyahAudioAction? get audioAction => widget.audioAction;
  QuranTafsirProvider? get tafsirProvider => widget.tafsirProvider;
  bool get wordMeaningsEnabled => widget.wordMeaningsEnabled;

  bool get _rangeMode => _rangeAnchor != null;

  (int, int)? get _range {
    final anchor = _rangeAnchor;
    final extent = _rangeExtent;
    if (anchor == null || extent == null) return null;
    return anchor <= extent ? (anchor, extent) : (extent, anchor);
  }

  bool _inRange(int ayahNumber) {
    final range = _range;
    return range != null && ayahNumber >= range.$1 && ayahNumber <= range.$2;
  }

  void _startRange(int ayahNumber) => setState(() {
    _rangeAnchor = ayahNumber;
    _rangeExtent = ayahNumber;
  });

  void _cancelRange() => setState(() {
    _rangeAnchor = null;
    _rangeExtent = null;
  });

  void _onTileTap(QuranAyah ayah) {
    if (_rangeMode) {
      setState(() => _rangeExtent = ayah.key.ayahNumber);
    } else {
      controller.selectAyah(ayah.key);
    }
  }

  List<QuranAyah> _rangeAyahs() {
    final range = _range;
    if (range == null) return const [];
    return controller.ayahs
        .where(
          (ayah) =>
              ayah.key.ayahNumber >= range.$1 &&
              ayah.key.ayahNumber <= range.$2,
        )
        .toList(growable: false);
  }

  String _formatAyahs(List<QuranAyah> ayahs) {
    final surahName = controller.surah?.nameArabic ?? '';
    final first = ArabicNumerals.integer(
      ayahs.first.key.ayahNumber,
      groupThousands: false,
    );
    final last = ArabicNumerals.integer(
      ayahs.last.key.ayahNumber,
      groupThousands: false,
    );
    final reference = first == last ? first : '$first إلى $last';
    final passage = ayahs
        .map(
          (ayah) =>
              '${ayah.textUthmani} '
              '(${ArabicNumerals.integer(ayah.key.ayahNumber, groupThousands: false)})',
        )
        .join(' ');
    return '﴿$passage﴾\n[سورة $surahName: $reference]';
  }

  Future<void> _copyAyahs(List<QuranAyah> ayahs) async {
    if (_busy || ayahs.isEmpty) return;
    setState(() => _busy = true);
    try {
      await Clipboard.setData(ClipboardData(text: _formatAyahs(ayahs)));
      if (mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(const SnackBar(content: Text('تم نسخ الآيات')));
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _shareAyahs(List<QuranAyah> ayahs) async {
    if (_busy || ayahs.isEmpty) return;
    setState(() => _busy = true);
    try {
      await _shareChannel.invokeMethod<void>('shareText', {
        'text': _formatAyahs(ayahs),
      });
    } on Object {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('تعذرت المشاركة الآن، حاول مرة أخرى.')),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _tile(QuranAyah ayah) => _AyahTile(
    ayah: ayah,
    selected: controller.selectedAyah == ayah.key,
    inRange: _inRange(ayah.key.ayahNumber),
    rangeMode: _rangeMode,
    busy: _busy,
    onTap: () => _onTileTap(ayah),
    onLongPress: () => _startRange(ayah.key.ayahNumber),
    onCopy: () => _copyAyahs([ayah]),
    onShare: () => _shareAyahs([ayah]),
    onStartRange: () => _startRange(ayah.key.ayahNumber),
    repository: repository,
    audioAction: audioAction,
    surahName: controller.surah?.nameArabic,
    tafsirProvider: tafsirProvider,
    wordMeaningsEnabled: wordMeaningsEnabled,
  );

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([controller, ?audioAction]),
    builder: (context, _) {
      if (controller.isLoading) {
        return const Center(child: CircularProgressIndicator());
      }
      if (controller.error != null) {
        return const _TextModeMessage(
          icon: Icons.error_outline_rounded,
          message: 'تعذر فتح نص السورة من المصدر المحلي.',
        );
      }
      if (controller.ayahs.isEmpty) {
        return const _TextModeMessage(
          icon: Icons.inventory_2_outlined,
          message: 'لا توجد بيانات نصية معتمدة لهذه السورة.',
        );
      }
      final targetIndex = controller.scrollTargetIndex ?? 0;
      final centerKey = ValueKey(
        'quran-text-target-${controller.scrollTarget}',
      );
      final colors = context.appColors;
      final surah = controller.surah;
      return Stack(
        children: [
          NotificationListener<ScrollStartNotification>(
            onNotification: (_) {
              _dismissMeaningPopups();
              return false;
            },
            child: CustomScrollView(
              key: PageStorageKey('quran-text-${controller.surah?.number}'),
              center: centerKey,
              keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
              slivers: [
                if (targetIndex > 0)
                  SliverList.builder(
                    itemCount: targetIndex,
                    itemBuilder: (context, index) =>
                        _tile(controller.ayahs[targetIndex - index - 1]),
                  ),
                SliverList.builder(
                  key: centerKey,
                  itemCount: controller.ayahs.length - targetIndex + 1,
                  itemBuilder: (context, index) {
                    if (index == 0) {
                      return surah == null
                          ? const SizedBox.shrink()
                          : Center(
                              child: ConstrainedBox(
                                constraints: const BoxConstraints(
                                  maxWidth: 760,
                                ),
                                child: Padding(
                                  padding: const EdgeInsets.fromLTRB(
                                    16,
                                    2,
                                    16,
                                    16,
                                  ),
                                  child: AppGlassSurface(
                                    borderRadius: BorderRadius.circular(24),
                                    level: AppGlassSurfaceLevel.reader,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 20,
                                      vertical: 16,
                                    ),
                                    child: Column(
                                      children: [
                                        Text(
                                          surah.nameArabic,
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontFamily: AppFonts.primary,
                                            fontSize: 30,
                                            height: 1.35,
                                            color: colors.primary,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Text(
                                          'سورة ${ArabicNumerals.integer(surah.number)} · '
                                          '${ArabicNumerals.integer(surah.ayahCount)} آية · '
                                          '${wordMeaningsEnabled ? 'معاني الكلمات مفعّلة · اضغط كلمة تحتها خط لعرض معناها · اضغط مطولًا على بطاقة الآية لتحديد آيات ونسخها أو مشاركتها' : 'فعّل معاني الكلمات من الأداة العلوية لعرض الكلمات المشروحة · اضغط مطولًا على بطاقة الآية لتحديد آيات ونسخها أو مشاركتها'}',
                                          textAlign: TextAlign.center,
                                          style: TextStyle(
                                            fontFamily: AppFonts.thmanyahSans,
                                            fontSize: 13.5,
                                            height: 1.55,
                                            color: colors.textSecondary,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            );
                    }
                    return _tile(controller.ayahs[targetIndex + index - 1]);
                  },
                ),
                SliverPadding(
                  padding: EdgeInsets.only(bottom: _rangeMode ? 120 : 32),
                ),
              ],
            ),
          ),
          if (_rangeMode)
            PositionedDirectional(
              start: 12,
              end: 12,
              bottom: 12,
              child: _RangeActionsBar(
                count: _rangeAyahs().length,
                busy: _busy,
                onCopy: () => _copyAyahs(_rangeAyahs()),
                onShare: () => _shareAyahs(_rangeAyahs()),
                onCancel: _cancelRange,
              ),
            ),
        ],
      );
    },
  );
}

final class _AyahTile extends StatelessWidget {
  const _AyahTile({
    required this.ayah,
    required this.selected,
    required this.inRange,
    required this.rangeMode,
    required this.busy,
    required this.onTap,
    required this.onLongPress,
    required this.onCopy,
    required this.onShare,
    required this.onStartRange,
    required this.repository,
    required this.audioAction,
    required this.surahName,
    required this.tafsirProvider,
    required this.wordMeaningsEnabled,
  });

  final QuranAyah ayah;
  final bool selected;
  final bool inRange;
  final bool rangeMode;
  final bool busy;
  final VoidCallback onTap;
  final VoidCallback onLongPress;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onStartRange;
  final QuranRepository repository;
  final QuranAyahAudioAction? audioAction;
  final String? surahName;
  final QuranTafsirProvider? tafsirProvider;
  final bool wordMeaningsEnabled;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      label:
          'الآية ${ArabicNumerals.integer(ayah.key.ayahNumber, groupThousands: false)}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 760),
            child: AppGlassSurface(
              borderRadius: BorderRadius.circular(24),
              level: AppGlassSurfaceLevel.reader,
              borderColor: selected || inRange
                  ? colors.primary
                  : colors.outline,
              backgroundColor: selected || inRange
                  ? colors.selected.withValues(alpha: .96)
                  : null,
              child: InkWell(
                borderRadius: BorderRadius.circular(24),
                onTap: onTap,
                onLongPress: onLongPress,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 18, 22, 20),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          Container(
                            constraints: const BoxConstraints(
                              minWidth: 44,
                              minHeight: 40,
                            ),
                            alignment: Alignment.center,
                            padding: const EdgeInsets.symmetric(horizontal: 12),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer,
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Text(
                              ArabicNumerals.integer(
                                ayah.key.ayahNumber,
                                groupThousands: false,
                              ),
                              style: TextStyle(
                                fontFamily: AppFonts.secondary,
                                color:
                                    colors.onPrimaryContainer ?? colors.primary,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Text(
                            'الآية ${ArabicNumerals.integer(ayah.key.ayahNumber, groupThousands: false)}',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                              color: colors.textSecondary,
                            ),
                          ),
                          if (selected || inRange) ...[
                            const Spacer(),
                            Icon(
                              Icons.check_circle_rounded,
                              size: 20,
                              color: colors.primary,
                            ),
                          ],
                        ],
                      ),
                      const SizedBox(height: 10),
                      SelectionArea(
                        child: _AyahWordsText(
                          ayah: ayah,
                          enabled: wordMeaningsEnabled,
                        ),
                      ),
                      if (selected && !rangeMode) ...[
                        const SizedBox(height: 12),
                        Divider(color: colors.outline),
                        Wrap(
                          spacing: 4,
                          children: [
                            TextButton.icon(
                              key: ValueKey(
                                'quran-copy-${ayah.key.serialize()}',
                              ),
                              onPressed: busy ? null : onCopy,
                              icon: const Icon(Icons.copy_rounded, size: 19),
                              label: const Text('نسخ'),
                              style: _actionStyle,
                            ),
                            TextButton.icon(
                              key: ValueKey(
                                'quran-share-${ayah.key.serialize()}',
                              ),
                              onPressed: busy ? null : onShare,
                              icon: const Icon(Icons.share_rounded, size: 19),
                              label: const Text('مشاركة'),
                              style: _actionStyle,
                            ),
                            TextButton.icon(
                              key: ValueKey(
                                'quran-range-${ayah.key.serialize()}',
                              ),
                              onPressed: busy ? null : onStartRange,
                              icon: const Icon(
                                Icons.checklist_rounded,
                                size: 19,
                              ),
                              label: const Text('تحديد آيات متتالية'),
                              style: _actionStyle,
                            ),
                            if (tafsirProvider != null)
                              TextButton.icon(
                                key: ValueKey(
                                  'quran-tafsir-${ayah.key.serialize()}',
                                ),
                                onPressed: busy
                                    ? null
                                    : () => Navigator.of(context).push<void>(
                                        MaterialPageRoute<void>(
                                          builder: (_) => TafsirDetailsScreen(
                                            initialAyah: ayah.key,
                                            repository: repository,
                                            tafsirProvider: tafsirProvider!,
                                          ),
                                        ),
                                      ),
                                icon: const Icon(
                                  Icons.auto_stories_outlined,
                                  size: 19,
                                ),
                                label: const Text('التفسير'),
                                style: _actionStyle,
                              ),
                          ],
                        ),
                      ],
                      if (selected && audioAction != null) ...[
                        const SizedBox(height: 12),
                        Divider(color: colors.outline),
                        const SizedBox(height: 4),
                        _AyahAudioAction(
                          ayahKey: ayah.key,
                          repository: repository,
                          action: audioAction!,
                        ),
                      ],
                    ],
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

const _actionStyle = ButtonStyle(
  minimumSize: WidgetStatePropertyAll(Size(48, 48)),
  textStyle: WidgetStatePropertyAll(
    TextStyle(fontFamily: AppFonts.thmanyahSans, fontWeight: FontWeight.w600),
  ),
);

/// Bottom bar shown while a consecutive ayah range is being selected.
final class _RangeActionsBar extends StatelessWidget {
  const _RangeActionsBar({
    required this.count,
    required this.busy,
    required this.onCopy,
    required this.onShare,
    required this.onCancel,
  });

  final int count;
  final bool busy;
  final VoidCallback onCopy;
  final VoidCallback onShare;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final dark = Theme.of(context).brightness == Brightness.dark;
    final surface = dark ? colors.surfaceElevated : colors.primary;
    final foreground = dark ? colors.primary : colors.onPrimary;
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Material(
          color: surface.withValues(alpha: dark ? .96 : .94),
          elevation: 6,
          borderRadius: BorderRadius.circular(22),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
            child: Wrap(
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 2,
              children: [
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Text(
                    count == 1
                        ? 'آية واحدة محددة · اضغط آية أخرى للتمديد'
                        : '${ArabicNumerals.integer(count, groupThousands: false)} آيات محددة',
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: foreground,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('quran-range-copy'),
                  tooltip: 'نسخ الآيات المحددة',
                  onPressed: busy ? null : onCopy,
                  icon: Icon(Icons.copy_rounded, color: foreground),
                ),
                IconButton(
                  key: const ValueKey('quran-range-share'),
                  tooltip: 'مشاركة الآيات المحددة',
                  onPressed: busy ? null : onShare,
                  icon: Icon(Icons.share_rounded, color: foreground),
                ),
                IconButton(
                  key: const ValueKey('quran-range-cancel'),
                  tooltip: 'إلغاء التحديد',
                  onPressed: busy ? null : onCancel,
                  icon: Icon(Icons.close_rounded, color: foreground),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _AyahAudioAction extends StatelessWidget {
  const _AyahAudioAction({
    required this.ayahKey,
    required this.repository,
    required this.action,
  });

  final AyahKey ayahKey;
  final QuranRepository repository;
  final QuranAyahAudioAction action;

  Future<void> _listen(BuildContext context) async {
    await prepareConsentAndPlayQuran(
      context,
      action: action,
      repository: repository,
      choice: QuranListeningChoice(
        label: 'الآية المحددة',
        request: QuranPlaybackRequest.singleAyah(ayahKey),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final isLoading = action.loadingAyah == ayahKey;
    final error = action.errorAyah == ayahKey ? action.errorMessage : null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Align(
          alignment: AlignmentDirectional.centerStart,
          child: TextButton.icon(
            key: ValueKey('quran-listen-${ayahKey.serialize()}'),
            onPressed: isLoading ? null : () => unawaited(_listen(context)),
            icon: isLoading
                ? const SizedBox.square(
                    dimension: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.play_arrow_rounded),
            label: Text(isLoading ? 'جارٍ تحميل التلاوة…' : 'استماع'),
            style: TextButton.styleFrom(
              minimumSize: const Size(48, 48),
              textStyle: const TextStyle(
                fontFamily: AppFonts.thmanyahSans,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
        if (error != null) ...[
          const SizedBox(height: 4),
          Semantics(
            liveRegion: true,
            child: Text(
              error,
              style: TextStyle(
                fontFamily: AppFonts.thmanyahSans,
                color: Theme.of(context).colorScheme.error,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

final class _TextModeMessage extends StatelessWidget {
  const _TextModeMessage({required this.icon, required this.message});

  final IconData icon;
  final String message;

  @override
  Widget build(BuildContext context) => Center(
    child: Padding(
      padding: const EdgeInsets.all(32),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 44, color: context.appColors.primary),
          const SizedBox(height: 12),
          Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              color: context.appColors.textSecondary,
            ),
          ),
        ],
      ),
    ),
  );
}

final class _WordMeaningsAppBarAction extends StatelessWidget {
  const _WordMeaningsAppBarAction({
    required this.enabled,
    required this.onChanged,
  });

  final bool enabled;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Tooltip(
      message: enabled ? 'إخفاء معاني الكلمات' : 'إظهار معاني الكلمات',
      child: Semantics(
        button: true,
        toggled: enabled,
        label: 'معاني الكلمات',
        hint: enabled ? 'اضغط لإخفاء خطوط المعاني' : 'اضغط لإظهار خطوط المعاني',
        child: IconButton(
          key: const ValueKey('quran-text-word-meanings-toggle'),
          isSelected: enabled,
          onPressed: () => onChanged(!enabled),
          style: IconButton.styleFrom(
            backgroundColor: enabled
                ? colors.primary.withValues(alpha: .12)
                : Colors.transparent,
            foregroundColor: enabled ? colors.primary : colors.textSecondary,
          ),
          icon: const Icon(Icons.auto_stories_outlined),
          selectedIcon: const Icon(Icons.auto_stories_rounded),
        ),
      ),
    );
  }
}

final class _AyahWordsText extends StatefulWidget {
  const _AyahWordsText({required this.ayah, required this.enabled});

  final QuranAyah ayah;
  final bool enabled;

  @override
  State<_AyahWordsText> createState() => _AyahWordsTextState();
}

class _AyahWordsTextState extends State<_AyahWordsText> {
  final GlobalKey _textKey = GlobalKey();
  final GlobalKey _underlineKey = GlobalKey();
  final List<TapGestureRecognizer> _recognizers = [];
  Map<int, QuranWordMeaningMatch> _matches = const {};
  OverlayEntry? _popupEntry;
  LocalHistoryEntry? _popupHistory;
  int? _selectedWord;
  int _lookupGeneration = 0;
  _TextModeViewState? _meaningPopupOwner;

  void dismissPopup() {
    if (_popupEntry != null) _dismissPopup();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final owner = context.findAncestorStateOfType<_TextModeViewState>();
    if (!identical(owner, _meaningPopupOwner)) {
      _meaningPopupOwner?._releaseMeaningPopup(this);
      _meaningPopupOwner = owner;
    }
  }

  @override
  void initState() {
    super.initState();
    if (widget.enabled) unawaited(_resolveMeanings());
  }

  @override
  void didUpdateWidget(covariant _AyahWordsText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.ayah.key != widget.ayah.key ||
        oldWidget.ayah.textUthmani != widget.ayah.textUthmani ||
        oldWidget.enabled != widget.enabled) {
      _dismissPopup();
      if (widget.enabled) {
        unawaited(_resolveMeanings());
      } else {
        _lookupGeneration++;
        _matches = const {};
      }
    }
  }

  Future<void> _resolveMeanings() async {
    final generation = ++_lookupGeneration;
    try {
      final resolved = await OfflineSerajMeaningsRepository.instance
          .resolveAyah(widget.ayah);
      if (!mounted || generation != _lookupGeneration || !widget.enabled) {
        return;
      }
      setState(() => _matches = _unambiguousWordMatches(resolved));
    } on Object {
      if (!mounted || generation != _lookupGeneration) return;
      setState(() => _matches = const {});
    }
  }

  static Map<int, QuranWordMeaningMatch> _unambiguousWordMatches(
    List<QuranWordMeaningMatch> matches,
  ) {
    final resolved = <int, QuranWordMeaningMatch>{};
    final ambiguous = <int>{};
    for (final match in matches) {
      for (
        var wordNumber = match.startWord;
        wordNumber <= match.endWord;
        wordNumber++
      ) {
        if (resolved.containsKey(wordNumber)) {
          resolved.remove(wordNumber);
          ambiguous.add(wordNumber);
        } else if (!ambiguous.contains(wordNumber)) {
          resolved[wordNumber] = match;
        }
      }
    }
    return Map.unmodifiable(resolved);
  }

  @override
  void dispose() {
    _lookupGeneration++;
    _dismissPopup();
    _meaningPopupOwner?._releaseMeaningPopup(this);
    _meaningPopupOwner = null;
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    super.dispose();
  }

  void _removePopupEntry() {
    final entry = _popupEntry;
    _popupEntry = null;
    _popupHistory = null;
    _selectedWord = null;
    entry?.remove();
    _meaningPopupOwner?._releaseMeaningPopup(this);
  }

  void _dismissPopup() {
    final history = _popupHistory;
    _popupHistory = null;
    if (history != null) {
      history.remove();
    }
    _removePopupEntry();
  }

  void _handlePopupHistoryRemoved() {
    _removePopupEntry();
  }

  void _dismissAfterOutsideTap(int selectedWord) {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _selectedWord != selectedWord || _popupEntry == null) {
        return;
      }
      _dismissPopup();
    });
  }

  RenderParagraph? _textParagraph() {
    final root = _textKey.currentContext?.findRenderObject();
    RenderParagraph? paragraph;
    void findParagraph(RenderObject child) {
      if (child is RenderParagraph) {
        paragraph = child;
        return;
      }
      if (paragraph == null) child.visitChildren(findParagraph);
    }

    if (root != null) findParagraph(root);
    return paragraph;
  }

  void _togglePopup(
    int wordNumber,
    int startOffset,
    int endOffset,
    QuranWordMeaningMatch match,
  ) {
    if (_selectedWord == wordNumber && _popupEntry != null) {
      _dismissPopup();
      return;
    }
    _dismissPopup();

    final paragraph = _textParagraph();
    final overlay = Overlay.of(context, rootOverlay: true);
    final overlayBox = overlay.context.findRenderObject();
    if (paragraph == null || overlayBox is! RenderBox) return;
    final boxes = paragraph.getBoxesForSelection(
      TextSelection(baseOffset: startOffset, extentOffset: endOffset),
    );
    if (boxes.isEmpty) return;
    final localRect = boxes.first.toRect();
    final topLeft = paragraph.localToGlobal(
      localRect.topLeft,
      ancestor: overlayBox,
    );
    final bottomRight = paragraph.localToGlobal(
      localRect.bottomRight,
      ancestor: overlayBox,
    );
    final anchorRect = Rect.fromPoints(topLeft, bottomRight);
    _meaningPopupOwner?._activateMeaningPopup(this);

    late final OverlayEntry entry;
    entry = OverlayEntry(
      builder: (_) => QuranAnchoredMeaningPopup(
        anchorRect: anchorRect,
        match: match,
        onTapOutside: () => _dismissAfterOutsideTap(wordNumber),
      ),
    );
    _popupEntry = entry;
    _selectedWord = wordNumber;
    overlay.insert(entry);
    final route = ModalRoute.of(context);
    if (route != null) {
      final history = LocalHistoryEntry(onRemove: _handlePopupHistoryRemoved);
      _popupHistory = history;
      route.addLocalHistoryEntry(history);
    }
  }

  @override
  Widget build(BuildContext context) {
    for (final recognizer in _recognizers) {
      recognizer.dispose();
    }
    _recognizers.clear();

    final colors = context.appColors;
    final underlineColor = Theme.of(context).brightness == Brightness.dark
        ? const Color(0xFFD1B878)
        : const Color(0xFFB39A62);
    final words = OfflineSerajMeaningsRepository.splitAyahWords(
      widget.ayah.textUthmani,
    );
    final spans = <TextSpan>[];
    final underlineRanges = <TextRange>[];
    var textOffset = 0;
    var wordNumber = 0;
    for (var index = 0; index < words.length; index++) {
      final word = words[index];
      // Marks between the words are shown but not counted.
      final counted = OfflineSerajMeaningsRepository.isAyahWord(word);
      if (counted) wordNumber++;
      final startOffset = textOffset;
      final endOffset = startOffset + word.length;
      final number = wordNumber;
      final match = widget.enabled && counted ? _matches[number] : null;
      GestureRecognizer? recognizer;
      if (match != null) {
        underlineRanges.add(TextRange(start: startOffset, end: endOffset));
        final tap = TapGestureRecognizer()
          ..onTap = () => _togglePopup(number, startOffset, endOffset, match);
        _recognizers.add(tap);
        recognizer = tap;
      }
      spans.add(TextSpan(text: word, recognizer: recognizer));
      textOffset = endOffset;
      if (index < words.length - 1) {
        spans.add(const TextSpan(text: ' '));
        textOffset++;
      }
    }

    return Stack(
      clipBehavior: Clip.none,
      children: [
        Text.rich(
          key: _textKey,
          TextSpan(children: spans),
          textAlign: TextAlign.justify,
          textDirection: TextDirection.rtl,
          style: TextStyle(
            fontFamily: AppFonts.quranText,
            fontSize: 27,
            height: 2.0,
            letterSpacing: 0,
            color: colors.textPrimary,
          ),
        ),
        Positioned.fill(
          child: IgnorePointer(
            child: CustomPaint(
              key: _underlineKey,
              painter: _MeaningUnderlinePainter(
                ranges: underlineRanges,
                color: underlineColor,
                paragraph: _textParagraph,
                paintBox: () =>
                    _underlineKey.currentContext?.findRenderObject()
                        as RenderBox?,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

final class _MeaningUnderlinePainter extends CustomPainter {
  const _MeaningUnderlinePainter({
    required this.ranges,
    required this.color,
    required this.paragraph,
    required this.paintBox,
  });

  final List<TextRange> ranges;
  final Color color;
  final RenderParagraph? Function() paragraph;
  final RenderBox? Function() paintBox;

  @override
  void paint(Canvas canvas, Size size) {
    final textParagraph = paragraph();
    final targetBox = paintBox();
    if (textParagraph == null || targetBox == null) return;

    final linePaint = Paint()
      ..color = color
      ..strokeWidth = 1.15
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    for (final range in ranges) {
      final boxes = textParagraph.getBoxesForSelection(
        TextSelection(baseOffset: range.start, extentOffset: range.end),
      );
      for (final box in boxes) {
        final rect = box.toRect();
        final start = targetBox.globalToLocal(
          textParagraph.localToGlobal(rect.bottomLeft),
        );
        final end = targetBox.globalToLocal(
          textParagraph.localToGlobal(rect.bottomRight),
        );
        const spacing = 2.0;
        canvas.drawLine(
          start.translate(0, spacing),
          end.translate(0, spacing),
          linePaint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MeaningUnderlinePainter oldDelegate) =>
      color != oldDelegate.color || !listEquals(ranges, oldDelegate.ranges);
}
