import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/app/navigation/main_shell_screen.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_screen.dart';
import 'package:tasbeh/features/home/presentation/home_screen.dart';

void main() {
  testWidgets('All Maab opens from Home and its back button goes home', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final cabinet = ValueNotifier(false);
    addTearDown(cabinet.dispose);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: MainShellScreen(
            adhkarVibrationEnabled: false,
            onAdhkarVibrationChanged: (_) {},
            adhkarSoundEnabled: false,
            onAdhkarSoundChanged: (_) {},
            radioCabinetNotifier: cabinet,
          ),
        ),
      ),
    );
    await tester.pump();
    tester.widget<HomeScreen>(find.byType(HomeScreen)).onOpenMore!();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.byType(AllMaabScreen), findsOneWidget);
    expect(find.text('كل مآب'), findsOneWidget);
    expect(
      find.descendant(
        of: find.byType(AllMaabScreen),
        matching: find.text('الإذاعة'),
      ),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsLabel('رجوع'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump();
    expect(find.text('كل مآب'), findsNothing);
  });
}
