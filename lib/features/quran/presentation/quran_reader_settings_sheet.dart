import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';

Future<void> showQuranReciterSelectionSheet(
  BuildContext context,
  QuranAudioRuntime runtime, {
  VoidCallback? onOpenReaderSettings,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  showDragHandle: true,
  builder: (context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 20),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('اختيار القارئ', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 8),
          for (final reciter in runtime.availableReciters)
            ListTile(
              key: ValueKey('quran-reciter-${reciter.editionId}'),
              title: Text(reciter.nameArabic),
              leading: const Icon(Icons.record_voice_over_rounded),
              trailing: runtime.selectedReciter.editionId == reciter.editionId
                  ? const Icon(Icons.check_circle_rounded)
                  : null,
              selected: runtime.selectedReciter.editionId == reciter.editionId,
              onTap: () async {
                await runtime.selectReciter(reciter);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          Text(
            'يُحفظ الاختيار، وتبقى تنزيلات كل قارئ منفصلة.',
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: context.appColors.textSecondary,
            ),
          ),
          if (onOpenReaderSettings != null) ...[
            const Divider(height: 24),
            ListTile(
              leading: const Icon(Icons.tune_rounded),
              title: const Text('إعدادات القراءة'),
              trailing: const Icon(Icons.chevron_left_rounded),
              onTap: () {
                Navigator.of(context).pop();
                onOpenReaderSettings();
              },
            ),
          ],
        ],
      ),
    ),
  ),
);

Future<void> showQuranReaderSettingsSheet(
  BuildContext context, {
  required bool autoFollowEnabled,
  required bool translationVisible,
  required QuranTranslationController? translationController,
  QuranAudioRuntime? audioRuntime,
  required ValueChanged<bool> onAutoFollowChanged,
  required ValueChanged<bool> onTranslationVisibilityChanged,
}) => showModalBottomSheet<void>(
  context: context,
  useSafeArea: true,
  isScrollControlled: true,
  showDragHandle: true,
  builder: (context) => _QuranReaderSettingsSheet(
    autoFollowEnabled: autoFollowEnabled,
    translationVisible: translationVisible,
    translationController: translationController,
    audioRuntime: audioRuntime,
    onAutoFollowChanged: onAutoFollowChanged,
    onTranslationVisibilityChanged: onTranslationVisibilityChanged,
  ),
);

final class _QuranReaderSettingsSheet extends StatefulWidget {
  const _QuranReaderSettingsSheet({
    required this.autoFollowEnabled,
    required this.translationVisible,
    required this.translationController,
    required this.audioRuntime,
    required this.onAutoFollowChanged,
    required this.onTranslationVisibilityChanged,
  });

  final bool autoFollowEnabled;
  final bool translationVisible;
  final QuranTranslationController? translationController;
  final QuranAudioRuntime? audioRuntime;
  final ValueChanged<bool> onAutoFollowChanged;
  final ValueChanged<bool> onTranslationVisibilityChanged;

  @override
  State<_QuranReaderSettingsSheet> createState() =>
      _QuranReaderSettingsSheetState();
}

class _QuranReaderSettingsSheetState extends State<_QuranReaderSettingsSheet> {
  late bool _autoFollow = widget.autoFollowEnabled;
  late bool _translationVisible = widget.translationVisible;

  @override
  Widget build(BuildContext context) {
    final controller = widget.translationController;
    final translationInstalled = controller?.isInstalled ?? false;
    final colors = context.appColors;
    final textTheme = Theme.of(context).textTheme;

    Widget group({
      required IconData icon,
      required String title,
      required List<Widget> children,
    }) => Container(
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
      decoration: BoxDecoration(
        color: colors.surfaceElevated,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: colors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, size: 20, color: colors.primary),
              ),
              const SizedBox(width: 10),
              Expanded(child: Text(title, style: textTheme.titleMedium)),
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );

    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .88,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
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
                      Icons.tune_rounded,
                      color: colors.primary,
                      size: 24,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'إعدادات عرض المصحف',
                      style: textTheme.headlineSmall,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'هذه الإعدادات للقراءة والعرض فقط. السرعة والتكرار في مشغل الصوت.',
                style: textTheme.bodyMedium?.copyWith(
                  color: colors.textSecondary,
                  height: 1.45,
                ),
              ),
              const SizedBox(height: 18),
              group(
                icon: Icons.record_voice_over_rounded,
                title: 'التلاوة',
                children: [
                  if (widget.audioRuntime case final runtime?) ...[
                    Text('القارئ', style: textTheme.titleSmall),
                    const SizedBox(height: 8),
                    DropdownButtonFormField<QuranAudioReciter>(
                      key: const ValueKey('quran-reciter-picker'),
                      initialValue: runtime.selectedReciter,
                      isExpanded: true,
                      dropdownColor: colors.surfaceElevated,
                      borderRadius: BorderRadius.circular(16),
                      decoration: InputDecoration(
                        filled: true,
                        fillColor: colors.surfaceSoft,
                        prefixIcon: const Icon(Icons.record_voice_over_rounded),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        enabledBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: colors.border),
                        ),
                        focusedBorder: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(16),
                          borderSide: BorderSide(color: colors.primary),
                        ),
                      ),
                      items: [
                        for (final reciter in runtime.availableReciters)
                          DropdownMenuItem(
                            value: reciter,
                            child: Text(
                              reciter.nameArabic,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (reciter) {
                        if (reciter != null) runtime.selectReciter(reciter);
                      },
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'يُحفظ اختيار القارئ، وتبقى تنزيلات كل قارئ منفصلة.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    Divider(height: 24, color: colors.border),
                  ],
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('متابعة التلاوة تلقائيًا'),
                    subtitle: Text(
                      'ينتقل المصحف إلى الآية المسموعة، مع بقاء التعليق اليدوي والاستئناف.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    value: _autoFollow,
                    onChanged: (value) {
                      setState(() => _autoFollow = value);
                      widget.onAutoFollowChanged(value);
                    },
                  ),
                ],
              ),
              const SizedBox(height: 14),
              group(
                icon: Icons.translate_rounded,
                title: 'الترجمة',
                children: [
                  SwitchListTile.adaptive(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('إظهار الترجمة أثناء الاستماع'),
                    subtitle: Text(
                      translationInstalled
                          ? 'تظهر ترجمة الآية الحالية المثبتة محليًا.'
                          : 'لا توجد ترجمة مثبتة محليًا. ثبّتها من إجراء «ترجمة» للآية.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                    value: translationInstalled && _translationVisible,
                    onChanged: translationInstalled
                        ? (value) {
                            setState(() => _translationVisible = value);
                            widget.onTranslationVisibilityChanged(value);
                          }
                        : null,
                  ),
                  Divider(height: 16, color: colors.border),
                  ListTile(
                    enabled: translationInstalled,
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.translate_rounded),
                    title: Text(
                      controller?.spec.title ?? 'لا توجد ترجمة متاحة',
                      style: textTheme.bodyMedium,
                    ),
                    subtitle: Text(
                      translationInstalled
                          ? 'مثبتة ومحددة · ${controller!.spec.publisher}'
                          : 'غير مثبتة',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                      ),
                    ),
                    trailing: translationInstalled
                        ? Icon(
                            Icons.check_circle_rounded,
                            color: colors.primary,
                          )
                        : null,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              group(
                icon: Theme.of(context).brightness == Brightness.dark
                    ? Icons.dark_mode_outlined
                    : Icons.light_mode_outlined,
                title: 'المظهر',
                children: [
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('مظهر الصفحة'),
                    subtitle: Text(
                      'يتبع مظهر التطبيق. تبقى ألوان التجويد محفوظة ولا يُعكس الرسم عكسًا لونيًا عامًا.',
                      style: textTheme.bodySmall?.copyWith(
                        color: colors.textSecondary,
                        height: 1.4,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
