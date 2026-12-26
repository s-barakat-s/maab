import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_icons.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// The number: how long until the next prayer, under its own sky.
///
/// Dragging along the five prayers looks at each one; dragging up opens the
/// month.
class AdhanNumberPage extends StatelessWidget {
  const AdhanNumberPage({required this.scene, this.onOpenQibla, super.key});

  final AdhanScene scene;

  /// Null: the qibla button is not shown.
  final VoidCallback? onOpenQibla;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scene.motion,
    builder: (context, _) {
      final motion = scene.motion;
      final leaving =
          (1 - AdhanCurve.unit(motion.list * 2.2)) *
          (1 - AdhanCurve.unit(motion.month * 2.2));
      final gone = leaving <= 0 || motion.moment >= 1;
      return Stack(
        children: [
          // Always here: the finger that opens the month is still down when
          // the page itself is gone.
          Positioned.fill(
            child: IgnorePointer(ignoring: gone, child: _gestures()),
          ),
          if (!gone)
            ..._page(leaving, 1 - AdhanCurve.unit(motion.moment * 2.4)),
        ],
      );
    },
  );

  List<Widget> _page(double leaving, double calm) {
    final AdhanScene(:theme, :layout, :motion, :moment) = scene;
    final t = motion.opening;
    final ink = theme.sky(motion.sky).ink;
    final looking = motion.isLooking;
    final look = motion.look.clamp(0.0, 4.0);
    final index = looking ? look.round() : moment.current.index;
    final first = look.floor(), part = look - first;

    // Between two prayers the words are away and the number is on its way.
    final words = looking
        ? AdhanCurve.unit((look - (first + .5)).abs() * 5)
        : 1.0;
    final num minutes = looking
        ? AdhanCurve.mix(
            moment.minutesAt(first).toDouble(),
            moment.minutesAt(part == 0 ? first : first + 1).toDouble(),
            part,
          )
        : moment.minutesLeft;

    double arrive(double from, double to) =>
        AdhanCurve.settle(AdhanCurve.part(t, from, to));
    final head = AdhanCurve.smooth(AdhanCurve.part(t, .7, 1.4));
    final up = -26 * motion.list;
    Widget line(double top, Widget child, double opacity, double dy) =>
        Positioned(
          left: 24,
          right: 24,
          top: layout.number(top),
          child: AdhanPiece(
            opacity: opacity,
            offset: Offset(0, dy + up),
            child: child,
          ),
        );

    return [
      Positioned(
        left: layout.margin(22),
        right: layout.margin(22),
        top: layout.number(56),
        height: 46,
        child: AdhanPiece(
          opacity: head * leaving * calm,
          offset: Offset(0, -10 * (1 - head)),
          child: Row(
            children: [
              Expanded(
                child: Text('الأذان', style: theme.serif(24, color: ink)),
              ),
              if (onOpenQibla case final open?) ...[
                AdhanRoundButton(
                  icon: AdhanIcon.compass,
                  label: 'القبلة',
                  color: ink,
                  fill: theme.skyFill,
                  onTap: open,
                ),
                const SizedBox(width: 10),
              ],
              AdhanRoundButton(
                icon: AdhanIcon.settings,
                label: 'التنبيهات',
                color: ink,
                fill: theme.skyFill,
                onTap: motion.openList,
              ),
            ],
          ),
        ),
      ),
      line(
        214,
        AdhanLine(
          looking ? moment.labelAt(index) : moment.label,
          animate: !looking,
          style: theme.sans(19, color: ink),
        ),
        .9 * arrive(.9, 1.7) * leaving * calm * words,
        24 * (1 - arrive(.9, 1.7)),
      ),
      line(
        236,
        // Already as large as the screen allows.
        IgnorePointer(
          child: MediaQuery.withNoTextScaling(
            child: _number(minutes, looking, ink),
          ),
        ),
        arrive(1.05, 2) *
            leaving *
            (1 - AdhanCurve.unit(motion.moment * (_rising ? 3.4 : 1.8))),
        70 * (1 - arrive(1.05, 2)) - 40 * motion.moment,
      ),
      line(
        410,
        AdhanLine(
          looking ? moment.detailAt(index) : moment.detail,
          animate: !looking,
          style: theme.number(15.5, color: ink, height: 1.4),
        ),
        .85 * arrive(1.35, 2.1) * leaving * calm * words,
        16 * (1 - arrive(1.35, 2.1)),
      ),
      for (final prayer in AdhanPrayer.values)
        _prayer(
          prayer,
          arrive(1.3 + prayer.index * .08, 2.1 + prayer.index * .08),
          leaving * calm,
        ),
      Positioned(
        left: layout.rowX(motion.active % 5) - 2.5,
        top: layout.number(642) + 53,
        child: AdhanPiece(
          opacity: arrive(1.35, 2.1) * leaving * calm * _dot,
          child: Container(
            width: 5,
            height: 5,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: theme.dark
                  ? const Color(0xFFE9C98C)
                  : theme.dots[motion.active.round() % 5],
            ),
          ),
        ),
      ),
    ];
  }

  bool get _rising => scene.motion.momentLeave == 0;

  /// The mark hides while it jumps from isha back to fajr.
  double get _dot {
    final active = scene.motion.active;
    return active <= 4 ? 1 : AdhanCurve.unit((active - 4.5).abs() * 4 - 1);
  }

  Widget _number(num minutes, bool looking, Color ink) {
    final layout = scene.layout;
    // Ten hours and more are written a little smaller.
    TextStyle style(num value) {
      final wide = AdhanCurve.part(value.toDouble(), 520, 599);
      return scene.theme.number(
        AdhanCurve.mix(148, 122, wide) * layout.display,
        color: ink,
        height: 1,
        spacing: -6 * layout.display,
      );
    }

    return SizedBox(
      height: 170 * layout.display,
      child: Center(
        child: AdhanChange<num>(
          value: minutes,
          animate: !looking,
          builder: (from, to, t) => AdhanDigits(
            from: AdhanFormat.span(from),
            to: AdhanFormat.span(to),
            progress: t,
            style: style(from),
            toStyle: style(to),
          ),
        ),
      ),
    );
  }

  Widget _prayer(AdhanPrayer prayer, double arrived, double opacity) {
    final AdhanScene(:theme, :layout, :motion, :moment) = scene;
    final active = motion.active;
    final away = (active - prayer.index).abs();
    final near = AdhanCurve.unit(1 - (away > 2.5 ? 5 - away : away));
    final past = prayer.index < active - .5 && active <= 4;
    final lift = near * motion.looking;
    final bold = near > .5;
    final color = Color.lerp(theme.soft, theme.text, near);
    return Positioned(
      left: layout.rowX(prayer.index.toDouble()) - layout.rowItem / 2,
      width: layout.rowItem,
      top: layout.number(642),
      child: IgnorePointer(
        child: AdhanPiece(
          opacity: arrived * opacity * AdhanCurve.mix(past ? .62 : 1, 1, near),
          offset: Offset(0, 26 * (1 - arrived) - 14 * lift),
          scale: 1 + .16 * lift,
          child: Column(
            children: [
              Text(
                prayer.label,
                maxLines: 1,
                style: theme.sans(
                  14.5,
                  color: color,
                  height: 22 / 14.5,
                  weight: bold ? FontWeight.w700 : FontWeight.w500,
                ),
              ),
              Text(
                AdhanFormat.clock(moment.day.timeOf(prayer)),
                maxLines: 1,
                style: theme.number(
                  16,
                  color: color,
                  height: 24 / 16,
                  weight: bold ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _gestures() {
    final AdhanScene(:layout, :motion, :moment) = scene;
    final rowTop = layout.number(642) - 22;
    void look(double x) {
      final before = motion.look.round();
      motion.lookAt(layout.rowIndex(x));
      if (motion.look.round() != before) HapticFeedback.selectionClick();
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragUpdate: (drag) =>
          motion.dragMonth(-drag.delta.dy / (layout.height * .55)),
      onVerticalDragEnd: (drag) =>
          motion.releaseMonth(-(drag.primaryVelocity ?? 0)),
      onVerticalDragCancel: () {
        if (motion.month > 0) motion.releaseMonth(0);
      },
      child: Stack(
        children: [
          Positioned(
            left: 0,
            right: 0,
            top: rowTop,
            bottom: 0,
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (drag) => look(drag.localPosition.dx),
              onHorizontalDragUpdate: (drag) => look(drag.localPosition.dx),
              onHorizontalDragEnd: (_) => motion.endLook(),
              onHorizontalDragCancel: motion.endLook,
              child: Row(
                children: [
                  for (final prayer in AdhanPrayer.values)
                    Expanded(
                      child: Semantics(
                        button: true,
                        label:
                            '${prayer.label} '
                            '${AdhanFormat.clock(moment.day.timeOf(prayer))}',
                        selected: prayer == moment.current,
                        child: GestureDetector(
                          behavior: HitTestBehavior.opaque,
                          onTap: () {
                            HapticFeedback.selectionClick();
                            motion.lookBriefly(prayer.index);
                          },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
