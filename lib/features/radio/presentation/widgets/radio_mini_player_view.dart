import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/application/radio_audio_runtime.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';

/// Radio-specific content for the one app-wide shared mini player.
///
/// Observes the authoritative [RadioMediaController]; tapping the body opens
/// the Radio expanded player without restarting playback. No seek progress
/// or recording duration is ever shown for live media.
class RadioMiniPlayerView extends StatelessWidget {
  const RadioMiniPlayerView({
    required this.controller,
    required this.onOpen,
    super.key,
  });

  final RadioMediaController controller;
  final VoidCallback onOpen;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([controller, RadioAudioRuntime.instance.sleepTimer]),
    builder: (context, _) {
      final colors = context.appColors;
      final tokens = RadioVisualTokens.of(context);
      final state = controller.playbackState;
      final station = controller.selectedStation;
      final capabilities = controller.capabilities;
      final sleepLabel = radioSleepRemainingLabel(
        RadioAudioRuntime.instance.sleepTimer,
      );
      final busy = switch (state.status) {
        RadioPlaybackStatus.connecting ||
        RadioPlaybackStatus.buffering ||
        RadioPlaybackStatus.reconnecting => true,
        RadioPlaybackStatus.idle ||
        RadioPlaybackStatus.playing ||
        RadioPlaybackStatus.paused ||
        RadioPlaybackStatus.stopped ||
        RadioPlaybackStatus.error => false,
      };
      final playing = state.status == RadioPlaybackStatus.playing;
      final primaryLabel = busy
          ? 'إلقاء الاتصال'
          : playing
          ? 'إيقاف مؤقت'
          : state.status == RadioPlaybackStatus.error
          ? 'إعادة المحاولة'
          : 'تشغيل';
      final primaryIcon = busy
          ? Icons.close_rounded
          : playing
          ? Icons.pause_rounded
          : Icons.play_arrow_rounded;
      final primaryAction = busy
          ? (capabilities.canPause ? () => unawaited(controller.pause()) : null)
          : playing
          ? (capabilities.canPause ? () => unawaited(controller.pause()) : null)
          : (capabilities.canPlay ? () => unawaited(controller.play()) : null);
      return ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 68),
        child: Padding(
          padding: const EdgeInsetsDirectional.fromSTEB(8, 8, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Semantics(
                  button: true,
                  label: 'فتح مشغل الإذاعة الكامل',
                  child: InkWell(
                    key: const ValueKey('radio-mini-player-open'),
                    onTap: onOpen,
                    borderRadius: BorderRadius.circular(14),
                    child: Padding(
                      padding: const EdgeInsetsDirectional.only(start: 6),
                      child: Row(
                        children: [
                          Container(
                            width: 42,
                            height: 42,
                            decoration: BoxDecoration(
                              color: tokens.enclosure,
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: tokens.brass, width: 1.2),
                              boxShadow: [
                                BoxShadow(
                                  color: tokens.enclosureShadow.withValues(
                                    alpha: .3,
                                  ),
                                  blurRadius: 6,
                                  offset: const Offset(0, 3),
                                ),
                              ],
                            ),
                            child: Icon(
                              Icons.radio_rounded,
                              color: tokens.control,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  (station == null ? null : radioStationDisplayName(station)) ?? 'إذاعة مَآب',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .labelLarge
                                      ?.copyWith(fontWeight: FontWeight.w700),
                                ),
                                const SizedBox(height: 2),
                                Row(
                                  children: [
                                    if (busy) ...[
                                      const SizedBox.square(
                                        dimension: 13,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      ),
                                      const SizedBox(width: 5),
                                    ] else if (playing) ...[
                                      Icon(
                                        Icons.graphic_eq_rounded,
                                        size: 14,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 4),
                                    ],
                                    if (sleepLabel.isNotEmpty) ...[
                                      Icon(
                                        Icons.bedtime_rounded,
                                        size: 12,
                                        color: colors.textSecondary,
                                      ),
                                      const SizedBox(width: 3),
                                      Flexible(
                                        child: Text(
                                          sleepLabel,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: Theme.of(
                                            context,
                                          ).textTheme.bodySmall?.copyWith(
                                            color: colors.textSecondary,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                    ],
                                    Flexible(
                                      child: Text(
                                        _compactStatusLabel(state),
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(
                                          context,
                                        ).textTheme.bodySmall?.copyWith(
                                          color: colors.textSecondary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              _MiniRadioTransportButton(
                key: const ValueKey('radio-mini-play-pause'),
                tooltip: primaryLabel,
                icon: primaryIcon,
                emphasized: true,
                onPressed: primaryAction,
              ),
              _MiniRadioTransportButton(
                key: const ValueKey('radio-mini-stop'),
                tooltip: 'إيقاف البث',
                icon: Icons.stop_rounded,
                onPressed: capabilities.canStop
                    ? () => unawaited(controller.stop())
                    : null,
              ),
            ],
          ),
        ),
      );
    },
  );

  String _compactStatusLabel(RadioPlaybackState state) =>
      switch (state.status) {
        RadioPlaybackStatus.idle => 'جاهز للاستماع',
        RadioPlaybackStatus.connecting => 'جاري الاتصال',
        RadioPlaybackStatus.buffering => 'جاري التحميل',
        RadioPlaybackStatus.playing => 'بث مباشر',
        RadioPlaybackStatus.paused => 'متوقف مؤقتًا',
        RadioPlaybackStatus.reconnecting =>
          'إعادة الاتصال · ${state.reconnectAttempt} من ${state.maximumReconnectAttempts}',
        RadioPlaybackStatus.stopped => 'جاهز للاستماع',
        RadioPlaybackStatus.error => 'تعذر التشغيل',
      };
}

class _MiniRadioTransportButton extends StatelessWidget {
  const _MiniRadioTransportButton({
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.emphasized = false,
    super.key,
  });

  final String tooltip;
  final IconData icon;
  final VoidCallback? onPressed;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    final colors = context.appColors;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: tooltip,
      child: IconButton(
        onPressed: onPressed,
        constraints: const BoxConstraints(minWidth: 44, minHeight: 48),
        padding: EdgeInsets.zero,
        style: emphasized
            ? IconButton.styleFrom(
                backgroundColor: colors.primary,
                foregroundColor: colors.onPrimary,
                disabledBackgroundColor: colors.surfaceSoft,
                disabledForegroundColor: colors.navigationInactive,
              )
            : null,
        icon: Icon(icon, size: emphasized ? 27 : 23),
      ),
    );
  }
}
