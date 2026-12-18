import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/application/radio_sleep_timer.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Reusable sleep-timer sheet matching the approved Maab vintage design.
///
/// A circular duration selector with brass accent, six preset buttons, a
/// custom-duration slider (5–120 minutes in five-minute increments), and
/// the optional fade-out checkbox. The single countdown engine is the
/// runtime-owned [RadioSleepTimer]; this sheet only starts, replaces, and
/// cancels it and renders authoritative remaining time.
Future<void> showRadioSleepTimerSheet({
  required BuildContext context,
  required RadioFeatureScope scope,
}) {
  return showModalBottomSheet<void>(
    context: context,
    useSafeArea: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (sheetContext) => _RadioSleepTimerSheetBody(scope: scope),
  );
}

class _RadioSleepTimerSheetBody extends StatefulWidget {
  const _RadioSleepTimerSheetBody({required this.scope});

  final RadioFeatureScope scope;

  @override
  State<_RadioSleepTimerSheetBody> createState() =>
      _RadioSleepTimerSheetBodyState();
}

class _RadioSleepTimerSheetBodyState extends State<_RadioSleepTimerSheetBody> {
  int _selectedMinutes = 30;
  bool? _fadeOutChoice;

  @override
  Widget build(BuildContext context) {
    final scope = widget.scope;
    final tokens = RadioVisualTokens.of(context);
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AnimatedBuilder(
        animation: Listenable.merge([scope, scope.sleepTimer]),
        builder: (context, _) {
          final timer = scope.sleepTimer;
          final active = timer.isActive;
          final fadeEnabled = active
              ? timer.fadeOutEnabled
              : (_fadeOutChoice ??
                    scope.repository.settings.sleepFadeOutDefault);
          return Container(
            decoration: BoxDecoration(
              color: Theme.of(context).colorScheme.surface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(30),
              ),
            ),
            child: SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(24, 18, 24, 22),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.bedtime_rounded,
                          color: Theme.of(context).colorScheme.primary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'مؤقت النوم',
                            style: Theme.of(context).textTheme.titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                        ),
                        CloseButton(onPressed: () => Navigator.pop(context)),
                      ],
                    ),
                    const SizedBox(height: 16),
                    Center(
                      child: _SleepDial(
                        tokens: tokens,
                        minutes: active
                            ? (timer.remaining.inMinutes +
                                  (timer.remaining.inSeconds % 60 > 0 ? 1 : 0))
                            : _selectedMinutes,
                        active: active,
                      ),
                    ),
                    const SizedBox(height: 18),
                    Wrap(
                      alignment: WrapAlignment.center,
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final preset in radioSleepPresetMinutes)
                          ChoiceChip(
                            key: ValueKey('radio-sleep-preset-$preset'),
                            label: Text('$preset د'),
                            selected: _selectedMinutes == preset,
                            onSelected: active
                                ? null
                                : (selected) {
                                    if (!selected) return;
                                    setState(
                                      () => _selectedMinutes = preset,
                                    );
                                  },
                          ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    if (!active) ...[
                      Text(
                        'مدة مخصصة',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      Slider(
                        key: const ValueKey('radio-sleep-custom-slider'),
                        value: _selectedMinutes
                            .clamp(
                              radioSleepCustomMinimumMinutes * 1.0,
                              radioSleepCustomMaximumMinutes * 1.0,
                            )
                            .toDouble(),
                        min: radioSleepCustomMinimumMinutes.toDouble(),
                        max: radioSleepCustomMaximumMinutes.toDouble(),
                        divisions:
                            (radioSleepCustomMaximumMinutes -
                                radioSleepCustomMinimumMinutes) ~/
                            5,
                        label: '$_selectedMinutes د',
                        onChanged: (value) => setState(
                          () => _selectedMinutes = (value.round() ~/ 5) * 5,
                        ),
                      ),
                    ],
                    const SizedBox(height: 6),
                    Semantics(
                      toggled: fadeEnabled,
                      label: 'خفوت الصوت قبل انتهاء المؤقت',
                      child: CheckboxListTile(
                        key: const ValueKey('radio-sleep-fade-check'),
                        value: fadeEnabled,
                        // While a timer is armed, the fade choice shows the
                        // armed value; changing it requires re-arming with a
                        // new duration, which is what "تحديث المدة" does.
                        onChanged: active
                            ? null
                            : (value) => setState(
                                () => _fadeOutChoice = value ?? false,
                              ),
                        title: const Text('خفوت الصوت قبل انتهاء المؤقت'),
                        subtitle: Text(
                          active
                              ? 'خيار المؤقت الحالي — يمكن تغييره عند تحديث المدة.'
                              : 'يبدأ الخفوت في آخر ٣٠ ثانية ويصل إلى الصفر عند الانتهاء.',
                        ),
                        controlAffinity: ListTileControlAffinity.leading,
                        contentPadding: EdgeInsets.zero,
                      ),
                    ),
                    const SizedBox(height: 10),
                    if (active) ...[
                      FilledButton.icon(
                        key: const ValueKey('radio-sleep-cancel'),
                        style: FilledButton.styleFrom(
                          backgroundColor:
                              Theme.of(context).colorScheme.error,
                        ),
                        onPressed: () {
                          timer.cancel();
                          Navigator.pop(context);
                        },
                        icon: const Icon(Icons.timer_off_rounded),
                        label: const Text('إلغاء المؤقت'),
                      ),
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('radio-sleep-replace'),
                        onPressed: () {
                          final started = timer.start(
                            duration: Duration(
                              minutes: _selectedMinutes,
                            ),
                            fadeOut: fadeEnabled,
                          );
                          if (started) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.update_rounded),
                        label: Text(
                          'تحديث المدة إلى $_selectedMinutes دقيقة',
                        ),
                      ),
                    ] else ...[
                      FilledButton.icon(
                        key: const ValueKey('radio-sleep-start'),
                        onPressed: () {
                          final started = timer.start(
                            duration: Duration(minutes: _selectedMinutes),
                            fadeOut: fadeEnabled,
                          );
                          if (started) Navigator.pop(context);
                        },
                        icon: const Icon(Icons.play_arrow_rounded),
                        label: Text(
                          'تشغيل الإذاعة ثم الإيقاط بعد $_selectedMinutes دقيقة',
                        ),
                      ),
                      const SizedBox(height: 8),
                      Center(
                        child: Text(
                          'يبدأ المؤقت أثناء جلسة استماع نشطة فقط، ويستمر مع تغيير الإذاعات وإعادة الاتصال.',
                          textAlign: TextAlign.center,
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(
                                color: Theme.of(
                                  context,
                                ).colorScheme.onSurfaceVariant,
                              ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

class _SleepDial extends StatelessWidget {
  const _SleepDial({
    required this.tokens,
    required this.minutes,
    required this.active,
  });

  final RadioVisualTokens tokens;
  final int minutes;
  final bool active;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Semantics(
      label: active
          ? 'الوقت المتبقي $minutes دقيقة'
          : 'المدة المختارة $minutes دقيقة',
      child: SizedBox.square(
        dimension: 190,
        child: CustomPaint(
          painter: _SleepDialPainter(
            surface: colors.surfaceContainerHighest.withValues(alpha: .55),
            accent: active ? tokens.brass : colors.primary,
            progress: active
                ? null
                : minutes / radioSleepCustomMaximumMinutes,
          ),
          child: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  active ? Icons.nightlight_round : Icons.bedtime_outlined,
                  color: active ? tokens.brass : colors.primary,
                  size: 26,
                ),
                const SizedBox(height: 6),
                Text(
                  '$minutes',
                  style: Theme.of(context).textTheme.displaySmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: active ? tokens.brass : colors.primary,
                  ),
                ),
                Text(
                  'دقيقة',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _SleepDialPainter extends CustomPainter {
  const _SleepDialPainter({
    required this.surface,
    required this.accent,
    required this.progress,
  });

  final Color surface;
  final Color accent;
  final double? progress;

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.shortestSide / 2 - 6;
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..color = surface;
    final arc = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10
      ..strokeCap = StrokeCap.round
      ..color = accent;
    canvas.drawCircle(center, radius, track);
    final fraction = progress;
    if (fraction != null) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -math.pi / 2,
        math.pi * 2 * fraction.clamp(0.0, 1.0),
        false,
        arc,
      );
    } else {
      canvas.drawCircle(center, radius, arc);
    }
    // Subtle brass tick marks.
    final tick = Paint()
      ..strokeWidth = 2
      ..color = accent.withValues(alpha: .45);
    for (var index = 0; index < 12; index++) {
      final angle = math.pi * 2 * index / 12;
      final outer = Offset(
        center.dx + math.cos(angle) * (radius - 14),
        center.dy + math.sin(angle) * (radius - 14),
      );
      final inner = Offset(
        center.dx + math.cos(angle) * (radius - 22),
        center.dy + math.sin(angle) * (radius - 22),
      );
      canvas.drawLine(inner, outer, tick);
    }
  }

  @override
  bool shouldRepaint(_SleepDialPainter oldDelegate) =>
      oldDelegate.progress != progress || oldDelegate.accent != accent;
}
