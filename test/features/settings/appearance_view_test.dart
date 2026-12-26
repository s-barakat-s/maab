import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_controls.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_model.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_turn.dart';
import 'package:tasbeh/features/settings/presentation/appearance/appearance_view.dart';

class _Host extends StatefulWidget {
  const _Host(this.choice, this.options);

  final AppearanceChoice choice;
  final AppearanceOptions options;

  @override
  State<_Host> createState() => _HostState();
}

class _HostState extends State<_Host> {
  late AppearanceChoice choice = widget.choice;
  AppearancePrayer prayer = AppearancePrayer.fajr;
  int changes = 0;

  void enter(AppearancePrayer next) => setState(() => prayer = next);

  @override
  Widget build(BuildContext context) => Material(
    child: AppearanceView(
      choice: choice,
      options: widget.options,
      prayer: prayer,
      onChanged: (next) => setState(() {
        choice = next;
        changes++;
      }),
    ),
  );
}

void main() {
  Future<_HostState> open(
    WidgetTester tester, {
    AppearanceChoice choice = const AppearanceChoice(mode: AppearanceMode.dark),
    AppearanceOptions options = AppearanceOptions.full,
    Size size = const Size(390, 844),
    double text = 1,
    bool still = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.dark,
        ),
        home: Builder(
          builder: (context) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(text),
              disableAnimations: still,
              padding: const EdgeInsets.only(top: 40),
            ),
            child: _Host(choice, options),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    return tester.state(find.byType(_Host));
  }

  Offset circle(WidgetTester tester, int index) {
    final box = tester.getRect(find.byType(AppearanceCircles));
    final middle = box.center;
    // Emerald is on the right.
    return Offset(middle.dx + (2 - index) * 69, box.top + 21);
  }

  test('a turn shows two skies, and settles on the nearer one', () {
    final emerald = AppearanceFace.color(AppearanceColor.emerald);
    final night = AppearanceFace.color(AppearanceColor.night);
    final still = AppearanceTurn.still(emerald);
    expect(still.progress, 0);
    final early = AppearanceTurn(emerald, night, .3);
    expect(early.settledOnNearest.from, emerald);
    final late = AppearanceTurn(emerald, night, .8);
    expect(late.settledOnNearest.from, night);
    expect(late.settledOnNearest.progress, closeTo(.2, .0001));
  });

  testWidgets('swiping moves one colour at a time and stops at the ends', (
    tester,
  ) async {
    final host = await open(tester);
    Future<void> swipe(double by) async {
      await tester.flingFrom(const Offset(195, 300), Offset(by, 0), 900);
      await tester.pumpAndSettle();
    }

    for (final color in AppearanceColor.values.skip(1)) {
      await swipe(180);
      expect(host.choice.color, color);
    }
    await swipe(180);
    expect(host.choice.color, AppearanceColor.values.last);
    expect(host.changes, AppearanceColor.values.length - 1);
    await swipe(-180);
    expect(host.choice.color, AppearanceColor.gold);
  });

  testWidgets('a small pull leans and comes back', (tester) async {
    final host = await open(tester);
    final finger = await tester.startGesture(const Offset(195, 300));
    for (var i = 0; i < 6; i++) {
      await finger.moveBy(const Offset(10, 0));
      await tester.pump(const Duration(milliseconds: 60));
    }
    await tester.pump(const Duration(milliseconds: 300));
    await finger.up();
    await tester.pumpAndSettle();
    expect(host.choice.color, AppearanceColor.emerald);
    expect(host.changes, 0);
  });

  testWidgets('a circle turns the sky, and another one can interrupt it', (
    tester,
  ) async {
    final host = await open(tester);
    await tester.tapAt(circle(tester, 2));
    await tester.pump(const Duration(milliseconds: 220));
    expect(host.choice.color, AppearanceColor.dawn);
    await tester.tapAt(circle(tester, 4));
    await tester.pumpAndSettle();
    expect(host.choice.color, AppearanceColor.sunset);
    expect(find.text('الغروب'), findsOneWidget);
    expect(find.text('الزمرد'), findsNothing);
  });

  testWidgets('following the prayer names it and turns when it enters', (
    tester,
  ) async {
    final host = await open(
      tester,
      choice: const AppearanceChoice(
        mode: AppearanceMode.dark,
        color: AppearanceColor.gold,
        followsPrayer: true,
      ),
    );
    // The big word and the name under its circle.
    expect(find.text('الفجر'), findsNWidgets(2));
    host.enter(AppearancePrayer.dhuhr);
    await tester.pumpAndSettle();
    expect(find.text('الظهر'), findsNWidgets(2));
    // The circles do not choose while the prayer does.
    await tester.tapAt(circle(tester, 0));
    await tester.pumpAndSettle();
    expect(host.choice.color, AppearanceColor.gold);
    expect(host.changes, 0);
  });

  testWidgets('the mode reports what was picked', (tester) async {
    final host = await open(tester);
    await tester.tap(find.text('فاتح'));
    await tester.pumpAndSettle();
    expect(host.choice.mode, AppearanceMode.light);
    await tester.tap(find.text('حسب الجهاز'));
    await tester.pumpAndSettle();
    expect(host.choice.mode, AppearanceMode.device);
    expect(find.text('جهازك الآن فاتح'), findsOneWidget);
  });

  testWidgets('reduced motion changes at once', (tester) async {
    final host = await open(tester, still: true);
    await tester.tapAt(circle(tester, 3));
    await tester.pump();
    await tester.pump();
    expect(host.choice.color, AppearanceColor.gold);
    expect(find.text('الذهب'), findsOneWidget);
    expect(find.text('الزمرد'), findsNothing);
    expect(tester.hasRunningAnimations, isFalse);
  });

  testWidgets('the first release shows light and dark only', (tester) async {
    final host = await open(tester, options: AppearanceOptions.v1);
    expect(find.byType(AppearanceCircles), findsNothing);
    expect(find.text('حسب الجهاز'), findsNothing);
    expect(find.text('لون التطبيق يتبع الصلاة'), findsNothing);
    await tester.tap(find.text('فاتح').last);
    await tester.pumpAndSettle();
    expect(host.choice.mode, AppearanceMode.light);
  });

  for (final options in [AppearanceOptions.v1, AppearanceOptions.full]) {
    for (final (width, height, text) in [
      (320.0, 568.0, 1.0),
      (360.0, 640.0, 2.0),
      (390.0, 844.0, 1.3),
      (844.0, 390.0, 1.0),
      (1024.0, 1366.0, 1.0),
    ]) {
      testWidgets('fits ${width.toInt()}x${height.toInt()} at x$text, '
          '${options.colors ? 'full' : 'v1'}', (tester) async {
        await open(
          tester,
          options: options,
          size: Size(width, height),
          text: text,
        );
        expect(tester.takeException(), isNull);
      });
    }
  }
}
