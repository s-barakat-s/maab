import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/audio/application/maryam_alafasy.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/data/quran_audio_repository.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_listening_sheets.dart';
import 'package:tasbeh/shared/widgets/app_glass_surface.dart';

final class QuranAudioSurahCacheStatus {
  const QuranAudioSurahCacheStatus({
    required this.surahNumber,
    required this.surahName,
    required this.totalAyahs,
    required this.cachedAyahs,
    required this.cachedBytes,
  });

  final int surahNumber;
  final String surahName;
  final int totalAyahs;
  final int cachedAyahs;
  final int cachedBytes;

  bool get isFullyCached => cachedAyahs == totalAyahs;
  bool get isPartiallyCached => cachedAyahs > 0 && !isFullyCached;
}

final class QuranAudioCacheInventory {
  const QuranAudioCacheInventory({required this.surahs});

  final List<QuranAudioSurahCacheStatus> surahs;
  int get recordingCount =>
      surahs.fold(0, (sum, item) => sum + item.cachedAyahs);
  int get sizeBytes => surahs.fold(0, (sum, item) => sum + item.cachedBytes);
}

final class QuranAudioDownloadsScreen extends StatefulWidget {
  const QuranAudioDownloadsScreen({
    required this.repository,
    required this.runtime,
    this.inventoryLoader,
    super.key,
  });

  final QuranRepository repository;
  final QuranAudioRuntime runtime;
  final Future<QuranAudioCacheInventory> Function()? inventoryLoader;

  @override
  State<QuranAudioDownloadsScreen> createState() =>
      _QuranAudioDownloadsScreenState();
}

class _QuranAudioDownloadsScreenState extends State<QuranAudioDownloadsScreen> {
  late Future<QuranAudioCacheInventory> _inventory = _load();

  @override
  void initState() {
    super.initState();
    widget.runtime.maryamStore.refresh();
  }

  Future<QuranAudioCacheInventory> _load() async {
    if (widget.inventoryLoader case final loader?) return loader();
    final values = await Future.wait<Object>([
      widget.repository.getSurahs(),
      widget.runtime.listVerifiedCached(),
    ]);
    final surahs = values[0] as List<QuranSurah>;
    final cached = values[1] as List<CachedQuranAudioRecording>;
    final counts = <int, int>{};
    final bytes = <int, int>{};
    for (final item in cached) {
      final number = item.recording.ayahKey.surahNumber;
      counts[number] = (counts[number] ?? 0) + 1;
      bytes[number] = (bytes[number] ?? 0) + item.sizeBytes;
    }
    return QuranAudioCacheInventory(
      surahs: [
        for (final surah in surahs)
          QuranAudioSurahCacheStatus(
            surahNumber: surah.number,
            surahName: surah.nameArabic,
            totalAyahs: surah.ayahCount,
            cachedAyahs: counts[surah.number] ?? 0,
            cachedBytes: bytes[surah.number] ?? 0,
          ),
      ],
    );
  }

  void _reload() {
    if (!mounted) return;
    final nextInventory = _load();
    setState(() {
      _inventory = nextInventory;
    });
  }

  Future<void> _download(QuranAudioSurahCacheStatus status) async {
    // Task 14 prototype: Maryam with Alafasy is one surah file, managed
    // by the card above the list (pause/resume/delete live there).
    if (status.surahNumber == MaryamAlafasyPrototype.surahNumber &&
        MaryamAlafasyPrototype.supportsReciter(
          widget.runtime.selectedReciter,
        )) {
      await widget.runtime.maryamStore.refresh();
      if (!mounted) return;
      if (widget.runtime.maryamStore.isDownloaded) {
        _message('سورة مريم محفوظة كاملة للاستماع دون اتصال.');
        return;
      }
      final confirmed = await _confirmDelete(
        title: 'تنزيل سورة مريم؟',
        message:
            'ملف سورة كامل بصوت مشاري راشد العفاسي من MP3Quran، '
            'حجمه ${_formatBytes(MaryamAlafasyPrototype.totalBytes)}، '
            'مع تظليل الآية أثناء التلاوة. يمكنك الإيقاف المؤقت '
            'والاستئناف من البطاقة أعلى القائمة.',
      );
      if (confirmed != true || !mounted) return;
      final completed = await widget.runtime.maryamStore.download();
      if (!mounted) return;
      _message(
        completed
            ? 'اكتمل حفظ سورة مريم دون تشغيل التلاوة.'
            : widget.runtime.maryamStore.errorMessage ??
                  'توقف تنزيل سورة مريم. يمكنك الاستئناف من البطاقة.',
      );
      return;
    }
    QuranAudioPreflight preflight;
    try {
      preflight = await widget.runtime.prepareRequest(
        widget.repository,
        QuranPlaybackRequest.fullSurah(AyahKey(status.surahNumber, 1)),
      );
    } on Object {
      _message('تعذر فحص التنزيل. تحقق من الاتصال وحاول مجددًا.');
      return;
    }
    if (!mounted) return;
    if (preflight.isFullyCached) {
      _message('السورة محفوظة كاملة للاستماع دون اتصال.');
      return;
    }
    final confirmed = await showQuranDownloadConsentSheet(
      context,
      preflight: preflight,
      scopeLabel: 'سورة ${status.surahName}',
      startPlayback: false,
    );
    if (confirmed != true || !mounted) return;
    final completed = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _OfflineDownloadDialog(runtime: widget.runtime, preflight: preflight),
    );
    if (!mounted) return;
    _reload();
    _message(
      completed == true
          ? 'اكتمل حفظ سورة ${status.surahName} دون تشغيل التلاوة.'
          : widget.runtime.offlineDownloadError ?? 'لم يكتمل التنزيل.',
    );
  }

  Future<void> _remove(QuranAudioSurahCacheStatus status) async {
    final confirmed = await _confirmDelete(
      title: 'حذف تلاوة السورة؟',
      message:
          'سيُحذف ${ArabicNumerals.integer(status.cachedAyahs)} تسجيلًا محفوظًا لسورة ${status.surahName} فقط.',
    );
    if (confirmed != true) return;
    try {
      await widget.runtime.removeSurahCache(status.surahNumber);
      if (!mounted) return;
      _reload();
      _message('حُذفت التلاوات المحفوظة للسورة.');
    } on QuranAudioCacheBusyException catch (error) {
      _message(error.userMessage);
    }
  }

  Future<void> _clearAll(QuranAudioCacheInventory inventory) async {
    if (inventory.recordingCount == 0) return;
    final confirmed = await _confirmDelete(
      title: 'حذف كل التلاوات المحفوظة؟',
      message:
          'سيُحذف ${ArabicNumerals.integer(inventory.recordingCount)} تسجيلًا قرآنيًا. لن تتأثر صفحات المصحف أو بياناتك الشخصية أو صوت الأذكار.',
    );
    if (confirmed != true) return;
    try {
      await widget.runtime.clearOfflineCache();
      if (!mounted) return;
      _reload();
      _message('حُذفت كل تلاوات القرآن المحفوظة.');
    } on QuranAudioCacheBusyException catch (error) {
      _message(error.userMessage);
    }
  }

  Future<bool?> _confirmDelete({
    required String title,
    required String message,
  }) => showDialog<bool>(
    context: context,
    builder: (context) {
      final colors = context.appColors;
      final scheme = Theme.of(context).colorScheme;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(24),
          ),
          icon: Container(
            width: 56,
            height: 56,
            decoration: BoxDecoration(
              color: scheme.errorContainer,
              shape: BoxShape.circle,
            ),
            child: Icon(
              Icons.delete_outline_rounded,
              size: 28,
              color: scheme.onErrorContainer,
            ),
          ),
          title: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 19,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
          content: Text(
            message,
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 14,
              height: 1.65,
              color: colors.textSecondary,
            ),
          ),
          actionsAlignment: MainAxisAlignment.center,
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء'),
            ),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: scheme.error,
                foregroundColor: scheme.onError,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              onPressed: () => Navigator.pop(context, true),
              icon: const Icon(Icons.delete_outline_rounded, size: 18),
              label: const Text('حذف'),
            ),
          ],
        ),
      );
    },
  );

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.transparent,
        appBar: AppBar(
          backgroundColor: Colors.transparent,
          elevation: 0,
          scrolledUnderElevation: 0,
          titleSpacing: 0,
          title: Text(
            'التلاوات المحفوظة',
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 21,
              fontWeight: FontWeight.w800,
              color: colors.textPrimary,
            ),
          ),
        ),
        body: SafeArea(
          top: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: FutureBuilder<QuranAudioCacheInventory>(
                future: _inventory,
                builder: (context, snapshot) {
                  if (snapshot.hasError) {
                    return _InventoryLoadError(onRetry: _reload);
                  }
                  if (!snapshot.hasData) {
                    return Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          CircularProgressIndicator(color: colors.primary),
                          const SizedBox(height: 16),
                          Text(
                            'جارٍ تحميل التلاوات المحفوظة…',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 14,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    );
                  }
                  final inventory = snapshot.requireData;
                  return CustomScrollView(
                    slivers: [
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 0),
                          child: Row(
                            children: [
                              Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.download_for_offline_outlined,
                                  color: colors.primary,
                                  size: 24,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'استمع دون اتصال بالإنترنت',
                                      style: TextStyle(
                                        fontFamily: AppFonts.thmanyahSans,
                                        fontSize: 17,
                                        fontWeight: FontWeight.w800,
                                        color: colors.textPrimary,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'نزّل تلاوة السورة مرة واحدة، وستبقى متاحة على جهازك.',
                                      style: TextStyle(
                                        fontFamily: AppFonts.thmanyahSans,
                                        fontSize: 12.5,
                                        height: 1.45,
                                        color: colors.textSecondary,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
                          child: _InventorySummary(
                            inventory: inventory,
                            reciterName:
                                widget.runtime.selectedReciter.nameArabic,
                            onClearAll: () => _clearAll(inventory),
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                          child: _MaryamPrototypeCard(
                            runtime: widget.runtime,
                            onDelete: () async {
                              final confirmed = await _confirmDelete(
                                title: 'حذف سورة مريم المحفوظة؟',
                                message:
                                    'سيُحذف ملف سورة مريم الكامل '
                                    '(${_formatBytes(MaryamAlafasyPrototype.totalBytes)}) '
                                    'من جهازك فقط.',
                              );
                              if (confirmed != true || !mounted) return;
                              await widget.runtime.deleteMaryamDownload();
                              if (mounted) {
                                _message('حُذف ملف سورة مريم المحفوظ.');
                              }
                            },
                          ),
                        ),
                      ),
                      SliverToBoxAdapter(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 2, 16, 10),
                          child: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(99),
                                ),
                                child: Text(
                                  '${ArabicNumerals.integer(inventory.surahs.length, groupThousands: false)} سورة',
                                  style: TextStyle(
                                    fontFamily: AppFonts.thmanyahSans,
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: colors.primary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  'اضغط زر التنزيل لحفظ السورة، وزر الحذف لإزالة المحفوظ منها',
                                  style: TextStyle(
                                    fontFamily: AppFonts.thmanyahSans,
                                    fontSize: 12.5,
                                    height: 1.45,
                                    color: colors.textSecondary,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                      SliverPadding(
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        sliver: SliverList.separated(
                          itemCount: inventory.surahs.length,
                          separatorBuilder: (_, _) =>
                              const SizedBox(height: 12),
                          itemBuilder: (context, index) {
                            final status = inventory.surahs[index];
                            return _SurahCacheTile(
                              status: status,
                              downloading:
                                  widget.runtime.isOfflineDownloadActive,
                              onDownload: () => _download(status),
                              onRemove: status.cachedAyahs == 0
                                  ? null
                                  : () => _remove(status),
                            );
                          },
                        ),
                      ),
                      const SliverToBoxAdapter(child: SizedBox(height: 32)),
                    ],
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }
}

final class _InventoryLoadError extends StatelessWidget {
  const _InventoryLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 40),
          decoration: BoxDecoration(
            color: colors.surfaceSoft.withValues(alpha: .55),
            borderRadius: BorderRadius.circular(24),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 72,
                height: 72,
                decoration: BoxDecoration(
                  color: colors.surface.withValues(alpha: .9),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  Icons.error_outline_rounded,
                  size: 34,
                  color: colors.primary,
                ),
              ),
              const SizedBox(height: 18),
              Text(
                'تعذر تحميل التلاوات المحفوظة.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 19,
                  fontWeight: FontWeight.w800,
                  color: colors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              Text(
                'حاول مرة أخرى، ولن تتأثر تلاواتك المحفوظة.',
                textAlign: TextAlign.center,
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 14,
                  height: 1.65,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 18),
              FilledButton.tonalIcon(
                onPressed: onRetry,
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('إعادة المحاولة'),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

final class _InventorySummary extends StatelessWidget {
  const _InventorySummary({
    required this.inventory,
    required this.reciterName,
    required this.onClearAll,
  });
  final QuranAudioCacheInventory inventory;
  final String reciterName;
  final VoidCallback onClearAll;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    final completed = inventory.surahs.where((s) => s.isFullyCached).length;
    final partial = inventory.surahs.where((s) => s.isPartiallyCached).length;
    final isEmpty = inventory.recordingCount == 0;
    return AppGlassSurface(
      borderRadius: BorderRadius.circular(24),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(
                    Icons.graphic_eq_rounded,
                    color: colors.primary,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        reciterName,
                        style: TextStyle(
                          fontFamily: AppFonts.thmanyahSans,
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: colors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        'المصحف متاح دون إنترنت · التلاوة تحتاج تنزيلًا مسبقًا',
                        style: TextStyle(
                          fontFamily: AppFonts.thmanyahSans,
                          fontSize: 12.5,
                          height: 1.45,
                          color: colors.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                _SummaryChip(
                  icon: Icons.library_music_outlined,
                  label:
                      '${ArabicNumerals.integer(inventory.recordingCount)} تسجيل موثّق',
                ),
                _SummaryChip(
                  icon: Icons.storage_outlined,
                  label: _formatBytes(inventory.sizeBytes),
                ),
                _SummaryChip(
                  icon: Icons.check_circle_outline_rounded,
                  label:
                      '${ArabicNumerals.integer(completed, groupThousands: false)} سورة كاملة',
                ),
                if (partial > 0)
                  _SummaryChip(
                    icon: Icons.downloading_rounded,
                    label:
                        '${ArabicNumerals.integer(partial, groupThousands: false)} سورة جزئية',
                  ),
              ],
            ),
            if (isEmpty) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 18,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceSoft.withValues(alpha: .65),
                  borderRadius: BorderRadius.circular(16),
                ),
                child: Column(
                  children: [
                    Icon(
                      Icons.cloud_download_outlined,
                      size: 34,
                      color: colors.primary,
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'لا توجد تلاوات محفوظة بعد',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: colors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'اختر أي سورة من القائمة بالأسفل واضغط زر التنزيل لحفظها دون اتصال.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 13,
                        height: 1.6,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ),
              ),
            ],
            if (!isEmpty) ...[
              const SizedBox(height: 14),
              OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: scheme.error,
                  side: BorderSide(color: scheme.error.withValues(alpha: .55)),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                  padding: const EdgeInsets.symmetric(vertical: 12),
                ),
                onPressed: onClearAll,
                icon: const Icon(Icons.delete_sweep_outlined, size: 20),
                label: const Text('حذف كل تلاوات القرآن المحفوظة'),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

final class _SummaryChip extends StatelessWidget {
  const _SummaryChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceSoft,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16, color: colors.primary),
          const SizedBox(width: 6),
          Text(
            label,
            style: TextStyle(
              fontFamily: AppFonts.thmanyahSans,
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: colors.textPrimary,
            ),
          ),
        ],
      ),
    );
  }
}

final class _SurahCacheTile extends StatelessWidget {
  const _SurahCacheTile({
    required this.status,
    required this.downloading,
    required this.onDownload,
    required this.onRemove,
  });
  final QuranAudioSurahCacheStatus status;
  final bool downloading;
  final VoidCallback onDownload;
  final VoidCallback? onRemove;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final scheme = Theme.of(context).colorScheme;
    final state = status.isFullyCached
        ? 'متاحة كاملة دون اتصال'
        : status.isPartiallyCached
        ? 'محفوظة جزئيًا'
        : 'غير منزّلة';
    final stateIcon = status.isFullyCached
        ? Icons.check_circle_rounded
        : status.isPartiallyCached
        ? Icons.downloading_rounded
        : Icons.cloud_off_outlined;
    final fraction = status.totalAyahs == 0
        ? 0.0
        : (status.cachedAyahs / status.totalAyahs).clamp(0.0, 1.0);
    return Semantics(
      label: 'سورة ${status.surahName}، $state',
      child: AppGlassSurface(
        borderRadius: BorderRadius.circular(20),
        level: AppGlassSurfaceLevel.reader,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Container(
                    width: 44,
                    height: 44,
                    decoration: BoxDecoration(
                      color: status.isFullyCached
                          ? colors.primary
                          : colors.primaryContainer,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Center(
                      child: Text(
                        ArabicNumerals.integer(
                          status.surahNumber,
                          groupThousands: false,
                        ),
                        style: TextStyle(
                          fontFamily: AppFonts.thmanyahSans,
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: status.isFullyCached
                              ? colors.onPrimary
                              : colors.primary,
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'سورة ${status.surahName}',
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 17,
                            fontWeight: FontWeight.w800,
                            color: colors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${ArabicNumerals.integer(status.cachedAyahs)} / ${ArabicNumerals.integer(status.totalAyahs)} آية'
                          '${status.cachedBytes == 0 ? '' : ' · ${_formatBytes(status.cachedBytes)}'}',
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 12.5,
                            color: colors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (!status.isFullyCached)
                    IconButton(
                      tooltip: status.isPartiallyCached
                          ? 'تنزيل التسجيلات الناقصة'
                          : 'تنزيل السورة',
                      onPressed: downloading ? null : onDownload,
                      style: IconButton.styleFrom(
                        backgroundColor: colors.primaryContainer,
                        foregroundColor: colors.primary,
                        disabledBackgroundColor: colors.surfaceSoft,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.download_rounded, size: 22),
                    ),
                  if (onRemove != null) ...[
                    if (!status.isFullyCached) const SizedBox(width: 8),
                    IconButton(
                      tooltip: 'حذف التلاوات المحفوظة',
                      onPressed: onRemove,
                      style: IconButton.styleFrom(
                        backgroundColor: scheme.errorContainer,
                        foregroundColor: scheme.onErrorContainer,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
                        ),
                      ),
                      icon: const Icon(Icons.delete_outline_rounded, size: 22),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: status.cachedAyahs == 0
                          ? colors.surfaceSoft
                          : colors.primaryContainer,
                      borderRadius: BorderRadius.circular(99),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          stateIcon,
                          size: 15,
                          color: status.cachedAyahs == 0
                              ? colors.textSecondary
                              : colors.primary,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          state,
                          style: TextStyle(
                            fontFamily: AppFonts.thmanyahSans,
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: status.cachedAyahs == 0
                                ? colors.textSecondary
                                : colors.primary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (status.cachedAyahs > 0) ...[
                    const SizedBox(width: 10),
                    Text(
                      '٪${ArabicNumerals.integer((fraction * 100).round(), groupThousands: false)}',
                      style: TextStyle(
                        fontFamily: AppFonts.thmanyahSans,
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: colors.textSecondary,
                      ),
                    ),
                  ],
                ],
              ),
              if (status.cachedAyahs > 0) ...[
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: fraction,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(99),
                  color: colors.progress,
                  backgroundColor: colors.progressTrack,
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Task 14 prototype card: the single Maryam surah file (Alafasy,
/// MP3Quran) with size, progress, pause/resume, integrity state and
/// deletion. Attribution is shown here as the rights audit requires.
final class _MaryamPrototypeCard extends StatelessWidget {
  const _MaryamPrototypeCard({required this.runtime, required this.onDelete});

  final QuranAudioRuntime runtime;
  final Future<void> Function() onDelete;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final store = runtime.maryamStore;
    return AnimatedBuilder(
      animation: store,
      builder: (context, _) {
        final status = switch (store.state) {
          MaryamDownloadState.downloaded => 'محفوظة كاملة · تعمل دون اتصال',
          MaryamDownloadState.downloading =>
            'جارٍ التنزيل · ${_formatBytes(store.receivedBytes)} من '
                '${_formatBytes(store.totalBytes)}',
          MaryamDownloadState.paused =>
            'متوقف مؤقتًا · ${_formatBytes(store.receivedBytes)} من '
                '${_formatBytes(store.totalBytes)}',
          MaryamDownloadState.error => store.errorMessage ?? 'حدث خطأ.',
          MaryamDownloadState.notDownloaded => 'غير محفوظة على الجهاز',
        };
        return AppGlassSurface(
          borderRadius: BorderRadius.circular(24),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.graphic_eq_rounded,
                        color: colors.primary,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'سورة مريم · ملف سورة كامل',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 16,
                              fontWeight: FontWeight.w800,
                              color: colors.textPrimary,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            'مشاري راشد العفاسي · MP3Quran · '
                            '${_formatBytes(MaryamAlafasyPrototype.totalBytes)} · '
                            'تظليل الآية أثناء التلاوة',
                            style: TextStyle(
                              fontFamily: AppFonts.thmanyahSans,
                              fontSize: 12.5,
                              height: 1.45,
                              color: colors.textSecondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  status,
                  style: TextStyle(
                    fontFamily: AppFonts.thmanyahSans,
                    fontSize: 13,
                    color: colors.textSecondary,
                  ),
                ),
                if (store.isDownloading || store.hasPartial) ...[
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: store.receivedBytes == 0 ? null : store.progress,
                    color: colors.primary,
                  ),
                ],
                if (store.isDownloaded && store.sha256Hex != null) ...[
                  const SizedBox(height: 6),
                  Text(
                    'تم التحقق من سلامة الملف (SHA-256: '
                    '${store.sha256Hex!.substring(0, 12)}…)',
                    style: TextStyle(
                      fontFamily: AppFonts.thmanyahSans,
                      fontSize: 12,
                      color: colors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                Row(
                  children: [
                    if (store.isDownloading)
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: () => store.pause(),
                          icon: const Icon(Icons.pause_rounded, size: 18),
                          label: const Text('إيقاف مؤقت'),
                        ),
                      )
                    else if (!store.isDownloaded)
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () => store.download(),
                          icon: const Icon(Icons.download_rounded, size: 18),
                          label: Text(
                            store.hasPartial ? 'استئناف التنزيل' : 'تنزيل',
                          ),
                        ),
                      ),
                    if (store.isDownloaded || store.hasPartial) ...[
                      if (!store.isDownloaded) const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: onDelete,
                          icon: const Icon(
                            Icons.delete_outline_rounded,
                            size: 18,
                          ),
                          label: const Text('حذف'),
                        ),
                      ),
                    ],
                  ],
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

final class _OfflineDownloadDialog extends StatefulWidget {
  const _OfflineDownloadDialog({
    required this.runtime,
    required this.preflight,
  });
  final QuranAudioRuntime runtime;
  final QuranAudioPreflight preflight;

  @override
  State<_OfflineDownloadDialog> createState() => _OfflineDownloadDialogState();
}

class _OfflineDownloadDialogState extends State<_OfflineDownloadDialog> {
  @override
  void initState() {
    super.initState();
    widget.runtime.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final completed = await widget.runtime.downloadPreparedForOffline(
      widget.preflight,
      authorization: widget.preflight.authorize(),
    );
    if (mounted) Navigator.pop(context, completed);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.runtime.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    final ready = widget.runtime.offlineDownloadReadyCount;
    final total = widget.runtime.offlineDownloadTotalCount == 0
        ? widget.preflight.ayahCount
        : widget.runtime.offlineDownloadTotalCount;
    final fraction = total == 0 ? null : (ready / total).clamp(0.0, 1.0);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
        icon: Container(
          width: 56,
          height: 56,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Icon(
            Icons.downloading_rounded,
            size: 28,
            color: colors.primary,
          ),
        ),
        title: Text(
          'جارٍ حفظ التلاوة',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: AppFonts.thmanyahSans,
            fontSize: 19,
            fontWeight: FontWeight.w800,
            color: colors.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(
              value: fraction,
              minHeight: 8,
              borderRadius: BorderRadius.circular(99),
              color: colors.progress,
              backgroundColor: colors.progressTrack,
            ),
            const SizedBox(height: 16),
            Text(
              'تم التحقق من ${ArabicNumerals.integer(ready)} من ${ArabicNumerals.integer(total)}',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontFamily: AppFonts.thmanyahSans,
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: colors.textPrimary,
              ),
            ),
            if (fraction != null) ...[
              const SizedBox(height: 4),
              Text(
                '٪${ArabicNumerals.integer((fraction * 100).round(), groupThousands: false)}',
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
            ],
            if (widget.runtime.offlineDownloadReceivedBytes > 0) ...[
              const SizedBox(height: 4),
              Text(
                _formatBytes(widget.runtime.offlineDownloadReceivedBytes),
                style: TextStyle(
                  fontFamily: AppFonts.thmanyahSans,
                  fontSize: 13,
                  color: colors.textSecondary,
                ),
              ),
            ],
          ],
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: [
          TextButton.icon(
            onPressed: () {
              widget.runtime.cancelOfflineDownload();
              Navigator.pop(context, false);
            },
            icon: const Icon(Icons.close_rounded, size: 18),
            label: const Text('إلغاء التنزيل'),
          ),
        ],
      ),
    );
  }
}

String _formatBytes(int bytes) {
  if (bytes < 1024) return '${ArabicNumerals.integer(bytes)} بايت';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} كيلوبايت';
  }
  return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} ميجابايت';
}
