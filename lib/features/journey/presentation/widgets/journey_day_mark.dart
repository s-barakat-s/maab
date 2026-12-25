import 'package:flutter/material.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_icons.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// What happened on a day.
enum JourneyDay {
  done('مكتمل'),
  grace('يوم سماح'),
  open('غير مكتمل'),
  future('لم يأتِ بعد');

  const JourneyDay(this.label);

  final String label;
}

/// The circle of one day: filled when complete, a golden ring on a grace day.
class JourneyDayMark extends StatelessWidget {
  const JourneyDayMark({
    required this.day,
    this.size = 34,
    this.strong = true,
    this.number,
    super.key,
  });

  final JourneyDay day;
  final double size;

  /// Today, or any day outside the row of the week.
  final bool strong;

  /// Shown in place of the tick.
  final int? number;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final done = day == JourneyDay.done;
    final Widget? inside;
    if (number != null) {
      inside = Text(
        '$number',
        textScaler: TextScaler.noScaling,
        style: p.number(
          14.5,
          weight: done ? FontWeight.w600 : FontWeight.w500,
          color: switch (day) {
            JourneyDay.done => p.onPrimary,
            JourneyDay.grace => p.gold,
            JourneyDay.open => p.soft,
            JourneyDay.future => p.faint.withValues(alpha: .35),
          },
        ),
      );
    } else if (done) {
      inside = HorizonIcon(
        HorizonGlyph.check,
        size: 17,
        stroke: 2.4,
        color: p.onPrimary,
      );
    } else {
      inside = null;
    }
    return Opacity(
      opacity: done && !strong ? .82 : 1,
      child: Container(
        width: size,
        height: size,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          gradient: done
              ? LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: p.primary,
                )
              : null,
          border: switch (day) {
            JourneyDay.grace => Border.all(color: p.gold, width: 1.5),
            JourneyDay.open => Border.all(color: p.line, width: 1.5),
            _ => null,
          },
        ),
        child: inside,
      ),
    );
  }
}
