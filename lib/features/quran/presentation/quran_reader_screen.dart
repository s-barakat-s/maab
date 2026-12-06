import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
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
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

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
    this.initialMode = QuranReadingMode.text,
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

  @override
  void initState() {
    super.initState();
    _mode = widget.initialMode;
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
        title: AnimatedBuilder(
          animation: _textMode,
          builder: (context, _) => Text(
            _textMode.surah?.nameArabic ?? 'القرآن الكريم',
            style: const TextStyle(fontFamily: AppFonts.thmanyahSans),
          ),
        ),
      ),
      body: SafeArea(
        top: false,
        child: Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: SegmentedButton<QuranReadingMode>(
                  segments: const [
                    ButtonSegment(
                      value: QuranReadingMode.paper,
                      icon: Icon(Icons.menu_book_outlined),
                      label: Text('المصحف'),
                    ),
                    ButtonSegment(
                      value: QuranReadingMode.text,
                      icon: Icon(Icons.format_align_right_rounded),
                      label: Text('النص'),
                    ),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (selection) {
                    setState(() => _mode = selection.single);
                  },
                  style: ButtonStyle(
                    minimumSize: const WidgetStatePropertyAll(Size(0, 48)),
                    textStyle: const WidgetStatePropertyAll(
                      TextStyle(fontFamily: AppFonts.thmanyahSans),
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: _mode == QuranReadingMode.paper
                  ? widget.qpcPackSource != null &&
                            widget.qpcPackManifest != null
                        ? QpcV4TajweedReader(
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
                            trackReadingProgress: widget.trackReadingProgress,
                            onOpenIndex: widget.onOpenIndex,
                            onOpenSearch: widget.onOpenSearch,
                            onRequestQuickJump: widget.onRequestQuickJump,
                          )
                        : _PaperPendingView(target: widget.target)
                  : _TextModeView(
                      controller: _textMode,
                      repository: widget.repository,
                      audioAction: _audioAction,
                    ),
            ),
          ],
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

final class _TextModeView extends StatelessWidget {
  const _TextModeView({
    required this.controller,
    required this.repository,
    required this.audioAction,
  });

  final QuranTextModeController controller;
  final QuranRepository repository;
  final QuranAyahAudioAction? audioAction;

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
      return CustomScrollView(
        key: PageStorageKey('quran-text-${controller.surah?.number}'),
        center: centerKey,
        keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
        slivers: [
          if (targetIndex > 0)
            SliverList.builder(
              itemCount: targetIndex,
              itemBuilder: (context, index) => _AyahTile(
                ayah: controller.ayahs[targetIndex - index - 1],
                selected:
                    controller.selectedAyah ==
                    controller.ayahs[targetIndex - index - 1].key,
                onSelected: controller.selectAyah,
                repository: repository,
                audioAction: audioAction,
              ),
            ),
          SliverList.builder(
            key: centerKey,
            itemCount: controller.ayahs.length - targetIndex,
            itemBuilder: (context, index) => _AyahTile(
              ayah: controller.ayahs[targetIndex + index],
              selected:
                  controller.selectedAyah ==
                  controller.ayahs[targetIndex + index].key,
              onSelected: controller.selectAyah,
              repository: repository,
              audioAction: audioAction,
            ),
          ),
          const SliverPadding(padding: EdgeInsets.only(bottom: 32)),
        ],
      );
    },
  );
}

final class _AyahTile extends StatelessWidget {
  const _AyahTile({
    required this.ayah,
    required this.selected,
    required this.onSelected,
    required this.repository,
    required this.audioAction,
  });

  final QuranAyah ayah;
  final bool selected;
  final ValueChanged<AyahKey> onSelected;
  final QuranRepository repository;
  final QuranAyahAudioAction? audioAction;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      selected: selected,
      label:
          'الآية ${ArabicNumerals.integer(ayah.key.ayahNumber, groupThousands: false)}',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
        child: AppGlassSurface(
          borderRadius: BorderRadius.circular(20),
          level: AppGlassSurfaceLevel.reader,
          borderColor: selected ? colors.primary : colors.outline,
          backgroundColor: selected
              ? colors.selected.withValues(alpha: .96)
              : null,
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () => onSelected(ayah.key),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: Container(
                      constraints: const BoxConstraints(
                        minWidth: 48,
                        minHeight: 48,
                      ),
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Text(
                        ArabicNumerals.integer(
                          ayah.key.ayahNumber,
                          groupThousands: false,
                        ),
                        style: TextStyle(
                          fontFamily: AppFonts.outfit,
                          color: colors.onPrimaryContainer ?? colors.primary,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  SelectionArea(
                    child: Text(
                      ayah.textUthmani,
                      textAlign: TextAlign.justify,
                      textDirection: TextDirection.rtl,
                      style: TextStyle(
                        fontFamily: AppFonts.reading,
                        fontSize: 25,
                        height: 1.9,
                        color: colors.textPrimary,
                      ),
                    ),
                  ),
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
