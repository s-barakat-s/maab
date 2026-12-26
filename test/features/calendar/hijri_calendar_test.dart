import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/calendar/domain/calendar_days.dart';
import 'package:tasbeh/features/calendar/domain/calendar_words.dart';
import 'package:tasbeh/features/calendar/presentation/screens/hijri_calendar_screen.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/home/data/home_prayer_mock_data.dart';
import 'package:tasbeh/features/home/presentation/home_screen.dart';

/// The page has moving springs and a loading picture: it is pumped by time.
Future<void> settle(WidgetTester tester) async {
  for (var i = 0; i < 90; i++) {
    await tester.pump(const Duration(milliseconds: 20));
  }
}

/// "Today" in the header, there only while another day is open.
final pill = find.ancestor(
  of: find.text('اليوم'),
  matching: find.byType(AnimatedOpacity),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DailyWirdRepository.instance.initialize();
  });

  Widget createTestWidget(Widget child) {
    return MaterialApp(
      theme: AppTheme.light(),
      home: Scaffold(body: child),
    );
  }

  testWidgets(
    'HomeScreen displays prayer header data and exposes Settings action',
    (tester) async {
      var settingsTaps = 0;
      await tester.pumpWidget(
        createTestWidget(
          HomeScreen(
            onOpenTasbeeh: () {},
            onOpenAdhkar: (_) async {},
            onOpenMore: () => settingsTaps++,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(HomePrayerMockData.header.hijriDate), findsOneWidget);
      await tester.tap(find.byTooltip('الإعدادات'));
      expect(settingsTaps, 1);
    },
  );

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    bool dark = false,
  }) async {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        locale: const Locale('ar'),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Builder(
            builder: (context) => TextButton(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute(
                  builder: (_) => const Directionality(
                    textDirection: TextDirection.rtl,
                    child: HijriCalendarScreen(),
                  ),
                ),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await settle(tester);
  }

  final today = CalendarDays.today();
  final now = CalendarDays.hijri(today);

  testWidgets('opens on tonight, with nothing to go back to', (tester) async {
    await open(tester);
    expect(find.text('${now.day}'), findsWidgets);
    expect(find.text(CalendarWords.gregorian(today)), findsWidgets);
    expect(find.text('الأيام البيض'), findsWidgets);
    expect(tester.widget<AnimatedOpacity>(pill).opacity, 0);
  });

  testWidgets('a swipe goes one day on, the pill comes back', (tester) async {
    await open(tester);
    await tester.timedDragFrom(
      const Offset(150, 220),
      const Offset(130, 0),
      const Duration(milliseconds: 400),
    );
    await settle(tester);
    expect(find.text(CalendarWords.gregorian(today + 1)), findsWidgets);
    expect(tester.widget<AnimatedOpacity>(pill).opacity, 1);

    await tester.tap(find.text('اليوم').first);
    await settle(tester);
    expect(find.text(CalendarWords.gregorian(today)), findsWidgets);
    expect(tester.widget<AnimatedOpacity>(pill).opacity, 0);
  });

  testWidgets('the month opens, a day is chosen, back returns to its night', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('ليل الشهر'));
    await settle(tester);
    expect(find.byTooltip('اختيار الشهر'), findsOneWidget);

    final other = now.day == 10 ? 11 : 10;
    final day = today - now.day + other;
    final label = '$other ${now.monthName}، ${CalendarWords.gregorian(day)}';
    final cell = find.byWidgetPredicate(
      (w) => w is Semantics && w.properties.label == label,
    );
    await tester.tap(cell.last);
    await settle(tester);

    await tester.tap(find.byTooltip('رجوع'));
    await settle(tester);
    expect(find.byType(HijriCalendarScreen), findsOneWidget);
    expect(find.byTooltip('ليل الشهر'), findsOneWidget);
    expect(find.text(CalendarWords.gregorian(day)), findsWidgets);

    await tester.tap(find.byTooltip('رجوع'));
    await settle(tester);
    expect(find.byType(HijriCalendarScreen), findsNothing);
  });

  testWidgets('swiping the month moves to the next and the previous one', (
    tester,
  ) async {
    await open(tester);
    await tester.tap(find.byTooltip('ليل الشهر'));
    await settle(tester);
    final month = CalendarDays.monthOf(now);
    String name(int m) => CalendarDays.monthStart(m).monthName;

    await tester.flingFrom(const Offset(80, 480), const Offset(240, 0), 900);
    await settle(tester);
    expect(find.text(name(month + 1)).hitTestable(), findsOneWidget);

    for (var i = 0; i < 2; i++) {
      await tester.flingFrom(
        const Offset(320, 480),
        const Offset(-240, 0),
        900,
      );
      await settle(tester);
    }
    expect(find.text(name(month - 1)).hitTestable(), findsOneWidget);
  });

  for (final dark in [false, true]) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.5),
      (Size(820, 1180), 1.0),
      (Size(844, 390), 1.0),
    ]) {
      testWidgets('fits ${size.width.toInt()}x${size.height.toInt()} '
          'text $text ${dark ? 'dark' : 'light'}', (tester) async {
        await open(tester, size: size, text: text, dark: dark);
        await tester.tap(find.byTooltip('بحث عن تاريخ'));
        await settle(tester);
        expect(find.text('الذهاب إلى تاريخ'), findsOneWidget);
        await tester.tapAt(const Offset(5, 5));
        await settle(tester);
        await tester.tap(find.byTooltip('ليل الشهر'));
        await settle(tester);
        expect(tester.takeException(), isNull);
      });
    }
  }
}
