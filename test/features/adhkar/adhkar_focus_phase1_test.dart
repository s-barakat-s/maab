import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_progress_repository.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/domain/entities/wird_reader_mode.dart';
import 'package:tasbeh/features/adhkar/presentation/controllers/wird_reader_controller.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/wird_reader_screen.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';

import 'package:tasbeh/features/adhkar_strand/adhkar_strand.dart' as strand;
import 'package:tasbeh/features/adhkar_strand/data/mushaf_fonts.dart';
import 'package:tasbeh/features/tasbeeh/presentation/painters/misbaha_assets.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/dhikr_details_screen.dart';

const category = AdhkarCategory(
  id: 'phase1-composite',
  kind: AdhkarCategoryKind.sleep,
  title: 'اختبار العرض',
  subtitle: '',
  items: [
    DhikrItem(
      id: 'step-a-cycle-1',
      order: 1,
      category: 'phase1-composite',
      text: 'نص الخطوة الأولى للاختبار',
      repeatCount: 3,
      entryType: DhikrEntryType.compositeStep,
      parentId: 'practice',
    ),
    DhikrItem(
      id: 'step-b-cycle-1',
      order: 2,
      category: 'phase1-composite',
      text: 'نص الخطوة الثانية للاختبار',
      repeatCount: 2,
      entryType: DhikrEntryType.compositeStep,
      parentId: 'practice',
    ),
  ],
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AppPreferencesRepository.instance.setReaderMode(WirdReaderMode.focus);
    await AppPreferencesRepository.instance.setAdhkarSound(false);
    await AppPreferencesRepository.instance.setAdhkarVibration(false);
  });

  test(
    'step navigation and repeat preserve other steps and multi-step undo',
    () async {
      final reader = WirdReaderController(category: category);
      await reader.initialize();
      addTearDown(reader.dispose);
      await reader.selectItem('step-b-cycle-1');
      expect(reader.remaining, 2);
      await reader.decrementItem('step-b-cycle-1');
      await reader.selectItem('step-a-cycle-1');
      for (var i = 0; i < 3; i++) {
        await reader.decrementItem('step-a-cycle-1');
      }
      expect(reader.isComplete, isFalse);
      expect(reader.remainingFor('step-b-cycle-1'), 1);
      await reader.restartItem('step-a-cycle-1');
      expect(reader.remainingFor('step-a-cycle-1'), 3);
      expect(reader.remainingFor('step-b-cycle-1'), 1);
      await reader.undo();
      expect(reader.isItemCompleted('step-a-cycle-1'), isTrue);
      await reader.undo();
      expect(reader.remainingFor('step-a-cycle-1'), 1);
      expect(reader.isItemCompleted('step-a-cycle-1'), isFalse);
      final stored = await AdhkarProgressRepository.instance.load(category);
      expect(stored.remainingCounts['step-b-cycle-1'], 1);
    },
  );

  Future<void> showReader(WidgetTester tester, {bool route = false}) async {
    await tester.runAsync(() async {
      await MisbahaAssets.load();
      await MushafFonts.load();
    });
    await tester.binding.setSurfaceSize(const Size(430, 932));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    final reader = WirdReaderScreen(
      category: category,
      vibrationEnabled: false,
      soundEnabled: false,
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: route
            ? Builder(
                builder: (context) => TextButton(
                  onPressed: () => Navigator.of(
                    context,
                  ).push(MaterialPageRoute<void>(builder: (_) => reader)),
                  child: const Text('فتح الورد'),
                ),
              )
            : reader,
      ),
    );
    if (route) {
      await tester.tap(find.text('فتح الورد'));
    }
    await tester.pumpAndSettle();
  }

  strand.WirdController motion(WidgetTester tester) =>
      (tester.state(find.byType(strand.WirdScreen)) as dynamic).c
          as strand.WirdController;
  Future<void> options(WidgetTester tester) async {
    await tester.tap(find.byKey(const ValueKey('adhkar-focus-options')));
    await tester.pumpAndSettle();
  }

  testWidgets(
    'saved Focus opens Claude directly with exactly three modes and no duplicate route',
    (tester) async {
      await showReader(tester, route: true);
      expect(WirdReaderMode.values, hasLength(3));
      expect(find.byType(strand.WirdScreen), findsOneWidget);
      expect(find.byKey(const ValueKey('adhkar-focus-beads')), findsNothing);
      await options(tester);
      expect(find.text('سبحة الأذكار'), findsNothing);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.text('فتح الورد'), findsOneWidget);
      expect(find.byType(WirdReaderScreen), findsNothing);
    },
  );

  testWidgets(
    'two repetitions survive List and Reading switches and saved preference',
    (tester) async {
      await showReader(tester);
      motion(tester).tap();
      motion(tester).tap();
      await tester.pumpAndSettle();
      expect(motion(tester).count, 2);
      await options(tester);
      await tester.tap(find.text(WirdReaderMode.list.label));
      await tester.pumpAndSettle();
      expect(find.byType(strand.WirdScreen), findsNothing);
      expect(find.byKey(const ValueKey('list-reader')), findsOneWidget);
      expect(
        (await AdhkarProgressRepository.instance.load(category)).remainingCount,
        1,
      );
      expect(
        AppPreferencesRepository.instance.value.readerMode,
        WirdReaderMode.list,
      );
      await tester.tap(
        find.byTooltip('التبديل إلى ${WirdReaderMode.reading.label}'),
      );
      await tester.pumpAndSettle();
      expect(find.byType(strand.WirdScreen), findsNothing);
      await tester.tap(
        find.byTooltip('التبديل إلى ${WirdReaderMode.focus.label}'),
      );
      await tester.pumpAndSettle();
      expect(motion(tester).count, 2);
    },
  );

  testWidgets('Undo and restart use the existing progress system', (
    tester,
  ) async {
    await showReader(tester);
    motion(tester).tap();
    motion(tester).tap();
    await tester.pumpAndSettle();
    await options(tester);
    await tester.tap(find.text('تراجع خطوة'));
    await tester.pumpAndSettle();
    expect(motion(tester).count, 1);
    await options(tester);
    await tester.tap(find.text('إعادة الورد'));
    await tester.pumpAndSettle();
    expect(motion(tester).count, 0);
    expect(
      (await AdhkarProgressRepository.instance.load(category)).remainingCount,
      3,
    );
  });

  testWidgets(
    'audio and long press details remain accessible without consuming repetitions',
    (tester) async {
      await showReader(tester);
      await tester.longPress(find.byType(strand.WirdScreen));
      await tester.pumpAndSettle();
      expect(find.byType(DhikrDetailsScreen), findsOneWidget);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      await options(tester);
      await tester.tap(find.text('الاستماع'));
      await tester.pumpAndSettle();
      expect(find.text('الاستماع إلى الذكر الحالي'), findsOneWidget);
      expect(
        (await AdhkarProgressRepository.instance.load(category)).remainingCount,
        3,
      );
    },
  );

  testWidgets('compound completion and reopening retain original completion', (
    tester,
  ) async {
    await showReader(tester);
    final c = motion(tester);
    c.reduceMotion = true;
    for (var i = 0; i < 3; i++) {
      c.tap();
    }
    await tester.pumpAndSettle();
    for (var i = 0; i < 2; i++) {
      c.tap();
    }
    await tester.pumpAndSettle();
    expect(
      (await AdhkarProgressRepository.instance.load(category)).isCompleted,
      true,
    );
    expect(find.text('تقبّل الله منك'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await showReader(tester);
    expect(find.text('تقبّل الله منك'), findsOneWidget);
  });
}
