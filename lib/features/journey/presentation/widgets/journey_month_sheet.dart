import 'package:flutter/material.dart';
import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_day_mark.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_week.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// Every day of the Hijri month.
class JourneyMonthSheet extends StatelessWidget {
  const JourneyMonthSheet({
    required this.store,
    required this.month,
    required this.start,
    required this.onDayTap,
    super.key,
  });

  final DailyWirdRepository store;

  /// Today; its month is the one shown.
  final HijriDate month;

  /// The first day of the month.
  final DateTime start;
  final ValueChanged<DateTime> onDayTap;

  /// The week starts on Saturday.
  static const _letters = HijriDate.shortWeekdayNames;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final p = HorizonPalette.of(context);
      final today = LocalDay.date(DateTime.now());
      final blanks = (start.weekday + 1) % 7;
      final count = HijriDate.getDaysInMonth(month.year, month.month);
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(child: Text(month.monthName, style: p.serif(27))),
              Text(
                '${store.completedBetween(start, today)} من ${JourneyWords.days(month.day)}',
                style: p.sans(14.5, color: p.soft),
              ),
            ],
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              for (final letter in _letters)
                Expanded(
                  child: Text(
                    letter,
                    textAlign: TextAlign.center,
                    style: p.sans(13, color: p.faint),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 6),
          for (var row = 0; row * 7 < blanks + count; row++)
            Row(
              children: [
                for (var column = 0; column < 7; column++)
                  Expanded(
                    child: _day(row * 7 + column - blanks + 1, count, today),
                  ),
              ],
            ),
        ],
      );
    },
  );

  Widget _day(int number, int count, DateTime today) {
    if (number < 1 || number > count) return const SizedBox(height: 46);
    final date = DateTime(start.year, start.month, start.day + number - 1);
    final future = date.isAfter(today);
    final day = future
        ? JourneyDay.future
        : journeyDayOf(store.recordFor(date));
    return Semantics(
      button: !future,
      label: '$number، ${day.label}',
      excludeSemantics: true,
      child: InkResponse(
        radius: 26,
        onTap: future ? null : () => onDayTap(date),
        child: SizedBox(
          height: 46,
          child: Center(
            child: JourneyDayMark(day: day, size: 38, number: number),
          ),
        ),
      ),
    );
  }
}
