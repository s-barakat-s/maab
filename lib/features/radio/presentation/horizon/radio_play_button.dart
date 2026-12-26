import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';

/// The radio's one play button. The stage moves and resizes it; it only knows
/// how to look at any size.
class RadioPlayButton extends StatelessWidget {
  const RadioPlayButton({required this.host, required this.size, super.key});

  final RadioStageHost host;
  final double size;

  /// Room around the button for the waiting arc.
  static const margin = 10.0;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) {
        final state = host.scope.playbackState;
        final on = state.hasActivePlaybackIntent;
        return CustomPaint(
          foregroundPainter: _WaitingArc(host, look.accent),
          child: Padding(
            padding: const EdgeInsets.all(margin),
            child: RadioPressable(
              label: on
                  ? 'إيقاف مؤقت'
                  : state.status == RadioPlaybackStatus.error
                  ? 'إعادة المحاولة'
                  : 'تشغيل',
              onTap: host.togglePlay,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: look.primary,
                  ),
                  boxShadow: look.primaryShadow,
                ),
                child: SizedBox.square(
                  dimension: size,
                  child: Center(
                    child: _PlayPause(
                      on: on,
                      color: look.onPrimary,
                      size: size * .41,
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

/// A round play button inside a page, for one station or one list.
class RadioPrimaryRound extends StatelessWidget {
  const RadioPrimaryRound({
    required this.label,
    required this.size,
    required this.on,
    required this.onTap,
    this.quiet = false,
    super.key,
  });

  final String label;
  final double size;
  final bool on;
  final VoidCallback? onTap;

  /// Without the full colour: one among many.
  final bool quiet;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    return RadioPressable(
      label: label,
      onTap: onTap,
      child: DecoratedBox(
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: quiet ? look.fill : null,
          gradient: quiet
              ? null
              : LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: look.primary,
                ),
          boxShadow: quiet ? null : look.primaryShadow,
        ),
        child: SizedBox.square(
          dimension: size,
          child: Center(
            child: _PlayPause(
              on: on,
              color: quiet ? look.text : look.onPrimary,
              size: size * .41,
            ),
          ),
        ),
      ),
    );
  }
}

class _PlayPause extends StatelessWidget {
  const _PlayPause({required this.on, required this.color, required this.size});

  final bool on;
  final Color color;
  final double size;

  @override
  Widget build(BuildContext context) => TweenAnimationBuilder<double>(
    tween: Tween(end: on ? 1 : 0),
    duration: const Duration(milliseconds: 220),
    curve: Curves.easeInOut,
    builder: (context, t, _) => Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: 1 - t,
          child: Transform.scale(
            scale: 1 - .3 * t,
            child: RadioIcon(RadioGlyph.play, color: color, size: size),
          ),
        ),
        Opacity(
          opacity: t,
          child: Transform.scale(
            scale: .7 + .3 * t,
            child: RadioIcon(RadioGlyph.pause, color: color, size: size),
          ),
        ),
      ],
    ),
  );
}

/// Turns around the button while the station is being reached.
class _WaitingArc extends CustomPainter {
  _WaitingArc(this.host, this.color) : super(repaint: host.voice);

  final RadioStageHost host;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final shown = host.voice.seeking;
    if (shown <= .003) return;
    canvas.drawArc(
      (Offset.zero & size).deflate(RadioPlayButton.margin - 7),
      host.voice.time * 300 * math.pi / 180,
      1.62,
      false,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.6
        ..strokeCap = StrokeCap.round
        ..color = color.withValues(alpha: shown.clamp(0, 1)),
    );
  }

  @override
  bool shouldRepaint(_WaitingArc old) => old.color != color || old.host != host;
}
