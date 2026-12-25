import 'package:flutter/material.dart';
import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/daily_wird/domain/entities/daily_wird.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_day_mark.dart';
import 'package:tasbeh/features/journey/presentation/widgets/journey_week.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';

/// One day: its wird, editable, and the grace day.
class JourneyDaySheet extends StatelessWidget {
  const JourneyDaySheet({required this.date, required this.store, super.key});

  final DateTime date;
  final DailyWirdRepository store;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: store,
    builder: (context, _) {
      final p = HorizonPalette.of(context);
      final record = store.recordFor(date);
      final day = journeyDayOf(record);
      final past = date.isBefore(LocalDay.date(DateTime.now()));
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${HijriDate.weekdayNames[date.weekday - 1]} ${date.day} '
                  '${HijriDate.gregorianMonthNames[date.month - 1]}',
                  style: p.serif(25),
                ),
              ),
              if (day != JourneyDay.open)
                Text(
                  day.label,
                  style: p.sans(
                    14,
                    bold: true,
                    color: day == JourneyDay.grace ? p.gold : p.accent,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 8),
          for (final (index, item) in (record?.items ?? const []).indexed) ...[
            if (index > 0) Divider(height: 1, color: p.line),
            _item(p, item),
          ],
          if (past && record != null && !record.completed)
            _grace(p, record.graceUsed),
        ],
      );
    },
  );

  Widget _item(HorizonPalette p, DailyItemSnapshot item) => Semantics(
    button: true,
    checked: item.completed,
    child: InkWell(
      onTap: () => store.setCompleted(
        item.id,
        !item.completed,
        day: date,
        source: 'manual',
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 66),
        child: Row(
          children: [
            JourneyDayMark(
              day: item.completed ? JourneyDay.done : JourneyDay.open,
              size: 30,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(item.title, style: p.serif(18)),
                  Text(
                    !item.completed
                        ? 'المس لتسجيل الإتمام'
                        : item.completionSource == 'reader'
                        ? 'مكتمل من القراءة'
                        : 'مكتمل بتسجيلك',
                    style: p.sans(13, color: p.faint),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _grace(HorizonPalette p, bool used) {
    final left = store.remainingGraceDaysInMonth(date);
    final words = used
        ? 'هذا اليوم محمي، وسلسلتك مستمرة.'
        : left > 0
        ? 'يوم السماح يحفظ سلسلتك. باقي لك ${JourneyWords.days(left)} هذا الشهر.'
        : 'استخدمت أيام السماح كلها هذا الشهر.';
    return Container(
      margin: const EdgeInsets.only(top: 16),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 14),
      decoration: BoxDecoration(
        color: p.fill,
        borderRadius: BorderRadius.circular(22),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(words, style: p.sans(14, color: p.soft)),
          if (used || left > 0)
            TextButton(
              onPressed: () => store.setGraceUsed(date, !used),
              style: TextButton.styleFrom(
                foregroundColor: p.gold,
                padding: EdgeInsets.zero,
                minimumSize: const Size(0, 44),
                textStyle: p.sans(15, bold: true),
              ),
              child: Text(used ? 'إلغاء السماح' : 'استخدام يوم سماح'),
            ),
        ],
      ),
    );
  }
}
