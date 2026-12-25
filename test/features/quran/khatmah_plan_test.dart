import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/presentation/khatmah/khatmah_plan.dart';

void main() {
  test('juz and surah of a page', () {
    expect(KhatmahMushaf.juzOfPage(1), 1);
    expect(KhatmahMushaf.juzOfPage(21), 1);
    expect(KhatmahMushaf.juzOfPage(22), 2);
    expect(KhatmahMushaf.juzOfPage(604), 30);
    expect(KhatmahMushaf.surahOfPage(1), 1);
    expect(KhatmahMushaf.surahOfPage(297), 18);
    expect(KhatmahMushaf.surahOfPage(309), 19);
    expect(KhatmahMushaf.surahOfPage(604), 112);
    var pages = 0;
    for (var juz = 1; juz <= KhatmahMushaf.juzCount; juz++) {
      pages += KhatmahMushaf.juzLength(juz);
    }
    expect(pages, KhatmahMushaf.pages);
  });

  test('a juz fills between its first and its last page', () {
    expect(KhatmahMushaf.juzFill(2, 21), 0);
    expect(KhatmahMushaf.juzFill(2, 31), .5);
    expect(KhatmahMushaf.juzFill(2, 41), 1);
    expect(KhatmahMushaf.juzFill(1, 300), 1);
  });

  test('the ending counts today as the first day', () {
    KhatmahPace pace(int left, int daily) => KhatmahPace(
      remainingPages: left,
      dailyPages: daily,
      today: DateTime(2026, 12, 25, 23, 50),
    );
    expect(pace(12, 12).finish, DateTime(2026, 12, 25));
    expect(pace(13, 12).finish, DateTime(2026, 12, 26));
    expect(pace(604, 20).days, 31);
    expect(pace(604, 20).finish, DateTime(2027, 1, 24));
  });

  test('counts and dates are worded in correct Arabic', () {
    expect([1, 2, 3, 10, 11, 100, 103, 604].map(KhatmahWords.pages), [
      'صفحة واحدة',
      'صفحتان',
      '3 صفحات',
      '10 صفحات',
      '11 صفحة',
      '100 صفحة',
      '103 صفحات',
      '604 صفحات',
    ]);
    expect([1, 2, 9, 31, 604].map(KhatmahWords.daysAfterPreposition), [
      'يوم واحد',
      'يومين',
      '9 أيام',
      '31 يومًا',
      '604 أيام',
    ]);
    final today = DateTime(2026, 12, 25);
    expect(KhatmahWords.date(DateTime(2027, 1, 19), today), '19 يناير');
    expect(KhatmahWords.date(DateTime(2028, 1, 19), today), '19 يناير 2028');
  });
}
