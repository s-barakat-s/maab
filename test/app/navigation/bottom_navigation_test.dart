import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/app/navigation/main_shell_screen.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/home/presentation/home_screen.dart';
import 'package:tasbeh/features/tasbeeh/presentation/widgets/app_bottom_nav_bar.dart';

const _labels = ['الرئيسية', 'الأذكار', 'القرآن', 'الأذان', 'الإذاعة'];

void main() {
  Widget page(Widget child, {bool dark = false}) => MaterialApp(
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    home: Directionality(textDirection: TextDirection.rtl, child: child),
  );

  testWidgets('five destinations from right to left, Radio the last', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final chosen = <int>[];
    await tester.pumpWidget(
      page(
        Scaffold(
          bottomNavigationBar: AppBottomNavBar(
            currentIndex: 2,
            onChanged: chosen.add,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('المزيد'), findsNothing);
    var last = double.infinity;
    for (final label in _labels) {
      final center = tester.getCenter(find.text(label));
      expect(center.dx, lessThan(last));
      last = center.dx;
      expect(
        tester.getSemantics(find.bySemanticsLabel(label)),
        matchesSemantics(
          label: label,
          isButton: true,
          hasSelectedState: true,
          isSelected: label == 'القرآن',
          hasTapAction: true,
        ),
      );
      await tester.tap(find.text(label));
    }
    expect(chosen, [0, 1, 2, 3, 4]);
    handle.dispose();
  });

  for (final dark in [false, true]) {
    for (final (width, text) in const [
      (320.0, 1.0),
      (360.0, 2.0),
      (820.0, 1.0),
    ]) {
      testWidgets('fits $width text $text ${dark ? 'dark' : 'light'}', (
        tester,
      ) async {
        tester.view
          ..physicalSize = Size(width, 800)
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = text;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        await tester.pumpWidget(
          page(
            dark: dark,
            Align(
              alignment: Alignment.bottomCenter,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: AppBottomNavBar(currentIndex: null, onChanged: (_) {}),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(
          tester.getSize(find.byType(AppBottomNavBar)).height,
          closeTo(AppBottomNavBar.height, 2),
        );
      });
    }
  }

  testWidgets('the page of everything opens from Home, off the bar', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final cabinet = ValueNotifier(false);
    addTearDown(cabinet.dispose);
    await tester.pumpWidget(
      page(
        MainShellScreen(
          adhkarVibrationEnabled: false,
          onAdhkarVibrationChanged: (_) {},
          adhkarSoundEnabled: false,
          onAdhkarSoundChanged: (_) {},
          radioCabinetNotifier: cabinet,
        ),
      ),
    );
    await tester.pump();
    AppBottomNavBar bar() => tester.widget(find.byType(AppBottomNavBar));
    expect(bar().currentIndex, 0);

    tester.widget<HomeScreen>(find.byType(HomeScreen)).onOpenMore!();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 60));
    // Both pages are there for a moment, so the screen is never empty.
    expect(find.byType(HomeScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(bar().currentIndex, isNull);
    expect(find.byType(HomeScreen), findsNothing);

    await tester.tap(find.text('الرئيسية'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    expect(bar().currentIndex, 0);
    expect(find.byType(HomeScreen), findsOneWidget);
  });
}
