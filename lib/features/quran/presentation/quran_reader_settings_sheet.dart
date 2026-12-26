import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_style.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';

Future<void> showQuranReciterSelectionSheet(
  BuildContext context,
  QuranAudioRuntime runtime, {
  VoidCallback? onOpenReaderSettings,
}) => showQuranSheet<void>(
  context: context,
  builder: (context) => Directionality(
    textDirection: TextDirection.rtl,
    child: Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 14),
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
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              trailing: runtime.selectedReciter.editionId == reciter.editionId
                  ? const QuranIcon(QuranGlyph.check, size: 20)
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
            Divider(
              height: 24,
              thickness: 1,
              color: QuranReadingStyle.of(context).line,
            ),
            ListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              title: const Text('إعدادات العرض'),
              trailing: const QuranIcon(QuranGlyph.chevron, size: 18),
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
}) => showQuranSheet<void>(
  context: context,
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
    final style = QuranReadingStyle.of(context);

    return ConstrainedBox(
      constraints: BoxConstraints(
        maxHeight: MediaQuery.sizeOf(context).height * .86,
      ),
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(22, 6, 22, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            QuranSheetHeader(
              title: 'العرض',
              onClose: () => Navigator.of(context).pop(),
            ),
            const SizedBox(height: 14),
            const _SettingsLabel('مظهر الصفحة'),
            Row(
              children: [
                for (final dark in const [true, false]) ...[
                  if (!dark) const SizedBox(width: 12),
                  Expanded(
                    child: _PaperChoice(
                      key: ValueKey('quran-paper-${dark ? 'dark' : 'light'}'),
                      dark: dark,
                      selected: style.dark == dark,
                      onTap: () =>
                          AppPreferencesRepository.instance.setDarkMode(dark),
                    ),
                  ),
                ],
              ],
            ),
            if (widget.audioRuntime case final runtime?) ...[
              const SizedBox(height: 20),
              const _SettingsLabel('القارئ'),
              DropdownButtonFormField<QuranAudioReciter>(
                key: const ValueKey('quran-reciter-picker'),
                initialValue: runtime.selectedReciter,
                isExpanded: true,
                dropdownColor: style.sheet,
                borderRadius: BorderRadius.circular(18),
                style: style.sans(15),
                icon: const QuranIcon(QuranGlyph.chevronDown, size: 18),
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
            ],
            const SizedBox(height: 12),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('متابعة التلاوة تلقائيًا'),
              subtitle: const Text('ينتقل المصحف إلى الآية المسموعة.'),
              value: _autoFollow,
              onChanged: (value) {
                setState(() => _autoFollow = value);
                widget.onAutoFollowChanged(value);
              },
            ),
            Divider(height: 1, thickness: 1, color: style.line),
            SwitchListTile(
              contentPadding: EdgeInsets.zero,
              title: const Text('إظهار الترجمة أثناء الاستماع'),
              subtitle: Text(
                translationInstalled
                    ? '${controller!.spec.title} · ${controller.spec.publisher}'
                    : 'لا توجد ترجمة مثبتة. ثبّتها من «الترجمة» بعد الضغط على آية.',
              ),
              value: translationInstalled && _translationVisible,
              onChanged: translationInstalled
                  ? (value) {
                      setState(() => _translationVisible = value);
                      widget.onTranslationVisibilityChanged(value);
                    }
                  : null,
            ),
          ],
        ),
      ),
    );
  }
}

final class _SettingsLabel extends StatelessWidget {
  const _SettingsLabel(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: 4, bottom: 8),
      child: Text(text, style: style.sans(13, color: style.faint)),
    );
  }
}

/// A small sheet of paper, dark or light.
final class _PaperChoice extends StatelessWidget {
  const _PaperChoice({
    required this.dark,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final bool dark;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final style = QuranReadingStyle.of(context);
    final ink = dark ? const Color(0xFFF0EAD8) : const Color(0xFF17211C);
    return Semantics(
      button: true,
      selected: selected,
      label: dark ? 'داكن' : 'فاتح',
      excludeSemantics: true,
      onTap: onTap,
      child: Column(
        children: [
          Material(
            color: dark ? const Color(0xFF0A1512) : const Color(0xFFFBF8EE),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(22),
              side: BorderSide(
                color: selected ? style.accent : style.line,
                width: selected ? 2 : 1,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: onTap,
              child: SizedBox(
                height: 82,
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var line = 0; line < 4; line++)
                      Container(
                        height: 3,
                        margin: EdgeInsetsDirectional.fromSTEB(
                          34,
                          5,
                          line == 3 ? 78 : 34,
                          5,
                        ),
                        decoration: BoxDecoration(
                          color: ink.withValues(alpha: .6),
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            dark ? 'داكن' : 'فاتح',
            style: style.sans(
              14,
              bold: selected,
              color: selected ? style.text : style.soft,
            ),
          ),
        ],
      ),
    );
  }
}
