import 'package:flutter/material.dart';
import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/daily_wird/domain/entities/daily_wird.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_day_mark.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// Reads one day of the history.
JourneyDay journeyDayOf(DailyHistoryRecord? record) => record == null
    ? JourneyDay.future
    : record.completed
    ? JourneyDay.done
    : record.graceUsed
    ? JourneyDay.grace
    : JourneyDay.open;

/// The last seven days, today at the end.
class JourneyWeek extends StatelessWidget {
  const JourneyWeek({
    required this.store,
    required this.entrance,
    required this.onDayTap,
    super.key,
  });

  final DailyWirdRepository store;
  final Animation<double> entrance;
  final ValueChanged<DateTime> onDayTap;

  /// Starting on Monday, like [DateTime.weekday].
  static const _letters = ['ن', 'ث', 'ر', 'خ', 'ج', 'س', 'ح'];

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final today = LocalDay.date(DateTime.now());
    return DecoratedBox(
      decoration: BoxDecoration(
        color: p.card,
        borderRadius: BorderRadius.circular(28),
        border: Border.all(color: p.cardLine),
        boxShadow: p.cardShadow,
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        child: Row(
          children: [
            for (var i = 0; i < 7; i++)
              Expanded(
                child: _day(
                  p,
                  DateTime(today.year, today.month, today.day - 6 + i),
                  i,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _day(HorizonPalette p, DateTime date, int index) {
    final isToday = index == 6;
    final day = journeyDayOf(store.recordFor(date));
    return Semantics(
      button: true,
      label: '${HijriDate.formatGregorianDayMonth(date)}، ${day.label}',
      excludeSemantics: true,
      onTap: () => onDayTap(date),
      child: InkResponse(
        key: ValueKey('journey-day-${LocalDay.key(date)}'),
        radius: 34,
        onTap: () => onDayTap(date),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Column(
            children: [
              // One after the other, right to left, like walking the week.
              ScaleTransition(
                scale: entrance.drive(
                  CurveTween(
                    curve: Interval(
                      .50 + index * .035,
                      .78 + index * .035,
                      curve: Curves.easeOutBack,
                    ),
                  ),
                ),
                child: JourneyDayMark(day: day, strong: isToday),
              ),
              const SizedBox(height: 9),
              Text(
                _letters[date.weekday - 1],
                style: p.sans(
                  13,
                  bold: isToday,
                  color: isToday ? p.text : p.faint,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
