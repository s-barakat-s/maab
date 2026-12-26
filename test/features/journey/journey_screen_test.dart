import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/features/journey/presentation/screens/journey_screen.dart';

/// Ends today; every day has the two basic adhkar.
Map<String, Object> _history(List<bool> days) {
  final today = LocalDay.date(DateTime.now());
  final keys = [
    for (var i = days.length - 1; i >= 0; i--)
      LocalDay.key(DateTime(today.year, today.month, today.day - i)),
  ];
  return {
    'journey_daily_history_v2.index': keys,
    for (final (index, key) in keys.indexed)
      'journey_daily_history_v2.$key': jsonEncode({
        'date': key,
        'items': [
          for (final (id, title) in [
            ('morning_adhkar', 'أذكار الصباح'),
            ('evening_adhkar', 'أذكار المساء'),
          ])
            {'id': id, 'title': title, 'type': 'ذكر', 'completed': days[index]},
        ],
      }),
  };
}

/// The real faces: the page is laid out for their widths.
Future<void> _loadFonts() async {
  for (final (family, file) in [
    ('ThmanyahSans', 'thmanyah/sans/thmanyahsans-Medium.otf'),
    (
      'ThmanyahSerifDisplay',
      'thmanyah/serif_display/thmanyahserifdisplay-Bold.otf',
    ),
    ('Outfit', 'Outfit/Outfit-VariableFont_wght.ttf'),
  ]) {
    final loader = FontLoader(family)
      ..addFont(
        File('assets/FONTS/$file').readAsBytes().then(ByteData.sublistView),
      );
    await loader.load();
  }
}

void main() {
  setUpAll(_loadFonts);

  test('days are counted in correct Arabic', () {
    expect(JourneyWords.days(1), 'يوم واحد');
    expect(JourneyWords.days(2), 'يومان');
    expect(JourneyWords.days(5), '5 أيام');
    expect(JourneyWords.days(11), '11 يومًا');
    expect(JourneyWords.days(100), '100 يوم');
    expect(JourneyWords.days(103), '103 أيام');
    expect(JourneyWords.streakTitle(0), 'ابدأ سلسلتك اليوم');
    expect(JourneyWords.streakTitle(1), 'يوم متواصل');
    expect(JourneyWords.streakTitle(2), 'يومان متواصلان');
    expect(JourneyWords.streakTitle(7), 'أيام متواصلة');
    expect(JourneyWords.streakTitle(21), 'يومًا متواصلًا');
  });

  test('the next station is the first one not reached', () {
    expect(JourneyStation.next(0)!.days, 1);
    expect(JourneyStation.next(1)!.days, 7);
    expect(JourneyStation.next(29)!.days, 30);
    expect(JourneyStation.next(100), isNull);
  });

  Future<void> open(
    WidgetTester tester,
    List<bool> days, {
    Size size = const Size(390, 844),
    bool dark = false,
    double text = 1,
  }) async {
    SharedPreferences.setMockInitialValues(_history(days));
    await tester.runAsync(DailyWirdRepository.instance.initialize);
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: TextScaler.linear(text)),
            child: const Directionality(
              textDirection: TextDirection.rtl,
              child: JourneyScreen(),
            ),
          ),
        ),
      ),
    );
    // The stars of the dark sky never stop, so nothing ever "settles".
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
  }

  testWidgets('shows the streak, the longest one and the next station', (
    tester,
  ) async {
    await open(tester, [
      ...List.filled(9, true),
      false,
      false,
      ...List.filled(5, true),
    ]);
    expect(find.text('أيام متواصلة'), findsOneWidget);
    expect(find.text('أطول سلسلة 9 أيام'), findsOneWidget);
    expect(find.text('سبعة أيام، باقي يومان'), findsOneWidget);
  });

  for (final dark in [true, false]) {
    for (final (width, height, text, streak) in [
      (320.0, 568.0, 1.0, 5),
      (360.0, 640.0, 2.0, 21),
      (820.0, 1180.0, 1.0, 100),
      (844.0, 390.0, 1.0, 2),
    ]) {
      testWidgets(
        'fits ${width.toInt()}x${height.toInt()} at x$text with $streak days, '
        '${dark ? 'dark' : 'light'}',
        (tester) async {
          await open(
            tester,
            List.filled(streak, true),
            size: Size(width, height),
            dark: dark,
            text: text,
          );
          expect(tester.takeException(), isNull);
          final station = find.text(
            streak >= 100 ? 'المحطات' : 'المحطة القادمة',
          );
          await tester.ensureVisible(station);
          await tester.pump(const Duration(milliseconds: 400));
          await tester.tap(station);
          for (var i = 0; i < 6; i++) {
            await tester.pump(const Duration(milliseconds: 100));
          }
          expect(find.text('أسبوع من المداومة'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
