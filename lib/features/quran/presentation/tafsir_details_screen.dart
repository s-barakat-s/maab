import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart' show ScrollDirection;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_source_selector.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_reading_text.dart';

final class TafsirDetailsScreen extends StatefulWidget {
  const TafsirDetailsScreen({
    required this.initialAyah,
    required this.repository,
    required this.tafsirProvider,
    this.packs,
    super.key,
  });

  final AyahKey initialAyah;
  final QuranRepository repository;
  final QuranTafsirProvider tafsirProvider;
  final QuranTafsirPacks? packs;

  @override
  State<TafsirDetailsScreen> createState() => _TafsirDetailsScreenState();
}

final class _TafsirDetailsScreenState extends State<TafsirDetailsScreen> {
  static const _returnThreshold = 360.0;
  final _scrollController = ScrollController(keepScrollOffset: false);
  final _showBackToAyah = ValueNotifier(false);
  late final Future<void> _fontLoad;
  SharedPreferences? _preferences;
  var _scrollReady = false;
  var _readingOffset = 0.0;
  var _previewingAyah = false;
  late AyahKey _currentAyah;
  Map<int, QuranSurah> _surahs = const {};
  _TafsirPageContent? _content;
  var _loading = true;
  var _requestGeneration = 0;

  // Shared across visits so an installed pack is parsed once.
  static final _sharedPacks = QuranTafsirPacksController();
  QuranTafsirPacks get _packs => widget.packs ?? _sharedPacks;

  @override
  void initState() {
    super.initState();
    _currentAyah = widget.initialAyah;
    _fontLoad = KfgqpcUthmanicHafsFont.load();
    _scrollController.addListener(_trackScroll);
    _initialize();
  }

  @override
  void dispose() {
    _saveReadingPosition();
    _requestGeneration++;
    _scrollController.dispose();
    _showBackToAyah.dispose();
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
      await _packs.initialize();
      try {
        _preferences = await SharedPreferences.getInstance();
      } on Exception catch (error) {
        debugPrint('Unable to load Tafsir reading positions: $error');
      }
      if (mounted) await _loadAyah(_currentAyah);
    } on Object catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
      });
    }
  }

  Future<void> _loadAyah(AyahKey key) async {
    _saveReadingPosition();
    _scrollReady = false;
    _previewingAyah = false;
    _showBackToAyah.value = false;
    final generation = ++_requestGeneration;
    setState(() {
      _currentAyah = key;
      _loading = true;
      _content = null;
    });
    try {
      final provider = _packs.providerFor(widget.tafsirProvider);
      final results = await Future.wait<Object?>([
        widget.repository.getAyah(key),
        provider.getEntries([key]),
        provider.getSourceInfo(),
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
          readingText: TafsirReadingText(
            rawText: tafsirEntries.single.translation,
            ayahText: coreAyah.textUthmani,
            key: key,
          ),
        );
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted ||
            generation != _requestGeneration ||
            !_scrollController.hasClients) {
          return;
        }
        final position = _scrollController.position;
        if (!position.hasContentDimensions) return;
        final saved = _preferences?.getDouble(_content!.positionKey) ?? 0;
        final offset = saved.isFinite
            ? saved
                  .clamp(position.minScrollExtent, position.maxScrollExtent)
                  .toDouble()
            : 0.0;
        _scrollController.jumpTo(offset);
        _scrollReady = true;
        _trackScroll();
      });
    } on Object catch (error) {
      debugPrint('Unable to load Tafsir details for $key: $error');
      if (!mounted || generation != _requestGeneration) return;
      setState(() {
        _loading = false;
      });
    }
  }

  void _trackScroll() {
    if (!_scrollReady || !_scrollController.hasClients) return;
    final position = _scrollController.position;
    if (!position.hasContentDimensions) return;
    _readingOffset = position.pixels
        .clamp(position.minScrollExtent, position.maxScrollExtent)
        .toDouble();
    _showBackToAyah.value = _readingOffset >= _returnThreshold;
  }

  void _saveReadingPosition() {
    final preferences = _preferences;
    final content = _content;
    if (!_scrollReady ||
        _previewingAyah ||
        preferences == null ||
        content == null) {
      return;
    }
    final key = content.positionKey;
    if ((preferences.getDouble(key) ?? 0) == _readingOffset) return;
    unawaited(_writeReadingPosition(preferences, key, _readingOffset));
  }

  Future<void> _writeReadingPosition(
    SharedPreferences preferences,
    String key,
    double offset,
  ) async {
    try {
      await preferences.setDouble(key, offset);
    } on Exception catch (error) {
      debugPrint('Unable to save Tafsir reading position: $error');
    }
  }

  void _backToAyah() {
    if (!_scrollReady || !_scrollController.hasClients) return;
    _saveReadingPosition();
    _previewingAyah = true;
    unawaited(
      _scrollController.animateTo(
        _scrollController.position.minScrollExtent,
        duration: const Duration(milliseconds: 240),
        curve: Curves.easeOut,
      ),
    );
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
              child: NotificationListener<ScrollNotification>(
                onNotification: (notification) {
                  if (notification.depth != 0) return false;
                  if (notification is UserScrollNotification &&
                      notification.direction != ScrollDirection.idle) {
                    _previewingAyah = false;
                  } else if (notification is ScrollEndNotification) {
                    _saveReadingPosition();
                  }
                  return false;
                },
                child: CustomScrollView(
                  controller: _scrollController,
                  slivers: [
                    SliverToBoxAdapter(
                      child: _TafsirHeader(
                        onBack: _close,
                        title: _packs.selectedName,
                      ),
                    ),
                    SliverPadding(
                      padding: const EdgeInsets.fromLTRB(26, 22, 26, 24),
                      sliver: SliverList.list(
                        children: [
                          if (_loading)
                            const _TafsirLoading()
                          else if (_content case final content?)
                            _TafsirContent(
                              content: content,
                              packs: _packs,
                              onSelectionChanged: () => _loadAyah(_currentAyah),
                            )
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
          ),
          ValueListenableBuilder<bool>(
            valueListenable: _showBackToAyah,
            builder: (context, visible, _) => visible
                ? Align(
                    alignment: AlignmentDirectional.centerEnd,
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(end: 20),
                      child: TextButton.icon(
                        onPressed: _backToAyah,
                        icon: const Icon(Icons.vertical_align_top, size: 18),
                        label: const Text('العودة للآية'),
                      ),
                    ),
                  )
                : const SizedBox.shrink(),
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

  void _close() {
    _saveReadingPosition();
    Navigator.of(context).pop();
  }
}

final class _TafsirHeader extends StatelessWidget {
  const _TafsirHeader({required this.onBack, required this.title});

  final VoidCallback onBack;
  final String title;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(18, 8, 18, 0),
    child: Row(
      children: [
        IconButton(
          onPressed: onBack,
          tooltip: 'رجوع',
          icon: const Icon(Icons.arrow_back_rounded),
        ),
        Expanded(
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(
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
  const _TafsirContent({
    required this.content,
    required this.packs,
    required this.onSelectionChanged,
  });

  final _TafsirPageContent content;
  final QuranTafsirPacks packs;
  final VoidCallback onSelectionChanged;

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
                    color: colors.surfaceSoft,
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
        QuranReadingSourceSelector(
          name: packs.selectedName,
          semanticLabel: 'اختيار التفسير، ${packs.selectedName} محدد',
          icon: Icons.menu_book_rounded,
          onTap: () => _showTafsirSelector(
            context,
            packs: packs,
            onSelectionChanged: onSelectionChanged,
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
            padding: const EdgeInsets.fromLTRB(22, 22, 22, 26),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.auto_stories_rounded,
                      size: 20,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'التفسير',
                      style: Theme.of(context).textTheme.titleSmall?.copyWith(
                        fontFamily: AppFonts.thmanyahSans,
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Divider(color: colors.divider.withValues(alpha: .55)),
                const SizedBox(height: 12),
                SelectableText.rich(
                  TextSpan(
                    children: [
                      for (final (index, line)
                          in content.readingText.lines.indexed) ...[
                        if (index > 0)
                          const TextSpan(
                            text: '\n',
                            style: TextStyle(height: 2.7),
                          ),
                        TextSpan(text: line),
                      ],
                    ],
                  ),
                  textAlign: TextAlign.start,
                  textDirection: TextDirection.rtl,
                  style: Theme.of(context).textTheme.bodyLarge?.copyWith(
                    fontFamily: AppFonts.editorialFor(
                      content.readingText.lines.join(" "),
                    ),
                    fontSize: 20,
                    height: 2.05,
                    color: colors.textPrimary,
                  ),
                ),
              ],
            ),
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

final class _TafsirAttribution extends StatelessWidget {
  const _TafsirAttribution({required this.sourceInfo});

  final QuranTafsirSourceInfo? sourceInfo;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final isPack = sourceInfo?.browseUrl.contains('quranpedia') ?? false;
    final isTafsirCenter =
        sourceInfo?.browseUrl.contains(
          'huggingface.co/datasets/tafsircenter/tafsir-mcp-data',
        ) ??
        false;
    final text = isTafsirCenter
        ? '${sourceInfo!.distributor} · ${sourceInfo!.sourceVersionStatus}'
        : isPack
        ? 'المصدر: ${sourceInfo!.originalPublisher} - عبر ${sourceInfo!.distributor} - إصدار ${sourceInfo!.sourceVersion}'
        : 'المصدر: التفسير الميسر - مجمع الملك فهد لطباعة المصحف الشريف - عبر QuranEnc';
    return FittedBox(
      fit: BoxFit.scaleDown,
      child: Text(
        text,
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

Future<void> _showTafsirSelector(
  BuildContext context, {
  required QuranTafsirPacks packs,
  required VoidCallback onSelectionChanged,
}) => showQuranSheet<void>(
  context: context,
  builder: (context) => SafeArea(
    top: false,
    child: AnimatedBuilder(
      animation: packs,
      builder: (context, _) => SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                child: Text(
                  'اختيار التفسير',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 20,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ListTile(
                selected: packs.selectedId == muyassarTafsirId,
                leading: Icon(
                  packs.selectedId == muyassarTafsirId
                      ? Icons.check_rounded
                      : Icons.menu_book_outlined,
                ),
                title: const Text(
                  'التفسير الميسر',
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                subtitle: const Text('مضمّن في التطبيق · يعمل دون إنترنت'),
                onTap: () async {
                  await packs.select(muyassarTafsirId);
                  onSelectionChanged();
                  if (context.mounted) Navigator.of(context).pop();
                },
              ),
              for (final spec in packs.catalog)
                _TafsirPackTile(
                  spec: spec,
                  packs: packs,
                  onSelectionChanged: onSelectionChanged,
                ),
            ],
          ),
        ),
      ),
    ),
  ),
);

final class _TafsirPackTile extends StatelessWidget {
  const _TafsirPackTile({
    required this.spec,
    required this.packs,
    required this.onSelectionChanged,
  });

  final QuranTafsirPackSpec spec;
  final QuranTafsirPacks packs;
  final VoidCallback onSelectionChanged;

  @override
  Widget build(BuildContext context) {
    final status = packs.statusOf(spec);
    final selected = packs.selectedId == spec.resourceId;
    final legacy =
        spec.resourceId == ibnKathirTafsirId && packs.hasLegacyIbnKathir;
    final installed = packs.isInstalled(spec);
    final sizeMb = spec.sizeBytes == null
        ? null
        : (spec.sizeBytes! / 1000000).toStringAsFixed(1);
    final String subtitle;
    if (!spec.approved) {
      subtitle = spec.blockerReason ?? 'غير متاح حاليًا';
    } else if (status == TafsirPackStatus.downloading) {
      final progress = packs.progressOf(spec);
      subtitle = progress == null
          ? 'جارٍ التنزيل…'
          : 'جارٍ التنزيل… ${(progress * 100).round()}٪';
    } else if (status == TafsirPackStatus.verifying) {
      subtitle = 'جارٍ التحقق…';
    } else if (status == TafsirPackStatus.preparing) {
      subtitle = 'جارٍ التجهيز…';
    } else if (status == TafsirPackStatus.installing) {
      subtitle = 'جارٍ التثبيت…';
    } else if (status == TafsirPackStatus.failed) {
      subtitle = 'تعذر التنزيل أو التحقق؛ تحقق من الاتصال وحاول مجددًا';
    } else if (installed) {
      subtitle = 'منزّل · يعمل دون إنترنت · ${spec.ayahCoverage}';
    } else if (legacy) {
      subtitle = spec.downloadable
          ? 'النسخة السابقة تعمل دون إنترنت · تحديث متاح · $sizeMb MB'
          : 'النسخة السابقة تعمل دون إنترنت';
    } else if (!spec.downloadable) {
      subtitle = 'غير متاح للتنزيل حاليًا · ${spec.ayahCoverage}';
    } else {
      subtitle =
          'حزمة إضافية${sizeMb == null ? '' : ' · $sizeMb MB'} · ${spec.ayahCoverage}';
    }
    return ListTile(
      selected: selected,
      leading: Icon(
        selected
            ? Icons.check_rounded
            : installed || legacy
            ? Icons.menu_book_outlined
            : Icons.download_outlined,
      ),
      title: Text(
        spec.name,
        style: const TextStyle(
          fontFamily: AppFonts.thmanyahSans,
          fontWeight: FontWeight.w700,
        ),
      ),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(subtitle),
          Text(
            '${spec.author}\nالمصدر: ${spec.source} · إصدار ${spec.version}',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          if (status == TafsirPackStatus.downloading) ...[
            const SizedBox(height: 8),
            LinearProgressIndicator(value: packs.progressOf(spec)),
          ],
        ],
      ),
      isThreeLine: true,
      trailing: !spec.approved
          ? const Icon(Icons.lock_outline_rounded)
          : installed
          ? IconButton(
              tooltip: 'حذف الحزمة',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: () => _confirmDelete(context),
            )
          : {
              TafsirPackStatus.downloading,
              TafsirPackStatus.verifying,
              TafsirPackStatus.preparing,
              TafsirPackStatus.installing,
            }.contains(status)
          ? const SizedBox(
              width: 24,
              height: 24,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : !spec.downloadable
          ? null
          : IconButton(
              tooltip: legacy ? 'تحديث الحزمة' : 'تنزيل الحزمة',
              icon: const Icon(Icons.download_rounded),
              onPressed: () async {
                final ok = await packs.install(spec);
                if (ok) {
                  await packs.select(spec.resourceId);
                  onSelectionChanged();
                  if (context.mounted) Navigator.of(context).pop();
                }
              },
            ),
      onTap: installed || legacy
          ? () async {
              await packs.select(spec.resourceId);
              onSelectionChanged();
              if (context.mounted) Navigator.of(context).pop();
            }
          : null,
    );
  }

  Future<void> _confirmDelete(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('حذف ${spec.name}؟'),
        content: const Text(
          'ستُحذف الحزمة المنزّلة من الجهاز، وسيبقى التفسير الميسر متاحًا. '
          'يمكنك تنزيلها مجددًا في أي وقت.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: const Text('إلغاء'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('حذف'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await packs.remove(spec);
      onSelectionChanged();
    }
  }
}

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
    required this.readingText,
  });

  final AyahKey key;
  final QuranSurah surah;
  final String textUthmani;
  final QuranTafsirEntry tafsir;
  final QuranTafsirSourceInfo sourceInfo;
  final TafsirReadingText readingText;

  String get positionKey =>
      'quran.tafsir.scroll.v1.${Uri.encodeComponent(sourceInfo.translationKey)}.${key.serialize()}';
}
