import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/radio_routes.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_driving_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_recent_screen.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_screen_shell.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_statistics_screen.dart';

/// Radio settings grouped into Playback, Experience, Personal data, and
/// Catalog. Every control is functional: no unavailable bitrate or
/// quality selectors, no global theme switch, and no placeholder for
/// future features.
class RadioSettingsScreen extends StatelessWidget {
  const RadioSettingsScreen({required this.scope, super.key});

  final RadioFeatureScope scope;

  Future<void> _update(
    BuildContext context,
    Future<void> Function() action,
  ) async {
    try {
      await action();
    } on Object {
      if (context.mounted) {
        ScaffoldMessenger.of(context)
          ..clearSnackBars()
          ..showSnackBar(
            const SnackBar(content: Text('تعذر حفظ الإعداد. حاول مرة أخرى.')),
          );
      }
    }
  }

  Future<void> _clearStatistics(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          title: const Text('مسح إحصاءات الاستماع'),
          content: const Text(
            'سيتم مسح أوقات الاستماع المسجلة محليًا. '
            'لن تتأثر مفضلاتك أو محطاتك المثبتة أو مجموعاتك أو سجل آخر استماع.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('إلغاء'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('مسح'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    // Clears stored totals and resets the active measurement baseline.
    await scope.listeningStats.clearStatistics();
    if (context.mounted) {
      ScaffoldMessenger.of(context)
        ..clearSnackBars()
        ..showSnackBar(
          const SnackBar(content: Text('تم مسح إحصاءات الاستماع.')),
        );
    }
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scope, scope.repository]),
    builder: (context, _) {
      final repository = scope.repository;
      final settings = repository.settings;
      return RadioScreenShell(
        title: 'إعدادات الإذاعة',
        subtitle: 'تحكم في سياسات التشغيل والتجربة',
        body: ListView(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 40),
          children: [
            _SettingsGroup(
              title: 'التشغيل',
              children: [
                _SettingsSwitchTile(
                  key: const ValueKey('radio-settings-wifi-only'),
                  title: 'الاستماع عبر Wi-Fi فقط',
                  subtitle: 'يُسمح ببدء البث وإعادة الاتصال على شبكة Wi-Fi '
                      'حالية مؤهلة فقط، ويتوقف البث تلقائيًا عند فقدانها. '
                      'لا يستأنف التشغيل تلقائيًا عند عودة Wi-Fi.',
                  value: settings.wifiOnlyPlayback,
                  onChanged: (value) => unawaited(
                    _update(
                      context,
                      () => scope.updateSettings(
                        settings.copyWith(wifiOnlyPlayback: value),
                      ),
                    ),
                  ),
                ),
                _SettingsVolumeTile(
                  key: const ValueKey('radio-settings-volume'),
                  title: 'مستوى صوت الإذاعة',
                  subtitle:
                      'يخصّص مستوى صوت بث الإذاعة فقط، ويُعاد مستوى الصوت '
                      'الأصلي تلقائيًا عند تشغيل القرآن أو الأذكار. '
                      'لا يغيّر مستوى صوت الجهاز.',
                  value: settings.volume,
                  divisions: 20,
                  onChanged: (value) => unawaited(
                    _update(
                      context,
                      () => scope.updateSettings(
                        settings.copyWith(volume: value),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'التجربة',
              children: [
                _SettingsSwitchTile(
                  key: const ValueKey('radio-settings-haptics'),
                  title: 'الاهتزاز التفاعلي',
                  subtitle: 'اهتزاز خفيف عند اختيار المحطات وأزرار التشغيل.',
                  value: settings.hapticFeedback,
                  onChanged: (value) => unawaited(
                    _update(
                      context,
                      () => scope.updateSettings(
                        settings.copyWith(hapticFeedback: value),
                      ),
                    ),
                  ),
                ),
                _SettingsSwitchTile(
                  key: const ValueKey('radio-settings-sleep-fade'),
                  title: 'خفوت الصوت قبل انتهاء مؤقت النوم',
                  subtitle: 'الخيار الافتراضي عند بدء المؤقت.',
                  value: settings.sleepFadeOutDefault,
                  onChanged: (value) => unawaited(
                    _update(
                      context,
                      () => scope.updateSettings(
                        settings.copyWith(sleepFadeOutDefault: value),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.directions_car_rounded),
                  title: const Text('وضع القيادة'),
                  subtitle: const Text('واجهة مبسطة بأزرار كبيرة أثناء التنقل.'),
                  onTap: () => Navigator.of(context).push(
                    radioFadeRoute(RadioDrivingScreen(scope: scope)),
                  ),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'البيانات الشخصية',
              children: [
                _SettingsSwitchTile(
                  key: const ValueKey('radio-settings-stats'),
                  title: 'تسجيل إحصاءات الاستماع',
                  subtitle: 'تُحفظ على جهازك فقط ولا تُرسل لأي جهة خارجية. '
                      'إيقاف التسجيل لا يمسح ما تم حفظه.',
                  value: settings.listeningStatsEnabled,
                  onChanged: (value) => unawaited(
                    _update(
                      context,
                      () => scope.updateSettings(
                        settings.copyWith(listeningStatsEnabled: value),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.bar_chart_rounded),
                  title: const Text('رحلة الاستماع'),
                  subtitle: const Text('إجمالي وقت الاستماع والإذاعات الأكثر تشغيلًا.'),
                  onTap: () => unawaited(
                    Navigator.of(context).push(
                      radioFadeRoute(RadioStatisticsScreen(scope: scope)),
                    ),
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.delete_sweep_outlined),
                  title: const Text('مسح إحصاءات الاستماع'),
                  subtitle: const Text('لا يؤثر على أي بيانات أخرى محفوظة.'),
                  onTap: () => unawaited(_clearStatistics(context)),
                ),
                ListTile(
                  leading: const Icon(Icons.history_rounded),
                  title: const Text('إدارة سجل آخر استماع'),
                  subtitle: const Text('عرض سجل الإذاعات ومسحه.'),
                  onTap: () => Navigator.of(context).push(
                    radioFadeRoute(RadioRecentScreen(scope: scope)),
                  ),
                ),
              ],
            ),
            _SettingsGroup(
              title: 'الفهرس',
              children: [
                ListTile(
                  leading: const Icon(Icons.radio_rounded),
                  title: const Text('عدد الإذاعات المتاحة'),
                  subtitle: Text(
                    '${ArabicNumerals.integer(repository.eligibleStationCount)} إذاعة',
                  ),
                ),
                ListTile(
                  leading: const Icon(Icons.cloud_done_outlined),
                  title: const Text('آخر تحديث ناجح للفهرس'),
                  subtitle: Text(_lastRefreshLabel(scope)),
                ),
                AnimatedBuilder(
                  animation: repository,
                  builder: (context, _) {
                    final refreshing =
                        repository.refreshState ==
                        RadioCatalogRefreshState.refreshing;
                    return ListTile(
                      leading: refreshing
                          ? const SizedBox.square(
                              dimension: 22,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                              ),
                            )
                          : const Icon(Icons.refresh_rounded),
                      title: const Text('تحديث فهرس الإذاعات'),
                      subtitle: refreshing
                          ? const Text('جاري التحديث...')
                          : const Text('من مزود MP3Quran عبر اتصال آمن.'),
                      enabled: !refreshing,
                      onTap: () => unawaited(
                        repository.refresh(force: true),
                      ),
                    );
                  },
                ),
              ],
            ),
            const SizedBox(height: 8),
            Center(
              child: Text(
                'بيانات المحطات من مزود MP3Quran — بث مباشر عبر الشبكة، '
                'ولا يتوفر استماع دون اتصال.',
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
        ),
      );
    },
  );

  static String _lastRefreshLabel(RadioFeatureScope scope) {
    final at = scope.repository.lastSuccessfulRefreshAt;
    if (at == null) return 'لم يتم بعد — يعمل الفهرس بالقائمة المحفوظة.';
    final local = at.toLocal();
    final date = '${local.year}/${local.month}/${local.day}';
    final time =
        '${local.hour.toString().padLeft(2, '0')}:'
        '${local.minute.toString().padLeft(2, '0')}';
    return 'آخر تحديث $date $time';
  }
}

class _SettingsGroup extends StatelessWidget {
  const _SettingsGroup({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsetsDirectional.only(start: 4, bottom: 4),
          child: Text(
            title,
            style: Theme.of(context).textTheme.titleSmall?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Material(
          color: colors.surfaceElevated,
          borderRadius: BorderRadius.circular(18),
          child: Column(children: children),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

class _SettingsSwitchTile extends StatelessWidget {
  const _SettingsSwitchTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    super.key,
  });

  final String title;
  final String subtitle;
  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) => SwitchListTile(
    value: value,
    onChanged: onChanged,
    title: Text(title, style: Theme.of(context).textTheme.titleSmall),
    subtitle: Text(
      subtitle,
      style: Theme.of(context).textTheme.bodySmall?.copyWith(
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
    ),
    contentPadding: const EdgeInsetsDirectional.symmetric(
      horizontal: 16,
      vertical: 6,
    ),
  );
}

class _SettingsVolumeTile extends StatelessWidget {
  const _SettingsVolumeTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.divisions,
    required this.onChanged,
    super.key,
  });

  final String title;
  final String subtitle;
  final double value;
  final int divisions;
  final ValueChanged<double> onChanged;

  @override
  Widget build(BuildContext context) => Semantics(
    slider: true,
    label: title,
    value: '${(value * 100).round()}%',
    child: ListTile(
      title: Text(title, style: Theme.of(context).textTheme.titleSmall),
      subtitle: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            subtitle,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
              color: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
          ),
          Slider(
            value: value.clamp(0.0, 1.0),
            divisions: divisions,
            label: '${(value * 100).round()}%',
            onChanged: onChanged,
          ),
        ],
      ),
      contentPadding: const EdgeInsetsDirectional.symmetric(
        horizontal: 16,
        vertical: 2,
    ),
    ),
  );
}
