import 'package:flutter/material.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_day_mark.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// The stations, reached or still ahead.
class JourneyStationsSheet extends StatelessWidget {
  const JourneyStationsSheet({required this.store, super.key});

  final DailyWirdRepository store;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final longest = store.longestStreak;
    // The first station is one complete day; the others are days in a row.
    final started = store.history.values.any((record) => record.completed);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text('المحطات', style: p.serif(27)),
        const SizedBox(height: 10),
        for (final (index, station) in JourneyStation.all.indexed) ...[
          if (index > 0) Divider(height: 1, color: p.line),
          _row(
            p,
            station,
            station.days == 1 ? started : longest >= station.days,
          ),
        ],
      ],
    );
  }

  Widget _row(HorizonPalette p, JourneyStation station, bool reached) =>
      Semantics(
        label: reached ? 'وصلت إليها' : 'لم تصل إليها بعد',
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 68),
          child: Row(
            children: [
              JourneyDayMark(day: reached ? JourneyDay.done : JourneyDay.open),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      station.title,
                      style: p.serif(18, color: reached ? p.text : p.soft),
                    ),
                    Text(
                      station.days == 1
                          ? station.length
                          : '${station.length} متواصلة',
                      style: p.sans(13, color: p.faint),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
}
