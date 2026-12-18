import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

Future<bool> showQuranTranslationDownloadSheet(
  BuildContext context,
  QuranTranslationController controller,
) async {
  await controller.initialize();
  if (!context.mounted) return false;
  if (controller.isInstalled) return true;
  return await showModalBottomSheet<bool>(
        context: context,
        isScrollControlled: true,
        useSafeArea: true,
        builder: (_) => _QuranTranslationDownloadSheet(controller: controller),
      ) ??
      false;
}

final class _QuranTranslationDownloadSheet extends StatefulWidget {
  const _QuranTranslationDownloadSheet({required this.controller});

  final QuranTranslationController controller;

  @override
  State<_QuranTranslationDownloadSheet> createState() =>
      _QuranTranslationDownloadSheetState();
}

final class _QuranTranslationDownloadSheetState
    extends State<_QuranTranslationDownloadSheet> {
  Future<void> _install() async {
    final installed = await widget.controller.install();
    if (installed && mounted) Navigator.of(context).pop(true);
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: widget.controller,
    builder: (context, _) {
      final controller = widget.controller;
      final colors = context.appColors;
      return Directionality(
        textDirection: TextDirection.rtl,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            24,
            8,
            24,
            24 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'تنزيل الترجمة الإنجليزية',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.titleLarge?.copyWith(
                  fontFamily: AppFonts.thmanyahSans,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              Text(
                'ترجمة مركز رواد الترجمة عبر QuranEnc. '
                'سيتم تنزيل ${_formatBytes(controller.spec.downloadSizeBytes)} '
                'مرة واحدة وحفظها داخل التطبيق للاستخدام دون إنترنت.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  height: 1.65,
                  color: colors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: colors.surfaceSoft,
                  borderRadius: BorderRadius.circular(18),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: .55),
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Icon(Icons.check_circle_rounded, color: colors.primary),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'الترجمة الإنجليزية',
                              style: Theme.of(context).textTheme.titleSmall
                                  ?.copyWith(
                                    fontFamily: AppFonts.thmanyahSans,
                                    color: colors.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'مركز رواد الترجمة · QuranEnc · تعمل دون إنترنت بعد التنزيل',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(
                                    height: 1.5,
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
              const SizedBox(height: 20),
              switch (controller.status) {
                QuranTranslationPackageStatus.checking => const Center(
                  child: CircularProgressIndicator(),
                ),
                QuranTranslationPackageStatus.downloading => Column(
                  children: [
                    LinearProgressIndicator(value: controller.progress),
                    const SizedBox(height: 10),
                    Text(
                      controller.progress == null
                          ? 'جارٍ التنزيل…'
                          : 'جارٍ التنزيل '
                                '${(controller.progress! * 100).round()}٪',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
                QuranTranslationPackageStatus.failed => Column(
                  children: [
                    Text(
                      _failureMessage(controller.failure?.kind),
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                    const SizedBox(height: 12),
                    FilledButton.icon(
                      onPressed: _install,
                      icon: const Icon(Icons.refresh_rounded),
                      label: const Text('إعادة المحاولة'),
                    ),
                  ],
                ),
                QuranTranslationPackageStatus.notInstalled => FilledButton.icon(
                  onPressed: _install,
                  icon: const Icon(Icons.download_rounded),
                  label: const Text('تنزيل وحفظ'),
                ),
                QuranTranslationPackageStatus.installed => FilledButton.icon(
                  onPressed: () => Navigator.of(context).pop(true),
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('فتح الترجمة'),
                ),
              },
              const SizedBox(height: 10),
              TextButton(
                onPressed:
                    controller.status ==
                        QuranTranslationPackageStatus.downloading
                    ? null
                    : () => Navigator.of(context).pop(false),
                child: const Text('ليس الآن'),
              ),
            ],
          ),
        ),
      );
    },
  );
}

String _formatBytes(int bytes) =>
    '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MiB '
    '(${bytes.toString()} bytes)';

String _failureMessage(QuranTranslationFailureKind? kind) => switch (kind) {
  QuranTranslationFailureKind.insufficientStorage =>
    'لا توجد مساحة تخزين كافية. حرّر بعض المساحة ثم حاول مجددًا.',
  QuranTranslationFailureKind.integrity =>
    'لم يجتز الملف فحص السلامة. لم يتم تثبيت أي محتوى غير موثوق.',
  QuranTranslationFailureKind.network =>
    'تعذر التنزيل. تحقق من الاتصال بالإنترنت ثم حاول مجددًا.',
  QuranTranslationFailureKind.unavailable =>
    'إصدار الترجمة المحدد غير متاح حاليًا لدى المصدر. حاول لاحقًا.',
  _ => 'تعذر تجهيز الترجمة. حاول مجددًا.',
};
