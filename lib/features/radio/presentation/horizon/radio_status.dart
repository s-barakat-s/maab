import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_voice.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

String radioClock(Duration left) =>
    '${left.inMinutes}:${(left.inSeconds % 60).toString().padLeft(2, '0')}';

/// One calm line for every state of the radio.
String radioStatusLabel(RadioStageHost host) {
  final scope = host.scope;
  final state = scope.playbackState;
  final station = scope.selectedStation;
  if (station == null) return 'اختر إذاعة';
  // Two recordings of one reciter carry the same name.
  final recording = radioRecording(station);
  String of(String words) => recording == null ? words : '$recording، $words';
  return switch (state.status) {
    RadioPlaybackStatus.stopped when host.timerFinished => 'انتهى مؤقت النوم',
    RadioPlaybackStatus.idle ||
    RadioPlaybackStatus.stopped => of('جاهز للاستماع'),
    RadioPlaybackStatus.connecting ||
    RadioPlaybackStatus.buffering => 'جارٍ الاتصال',
    RadioPlaybackStatus.reconnecting => 'انقطع الاتصال، جارٍ المحاولة',
    RadioPlaybackStatus.playing ||
    RadioPlaybackStatus.paused => of(radioPlaybackLabel(state)),
    RadioPlaybackStatus.error => radioPlaybackLabel(state),
  };
}

String? radioTimerLabel(RadioStageHost host) {
  final timer = host.scope.sleepTimer;
  if (!timer.isActive) return null;
  final left = radioClock(timer.remaining);
  return timer.isFading ? 'يخفت الصوت $left' : 'يتوقف بعد $left';
}

RadioVoiceMode radioVoiceMode(RadioPlaybackStatus status) => switch (status) {
  RadioPlaybackStatus.playing => RadioVoiceMode.speaking,
  RadioPlaybackStatus.connecting ||
  RadioPlaybackStatus.buffering ||
  RadioPlaybackStatus.reconnecting => RadioVoiceMode.seeking,
  RadioPlaybackStatus.idle ||
  RadioPlaybackStatus.paused ||
  RadioPlaybackStatus.stopped ||
  RadioPlaybackStatus.error => RadioVoiceMode.silent,
};

/// The dot and the words under the station's name.
class RadioStatusLine extends StatelessWidget {
  const RadioStatusLine({
    required this.host,
    this.size = 14,
    this.dot = true,
    this.timer = true,
    super.key,
  });

  final RadioStageHost host;
  final double size;
  final bool dot, timer;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([host.scope, host.scope.sleepTimer]),
      builder: (context, _) {
        final status = host.scope.playbackState.status;
        final live = status == RadioPlaybackStatus.playing;
        final lost =
            status == RadioPlaybackStatus.reconnecting ||
            status == RadioPlaybackStatus.error;
        final label = radioStatusLabel(host);
        final left = timer ? radioTimerLabel(host) : null;
        final style = look.sans(size, color: dot ? look.soft : look.faint);
        final line = Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (dot) ...[
              ListenableBuilder(
                listenable: host.voice,
                builder: (context, _) => _Dot(
                  color: lost
                      ? RadioLook.waiting
                      : live
                      ? look.accent
                      : look.faint,
                  lit: live,
                  opacity: host.voice.seeking > 0
                      ? .45 + .55 * _pulse(host.voice.time)
                      : 1,
                ),
              ),
              const SizedBox(width: 8),
            ],
            // The countdown changes every second: only the words before it
            // are part of the fade.
            AnimatedSwitcher(
              duration: const Duration(milliseconds: 300),
              child: Text(label, key: ValueKey(label), style: style),
            ),
            if (left != null) RadioText('  ·  $left', style),
          ],
        );
        return Semantics(
          liveRegion: true,
          label: left == null ? label : '$label، $left',
          excludeSemantics: true,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            alignment: dot ? Alignment.center : Alignment.centerRight,
            child: line,
          ),
        );
      },
    );
  }

  static double _pulse(double time) {
    final p = (time * 1.27) % 1;
    return (2 * p - 1).abs();
  }
}

class _Dot extends StatelessWidget {
  const _Dot({required this.color, required this.lit, required this.opacity});

  final Color color;
  final bool lit;
  final double opacity;

  @override
  Widget build(BuildContext context) => AnimatedContainer(
    duration: const Duration(milliseconds: 300),
    width: 7,
    height: 7,
    decoration: BoxDecoration(
      shape: BoxShape.circle,
      color: color.withValues(alpha: color.a * opacity),
      boxShadow: [
        BoxShadow(
          color: color.withValues(alpha: lit ? .9 : 0),
          blurRadius: lit ? 10 : 0,
        ),
      ],
    ),
  );
}
