import 'dart:async';

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/theme/radio_visual_tokens.dart';
import 'package:tasbeh/features/radio/presentation/widgets/radio_tactile_button.dart';

class RadioTransportControls extends StatelessWidget {
  const RadioTransportControls({
    required this.scope,
    required this.tokens,
    this.compact = false,
    this.scale = 1,
    super.key,
  });

  final RadioFeatureScope scope;
  final RadioVisualTokens tokens;
  final bool compact;

  /// Landscape-only proportional scaling (tablets).
  final double scale;

  static double requiredWidth({required bool compact}) => compact ? 158 : 170;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scope,
    builder: (context, _) {
      final state = scope.playbackState;
      final busy = switch (state.status) {
        RadioPlaybackStatus.connecting ||
        RadioPlaybackStatus.buffering ||
        RadioPlaybackStatus.reconnecting => true,
        _ => false,
      };
      final playing = state.status == RadioPlaybackStatus.playing;
      final primaryLabel = busy
          ? 'إلغاء الاتصال'
          : playing
          ? 'إيقاف مؤقت'
          : state.status == RadioPlaybackStatus.error
          ? 'إعادة المحاولة'
          : 'تشغيل';
      return Row(
        mainAxisSize: MainAxisSize.min,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          RadioTactileButton(
            tokens: tokens,
            icon: Icons.skip_previous_rounded,
            semanticLabel: 'المحطة السابقة',
            onPressed: scope.canSelectPrevious
                ? () => unawaited(scope.selectPrevious())
                : null,
            size: 48 * scale,
          ),
          SizedBox(width: (compact ? 4 : 8) * scale),
          RadioTactileButton(
            tokens: tokens,
            icon: playing ? Icons.pause_rounded : Icons.play_arrow_rounded,
            semanticLabel: primaryLabel,
            onPressed: scope.selectedStation == null
                ? null
                : () => unawaited(scope.togglePrimary()),
            size: (compact ? 54 : 58) * scale,
            primary: true,
            busy: busy,
          ),
          SizedBox(width: (compact ? 4 : 8) * scale),
          RadioTactileButton(
            tokens: tokens,
            icon: Icons.skip_next_rounded,
            semanticLabel: 'المحطة التالية',
            onPressed: scope.canSelectNext
                ? () => unawaited(scope.selectNext())
                : null,
            size: 48 * scale,
          ),
        ],
      );
    },
  );
}
