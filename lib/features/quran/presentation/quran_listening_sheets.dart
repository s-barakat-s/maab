import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/audio/application/maryam_alafasy.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

final class QuranListeningScopeOption {
  const QuranListeningScopeOption({
    required this.label,
    required this.subtitle,
    required this.icon,
    this.request,
    this.custom = false,
  });

  final String label;
  final String subtitle;
  final IconData icon;
  final QuranPlaybackRequest? request;
  final bool custom;
}

final class QuranListeningChoice {
  const QuranListeningChoice({required this.label, required this.request});
  final String label;
  final QuranPlaybackRequest request;
}

Future<QuranListeningChoice?> showQuranListeningScopeSheet(
  BuildContext context, {
  required List<QuranListeningScopeOption> options,
  required QuranRepository repository,
  required AyahKey customStart,
  required AyahKey customEnd,
}) async {
  final selected = await showModalBottomSheet<QuranListeningScopeOption>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .82,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'الاستماع إلى',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'اختر نطاق التلاوة. لن يبدأ أي تنزيل قبل مراجعتك وتأكيدك.',
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: context.appColors.textSecondary,
                    ),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 20),
                itemCount: options.length,
                separatorBuilder: (_, _) => const SizedBox(height: 4),
                itemBuilder: (context, index) {
                  final option = options[index];
                  return Semantics(
                    button: true,
                    label: '${option.label}، ${option.subtitle}',
                    child: ListTile(
                      minTileHeight: 64,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(18),
                      ),
                      leading: CircleAvatar(
                        backgroundColor: context.appColors.primary.withValues(
                          alpha: .1,
                        ),
                        foregroundColor: context.appColors.primary,
                        child: Icon(option.icon, size: 22),
                      ),
                      title: Text(option.label),
                      subtitle: Text(option.subtitle),
                      trailing: const Icon(Icons.chevron_left_rounded),
                      onTap: () => Navigator.of(context).pop(option),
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
  if (selected == null) return null;
  if (!selected.custom) {
    return QuranListeningChoice(
      label: selected.label,
      request: selected.request!,
    );
  }
  if (!context.mounted) return null;
  final request = await showQuranCustomRangeSheet(
    context,
    repository: repository,
    initialStart: customStart,
    initialEnd: customEnd,
  );
  return request == null
      ? null
      : QuranListeningChoice(label: 'نطاق مخصص', request: request);
}

Future<QuranPlaybackRequest?> showQuranCustomRangeSheet(
  BuildContext context, {
  required QuranRepository repository,
  required AyahKey initialStart,
  required AyahKey initialEnd,
}) async {
  final surahs = await repository.getSurahs();
  if (!context.mounted || surahs.isEmpty) return null;
  final byNumber = {for (final surah in surahs) surah.number: surah};
  var startSurah = initialStart.surahNumber;
  var startAyah = initialStart.ayahNumber;
  var endSurah = initialEnd.surahNumber;
  var endAyah = initialEnd.ayahNumber;
  String? error;

  return showModalBottomSheet<QuranPlaybackRequest>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => StatefulBuilder(
      builder: (context, setModalState) {
        final start = AyahKey(startSurah, startAyah);
        final end = AyahKey(endSurah, endAyah);
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: EdgeInsets.fromLTRB(
              20,
              0,
              20,
              16 + MediaQuery.viewInsetsOf(context).bottom,
            ),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'تحديد نطاق الاستماع',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                  const SizedBox(height: 16),
                  _RangeFields(
                    title: 'البداية',
                    surahs: surahs,
                    surahNumber: startSurah,
                    ayahNumber: startAyah,
                    onSurahChanged: (value) => setModalState(() {
                      startSurah = value;
                      startAyah = startAyah.clamp(
                        1,
                        byNumber[value]!.ayahCount,
                      );
                      error = null;
                    }),
                    onAyahChanged: (value) => setModalState(() {
                      startAyah = value;
                      error = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  _RangeFields(
                    title: 'النهاية',
                    surahs: surahs,
                    surahNumber: endSurah,
                    ayahNumber: endAyah,
                    onSurahChanged: (value) => setModalState(() {
                      endSurah = value;
                      endAyah = endAyah.clamp(1, byNumber[value]!.ayahCount);
                      error = null;
                    }),
                    onAyahChanged: (value) => setModalState(() {
                      endAyah = value;
                      error = null;
                    }),
                  ),
                  const SizedBox(height: 16),
                  DecoratedBox(
                    decoration: BoxDecoration(
                      color: context.appColors.primary.withValues(alpha: .08),
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Text(
                        'من ${byNumber[startSurah]!.nameArabic}، الآية '
                        '${ArabicNumerals.integer(startAyah, groupThousands: false)} '
                        'إلى ${byNumber[endSurah]!.nameArabic}، الآية '
                        '${ArabicNumerals.integer(endAyah, groupThousands: false)}',
                      ),
                    ),
                  ),
                  if (error != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ],
                  const SizedBox(height: 20),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.of(context).pop(),
                          child: const Text('إلغاء'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: FilledButton(
                          onPressed: () {
                            if (start.compareTo(end) > 0) {
                              setModalState(() {
                                error = 'يجب أن تسبق بداية النطاق نهايته.';
                              });
                              return;
                            }
                            Navigator.of(
                              context,
                            ).pop(QuranPlaybackRequest.customRange(start, end));
                          },
                          child: const Text('متابعة'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Future<bool?> showQuranDownloadConsentSheet(
  BuildContext context, {
  required QuranAudioPreflight preflight,
  required String scopeLabel,
  bool startPlayback = true,
}) {
  return showModalBottomSheet<bool>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    isDismissible: true,
    showDragHandle: true,
    builder: (context) => Builder(
      builder: (context) {
        final first = preflight.sequence.items.first;
        final last = preflight.sequence.items.last;
        final known = preflight.knownNewDownloadBytes;
        return Directionality(
          textDirection: TextDirection.rtl,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        backgroundColor: context.appColors.primary.withValues(
                          alpha: .1,
                        ),
                        foregroundColor: context.appColors.primary,
                        child: const Icon(Icons.download_for_offline_outlined),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'تجهيز التلاوة',
                          style: Theme.of(context).textTheme.headlineSmall,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    startPlayback
                        ? 'سيتم تنزيل جميع الآيات المطلوبة قبل بدء التلاوة، وحفظها للاستماع دون اتصال.'
                        : 'سيتم تنزيل التسجيلات الناقصة والتحقق منها وحفظها للاستماع لاحقًا دون تشغيل التلاوة.',
                  ),
                  const SizedBox(height: 16),
                  _PreflightRow(label: 'النطاق', value: scopeLabel),
                  _PreflightRow(
                    label: 'البداية',
                    value:
                        '${first.surahName} ${ArabicNumerals.integer(first.ayahKey.ayahNumber, groupThousands: false)}',
                  ),
                  _PreflightRow(
                    label: 'النهاية',
                    value:
                        '${last.surahName} ${ArabicNumerals.integer(last.ayahKey.ayahNumber, groupThousands: false)}',
                  ),
                  _PreflightRow(
                    label: 'عدد الآيات',
                    value: ArabicNumerals.integer(preflight.ayahCount),
                  ),
                  _PreflightRow(
                    label: 'المحفوظ على الجهاز',
                    value: preflight.cachedCount == 0
                        ? ArabicNumerals.integer(0)
                        : '${ArabicNumerals.integer(preflight.cachedCount)} (${_formatDecimalMegabytes(preflight.cachedBytes)})',
                  ),
                  _PreflightRow(
                    label: 'المطلوب تنزيله',
                    value: ArabicNumerals.integer(preflight.missingCount),
                  ),
                  if (!preflight.hasExactMissingSize) ...[
                    const SizedBox(height: 4),
                    Text(
                      'تعذر معرفة الحجم الكامل بدقة من بيانات الخادم.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: context.appColors.textSecondary,
                      ),
                    ),
                  ],
                  _PreflightRow(
                    label: preflight.hasExactMissingSize
                        ? 'حجم التنزيل'
                        : 'الحجم المتوقع',
                    value: preflight.hasExactMissingSize && known != null
                        ? _formatDecimalMegabytes(known)
                        : 'الحجم الإجمالي غير معروف بدقة',
                  ),
                  const SizedBox(height: 12),
                  Text(
                    preflight.ayahCount >= 50
                        ? 'تنبيه: هذا نطاق كبير، وسينزّل التطبيق كل التسجيلات الناقصة قبل بدء الاستماع.'
                        : 'لن يبدأ الاستماع حتى يكتمل تجهيز جميع الآيات.',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: context.appColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 20),
                  FilledButton.icon(
                    onPressed: () => Navigator.of(context).pop(true),
                    icon: Icon(
                      startPlayback
                          ? Icons.play_arrow_rounded
                          : Icons.download_rounded,
                    ),
                    label: Text(
                      startPlayback
                          ? 'تنزيل وبدء الاستماع'
                          : 'تنزيل للحفظ دون اتصال',
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('إلغاء'),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    ),
  );
}

Future<bool> prepareConsentAndPlayQuran(
  BuildContext context, {
  required QuranAyahAudioAction action,
  required QuranRepository repository,
  required QuranListeningChoice choice,
}) async {
  // Task 14 prototype: Alafasy + a range inside Maryam plays from the
  // single MP3Quran surah file. Consent (stream or download) is
  // collected here, exactly like the per-ayah download consent below.
  if (action is QuranAudioRuntime) {
    final runtime = action;
    await runtime.ensureReciterPreferenceLoaded();
    if (runtime.isMaryamPrototypeRequest(choice.request)) {
      if (!context.mounted) return false;
      return _prepareMaryamAndPlay(context, runtime, repository, choice);
    }
  }
  late final QuranAudioPreflight preflight;
  try {
    preflight = await action.prepareRequest(repository, choice.request);
  } on Object {
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          const SnackBar(
            content: Text(
              'تعذر تجهيز نطاق الاستماع. اختر نطاقًا آخر وحاول مجددًا.',
            ),
          ),
        );
    }
    return false;
  }
  if (!context.mounted) return false;
  if (preflight.isFullyCached) return action.playPrepared(preflight);
  final confirmed = await showQuranDownloadConsentSheet(
    context,
    preflight: preflight,
    scopeLabel: choice.label,
  );
  if (confirmed != true || !context.mounted) return false;
  return showQuranPreparationSheet(
    context,
    action: action,
    preflight: preflight,
  );
}

Future<bool> showQuranPreparationSheet(
  BuildContext context, {
  required QuranAyahAudioAction action,
  required QuranAudioPreflight preflight,
}) async {
  final result = await showDialog<bool>(
    context: context,
    barrierDismissible: false,
    builder: (_) =>
        _QuranPreparationDialog(action: action, preflight: preflight),
  );
  return result ?? false;
}

Future<bool> _prepareMaryamAndPlay(
  BuildContext context,
  QuranAudioRuntime runtime,
  QuranRepository repository,
  QuranListeningChoice choice,
) async {
  await runtime.maryamStore.refresh();
  if (!context.mounted) return false;
  if (runtime.maryamStore.isDownloaded) {
    return runtime.playMaryamPrototype(repository, choice.request);
  }
  final decision = await showModalBottomSheet<String>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (context) => Directionality(
      textDirection: TextDirection.rtl,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: context.appColors.primary.withValues(
                    alpha: .1,
                  ),
                  foregroundColor: context.appColors.primary,
                  child: const Icon(Icons.graphic_eq_rounded),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'تلاوة سورة مريم',
                    style: Theme.of(context).textTheme.headlineSmall,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'مشاري راشد العفاسي — ملف سورة كامل من MP3Quran '
              '(${_formatDecimalMegabytes(MaryamAlafasyPrototype.totalBytes)}) '
              'مع تظليل الآية أثناء التلاوة. النطاق: ${choice.label}.',
            ),
            const SizedBox(height: 20),
            FilledButton.icon(
              onPressed: () => Navigator.of(context).pop('stream'),
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('تشغيل بالبث الآن'),
            ),
            const SizedBox(height: 8),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).pop('download'),
              icon: const Icon(Icons.download_rounded),
              label: const Text('تنزيل ثم التشغيل دون اتصال'),
            ),
            const SizedBox(height: 8),
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('إلغاء'),
            ),
          ],
        ),
      ),
    ),
  );
  if (!context.mounted || decision == null) return false;
  if (decision == 'download') {
    final downloaded = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _MaryamDownloadDialog(runtime: runtime),
    );
    if (downloaded != true || !context.mounted) return false;
  }
  return runtime.playMaryamPrototype(repository, choice.request);
}

final class _MaryamDownloadDialog extends StatefulWidget {
  const _MaryamDownloadDialog({required this.runtime});

  final QuranAudioRuntime runtime;

  @override
  State<_MaryamDownloadDialog> createState() => _MaryamDownloadDialogState();
}

class _MaryamDownloadDialogState extends State<_MaryamDownloadDialog> {
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    widget.runtime.maryamStore.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _download());
  }

  Future<void> _download() async {
    final completed = await widget.runtime.maryamStore.download();
    if (!mounted || _finishing) return;
    if (completed) {
      _finishing = true;
      Navigator.of(context).pop(true);
    }
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    widget.runtime.maryamStore.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.runtime.maryamStore;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        icon: const Icon(Icons.downloading_rounded),
        title: const Text('تنزيل سورة مريم'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(
              value: store.receivedBytes == 0 ? null : store.progress,
            ),
            const SizedBox(height: 16),
            Text(
              '${_formatDecimalMegabytes(store.receivedBytes)} من '
              '${_formatDecimalMegabytes(store.totalBytes)}',
              textAlign: TextAlign.center,
            ),
            if (store.errorMessage != null) ...[
              const SizedBox(height: 8),
              Text(store.errorMessage!, textAlign: TextAlign.center),
            ],
          ],
        ),
        actions: [
          if (store.isDownloading)
            TextButton(
              onPressed: () => store.pause(),
              child: const Text('إيقاف مؤقت'),
            )
          else if (!store.isDownloaded)
            TextButton(
              onPressed: _download,
              child: Text(store.hasPartial ? 'استئناف' : 'إعادة المحاولة'),
            ),
          TextButton(
            onPressed: () {
              _finishing = true;
              if (store.isDownloading) store.pause();
              Navigator.of(context).pop(false);
            },
            child: const Text('إلغاء'),
          ),
        ],
      ),
    );
  }
}

final class _QuranPreparationDialog extends StatefulWidget {
  const _QuranPreparationDialog({
    required this.action,
    required this.preflight,
  });

  final QuranAyahAudioAction action;
  final QuranAudioPreflight preflight;

  @override
  State<_QuranPreparationDialog> createState() =>
      _QuranPreparationDialogState();
}

final class _QuranPreparationDialogState
    extends State<_QuranPreparationDialog> {
  bool _finishing = false;

  @override
  void initState() {
    super.initState();
    widget.action.addListener(_refresh);
    WidgetsBinding.instance.addPostFrameCallback((_) => _prepare());
  }

  Future<void> _prepare() async {
    final played = await widget.action.playPrepared(
      widget.preflight,
      authorization: widget.preflight.authorize(),
    );
    if (!mounted || _finishing) return;
    _finishing = true;
    Navigator.of(context).pop(played);
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  void _cancel() {
    if (_finishing) return;
    _finishing = true;
    widget.action.cancelDownload();
    Navigator.of(context).pop(false);
  }

  @override
  void dispose() {
    widget.action.removeListener(_refresh);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ready = widget.action.preparationReadyCount;
    final total = widget.action.preparationTotalCount == 0
        ? widget.preflight.ayahCount
        : widget.action.preparationTotalCount;
    final remaining = (total - ready).clamp(0, total);
    final bytes = widget.action.preparationReceivedBytes;
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        icon: const Icon(Icons.downloading_rounded),
        title: const Text('جارٍ تجهيز التلاوة'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            LinearProgressIndicator(value: total == 0 ? null : ready / total),
            const SizedBox(height: 16),
            Text(
              'تم تجهيز ${ArabicNumerals.integer(ready)} من '
              '${ArabicNumerals.integer(total)} تسجيلات',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 6),
            Text(
              'المتبقي: ${ArabicNumerals.integer(remaining)}',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (bytes > 0) ...[
              const SizedBox(height: 6),
              Text(
                'تم استلام ${_formatDecimalMegabytes(bytes)}',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ],
        ),
        actions: [TextButton(onPressed: _cancel, child: const Text('إلغاء'))],
      ),
    );
  }
}

final class _RangeFields extends StatelessWidget {
  const _RangeFields({
    required this.title,
    required this.surahs,
    required this.surahNumber,
    required this.ayahNumber,
    required this.onSurahChanged,
    required this.onAyahChanged,
  });

  final String title;
  final List<QuranSurah> surahs;
  final int surahNumber;
  final int ayahNumber;
  final ValueChanged<int> onSurahChanged;
  final ValueChanged<int> onAyahChanged;

  @override
  Widget build(BuildContext context) {
    final surah = surahs.firstWhere((value) => value.number == surahNumber);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(title, style: Theme.of(context).textTheme.titleMedium),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              flex: 2,
              child: DropdownButtonFormField<int>(
                key: ValueKey('$title-surah-$surahNumber'),
                initialValue: surahNumber,
                decoration: const InputDecoration(labelText: 'السورة'),
                items: [
                  for (final value in surahs)
                    DropdownMenuItem(
                      value: value.number,
                      child: Text(value.nameArabic),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) onSurahChanged(value);
                },
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: DropdownButtonFormField<int>(
                key: ValueKey('$title-ayah-$surahNumber-$ayahNumber'),
                initialValue: ayahNumber,
                decoration: const InputDecoration(labelText: 'الآية'),
                items: [
                  for (var value = 1; value <= surah.ayahCount; value++)
                    DropdownMenuItem(
                      value: value,
                      child: Text(
                        ArabicNumerals.integer(value, groupThousands: false),
                      ),
                    ),
                ],
                onChanged: (value) {
                  if (value != null) onAyahChanged(value);
                },
              ),
            ),
          ],
        ),
      ],
    );
  }
}

final class _PreflightRow extends StatelessWidget {
  const _PreflightRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 5),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Text(
            label,
            style: TextStyle(color: context.appColors.textSecondary),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(child: Text(value, textAlign: TextAlign.end)),
      ],
    ),
  );
}

String _formatDecimalMegabytes(int bytes) =>
    '${(bytes / 1000000).toStringAsFixed(bytes >= 10000000 ? 1 : 2)} MB';
