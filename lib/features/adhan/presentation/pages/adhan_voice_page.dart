import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/painters/adhan_wave_painter.dart';
import 'package:tasbeh/features/adhan/presentation/pages/adhan_prayer_page.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_icons.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// Choosing the voice, for the prayer it was opened from and for the others.
class AdhanVoicePage extends StatelessWidget {
  const AdhanVoicePage({required this.scene, required this.apex, super.key});

  final AdhanScene scene;
  final ValueGetter<double> apex;

  static const _names = AdhanAlerts.voices;
  static const _nameSize = 42.0, _rowSize = 14.5;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: Listenable.merge([scene.motion, scene.alerts]),
    builder: (context, _) =>
        scene.motion.voicePage <= 0 ? const SizedBox.shrink() : _page(context),
  );

  void _choose(int voice) {
    final AdhanScene(:motion, :alerts) = scene;
    final next = voice.clamp(0, _names.length - 1);
    motion.glide(motion.voice, next);
    final prayer = motion.prayer.value.round();
    if (alerts.of(prayer).voice != next) {
      HapticFeedback.selectionClick();
      alerts.update(prayer, alerts.of(prayer).copyWith(voice: next));
    }
  }

  Widget _page(BuildContext context) {
    final AdhanScene(:theme, :layout, :motion, :alerts) = scene;
    final open = motion.voicePage;
    final position = motion.voice.value;
    final voice = position.round().clamp(0, _names.length - 1);
    final sky = theme.emerald;
    Widget rising(double top, double from, double move, Widget child) =>
        Positioned(
          left: layout.margin(22),
          right: layout.margin(22),
          top: layout.page(top),
          child: AdhanPiece(
            opacity: AdhanCurve.unit(open * 3 - from),
            offset: Offset(0, move * (1 - open)),
            child: child,
          ),
        );
    return Stack(
      children: [
        Positioned.fill(
          child: IgnorePointer(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: AdhanWavePainter(
                  apex: apex,
                  unit: layout.unit,
                  color: theme.dark ? const Color(0xFFBFFFE0) : sky.far,
                  grown: () => motion.voicePage,
                  playing: () => motion.playing,
                  voice: () => motion.voice.value.clamp(0, 9),
                  time: () => motion.seconds,
                  repaint: Listenable.merge([motion, motion.life]),
                ),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: layout.page(110),
          height: layout.page(405) - layout.page(110),
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onHorizontalDragUpdate: (drag) {
              motion.voice.value =
                  (motion.voice.value + drag.delta.dx / layout.width).clamp(
                    -.15,
                    _names.length - .85,
                  );
            },
            onHorizontalDragEnd: (drag) => _choose(
              (motion.voice.value +
                      (drag.primaryVelocity ?? 0) / layout.width * .3)
                  .round()
                  .clamp(voice - 1, voice + 1),
            ),
          ),
        ),
        Positioned(
          left: layout.margin(20),
          right: layout.margin(20),
          top: layout.page(54),
          height: 46,
          child: AdhanPiece(
            opacity: AdhanCurve.unit(open * 2 - 1),
            child: AdhanHeader(
              title: 'صوت الأذان',
              theme: theme,
              color: sky.ink,
              fill: theme.skyFill,
              onBack: motion.back,
            ),
          ),
        ),
        for (var i = 0; i < _names.length; i++)
          if ((i - position).abs() < .6) _name(context, i, position, open),
        rising(
          376,
          2,
          16,
          Text(
            'أذان كامل، ثلاث دقائق',
            textAlign: TextAlign.center,
            style: theme.sans(15, color: theme.soft),
          ),
        ),
        rising(420, 1.8, 30, _controls(voice)),
        rising(534, 2, 46, _prayers(voice)),
        // Left out where the prayers reach down to it.
        if (layout.span(690 - 534) > 140)
          rising(
            690,
            2,
            46,
            Text(
              'المس صلاة ليؤذن لها هذا الصوت',
              textAlign: TextAlign.center,
              style: theme.sans(13.5, color: theme.faint),
            ),
          ),
      ],
    );
  }

  Widget _name(BuildContext context, int index, double position, double open) {
    final AdhanScene(:theme, :layout) = scene;
    final away = index - position;
    // Short screens leave less room above the line under the name.
    final nameHeight = math.min(60.0, layout.span(62));
    var offset = Offset(-away * 120, 0), scale = 1.0;
    if (open < 1) {
      // From the end of its row to the middle of the page.
      final width = adhanTextWidth(
        context,
        _names[index],
        theme.sans(_rowSize),
      );
      final from = Offset(
        layout.margin(28) + 24 + width / 2 - layout.width / 2,
        AdhanPrayerPage.voiceRowMiddle(scene) -
            layout.page(312) -
            nameHeight / 2,
      );
      offset += from * (1 - open);
      final full = adhanTextWidth(
        context,
        _names[index],
        theme.serif(_nameSize),
      ).clamp(1.0, layout.width - 48);
      scale = AdhanCurve.mix(width / full, 1, open);
    }
    return Positioned(
      left: 24,
      right: 24,
      top: layout.page(312),
      height: nameHeight,
      child: IgnorePointer(
        child: AdhanPiece(
          opacity:
              AdhanCurve.unit(open * 4) * AdhanCurve.unit(1 - away.abs() * 1.8),
          offset: offset,
          scale: scale,
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: Text(
              _names[index],
              maxLines: 1,
              style: theme.serif(_nameSize),
            ),
          ),
        ),
      ),
    );
  }

  Widget _controls(int voice) {
    final AdhanScene(:theme, :motion) = scene;
    final playing = motion.playing, button = theme.emerald.button;
    Widget step(AdhanIcon icon, String label, int to) {
      final possible = to >= 0 && to < _names.length;
      return AdhanTap(
        label: label,
        give: .88,
        onTap: possible ? () => _choose(to) : null,
        child: SizedBox.square(
          dimension: 52,
          child: Center(
            child: AnimatedOpacity(
              duration: const Duration(milliseconds: 250),
              opacity: possible ? 1 : .3,
              child: icon.draw(size: 26, stroke: 1.5, color: theme.text),
            ),
          ),
        ),
      );
    }

    Widget face(AdhanIcon icon, double shown) => AdhanPiece(
      opacity: shown,
      scale: .6 + .4 * shown,
      child: icon.draw(size: 30, color: theme.onButton),
    );
    return Row(
      textDirection: TextDirection.ltr,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        // The next voice comes from the left, like the next prayer.
        step(AdhanIcon.next, 'الصوت التالي', voice + 1),
        const SizedBox(width: 13),
        AdhanTap(
          label: motion.isPlaying ? 'إيقاف' : 'استماع',
          onTap: () => motion.play(!motion.isPlaying),
          child: Container(
            width: 68,
            height: 68,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [button.$1, button.$2],
              ),
            ),
            child: Stack(
              alignment: Alignment.center,
              children: [
                face(AdhanIcon.play, 1 - playing),
                face(AdhanIcon.pause, playing),
              ],
            ),
          ),
        ),
        const SizedBox(width: 13),
        step(AdhanIcon.previous, 'الصوت السابق', voice - 1),
      ],
    );
  }

  Widget _prayers(int voice) {
    final AdhanScene(:theme, :layout, :alerts) = scene;
    final button = theme.emerald.button;
    final circle = math.min(52.0, (layout.width - 56) / 5 - 8);
    return Container(
      height: 128,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(
        color: theme.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: theme.cardLine),
        boxShadow: theme.cardShadow,
      ),
      child: Row(
        children: [
          for (final prayer in AdhanPrayer.values)
            Expanded(
              child: Builder(
                builder: (_) {
                  final alert = alerts.of(prayer.index);
                  final chosen = alert.voice == voice && alert.audible;
                  return AdhanTap(
                    label: prayer.label,
                    selected: chosen,
                    onTap: () {
                      HapticFeedback.selectionClick();
                      alerts.update(
                        prayer.index,
                        alert.copyWith(
                          voice: voice,
                          mode: alert.audible ? null : AdhanAlertMode.full,
                        ),
                      );
                    },
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        AnimatedContainer(
                          duration: const Duration(milliseconds: 280),
                          width: circle,
                          height: circle,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            gradient: LinearGradient(
                              begin: Alignment.topCenter,
                              end: Alignment.bottomCenter,
                              colors: chosen
                                  ? [button.$1, button.$2]
                                  : [theme.fill, theme.fill],
                            ),
                          ),
                          child:
                              (alert.audible
                                      ? AdhanIcon.bell
                                      : AdhanIcon.bellOff)
                                  .draw(
                                    size: 21,
                                    color: chosen
                                        ? theme.onButton
                                        : theme.faint,
                                  ),
                        ),
                        const SizedBox(height: 10),
                        Text(
                          prayer.label,
                          maxLines: 1,
                          style: theme.sans(
                            13.5,
                            color: chosen ? theme.text : theme.faint,
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
        ],
      ),
    );
  }
}
