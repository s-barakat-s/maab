import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

final class TafsirDetailsScreen extends StatefulWidget {
  const TafsirDetailsScreen({
    required this.initialAyah,
    required this.repository,
    required this.tafsirProvider,
    super.key,
  });

  final AyahKey initialAyah;
  final QuranRepository repository;
  final QuranTafsirProvider tafsirProvider;

  @override
  State<TafsirDetailsScreen> createState() => _TafsirDetailsScreenState();
}

final class _TafsirDetailsScreenState extends State<TafsirDetailsScreen> {
  final ScrollController _scrollController = ScrollController();
  late final Future<void> _fontLoad;
  late AyahKey _currentAyah;
  Map<int, QuranSurah> _surahs = const {};
  _TafsirPageContent? _content;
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
    if (!_loading) {
      setState(() {
        _loading = true;
        _content = null;
      });
    }
    try {
      final values = await widget.repository.getSurahs();
      if (values.length != 114) {
        throw StateError('Quran Core Surah metadata is incomplete');
      }
      final surahs = {for (final surah in values) surah.number: surah};
      if (!mounted) return;
      _surahs = Map.unmodifiable(surahs);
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
      final results = await Future.wait<Object?>([
        widget.repository.getAyah(key),
        widget.tafsirProvider.getEntries([key]),
        widget.tafsirProvider.getSourceInfo(),
        _fontLoad,
      ]);
      final coreAyah = results[0] as QuranAyah?;
      final tafsirEntries = results[1] as List<QuranTafsirEntry>?;
      final sourceInfo = results[2] as QuranTafsirSourceInfo;
      final surah = _surahs[key.surahNumber];
      if (coreAyah?.key != key ||
          coreAyah!.textUthmani.isEmpty ||
          surah == null ||
          tafsirEntries?.length != 1 ||
          tafsirEntries!.single.key != key) {
        throw StateError('Offline Tafsir content is incomplete for $key');
      }
      if (!mounted || generation != _requestGeneration) {
        return;
      }
      setState(() {
        _loading = false;
        _content = _TafsirPageContent(
          key: key,
          surah: surah,
          textUthmani: coreAyah.textUthmani,
          tafsir: tafsirEntries.single,
          sourceInfo: sourceInfo,
        );
      });
      if (resetScroll && _scrollController.hasClients) {
        _scrollController.jumpTo(0);
      }
    } on Object catch (error) {
      debugPrint('Unable to load Tafsir details for $key: $error');
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loading = false;
      });
    }
  }

  AyahKey? get _previousAyah {
    if (_surahs.isEmpty) return null;
    if (_currentAyah.ayahNumber > 1) {
      return AyahKey(_currentAyah.surahNumber, _currentAyah.ayahNumber - 1);
    }
    if (_currentAyah.surahNumber == 1) return null;
    final previousSurah = _surahs[_currentAyah.surahNumber - 1];
    return previousSurah == null
        ? null
        : AyahKey(previousSurah.number, previousSurah.ayahCount);
  }

  AyahKey? get _nextAyah {
    if (_surahs.isEmpty) return null;
    final currentSurah = _surahs[_currentAyah.surahNumber];
    if (currentSurah == null) return null;
    if (_currentAyah.ayahNumber < currentSurah.ayahCount) {
      return AyahKey(_currentAyah.surahNumber, _currentAyah.ayahNumber + 1);
    }
    return _currentAyah.surahNumber == 114
        ? null
        : AyahKey(_currentAyah.surahNumber + 1, 1);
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
                  SliverToBoxAdapter(child: _TafsirHeader(onBack: _close)),
                  SliverPadding(
                    padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
                    sliver: SliverList.list(
                      children: [
                        if (_loading)
                          const _TafsirLoading()
                        else if (_content case final content?)
                          _TafsirContent(content: content)
                        else
                          _TafsirError(
                            onRetry: _surahs.isEmpty
                                ? _initialize
                                : () => _loadAyah(_currentAyah),
                          ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SafeArea(
            top: false,
            child: _TafsirBottomActions(
              previousAyah: _previousAyah,
              nextAyah: _nextAyah,
              enabled: _surahs.isNotEmpty,
              sourceInfo: _content?.sourceInfo,
              onNavigate: _loadAyah,
            ),
          ),
        ],
      ),
    ),
  );

  void _close() => Navigator.of(context).pop();
}

final class _TafsirHeader extends StatelessWidget {
  const _TafsirHeader({required this.onBack});

  final VoidCallback onBack;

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
            'التفسير الميسر',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 26,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        const SizedBox(width: 48),
      ],
    ),
  );
}

final class _TafsirContent extends StatelessWidget {
  const _TafsirContent({required this.content});

  final _TafsirPageContent content;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ayahNumber = ArabicNumerals.integer(
      content.key.ayahNumber,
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
                    color: AppPalette.rafiqiLightCardSurface,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(8),
                    child: UthmanicAyahText(
                      text: content.textUthmani,
                      ayahNumber: content.key.ayahNumber,
                      semanticLabel:
                          'الآية $ayahNumber: ${content.textUthmani}',
                      style: TextStyle(color: colors.textPrimary),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 28),
        _TafsirSelector(onTap: () => _showTafsirSelector(context)),
        const SizedBox(height: 20),
        SelectableText(
          content.tafsir.translation,
          textAlign: TextAlign.start,
          textDirection: TextDirection.rtl,
          style: Theme.of(context).textTheme.bodyLarge?.copyWith(
            fontFamily: AppFonts.reading,
            fontSize: 20,
            height: 1.9,
            color: colors.textPrimary,
          ),
        ),
        if (content.tafsir.footnotes case final footnotes?
            when footnotes.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text(
            'الهوامش',
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          SelectableText(
            footnotes,
            textDirection: TextDirection.rtl,
            style: Theme.of(
              context,
            ).textTheme.bodyLarge?.copyWith(height: 1.75),
          ),
        ],
      ],
    );
  }
}

final class _TafsirSelector extends StatelessWidget {
  const _TafsirSelector({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      label: 'اختيار التفسير، التفسير الميسر محدد',
      child: Material(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(16),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            constraints: const BoxConstraints(minHeight: 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            decoration: BoxDecoration(
              border: Border.all(color: colors.outline.withValues(alpha: .5)),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'التفسير الميسر',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(
                      fontFamily: AppFonts.thmanyahSans,
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Icon(
                  Icons.keyboard_arrow_down_rounded,
                  color: colors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

final class _TafsirAttribution extends StatelessWidget {
  const _TafsirAttribution({required this.sourceInfo});

  final QuranTafsirSourceInfo? sourceInfo;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final distributor =
        sourceInfo == null || sourceInfo!.distributor.startsWith('QuranEnc')
        ? 'QuranEnc'
        : sourceInfo!.distributor;
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        'المصدر: التفسير الميسر - '
        'مجمع الملك فهد لطباعة المصحف الشريف - عبر $distributor',
        maxLines: 1,
        textAlign: TextAlign.center,
        textDirection: TextDirection.rtl,
        softWrap: false,
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          fontSize: 11,
          height: 1.4,
          color: colors.textSecondary.withValues(alpha: .72),
        ),
      ),
    );
  }
}

Future<void> _showTafsirSelector(BuildContext context) =>
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ListTile(
                selected: true,
                leading: const Icon(Icons.check_rounded),
                title: const Text(
                  'التفسير الميسر',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text('التفسير المتاح حاليًا'),
                onTap: () => Navigator.of(context).pop(),
              ),
              const ListTile(
                enabled: false,
                leading: Icon(Icons.auto_stories_outlined),
                title: Text('تفاسير أخرى قريبًا'),
              ),
            ],
          ),
        ),
      ),
    );

final class _TafsirBottomActions extends StatelessWidget {
  const _TafsirBottomActions({
    required this.previousAyah,
    required this.nextAyah,
    required this.enabled,
    required this.sourceInfo,
    required this.onNavigate,
  });

  final AyahKey? previousAyah;
  final AyahKey? nextAyah;
  final bool enabled;
  final QuranTafsirSourceInfo? sourceInfo;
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
        _TafsirAttribution(sourceInfo: sourceInfo),
      ],
    ),
  );
}

final class _TafsirLoading extends StatelessWidget {
  const _TafsirLoading();

  @override
  Widget build(BuildContext context) => const SizedBox(
    height: 320,
    child: Center(child: CircularProgressIndicator()),
  );
}

final class _TafsirError extends StatelessWidget {
  const _TafsirError({required this.onRetry});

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
            'تعذر تحميل نص الآية أو تفسيرها من الموارد المحلية.',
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

@immutable
final class _TafsirPageContent {
  const _TafsirPageContent({
    required this.key,
    required this.surah,
    required this.textUthmani,
    required this.tafsir,
    required this.sourceInfo,
  });

  final AyahKey key;
  final QuranSurah surah;
  final String textUthmani;
  final QuranTafsirEntry tafsir;
  final QuranTafsirSourceInfo sourceInfo;
}
