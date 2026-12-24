import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/home/data/repositories/quick_access_preferences_repository.dart';
import 'package:tasbeh/features/home/domain/home_feature.dart';
import 'package:tasbeh/features/home/presentation/models/home_feature_item.dart';
import 'package:tasbeh/features/settings/presentation/screens/more_screen.dart';
import 'package:tasbeh/features/settings/data/launcher_preferences.dart';

void main() {
  setUp(() => SharedPreferences.setMockInitialValues({}));

  testWidgets('search filters features and opens the matching destination', (
    tester,
  ) async {
    var radioOpened = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: MoreScreen(
            features: [
              HomeFeatureItem(
                feature: HomeFeature.radio,
                label: 'الإذاعة',
                icon: null,
                fallbackIcon: Icons.radio,
                onTap: () => radioOpened = true,
              ),
              HomeFeatureItem(
                feature: HomeFeature.appearance,
                label: 'المظهر',
                icon: null,
                fallbackIcon: Icons.settings,
                onTap: () {},
              ),
              HomeFeatureItem(
                feature: HomeFeature.prayerTimes,
                label: 'مواقيت الصلاة',
                icon: null,
                onTap: () {},
              ),
            ],
          ),
        ),
      ),
    );
    expect(find.text('الإعدادات'), findsOneWidget);
    expect(find.text('مواقيت الصلاة'), findsNothing);
    await tester.enterText(find.byType(TextField), 'رَاديو');
    await tester.pump();
    expect(find.text('المظهر'), findsNothing);
    expect(find.text('مواقيت الصلاة'), findsNothing);
    expect(find.text('الاستماع والمساعدة'), findsOneWidget);
    await tester.tap(find.text('الإذاعة'));
    expect(radioOpened, isTrue);
  });

  final apps = [
    for (final feature in HomeFeature.values)
      if (feature != HomeFeature.prayerTimes &&
          feature != HomeFeature.appearance)
        HomeFeatureItem(
          feature: feature,
          label: feature.name,
          icon: null,
          fallbackIcon: Icons.apps,
          onTap: () {},
        ),
  ];

  Widget launcher({QuickAccessPreferencesRepository? shortcuts}) => MaterialApp(
    theme: AppTheme.light(),
    home: Scaffold(
      body: MoreScreen(features: apps, quickAccess: shortcuts),
    ),
  );

  testWidgets('create, edit, reorder apps and delete a folder', (tester) async {
    await tester.pumpWidget(launcher());
    await tester.pumpAndSettle();
    await tester.tap(find.text('أنشئ أول مجلد'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField).last, 'مختاراتي');
    await tester.tap(find.widgetWithText(InkWell, 'adhkar').last);
    await tester.pumpAndSettle();
    final quran = find.widgetWithText(InkWell, 'quran').last;
    await tester.ensureVisible(quran);
    await tester.tap(quran);
    await tester.pumpAndSettle();
    await tester.tap(find.text('إنشاء المجلد'));
    await tester.pumpAndSettle();
    expect((await LauncherPreferences.load()).folders.single.apps, [
      'adhkar',
      'quran',
    ]);
    await tester.longPress(find.text('مختاراتي'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('ترتيبها'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('نقل quran لأعلى'));
    await tester.pump();
    await tester.tap(find.byTooltip('إزالة adhkar من المجلد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حفظ التعديلات'));
    await tester.pumpAndSettle();
    expect((await LauncherPreferences.load()).folders.single.apps, ['quran']);
    await tester.tap(find.text('مختاراتي'));
    await tester.pumpAndSettle();
    expect(find.byType(Dialog), findsOneWidget);
    await tester.tap(find.byTooltip('خيارات المجلد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف المجلد'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('حذف'));
    await tester.pumpAndSettle();
    expect((await LauncherPreferences.load()).folders, isEmpty);
    expect(find.text('quran'), findsOneWidget);
  });

  for (final count in [3, 15]) {
    testWidgets('shows $count folders with the correct expansion behavior', (
      tester,
    ) async {
      await LauncherPreferences(
        folders: [
          for (var i = 1; i <= count; i++)
            (
              name: 'مجلد $i',
              apps: apps.map((app) => app.feature.name).toList(),
            ),
        ],
      ).save();
      await tester.pumpWidget(launcher());
      await tester.pumpAndSettle();
      if (count == 15) {
        expect(find.text('مجلد 9'), findsNothing);
        await tester.tap(find.text('عرض كل المجلدات'));
        await tester.pumpAndSettle();
      }
      expect(find.text('مجلد $count'), findsOneWidget);
      await tester.tap(find.text('مجلد 1'));
      await tester.pumpAndSettle();
      expect(find.text('ذكر اليوم'), findsNothing);
      expect(find.text('tasbeehStatistics'), findsWidgets);
    });
  }

  testWidgets('launcher pinning keeps prior shortcuts and unavailable IDs', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({
      QuickAccessPreferencesRepository.storageKey: [
        'calendar',
        'futureApp',
        'adhkar',
      ],
    });
    final shortcuts = QuickAccessPreferencesRepository();
    await tester.pumpWidget(launcher(shortcuts: shortcuts));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'راديو');
    await tester.pumpAndSettle();
    await tester.longPress(find.text('radio'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إضافة إلى الوصول السريع'));
    await tester.pumpAndSettle();
    final reopened = QuickAccessPreferencesRepository();
    await reopened.initialize();
    expect(reopened.features, [
      HomeFeature.calendar,
      HomeFeature.adhkar,
      HomeFeature.radio,
    ]);
    expect(
      (await SharedPreferences.getInstance()).getStringList(
        QuickAccessPreferencesRepository.storageKey,
      ),
      contains('futureApp'),
    );
  });
}
