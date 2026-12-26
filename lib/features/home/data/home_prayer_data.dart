import 'package:tasbeh/core/time/hijri_date.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/domain/adhan_moment.dart';
import 'package:tasbeh/features/home/presentation/models/prayer_header_data.dart';

/// Maps the Adhan calculation source into the existing Home presentation.
/// The source's city is explicit; no device location is inferred.
PrayerHeaderData homePrayerData(AdhanTimesSource source) {
  final now = source.now();
  final hijri = HijriDate.fromGregorian(now);
  final day = source.day(civilDate(now));
  final moment = AdhanMoment.at(source, now);
  final currentTime = moment?.day.timeOf(moment.current);
  return PrayerHeaderData(
    hijriDate: hijri.formatFull(),
    hijriMonth: hijri.monthName,
    weekday: AppWeekday.values[now.weekday % 7],
    nowLabel: 'الآن',
    currentPrayerName: moment?.current.label ?? 'مواقيت الصلاة غير متاحة',
    currentPrayerTime: currentTime == null
        ? ''
        : AdhanFormat.clock(currentTime),
    period: currentTime == null ? '' : (currentTime.hour < 12 ? 'AM' : 'PM'),
    remainingLabel: moment == null
        ? source.city
        : '${source.city} · ${moment.label} ${AdhanFormat.span(moment.minutesLeft)}',
    prayerTimesActionLabel: 'المزيد من مواقيت الصلاة',
    qiblaActionLabel: 'تحديد اتجاه القبلة',
    prayerTimes: [
      if (day != null)
        for (final prayer in AdhanPrayer.values)
          PrayerTimeData(
            name: prayer.label,
            time: AdhanFormat.clock(day.timeOf(prayer)),
            isCurrent: moment?.current == prayer,
          ),
    ],
  );
}
