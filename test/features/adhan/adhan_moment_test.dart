import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/adhan/data/calculated_adhan_times.dart';
import 'package:tasbeh/features/adhan/domain/adhan_alerts.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/domain/adhan_format.dart';
import 'package:tasbeh/features/adhan/domain/adhan_moment.dart';

void main() {
  // Cairo is two hours ahead of UTC in December.
  final times = CalculatedAdhanTimes(clock: () => DateTime.utc(2026, 12, 24));
  final day = times.day(DateTime.utc(2026, 12, 24))!;
  AdhanMoment at(DateTime time) => AdhanMoment.at(times, time)!;

  test('the times are on the wall clock of the city and in order', () {
    expect(day.prayers.map(AdhanFormat.clock), [
      '5:15',
      '11:55',
      '2:42',
      '5:01',
      '6:24',
    ]);
    expect(day.sunrise.hour, 6);
  });

  test('before fajr the page still belongs to the evening before', () {
    final moment = at(day.prayers.first.subtract(const Duration(hours: 1)));
    expect(moment.current, AdhanPrayer.isha);
    expect(moment.day.date, DateTime.utc(2026, 12, 23));
    expect(moment.label, 'باقي على الفجر');
    expect(moment.minutesLeft, 60);
  });

  test('after fajr it counts to sunrise, then to dhuhr', () {
    final before = at(day.sunrise.subtract(const Duration(minutes: 5)));
    expect(before.label, 'باقي على الشروق');
    expect(before.minutesLeft, 5);
    expect(before.melt, 0);
    final after = at(day.sunrise);
    expect(after.label, 'باقي على الظهر');
    expect(after.detail, startsWith('أشرقت الشمس 6:'));
  });

  test('zero is shown only when the time has come', () {
    final maghrib = day.timeOf(AdhanPrayer.maghrib);
    expect(at(maghrib.subtract(const Duration(seconds: 1))).minutesLeft, 1);
    final moment = at(maghrib);
    expect(moment.current, AdhanPrayer.maghrib);
    expect(moment.label, 'باقي على العشاء');
    expect(moment.melt, 0);
  });

  test('the sky melts in the last fifteen minutes', () {
    final asr = day.timeOf(AdhanPrayer.asr);
    expect(at(asr.subtract(const Duration(minutes: 15))).melt, 0);
    expect(
      at(asr.subtract(const Duration(minutes: 3))).melt,
      closeTo(.8, .001),
    );
  });

  test('looking at another prayer says how far it is', () {
    final moment = at(
      day.timeOf(AdhanPrayer.asr).add(const Duration(hours: 1)),
    );
    expect(moment.labelAt(0), 'مضى على الفجر');
    expect(moment.labelAt(2), 'باقي على المغرب');
    expect(moment.labelAt(4), 'باقي على العشاء');
    expect(moment.detailAt(4), 'أذان العشاء 6:24');
    expect(moment.minutesAt(2), moment.minutesLeft);
  });

  test('numbers', () {
    expect(AdhanFormat.span(649), '10:49');
    expect(AdhanFormat.span(-1), '0:00');
    expect(AdhanFormat.clock(DateTime(2026, 1, 1, 0, 5)), '12:05');
    expect(AdhanFormat.minutes(10), '10 دقائق');
    expect(AdhanFormat.minutes(15), '15 دقيقة');
  });

  test('the switch silences a prayer and brings its own sound back', () {
    final alerts = AdhanAlerts();
    alerts.update(1, alerts.of(1).copyWith(mode: AdhanAlertMode.short));
    alerts.toggle(1);
    expect(alerts.of(1).audible, isFalse);
    alerts.toggle(1);
    expect(alerts.of(1).mode, AdhanAlertMode.short);
    alerts.update(0, alerts.of(0).copyWith(reminder: 5));
    expect(alerts.commonReminder, isNull);
    alerts.remindAll(15);
    expect(alerts.commonReminder, 15);
  });
}
