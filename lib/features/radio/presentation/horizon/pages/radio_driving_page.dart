import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_glyphs.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_metrics.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_status.dart';
import 'package:tasbeh/features/radio/presentation/radio_presentation_utils.dart';

/// «وضع القيادة»: three things to touch, all of them large.
class RadioDrivingPage extends StatelessWidget {
  const RadioDrivingPage({
    required this.host,
    required this.metrics,
    required this.entrance,
    super.key,
  });

  final RadioStageHost host;
  final RadioMetrics metrics;
  final Animation<double> entrance;

  @override
  Widget build(BuildContext context) {
    final look = RadioLook.of(context);
    final m = metrics;
    final radius = m.drivingPlay / 2;
    final playTop = m.drivingPlayY - radius;
    final playBottom = m.drivingPlayY + radius;
    final foot = math.max(m.padding.bottom, 12.0);
    final exit = math.max(52.0, m.scaled(17) + 24);
    final nameTop = m.headerBottom + (m.short ? 0 : 22);
    final statusHeight = m.scaled(15);

    Widget skip({required bool next}) => ListenableBuilder(
      listenable: host.scope,
      builder: (context, _) {
        final can = next
            ? host.scope.canSelectNext
            : host.scope.canSelectPrevious;
        return AnimatedOpacity(
          duration: const Duration(milliseconds: 200),
          opacity: can ? 1 : .4,
          child: RadioPressable(
            label: next ? 'التالي' : 'السابق',
            onTap: !can
                ? null
                : next
                ? host.next
                : host.previous,
            sink: .05,
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: look.fill,
                borderRadius: BorderRadius.circular(40),
              ),
              child: SizedBox.expand(
                child: Center(
                  child: RadioIcon(
                    next ? RadioGlyph.next : RadioGlyph.previous,
                    color: look.text,
                    size: 46,
                    stroke: 1.4,
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );

    // The two buttons come up from below as the light opens.
    Widget rising(Widget child) => AnimatedBuilder(
      animation: entrance,
      child: child,
      builder: (context, child) => Transform.translate(
        offset: Offset(0, 50 * (1 - entrance.value)),
        child: child,
      ),
    );

    final buttonsTop = playBottom + (m.height * .055).clamp(20, 56);
    final buttonsHeight = math.min(
      150.0,
      m.height - foot - exit - 12 - buttonsTop,
    );
    final sideWidth = m.width / 2 - radius - 28 - 24 - m.padding.left;

    return Stack(
      children: [
        Positioned(
          left: 20,
          right: 20,
          top: m.headerTop,
          height: RadioMetrics.headerHeight,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Row(
              children: [
                RadioIcon(RadioGlyph.car, color: look.soft, size: 22),
                const SizedBox(width: 10),
                Text('وضع القيادة', style: look.sans(16, color: look.soft)),
              ],
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          top: nameTop,
          height: math.max(0, playTop - 22 - statusHeight - nameTop),
          child: ListenableBuilder(
            listenable: host.scope,
            builder: (context, _) => RadioNameSwitcher(
              name:
                  radioStationDisplayNameOrNull(host.scope.selectedStation) ??
                  'اختر إذاعة',
              style: look.serif(46, height: 1.3),
              direction: host.direction,
              travel: 60,
              lines: m.short ? 1 : 2,
            ),
          ),
        ),
        Positioned(
          left: 24,
          right: 24,
          top: playTop - 16 - statusHeight,
          height: statusHeight,
          child: ListenableBuilder(
            listenable: host.scope,
            // While it plays, the name alone is enough.
            builder: (context, child) => AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity:
                  host.scope.playbackState.status == RadioPlaybackStatus.playing
                  ? 0
                  : 1,
              child: child,
            ),
            child: Center(
              child: RadioStatusLine(host: host, size: 15, timer: false),
            ),
          ),
        ),
        if (m.short) ...[
          Positioned(
            left: 24 + m.padding.left,
            width: sideWidth,
            top: playTop,
            height: m.drivingPlay,
            child: skip(next: false),
          ),
          Positioned(
            right: 24 + m.padding.left,
            width: sideWidth,
            top: playTop,
            height: m.drivingPlay,
            child: skip(next: true),
          ),
        ] else
          Positioned(
            left: m.side - 6,
            right: m.side - 6,
            top: buttonsTop,
            height: buttonsHeight,
            child: rising(
              Row(
                textDirection: TextDirection.ltr,
                children: [
                  Expanded(child: skip(next: false)),
                  const SizedBox(width: 12),
                  Expanded(child: skip(next: true)),
                ],
              ),
            ),
          ),
        Positioned(
          left: m.width / 2 - 90,
          width: 180,
          bottom: foot,
          height: exit,
          child: RadioPressable(
            label: 'خروج من وضع القيادة',
            onTap: host.back,
            child: Center(
              child: Text('خروج', style: look.sans(17, color: look.soft)),
            ),
          ),
        ),
      ],
    );
  }
}
