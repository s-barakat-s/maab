import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_scene.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_controls.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

/// The days that can be looked through: this Hijri month and the next.
class AdhanMonthDays {
  factory AdhanMonthDays.around(DateTime wall) {
    final hijri = HijriDate.fromGregorian(
      DateTime(wall.year, wall.month, wall.day),
    );
    final next = hijri.month == 12
        ? (hijri.year + 1, 1)
        : (hijri.year, hijri.month + 1);
    return AdhanMonthDays._(
      civilDate(wall, 1 - hijri.day),
      hijri.day - 1,
      HijriDate.getDaysInMonth(hijri.year, hijri.month) +
          HijriDate.getDaysInMonth(next.$1, next.$2),
    );
  }

  AdhanMonthDays._(this._first, this.today, this.length);

  final DateTime _first;

  /// Index of today, and how many days there are.
  final int today, length;
  final _hijri = <int, HijriDate>{};

  DateTime date(int index) =>
      DateTime.utc(_first.year, _first.month, _first.day + index);

  HijriDate hijri(int index) => _hijri.putIfAbsent(index, () {
    final day = date(index);
    return HijriDate.fromGregorian(DateTime(day.year, day.month, day.day));
  });

  String title(int index) =>
      '${HijriDate.weekdayNames[date(index).weekday - 1]}، '
      '${hijri(index).monthName}';
}

/// One day at a time: its number on the sky and its five prayers under it.
class AdhanMonthPage extends StatelessWidget {
  const AdhanMonthPage({required this.scene, required this.days, super.key});

  final AdhanScene scene;
  final AdhanMonthDays days;

  static const _step = 107.0;

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: scene.motion,
    builder: (context, _) =>
        scene.motion.month <= 0 ? const SizedBox.shrink() : _page(),
  );

  Widget _page() {
    final AdhanScene(:theme, :layout, :motion) = scene;
    final open = motion.month, shown = AdhanCurve.unit(open * 2 - 1);
    final position = motion.day.value.clamp(0.0, days.length - 1.0);
    final first = position.floor();
    final away = AdhanCurve.unit((position - days.today).abs() * 2);
    final late = AdhanCurve.unit(open * 3 - 2);
    return Stack(
      children: [
        Positioned.fill(child: _gestures(position)),
        Positioned(
          left: layout.margin(20),
          right: layout.margin(20),
          top: layout.page(54),
          height: 46,
          child: AdhanPiece(
            opacity: shown,
            child: AdhanHeader(
              title: 'مواقيت الشهر',
              theme: theme,
              color: theme.emerald.ink,
              fill: theme.skyFill,
              onBack: motion.back,
            ),
          ),
        ),
        for (var i = first - 2; i <= first + 3; i++)
          if (i >= 0 && i < days.length) _day(i, i - position, open, shown),
        for (final i in {first, first + 1})
          if (i < days.length && (i - position).abs() < .42)
            Positioned(
              left: 24,
              right: 24,
              top: layout.page(352),
              child: IgnorePointer(
                child: AdhanPiece(
                  opacity: (1 - (i - position).abs() * 2.4) * shown,
                  child: Text(
                    days.title(i),
                    textAlign: TextAlign.center,
                    style: theme.sans(16, color: theme.emerald.ink),
                  ),
                ),
              ),
            ),
        for (final prayer in AdhanPrayer.values)
          _prayer(prayer, first, position - first, open),
        Positioned(
          left: 24,
          right: 24,
          top: layout.page(766),
          child: IgnorePointer(
            child: AdhanPiece(
              opacity: late * (1 - away),
              child: Text(
                'اسحب يمينًا ويسارًا لباقي الأيام',
                textAlign: TextAlign.center,
                style: theme.sans(13.5, color: theme.faint),
              ),
            ),
          ),
        ),
        Positioned(
          left: 0,
          right: 0,
          top: layout.page(752),
          child: Center(
            child: AdhanPiece(
              opacity: late * away,
              offset: Offset(0, 10 * (1 - away)),
              child: AdhanTap(
                onTap: () => motion.glide(motion.day, days.today),
                child: Container(
                  height: 44,
                  padding: const EdgeInsets.symmetric(horizontal: 24),
                  decoration: BoxDecoration(
                    color: theme.fill,
                    borderRadius: BorderRadius.circular(22),
                  ),
                  child: Center(
                    widthFactor: 1,
                    child: Text(
                      'ارجع لليوم',
                      style: theme.sans(14.5, weight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _gestures(double position) {
    final AdhanScene(:layout, :motion) = scene;
    final step = _step * layout.unit;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapUp: (tap) {
        if (tap.localPosition.dy > layout.page(330)) return;
        final x = (tap.localPosition.dx - layout.width / 2) / layout.unit;
        if (x.abs() < 60) return;
        final days = x.abs() < 140 ? 1 : 2;
        _glide(position.round() + (x < 0 ? days : -days));
      },
      onHorizontalDragUpdate: (drag) {
        final before = motion.day.value.round();
        motion.day.value = (motion.day.value + drag.delta.dx / step).clamp(
          -.2,
          days.length - .8,
        );
        if (motion.day.value.round() != before) HapticFeedback.selectionClick();
      },
      onHorizontalDragEnd: (drag) => motion.settle(
        motion.day,
        (drag.primaryVelocity ?? 0) / step,
        last: days.length - 1,
      ),
      onVerticalDragUpdate: (drag) =>
          motion.dragMonth(-drag.delta.dy / (layout.height * .55)),
      onVerticalDragEnd: (drag) =>
          motion.releaseMonth(-(drag.primaryVelocity ?? 0)),
    );
  }

  void _glide(int day) =>
      scene.motion.glide(scene.motion.day, day.clamp(0, days.length - 1));

  Widget _day(int index, double from, double open, double shown) {
    final AdhanScene(:theme, :layout) = scene;
    final far = from.abs(), next = AdhanCurve.unit(far - 1);
    final near = AdhanCurve.unit(1 - far);
    final size = 122 * layout.display;
    final x = far <= 1 ? _step * from : from.sign * (_step + 58 * (far - 1));
    final scale = far <= 1
        ? AdhanCurve.mix(38 / 122, 1, AdhanCurve.smooth(near))
        : AdhanCurve.mix(38, 25, next) / 122;
    final opacity = far <= 1
        ? AdhanCurve.mix(.65, 1, near)
        : AdhanCurve.mix(.65, .35, next) * AdhanCurve.unit(3 - far);
    return Positioned(
      left: 0,
      right: 0,
      top: layout.page(146),
      height: 150 * layout.display,
      child: IgnorePointer(
        child: AdhanPiece(
          opacity: opacity * shown,
          offset: Offset(-x * layout.unit, 40 * (1 - open)),
          scale: scale,
          child: Center(
            child: Text(
              '${days.hijri(index).day}',
              textScaler: TextScaler.noScaling,
              style: theme.number(
                size,
                color: theme.emerald.ink,
                height: 1,
                spacing: -4 * layout.display,
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _prayer(AdhanPrayer prayer, int first, double part, double open) {
    final AdhanScene(:theme, :layout, :times) = scene;
    final index = prayer.index;
    final arrived = AdhanCurve.unit((open - .04 * index) / .84);
    String time(int day) {
      final day_ = times.day(days.date(day.clamp(0, days.length - 1)));
      return day_ == null ? '' : AdhanFormat.clock(day_.timeOf(prayer));
    }

    return Positioned(
      left: layout.margin(28),
      right: layout.margin(28),
      top: layout.page(396 + 68.0 * index),
      height: layout.span(68),
      child: IgnorePointer(
        child: AdhanPiece(
          opacity: AdhanCurve.unit(arrived * 2.6 - 1.1),
          offset: Offset(0, (70 + 16 * index) * (1 - arrived)),
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: index == AdhanPrayer.values.length - 1
                  ? null
                  : Border(bottom: BorderSide(color: theme.line)),
            ),
            child: Row(
              children: [
                Expanded(child: Text(prayer.label, style: theme.serif(23))),
                AdhanDigits(
                  from: time(first),
                  to: time(first + 1),
                  progress: part,
                  style: theme.number(23),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
