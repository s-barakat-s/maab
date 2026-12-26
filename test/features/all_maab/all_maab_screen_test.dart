import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/assets/rafiqi_icons.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/all_maab/presentation/all_maab_screen.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';

void main() {
  late List<HomeFeature> opened;
  late List<QuranReadingPosition> continued;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    opened = [];
    continued = [];
  });

  HomeFeatureItem item(HomeFeature feature, String label, String icon) =>
      HomeFeatureItem(
        feature: feature,
        label: label,
        icon: icon,
        onTap: () => opened.add(feature),
      );

  Widget app({
    QuranReadingPosition? position,
    bool broken = false,
    bool dark = false,
    double textScale = 1,
    QuickAccessPreferencesRepository? shortcuts,
  }) => MaterialApp(
    theme: dark ? AppTheme.dark() : AppTheme.light(),
    builder: (context, child) => MediaQuery(
      data: MediaQuery.of(
        context,
      ).copyWith(textScaler: TextScaler.linear(textScale)),
      child: child!,
    ),
    home: Scaffold(
      body: AllMaabScreen(
        features: [
          item(HomeFeature.adhkar, 'الأذكار', RafiqiIcons.adhkar),
          item(HomeFeature.quran, 'القرآن الكريم', RafiqiIcons.quran),
          item(HomeFeature.radio, 'الإذاعة', RafiqiIcons.radio),
          item(HomeFeature.tasbeeh, 'التسبيح', RafiqiIcons.tasbeeh),
          item(HomeFeature.appearance, 'المظهر', RafiqiIcons.themePalette),
        ],
        quickAccess: shortcuts,
        loadPosition: () async => broken ? throw StateError('no db') : position,
        onContinueReading: (position) async => continued.add(position),
      ),
    ),
  );

  final kahf = QuranReadingPosition(
    pageNumber: 297,
    surahName: 'الكهف',
    updatedAt: DateTime(2026, 12, 25),
  );

  testWidgets('continues the reading from the saved page', (tester) async {
    await tester.pumpWidget(app(position: kahf));
    await tester.pumpAndSettle();
    expect(find.text('أكمل القراءة، صفحة 297'), findsOneWidget);
    await tester.tap(find.text('سورة الكهف'));
    await tester.pumpAndSettle();
    expect(continued, [kahf]);
    expect(opened, isEmpty);
  });

  for (final broken in [false, true]) {
    testWidgets('offers to start reading (storage broken: $broken)', (
      tester,
    ) async {
      await tester.pumpWidget(app(broken: broken));
      await tester.pumpAndSettle();
      await tester.tap(find.text('ابدأ القراءة'));
      expect(opened, [HomeFeature.quran]);
    });
  }

  testWidgets('search finds aliases, reports nothing found, and closes', (
    tester,
  ) async {
    await tester.pumpWidget(app(position: kahf));
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsLabel('بحث'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'سِبحة');
    await tester.pumpAndSettle();
    expect(find.text('التسبيح'), findsOneWidget);
    expect(find.text('الإذاعة'), findsNothing);
    await tester.tap(find.text('التسبيح'));
    expect(opened, [HomeFeature.tasbeeh]);

    await tester.enterText(find.byType(TextField), 'xyz');
    await tester.pumpAndSettle();
    expect(find.text('لا توجد نتائج'), findsOneWidget);

    await tester.tap(find.bySemanticsLabel('إغلاق البحث'));
    await tester.pumpAndSettle();
    expect(find.text('كل مآب'), findsOneWidget);
    expect(find.text('سورة الكهف'), findsOneWidget);
  });

  testWidgets('long press pins a feature to the home shortcuts', (
    tester,
  ) async {
    final shortcuts = QuickAccessPreferencesRepository();
    addTearDown(shortcuts.dispose);
    await tester.pumpWidget(app(shortcuts: shortcuts));
    await tester.pumpAndSettle();
    await tester.longPress(find.text('المظهر'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة إلى الوصول السريع'));
    await tester.pumpAndSettle();
    expect(shortcuts.features, contains(HomeFeature.appearance));
  });

  for (final dark in [false, true]) {
    for (final (width, scale) in [(320.0, 1.0), (390.0, 2.0), (820.0, 1.0)]) {
      testWidgets('fits $width wide at ×$scale (dark: $dark)', (tester) async {
        tester.view
          ..devicePixelRatio = 1
          ..physicalSize = Size(width, 800);
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          app(position: kahf, dark: dark, textScale: scale),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
