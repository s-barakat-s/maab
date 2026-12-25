import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/adhan/domain/adhan_day.dart';
import 'package:tasbeh/features/adhan/presentation/adhan_screen.dart';
import 'package:tasbeh/features/adhan/presentation/widgets/adhan_moves.dart';

class _Times implements AdhanTimesSource {
  _Times(this.start);

  final DateTime start;
  Duration passed = Duration.zero;

  @override
  String get city => 'القاهرة';

  @override
  DateTime now() => start.add(passed);

  @override
  AdhanDay? day(DateTime date) {
    DateTime at(int hour, int minute) =>
        date.add(Duration(hours: hour, minutes: minute));
    return AdhanDay(
      date: date,
      sunrise: at(6, 46),
      prayers: [at(5, 14), at(11, 57), at(14, 46), at(17, 2), at(18, 25)],
    );
  }
}

/// The real faces: the pages are laid out for their widths.
Future<void> _loadFonts() async {
  const folder = 'assets/FONTS';
  for (final MapEntry(key: family, value: files) in {
    AppFonts.primary: [
      for (final weight in ['Regular', 'Medium', 'Bold'])
        'thmanyah/sans/thmanyahsans-$weight.otf',
    ],
    AppFonts.expressive: [
      'thmanyah/serif_display/thmanyahserifdisplay-Bold.otf',
    ],
    'Outfit': ['Outfit/Outfit-VariableFont_wght.ttf'],
  }.entries) {
    final loader = FontLoader(family);
    for (final file in files) {
      loader.addFont(
        File('$folder/$file').readAsBytes().then(ByteData.sublistView),
      );
    }
    await loader.load();
  }
}

/// A number, as it is read out: on the page every digit moves alone.
Finder _number(String text) => find.byWidgetPredicate(
  (widget) => widget is AdhanDigits && widget.to == text,
);

void main() {
  setUpAll(_loadFonts);

  late _Times times;
  late List<bool> bar;

  Future<void> open(
    WidgetTester tester, {
    DateTime? at,
    Size size = const Size(390, 844),
    Brightness brightness = Brightness.dark,
    double text = 1,
    bool still = false,
  }) async {
    times = _Times(at ?? DateTime.utc(2026, 12, 24, 15, 50));
    bar = [];
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: brightness,
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
            ),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: AdhanScreen(
                  times: times,
                  onNavBar: bar.add,
                  onOpenQibla: () {},
                ),
              ),
            ),
          ),
        ),
      ),
    );
    // The sky is loaded from the real bundle.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 60)),
    );
    await tester.pump();
  }

  /// The sky never stops breathing, so nothing ever "settles".
  Future<void> run(WidgetTester tester, int milliseconds) async {
    for (var i = 0; i < milliseconds ~/ 50; i++) {
      final step = const Duration(milliseconds: 50);
      times.passed += step;
      await tester.pump(step);
    }
  }

  Future<void> close(WidgetTester tester) =>
      tester.pumpWidget(const SizedBox.shrink());

  testWidgets('says how long is left, and changes with the minute', (
    tester,
  ) async {
    await open(tester);
    await run(tester, 2500);
    expect(find.text('باقي على المغرب'), findsOneWidget);
    expect(_number('1:12'), findsOneWidget);
    await run(tester, 60000);
    expect(_number('1:11'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a finger along the row leads the page while it moves', (
    tester,
  ) async {
    await open(tester);
    await run(tester, 2500);
    final row = tester.getCenter(find.text('العصر').last).dy;
    final finger = await tester.startGesture(Offset(195, row));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(-7, 0));
      await run(tester, 50);
    }
    await run(tester, 400);
    // Isha is on the left, and the finger is still down.
    expect(find.text('باقي على العشاء'), findsOneWidget);
    expect(_number('2:35'), findsOneWidget);
    await finger.up();
    await run(tester, 2000);
    expect(find.text('باقي على المغرب'), findsOneWidget);
    await close(tester);
  });

  testWidgets('a slow drag opens the month and another closes it', (
    tester,
  ) async {
    await open(tester);
    await run(tester, 2500);
    Future<void> drag(double y, double by) async {
      final finger = await tester.startGesture(Offset(195, y));
      for (var i = 0; i < 20; i++) {
        await finger.moveBy(Offset(0, by / 20));
        await run(tester, 50);
      }
      // Held before it is lifted: no throw.
      await run(tester, 200);
      await finger.up();
      await run(tester, 1200);
    }

    await drag(560, -230);
    expect(find.text('مواقيت الشهر'), findsOneWidget);
    expect(bar, [false]);
    await drag(420, 200);
    expect(find.text('مواقيت الشهر'), findsNothing);
    expect(_number('1:12'), findsOneWidget);
    expect(bar, [false, true]);
    await close(tester);
  });

  testWidgets('the alerts open one inside the other and go back', (
    tester,
  ) async {
    await open(tester);
    await run(tester, 2500);
    Future<void> tap(Finder finder) async {
      await tester.tap(finder);
      await run(tester, 1300);
    }

    final semantics = tester.ensureSemantics();
    await tap(find.bySemanticsLabel('التنبيهات'));
    semantics.dispose();
    await tap(find.text('المغرب').last);
    await tap(find.text('صامت'));
    await tap(find.text('المؤذن'));
    expect(find.text('صوت الأذان'), findsOneWidget);
    for (var i = 0; i < 3; i++) {
      await tester.binding.handlePopRoute();
      await run(tester, 1300);
    }
    expect(_number('1:12'), findsOneWidget);
    expect(bar, [false, true]);
    await close(tester);
  });

  testWidgets('the adhan rises on time, and can be stopped', (tester) async {
    await open(tester, at: DateTime.utc(2026, 12, 24, 17, 1, 57));
    await run(tester, 2500);
    expect(find.text('حان الآن وقت صلاة'), findsNothing);
    await run(tester, 3500);
    expect(find.text('حان الآن وقت صلاة'), findsOneWidget);
    expect(bar.last, isFalse);
    await tester.tap(find.text('إيقاف الأذان'));
    await run(tester, 2000);
    expect(find.text('حان الآن وقت صلاة'), findsNothing);
    expect(find.text('باقي على العشاء'), findsOneWidget);
    expect(bar.last, isTrue);
    await close(tester);
  });

  for (final brightness in Brightness.values) {
    for (final (width, height, text) in [
      (320.0, 568.0, 1.0),
      (360.0, 640.0, 2.0),
      (390.0, 844.0, 1.3),
      (430.0, 932.0, 1.3),
      (820.0, 1180.0, 1.0),
      (844.0, 390.0, 1.0),
    ]) {
      testWidgets(
        'fits ${width.toInt()}x${height.toInt()} at x$text, ${brightness.name}',
        (tester) async {
          await open(
            tester,
            size: Size(width, height),
            brightness: brightness,
            text: text,
            still: true,
          );
          await run(tester, 2500);
          expect(tester.takeException(), isNull);
          final semantics = tester.ensureSemantics();
          await tester.tap(find.bySemanticsLabel('التنبيهات'));
          semantics.dispose();
          await run(tester, 1300);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('الفجر').last);
          await run(tester, 1300);
          await tester.ensureVisible(find.text('المؤذن'));
          await tester.tap(find.text('المؤذن'));
          await run(tester, 1300);
          expect(find.text('صوت الأذان'), findsOneWidget);
          expect(tester.takeException(), isNull);
          await close(tester);
        },
      );
    }
  }
}
