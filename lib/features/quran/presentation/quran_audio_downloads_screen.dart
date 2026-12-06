import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/data/quran_audio_repository.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_listening_sheets.dart';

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
    builder: (context) => AlertDialog(
      title: Text(title),
      content: Text(message),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('إلغاء'),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: Theme.of(context).colorScheme.error,
            foregroundColor: Theme.of(context).colorScheme.onError,
          ),
          onPressed: () => Navigator.pop(context, true),
          child: const Text('حذف'),
        ),
      ],
    ),
  );

  void _message(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(text)));
  }

  @override
  Widget build(BuildContext context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      backgroundColor: Colors.transparent,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        title: const Text('التلاوات المحفوظة'),
      ),
      body: FutureBuilder<QuranAudioCacheInventory>(
        future: _inventory,
        builder: (context, snapshot) {
          if (snapshot.hasError) {
            return _InventoryLoadError(onRetry: _reload);
          }
          if (!snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final inventory = snapshot.requireData;
          return CustomScrollView(
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: _InventorySummary(
                    inventory: inventory,
                    reciterName: widget.runtime.selectedReciter.nameArabic,
                    onClearAll: () => _clearAll(inventory),
                  ),
                ),
              ),
              SliverList.builder(
                itemCount: inventory.surahs.length,
                itemBuilder: (context, index) {
                  final status = inventory.surahs[index];
                  return _SurahCacheTile(
                    status: status,
                    downloading: widget.runtime.isOfflineDownloadActive,
                    onDownload: () => _download(status),
                    onRemove: status.cachedAyahs == 0
                        ? null
                        : () => _remove(status),
                  );
                },
              ),
              const SliverToBoxAdapter(child: SizedBox(height: 32)),
            ],
          );
        },
      ),
    ),
  );
}

final class _InventoryLoadError extends StatelessWidget {
  const _InventoryLoadError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) => Center(
    child: Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text('تعذر تحميل التلاوات المحفوظة.'),
        const SizedBox(height: 12),
        FilledButton.tonal(
          onPressed: onRetry,
          child: const Text('إعادة المحاولة'),
        ),
      ],
    ),
  );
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
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ListTile(
            contentPadding: EdgeInsets.zero,
            leading: Icon(Icons.graphic_eq_rounded),
            title: Text(reciterName),
            subtitle: const Text(
              'المصحف متاح دون إنترنت · التلاوة تحتاج تنزيلًا مسبقًا',
            ),
          ),
          Text(
            '${ArabicNumerals.integer(inventory.recordingCount)} تسجيل موثّق · ${_formatBytes(inventory.sizeBytes)}',
          ),
          if (inventory.recordingCount > 0) ...[
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: onClearAll,
              icon: const Icon(Icons.delete_sweep_outlined),
              label: const Text('حذف كل تلاوات القرآن المحفوظة'),
            ),
          ],
        ],
      ),
    ),
  );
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
    final state = status.isFullyCached
        ? 'متاحة كاملة دون اتصال'
        : status.isPartiallyCached
        ? 'محفوظة جزئيًا'
        : 'غير منزّلة';
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 3),
      child: Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          minTileHeight: 76,
          leading: SizedBox.square(
            dimension: 44,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: context.appColors.primary.withValues(alpha: .1),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Center(
                child: Text(ArabicNumerals.integer(status.surahNumber)),
              ),
            ),
          ),
          title: Text('سورة ${status.surahName}'),
          subtitle: Text(
            '${ArabicNumerals.integer(status.cachedAyahs)} / ${ArabicNumerals.integer(status.totalAyahs)} · $state'
            '${status.cachedBytes == 0 ? '' : ' · ${_formatBytes(status.cachedBytes)}'}',
          ),
          trailing: PopupMenuButton<String>(
            tooltip: 'إجراءات السورة',
            onSelected: (value) {
              if (value == 'download') onDownload();
              if (value == 'remove') onRemove?.call();
            },
            itemBuilder: (context) => [
              if (!status.isFullyCached)
                PopupMenuItem(
                  value: 'download',
                  enabled: !downloading,
                  child: Text(
                    status.isPartiallyCached
                        ? 'تنزيل التسجيلات الناقصة'
                        : 'تنزيل السورة',
                  ),
                ),
              if (onRemove != null)
                const PopupMenuItem(
                  value: 'remove',
                  child: Text('حذف التلاوات المحفوظة'),
                ),
            ],
          ),
        ),
      ),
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
    final ready = widget.runtime.offlineDownloadReadyCount;
    final total = widget.runtime.offlineDownloadTotalCount == 0
        ? widget.preflight.ayahCount
        : widget.runtime.offlineDownloadTotalCount;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        icon: const Icon(Icons.downloading_rounded),
        title: const Text('جارٍ حفظ التلاوة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            LinearProgressIndicator(value: total == 0 ? null : ready / total),
            const SizedBox(height: 16),
            Text(
              'تم التحقق من ${ArabicNumerals.integer(ready)} من ${ArabicNumerals.integer(total)}',
              textAlign: TextAlign.center,
            ),
            if (widget.runtime.offlineDownloadReceivedBytes > 0)
              Text(_formatBytes(widget.runtime.offlineDownloadReceivedBytes)),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              widget.runtime.cancelOfflineDownload();
              Navigator.pop(context, false);
            },
            child: const Text('إلغاء التنزيل'),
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
