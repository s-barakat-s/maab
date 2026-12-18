import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

final class QuranTranslationDetailsScreen extends StatefulWidget {
  const QuranTranslationDetailsScreen({
    required this.initialAyah,
    required this.repository,
    required this.translationController,
    super.key,
  });

  final AyahKey initialAyah;
  final QuranRepository repository;
  final QuranTranslationController translationController;

  @override
  State<QuranTranslationDetailsScreen> createState() =>
      _QuranTranslationDetailsScreenState();
}

final class _QuranTranslationDetailsScreenState
    extends State<QuranTranslationDetailsScreen> {
  final ScrollController _scrollController = ScrollController();
  late final Future<void> _fontLoad;
  late AyahKey _currentAyah;
  Map<int, QuranSurah> _surahs = const {};
  _TranslationPageContent? _content;
  var _loading = true;
  var _requestGeneration = 0;

  @override
  void initState() {
    super.initState();
    _currentAyah = widget.initialAyah;
    _fontLoad = KfgqpcUthmanicHafsFont.load();
    _initialize();
  }

  @override
  void dispose() {
    _requestGeneration++;
    _scrollController.dispose();
    super.dispose();
  }

  Future<void> _initialize() async {
    setState(() {
      _loading = true;
    });
    try {
      final surahs = await widget.repository.getSurahs();
      if (surahs.length != 114) {
        throw StateError('Quran Core Surah metadata is incomplete');
      }
      if (!mounted) return;
      _surahs = Map.unmodifiable({
        for (final surah in surahs) surah.number: surah,
      });
      await _loadAyah(_currentAyah, resetScroll: false);
    } on Object catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _loadAyah(AyahKey key, {bool resetScroll = true}) async {
    final generation = ++_requestGeneration;
    setState(() {
      _currentAyah = key;
      _loading = true;
      _content = null;
    });
    try {
      final values = await Future.wait<Object?>([
        widget.repository.getAyah(key),
        widget.translationController.getEntry(key),
        _fontLoad,
      ]);
      final ayah = values[0] as QuranAyah?;
      final translation = values[1] as QuranTranslationEntry?;
      final surah = _surahs[key.surahNumber];
      if (ayah?.key != key ||
          ayah!.textUthmani.isEmpty ||
          translation?.key != key ||
          translation!.translation.isEmpty ||
          surah == null) {
        throw StateError('Offline English translation is incomplete for $key');
      }
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loading = false;
        _content = _TranslationPageContent(
          ayah: ayah,
          surah: surah,
          translation: translation,
        );
      });
      if (resetScroll && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } on Object catch (_) {
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loading = false;
      });
    }
  }

  AyahKey? get _previousAyah {
    if (_currentAyah.ayahNumber > 1) {
      return AyahKey(_currentAyah.surahNumber, _currentAyah.ayahNumber - 1);
    }
    if (_currentAyah.surahNumber == 1) return null;
    final previous = _surahs[_currentAyah.surahNumber - 1];
    return previous == null
        ? null
        : AyahKey(previous.number, previous.ayahCount);
  }

  AyahKey? get _nextAyah {
    final surah = _surahs[_currentAyah.surahNumber];
    if (surah == null) return null;
    if (_currentAyah.ayahNumber < surah.ayahCount) {
      return AyahKey(_currentAyah.surahNumber, _currentAyah.ayahNumber + 1);
    }
    return _currentAyah.surahNumber == 114
        ? null
        : AyahKey(_currentAyah.surahNumber + 1, 1);
  }

  Future<void> _removeTranslation() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('إزالة الترجمة؟'),
        content: const Text(
          'سيُحذف ملف الترجمة الإنجليزية من هذا الجهاز. يمكنك تنزيله مجددًا لاحقًا.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('إزالة'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await widget.translationController.remove();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      body: Column(
        children: [
          Expanded(
            child: SafeArea(
              bottom: false,
              child: CustomScrollView(
                controller: _scrollController,
                slivers: [
                  SliverToBoxAdapter(
                    child: _TranslationHeader(
                      onBack: () => Navigator.of(context).pop(),
                      onRemove: _removeTranslation,
                    ),
                  ),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
                    sliver: SliverList.list(
                      children: [
                        if (_loading)
                          const SizedBox(
                            height: 320,
                            child: Center(child: CircularProgressIndicator()),
                          )
                        else if (_content case final content?)
                          _TranslationContent(content: content)
                        else
                          _TranslationError(onRetry: _initialize),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: _TranslationBottomActions(
              previousAyah: _previousAyah,
              nextAyah: _nextAyah,
              enabled: _surahs.isNotEmpty && !_loading,
              sourceVersion:
                  widget.translationController.metadata?.sourceVersion ??
                  widget.translationController.spec.sourceVersion,
              onNavigate: _loadAyah,
            ),
          ),
        ],
      ),
    ),
  );
}

enum _TranslationMenuAction { remove }

final class _TranslationHeader extends StatelessWidget {
  const _TranslationHeader({required this.onBack, required this.onRemove});

  final VoidCallback onBack;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    child: Row(
      children: [
        IconButton(
          onPressed: onBack,
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_forward_rounded),
        ),
        const Expanded(
          child: Text(
            'الترجمة الإنجليزية',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        PopupMenuButton<_TranslationMenuAction>(
          tooltip: 'خيارات الترجمة',
          onSelected: (action) {
            if (action == _TranslationMenuAction.remove) onRemove();
          },
          itemBuilder: (_) => const [
            PopupMenuItem<_TranslationMenuAction>(
              value: _TranslationMenuAction.remove,
              child: Row(
                children: [
                  Icon(Icons.delete_outline_rounded),
                  SizedBox(width: 10),
                  Text('إزالة الترجمة من الجهاز'),
                ],
              ),
            ),
          ],
        ),
      ],
    ),
  );
}

final class _TranslationContent extends StatelessWidget {
  const _TranslationContent({required this.content});

  final _TranslationPageContent content;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ayahNumber = ArabicNumerals.integer(
      content.ayah.key.ayahNumber,
      groupThousands: false,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outline.withValues(alpha: .45)),
            boxShadow: [
              BoxShadow(
                color: colors.primary.withValues(alpha: .06),
                blurRadius: 24,
                offset: const Offset(0, 10),
              ),
            ],
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(18, 16, 18, 18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'سورة ${content.surah.nameArabic} · الآية $ayahNumber',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleSmall?.copyWith(
                    fontFamily: AppFonts.thmanyahSans,
                    color: colors.secondary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 14),
                Divider(color: colors.divider.withValues(alpha: .55)),
                const SizedBox(height: 14),
                DecoratedBox(
                  decoration: BoxDecoration(
                    color: colors.surfaceSoft,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: UthmanicAyahText(
                      text: content.ayah.textUthmani,
                      ayahNumber: content.ayah.key.ayahNumber,
                      semanticLabel:
                          'الآية $ayahNumber: ${content.ayah.textUthmani}',
                      style: TextStyle(color: colors.textPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 20),
        DecoratedBox(
          decoration: BoxDecoration(
            color: colors.surfaceElevated,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: colors.outline.withValues(alpha: .45)),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 18, 20, 20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  textDirection: TextDirection.ltr,
                  children: [
                    Icon(
                      Icons.translate_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'English translation',
                      textDirection: TextDirection.ltr,
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontFamily: AppFonts.outfit,
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: colors.divider.withValues(alpha: .55)),
                const SizedBox(height: 12),
                EnglishQuranTranslationText(
                  text: content.translation.translation,
                  color: colors.textPrimary,
                ),
              ],
            ),
          ),
        ),
        if (content.translation.footnotes case final footnotes?
            when footnotes.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'Footnotes',
            textAlign: TextAlign.left,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              fontFamily: AppFonts.outfit,
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            footnotes,
            textAlign: TextAlign.start,
            textDirection: TextDirection.ltr,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
              fontFamily: AppFonts.outfit,
              height: 1.6,
              color: colors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

final class _TranslationAttribution extends StatelessWidget {
  const _TranslationAttribution({required this.sourceVersion});

  final String sourceVersion;

  @override
  Widget build(BuildContext context) => FittedBox(
    fit: BoxFit.scaleDown,
    child: Text(
      'المصدر: مركز رواد الترجمة · عبر QuranEnc · الإصدار $sourceVersion',
      maxLines: 1,
      textAlign: TextAlign.center,
      textDirection: TextDirection.rtl,
      softWrap: false,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        fontSize: 11,
        height: 1.4,
        color: context.appColors.textSecondary.withValues(alpha: .72),
      ),
    ),
  );
}

final class _TranslationBottomActions extends StatelessWidget {
  const _TranslationBottomActions({
    required this.previousAyah,
    required this.nextAyah,
    required this.enabled,
    required this.sourceVersion,
    required this.onNavigate,
  });

  final AyahKey? previousAyah;
  final AyahKey? nextAyah;
  final bool enabled;
  final String sourceVersion;
  final ValueChanged<AyahKey> onNavigate;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(26, 8, 26, 12),
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: enabled && previousAyah != null
                    ? () => onNavigate(previousAyah!)
                    : null,
                icon: const Directionality(
                  textDirection: TextDirection.ltr,
                  child: Icon(Icons.arrow_forward_rounded),
                ),
                label: const Text('الآية السابقة'),
                style: const ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
                  iconAlignment: IconAlignment.start,
                ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: enabled && nextAyah != null
                    ? () => onNavigate(nextAyah!)
                    : null,
                icon: const Directionality(
                  textDirection: TextDirection.ltr,
                  child: Icon(Icons.arrow_back_rounded),
                ),
                label: const Text('الآية التالية'),
                style: const ButtonStyle(
                  minimumSize: WidgetStatePropertyAll(Size.fromHeight(48)),
                  iconAlignment: IconAlignment.end,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _TranslationAttribution(sourceVersion: sourceVersion),
      ],
    ),
  );
}

final class EnglishQuranTranslationText extends StatelessWidget {
  const EnglishQuranTranslationText({
    required this.text,
    this.color,
    super.key,
  });

  final String text;
  final Color? color;

  @override
  Widget build(BuildContext context) => SelectableText(
    text,
    textAlign: TextAlign.start,
    textDirection: TextDirection.ltr,
    style: Theme.of(context).textTheme.bodyLarge?.copyWith(
      fontFamily: AppFonts.outfit,
      fontSize: 19,
      height: 1.65,
      color: color,
    ),
  );
}

final class _TranslationError extends StatelessWidget {
  const _TranslationError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Material(
    color: context.appColors.surfaceElevated,
    borderRadius: BorderRadius.circular(22),
    child: Padding(
      padding: const EdgeInsets.all(22),
      child: Column(
        children: [
          Icon(
            Icons.error_outline_rounded,
            size: 40,
            color: Theme.of(context).colorScheme.error,
          ),
          const SizedBox(height: 12),
          const Text(
            'تعذر فتح الترجمة المحفوظة. تحقق من توفرها ثم حاول مجددًا.',
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 16),
          OutlinedButton.icon(
            onPressed: onRetry,
            icon: const Icon(Icons.refresh_rounded),
            label: const Text('إعادة المحاولة'),
          ),
        ],
      ),
    ),
  );
}

final class _TranslationPageContent {
  const _TranslationPageContent({
    required this.ayah,
    required this.surah,
    required this.translation,
  });

  final QuranAyah ayah;
  final QuranSurah surah;
  final QuranTranslationEntry translation;
}
