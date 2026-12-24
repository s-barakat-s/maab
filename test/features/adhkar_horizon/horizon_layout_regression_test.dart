import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/adhkar_categories_screen.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/wird_reader_screen.dart';
import 'package:tasbeh/features/adhkar/domain/entities/wird_reader_mode.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';
import 'package:tasbeh/features/adhkar_horizon/adhkar_horizon.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_scene.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/controllers/horizon_controller.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/screens/wird_editor_panel.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_metrics.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/widgets/horizon_theme.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader('ThmanyahSans')..addFont(
          rootBundle.load(
            'assets/fonts/thmanyah/sans/thmanyahsans-Regular.otf',
          ),
        ))
        .load();
    await (FontLoader('ThmanyahSerifDisplay')..addFont(
          rootBundle.load(
            'assets/fonts/thmanyah/serif_display/thmanyahserifdisplay-Regular.otf',
          ),
        ))
        .load();
  });
  for (final width in [360.0, 390.0, 412.0, 430.0]) {
    testWidgets('horizon covers its whole RTL tab at width $width', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = Size(width, 915);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: MediaQueryData(
              size: Size(width, 915),
              disableAnimations: true,
            ),
            child: Scaffold(
              body: Directionality(
                textDirection: TextDirection.rtl,
                // The shell's IndexedStack gives its children loose constraints.
                child: IndexedStack(
                  children: [
                    AdhkarHorizonPage(
                      dark: false,
                      initial: BasicWird.morning,
                      progress: const {},
                      onStart: (_) async {},
                      onStartCustom: (_) async {},
                      onSaveCustom: (_) {},
                      onFavourite: (_, _) {},
                      duas: const [],
                      sections: const [],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      );
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
      final sky = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is HorizonPainter,
      );
      final rect = tester.getRect(sky);
      expect(rect.left, closeTo(0, .01));
      expect(rect.right, closeTo(width, .01));
      expect(rect.top, closeTo(0, .01));
      expect(rect.bottom, closeTo(915, .01));
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }

  testWidgets(
    'a long suggestion stays inside the editor and adds its full content',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final controller =
          HorizonController(
              vsync: tester,
              page: const PageState(
                basics: ['morning', 'evening', 'afterPrayer', 'sleep'],
                open: '+',
              ),
            )
            ..reduceMotion = true
            ..enter(HorizonPanel.editor);
      final label = List.filled(15, 'عنوان طويل للاختبار').join(' ');
      CustomWird? saved;
      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              body: WirdEditorPanel(
                c: controller,
                theme: HorizonTheme.of(dark: true),
                metrics: const HorizonMetrics(
                  Size(390, 844),
                  top: 0,
                  bottom: 0,
                  keyboard: 0,
                ),
                wird: null,
                pageTitle: 'ورد خاص بك',
                pageTitleY: 121,
                pageTitleScale: 1,
                suggestions: [
                  DhikrChoice(
                    id: 'long',
                    text: 'النص الكامل للاختبار',
                    label: label,
                    count: 7,
                  ),
                ],
                library: const [],
                onSave: (w) => saved = w,
                onDelete: null,
                onLeave: () {},
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      expect(tester.takeException(), isNull);
      await tester.tap(find.text(label));
      await tester.pump(const Duration(seconds: 1));
      await tester.tap(find.text('حفظ الورد'));
      await tester.pump();
      expect(saved?.adhkar.single.text, 'النص الكامل للاختبار');
      expect(saved?.adhkar.single.count, 7);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      controller.dispose();
    },
  );

  testWidgets(
    'starting a wird moves the horizon into the reader strand before showing its content',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      await AppPreferencesRepository.instance.setReaderMode(
        WirdReaderMode.focus,
      );
      await AppPreferencesRepository.instance.setAdhkarSound(false);
      await AppPreferencesRepository.instance.setAdhkarVibration(false);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(390, 844);
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final nav = GlobalKey<NavigatorState>();
      await tester.pumpWidget(
        MaterialApp(
          navigatorKey: nav,
          home: const Scaffold(
            resizeToAvoidBottomInset: false,
            body: AdhkarCategoriesScreen(
              vibrationEnabled: false,
              soundEnabled: false,
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 100 && find.byType(AdhkarHorizonPage).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(find.byType(AdhkarHorizonPage), findsOneWidget);
      final page = tester.widget<AdhkarHorizonPage>(
        find.byType(AdhkarHorizonPage),
      );
      expect(
        page.suggestions.every((s) => s.label != null && s.label!.length < 30),
        isTrue,
        reason: 'The approved chips use short labels, never the entire dhikr.',
      );
      await tester.tap(find.text('ابدأ الورد').first);
      for (var i = 0; i < 100 && !nav.currentState!.canPop(); i++) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 20)),
        );
        await tester.pump();
      }
      expect(nav.currentState!.canPop(), isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 650));
      final arcs = find.byWidgetPredicate(
        (w) => w is CustomPaint && w.painter is HorizonPainter,
      );
      expect(
        arcs,
        findsWidgets,
        reason: 'A fade alone removes the horizon without moving it.',
      );
      final travelling =
          tester.widget<CustomPaint>(arcs.last).painter! as HorizonPainter;
      expect(travelling.frames.single.apex, greaterThan(300));
      final coverAtTravel = tester.widget<Opacity>(
        find.ancestor(of: arcs.last, matching: find.byType(Opacity)).first,
      );
      expect(
        coverAtTravel.opacity,
        greaterThan(.90),
        reason: 'The travelling arc must cover preloaded reader content.',
      );
      await tester.pump(const Duration(milliseconds: 200));
      final reader = find.byType(WirdReaderScreen);
      expect(reader, findsOneWidget);
      final destinationFades = find.ancestor(
        of: reader,
        matching: find.byType(Opacity),
      );
      final destinationOpacity = destinationFades.evaluate().isEmpty
          ? 1.0
          : tester.widget<Opacity>(destinationFades.first).opacity;
      final cover = tester
          .widget<Opacity>(
            find.ancestor(of: arcs.last, matching: find.byType(Opacity)).first,
          )
          .opacity;
      expect(
        cover + destinationOpacity * (1 - cover),
        closeTo(1, .001),
        reason:
            'The original hub must not show through the handoff as a second arc.',
      );
      await tester.pump(const Duration(seconds: 1));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
      expect(find.byType(WirdReaderScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(WirdReaderScreen), findsNothing);
      expect(find.byType(AdhkarHorizonPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}
