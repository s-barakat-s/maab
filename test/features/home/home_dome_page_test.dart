import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/core/time/local_day.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/home/data/home_prayer_data.dart';
import 'package:tasbeh/features/adhan/data/calculated_adhan_times.dart';
import 'package:tasbeh/features/home/data/repositories/daily_dhikr_repository.dart';
import 'package:tasbeh/features/home/presentation/home_screen.dart';
import 'package:tasbeh/features/home/presentation/models/prayer_header_data.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_dome.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_page.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_prayer_times.dart';
import 'package:tasbeh/features/home/presentation/widgets/dome/home_style.dart';
import 'package:tasbeh/features/home/presentation/widgets/prayer_header/weekday_assets.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() async {
    await DailyDhikrRepository.instance.resetForTesting();
    SharedPreferences.setMockInitialValues({
      'daily_dhikr_day_key': LocalDay.key(LocalDay.date(DateTime.now())),
      'daily_dhikr_shuffled_ids': ['daily_dhikr_003', 'daily_salawat_001'],
      'daily_dhikr_current_index': 0,
      'daily_dhikr_remaining_count': 2,
    });
    await DailyDhikrRepository.instance.initialize();
    await DailyWirdRepository.instance.initialize();
    HomePage.replayOpening();
  });

  Widget app(
    Widget home, {
    Brightness brightness = Brightness.light,
    double textScale = 1,
    bool reduceMotion = false,
  }) => MaterialApp(
    theme: buildRafiqiTheme(
      palette: RafiqiPalette.rafiqi,
      brightness: brightness,
    ),
    home: Builder(
      builder: (context) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          disableAnimations: reduceMotion,
          padding: const EdgeInsets.only(top: 40),
        ),
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(body: home),
        ),
      ),
    ),
  );

  void size(WidgetTester tester, Size size) {
    tester.view.physicalSize = size;
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
  }

  test('every weekday has its artwork and a spoken name', () async {
    expect(WeekdayAssets.paths.length, AppWeekday.values.length);
    for (final day in AppWeekday.values) {
      expect(
        (await rootBundle.load(WeekdayAssets.pathFor(day))).lengthInBytes,
        greaterThan(0),
      );
      expect(WeekdayAssets.labelFor(day), isNotEmpty);
    }
  });

  testWidgets('both domes are bundled', (tester) async {
    for (final brightness in Brightness.values) {
      late HomeStyle style;
      await tester.pumpWidget(
        app(
          Builder(
            builder: (context) {
              style = HomeStyle.of(context);
              return const SizedBox();
            },
          ),
          brightness: brightness,
        ),
      );
      await tester.pumpAndSettle();
      for (final asset in [style.dome, style.domeUnlit]) {
        expect((await rootBundle.load(asset)).lengthInBytes, greaterThan(0));
      }
    }
  });

  for (final brightness in Brightness.values) {
    for (final (width, height, scale) in [
      (320.0, 568.0, 1.0),
      (320.0, 640.0, 1.6),
      (390.0, 844.0, 1.0),
      (430.0, 932.0, 1.3),
      (820.0, 1180.0, 1.0),
      (844.0, 390.0, 1.0),
    ]) {
      testWidgets(
        'fits ${width.toInt()}x${height.toInt()} at x$scale, ${brightness.name}',
        (tester) async {
          size(tester, Size(width, height));
          await tester.pumpWidget(
            app(
              HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {}),
              brightness: brightness,
              textScale: scale,
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          await tester.drag(
            find.byType(SingleChildScrollView),
            const Offset(0, -2000),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          expect(find.text('الوصول السريع'), findsOneWidget);
        },
      );
    }
  }

  testWidgets('shows the prayer data and opens settings and prayer times', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    var settings = 0;
    var times = 0;
    final source = CalculatedAdhanTimes(
      clock: () => DateTime.utc(2026, 12, 26, 14),
    );
    await tester.pumpWidget(
      app(
        HomeScreen(
          onOpenTasbeeh: () {},
          onOpenAdhkar: (_) async {},
          onOpenMore: () => settings++,
          onOpenPrayerTimes: () => times++,
          prayerTimes: source,
        ),
      ),
    );
    await tester.pumpAndSettle();

    final header = homePrayerData(source);
    expect(find.text('العصر'), findsNWidgets(2));
    expect(find.text(header.currentPrayerTime), findsOneWidget);
    expect(find.text(header.hijriDate), findsOneWidget);
    expect(find.text(header.remainingLabel!), findsOneWidget);
    expect(find.bySemanticsLabel('السبت'), findsOneWidget);

    await tester.tap(find.byTooltip('الإعدادات'));
    await tester.tap(find.byType(HomePrayerTimes));
    expect((settings, times), (1, 1));
  });

  testWidgets('the opening waits for the intro and plays once', (tester) async {
    size(tester, const Size(390, 844));
    final revealed = ValueNotifier(false);
    addTearDown(revealed.dispose);
    double sheet() => tester.getTopLeft(find.byType(HomePrayerTimes)).dy;
    Widget home(int generation) => app(
      HomeScreen(
        key: ValueKey(generation),
        onOpenTasbeeh: () {},
        onOpenAdhkar: (_) async {},
        revealed: revealed,
      ),
    );

    await tester.pumpWidget(home(0));
    await tester.pump(const Duration(seconds: 3));
    final waiting = sheet();
    revealed.value = true;
    await tester.pumpAndSettle();
    final settled = sheet();
    expect(settled, lessThan(waiting));

    await tester.pumpWidget(home(1));
    expect(sheet(), settled);
    await tester.pumpAndSettle();
  });

  for (final (width, height) in [
    (320.0, 568.0),
    (390.0, 844.0),
    (820.0, 1180.0),
    (844.0, 390.0),
  ]) {
    testWidgets('the dome stays centred at ${width.toInt()} wide', (
      tester,
    ) async {
      size(tester, Size(width, height));
      await tester.pumpWidget(
        app(HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {})),
      );
      await tester.pumpAndSettle();
      final images = find.descendant(
        of: find.byType(HomeDome),
        matching: find.byType(Image),
      );
      expect(images, findsNWidgets(2));
      for (final image in images.evaluate()) {
        final centre = tester.getCenter(find.byWidget(image.widget)).dx;
        expect(centre, moreOrLessEquals(width / 2, epsilon: .5));
      }
    });
  }

  testWidgets('the foot of the dome is never seen above the sheet', (
    tester,
  ) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(
      app(HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {})),
    );
    final dome = find.descendant(
      of: find.byType(HomeDome),
      matching: find.byType(Image),
    );
    final start = tester.getBottomLeft(dome.first).dy;
    // The times are 16 below the top of the sheet.
    for (var frame = 0; frame < 120; frame++) {
      final sheet = tester.getTopLeft(find.byType(HomePrayerTimes)).dy - 16;
      final foot = tester.getBottomLeft(dome.first).dy;
      expect(foot - sheet, moreOrLessEquals(26, epsilon: .1));
      await tester.pump(const Duration(milliseconds: 16));
    }
    expect(tester.getBottomLeft(dome.first).dy, lessThan(start));
  });

  testWidgets('the sheet goes on past the last card', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(
      app(HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {})),
    );
    await tester.pumpAndSettle();
    final scroll = tester
        .state<ScrollableState>(find.byType(Scrollable).first)
        .position;
    scroll.jumpTo(scroll.maxScrollExtent);
    await tester.pump();
    // A finger that pulls past the end and stays there.
    final finger = await tester.startGesture(const Offset(195, 700));
    await finger.moveBy(const Offset(0, -500));
    await tester.pump();
    expect(scroll.pixels, greaterThan(scroll.maxScrollExtent));
    final page = tester.getRect(find.byType(HomePage));
    final sheet = find.descendant(
      of: find.byType(SingleChildScrollView),
      matching: find.byWidgetPredicate(
        (widget) =>
            widget is ColoredBox &&
            widget.color ==
                HomeStyle.of(tester.element(find.byType(HomePage))).ground,
      ),
    );
    expect(tester.getRect(sheet).bottom, greaterThanOrEqualTo(page.bottom));
    await finger.up();
    await tester.pumpAndSettle();
  });

  testWidgets('reduced motion skips the opening', (tester) async {
    size(tester, const Size(390, 844));
    await tester.pumpWidget(
      app(
        HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {}),
        reduceMotion: true,
      ),
    );
    final first = tester.getTopLeft(find.byType(HomePrayerTimes)).dy;
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(find.byType(HomePrayerTimes)).dy, first);
  });

  testWidgets('the dhikr card counts, then brings the next dhikr whole', (
    tester,
  ) async {
    size(tester, const Size(390, 1600));
    await tester.pumpWidget(
      app(HomeScreen(onOpenTasbeeh: () {}, onOpenAdhkar: (_) async {})),
    );
    await tester.pumpAndSettle();
    final dhikr = find.text('سبحان الله', findRichText: true);
    expect(dhikr, findsOneWidget);
    expect(find.text('مرتان'), findsOneWidget);

    await tester.tap(dhikr);
    await tester.pumpAndSettle();
    expect(find.text('مرة واحدة'), findsOneWidget);
    expect(DailyDhikrRepository.instance.remainingCount, 1);

    await tester.tap(dhikr);
    await tester.pumpAndSettle();
    expect(dhikr, findsNothing);
    final next = DailyDhikrRepository.instance.currentDhikr!.text;
    expect(find.text(next, findRichText: true), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
