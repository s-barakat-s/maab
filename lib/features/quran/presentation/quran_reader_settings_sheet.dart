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
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxHeight: MediaQuery.sizeOf(context).height * .86,
        ),
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'إعدادات عرض المصحف',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 6),
              Text(
                'هذه الإعدادات للقراءة والعرض فقط. السرعة والتكرار في مشغل الصوت.',
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: context.appColors.textSecondary,
                ),
              ),
              const SizedBox(height: 20),
              if (widget.audioRuntime case final runtime?) ...[
                Text('القارئ', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                DropdownButtonFormField<QuranAudioReciter>(
                  key: const ValueKey('quran-reciter-picker'),
                  initialValue: runtime.selectedReciter,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.record_voice_over_rounded),
                    border: OutlineInputBorder(),
                  ),
                  items: [
                    for (final reciter in runtime.availableReciters)
                      DropdownMenuItem(
                        value: reciter,
                        child: Text(reciter.nameArabic),
                      ),
                  ],
                  onChanged: (reciter) {
                    if (reciter != null) runtime.selectReciter(reciter);
                  },
                ),
                const SizedBox(height: 8),
                Text(
                  'يُحفظ اختيار القارئ، وتبقى تنزيلات كل قارئ منفصلة.',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: context.appColors.textSecondary,
                  ),
                ),
                const Divider(height: 32),
              ],
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('متابعة التلاوة تلقائيًا'),
                subtitle: const Text(
                  'ينتقل المصحف إلى الآية المسموعة، مع بقاء التعليق اليدوي والاستئناف.',
                ),
                value: _autoFollow,
                onChanged: (value) {
                  setState(() => _autoFollow = value);
                  widget.onAutoFollowChanged(value);
                },
              ),
              const Divider(),
              SwitchListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                title: const Text('إظهار الترجمة أثناء الاستماع'),
                subtitle: Text(
                  translationInstalled
                      ? 'تظهر ترجمة الآية الحالية المثبتة محليًا.'
                      : 'لا توجد ترجمة مثبتة محليًا. ثبّتها من إجراء «ترجمة» للآية.',
                ),
                value: translationInstalled && _translationVisible,
                onChanged: translationInstalled
                    ? (value) {
                        setState(() => _translationVisible = value);
                        widget.onTranslationVisibilityChanged(value);
                      }
                    : null,
              ),
              const SizedBox(height: 8),
              Text(
                'الترجمة المتاحة',
                style: Theme.of(context).textTheme.titleMedium,
              ),
              const SizedBox(height: 6),
              ListTile(
                enabled: translationInstalled,
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.translate_rounded),
                title: Text(controller?.spec.title ?? 'لا توجد ترجمة متاحة'),
                subtitle: Text(
                  translationInstalled
                      ? 'مثبتة ومحددة · ${controller!.spec.publisher}'
                      : 'غير مثبتة',
                ),
                trailing: translationInstalled
                    ? const Icon(Icons.check_circle_rounded)
                    : null,
              ),
              const Divider(),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  Theme.of(context).brightness == Brightness.dark
                      ? Icons.dark_mode_outlined
                      : Icons.light_mode_outlined,
                ),
                title: const Text('مظهر الصفحة'),
                subtitle: const Text(
                  'يتبع مظهر التطبيق. تبقى ألوان التجويد محفوظة ولا يُعكس الرسم عكسًا لونيًا عامًا.',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
