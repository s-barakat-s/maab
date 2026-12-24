import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar_progress.dart';
import 'package:tasbeh/features/adhkar/domain/entities/custom_adhkar_collection.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/adhkar_categories_screen.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/wird_reader_screen.dart';
import 'package:tasbeh/features/adhkar/data/repositories/custom_adhkar_collections_repository.dart';
import 'package:tasbeh/features/adhkar_horizon/adhkar_horizon.dart';
import 'package:tasbeh/features/adhkar_horizon/data/adhkar_horizon_adapter.dart';
import 'package:tasbeh/features/adhkar_horizon/data/dua_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'legacy custom survives rename and reorder with IDs and dates intact',
    () {
      final original = CustomAdhkarCollection.fromJson({
        'id': 'legacy',
        'name': 'ورد سابق',
        'createdAt': '2025-01-01T00:00:00.000',
        'updatedAt': '2025-01-02T00:00:00.000',
        'items': [
          {'id': 'one', 'text': 'نص أول', 'repeatCount': 3, 'order': 0},
          {'id': 'two', 'text': 'نص ثان', 'repeatCount': 5, 'order': 1},
        ],
      });
      final view = horizonCustom(
        original,
        const WirdProgress(read: 1, total: 2),
      );
      final edited = collectionFromHorizon(
        CustomWird(
          id: view.id,
          name: 'اسم جديد',
          adhkar: view.adhkar.reversed.toList(),
        ),
        previous: original,
      );
      expect(edited.id, 'legacy');
      expect(edited.items.map((item) => item.id), ['two', 'one']);
      expect(edited.createdAt, original.createdAt);
      expect(sameCustomContent(original, edited), isTrue);
      final changed = collectionFromHorizon(
        CustomWird(
          id: view.id,
          name: view.name,
          adhkar: [view.adhkar.first.copyWith(count: 8), view.adhkar.last],
        ),
        previous: original,
      );
      expect(changed.items.first.id, 'one');
      expect(sameCustomContent(original, changed), isFalse);
    },
  );

  test(
    'duplicate library picks keep separate stable IDs and Quran metadata',
    () {
      const picked = CustomDhikr(text: 'نص تجريبي', count: 3, sourceId: 'ayah');
      final collection = collectionFromHorizon(
        const CustomWird(name: 'ورد', adhkar: [picked, picked]),
      );
      expect(collection.items.map((item) => item.id).toSet().length, 2);
      expect(collection.items.map((item) => item.sourceId), ['ayah', 'ayah']);
      final roundTrip = CustomAdhkarCollection.fromJson(
        jsonDecode(jsonEncode(collection.toJson())) as Map<String, dynamic>,
      );
      final category = roundTrip.toAdhkarCategory(
        source: {
          'ayah': const DhikrItem(
            id: 'ayah',
            order: 1,
            category: 'morning',
            text: 'نص تجريبي',
            repeatCount: 1,
            entryType: DhikrEntryType.single,
            isQuran: true,
            surah: 'الفاتحة',
            ayahFrom: 1,
            ayahTo: 7,
            source: 'مرجع تجريبي',
          ),
        },
      );
      expect(category.items.first.isQuran, isTrue);
      expect(category.items.first.ayahTo, 7);
      expect(category.items.first.source, 'مرجع تجريبي');
      final saved = collectionFromHorizon(
        horizonCustom(roundTrip, const WirdProgress()),
        previous: roundTrip,
      );
      expect(
        saved.items.map((item) => item.id),
        collection.items.map((item) => item.id),
      );
      expect(saved.items.map((item) => item.sourceId), ['ayah', 'ayah']);
    },
  );

  test(
    'partial first dhikr offers resume without counting a completed dhikr',
    () {
      final progress = horizonProgress(
        const AdhkarProgressSummary(
          categoryId: 'morning',
          completedSteps: 0,
          totalSteps: 10,
          isCompleted: false,
          hasProgress: true,
        ),
      );
      expect(progress.started, isTrue);
      expect(progress.read, 0);
      expect(categoryIdFor(BasicWird.afterPrayer), 'after_prayer');
    },
  );

  test(
    'Hisn asset is intentionally empty and favourites persist independently',
    () async {
      SharedPreferences.setMockInitialValues({});
      final catalog = await const AssetDuaRepository().load();
      expect(catalog.duas, isEmpty);
      expect(catalog.sections, isEmpty);
      await const DuaFavouritesRepository().save(['dua-a', 'dua-b', 'dua-a']);
      expect(await const DuaFavouritesRepository().load(), ['dua-a', 'dua-b']);
    },
  );

  for (final dark in [false, true]) {
    testWidgets(
      'horizon opens pending Hisn and handles back (${dark ? 'dark' : 'light'})',
      (tester) async {
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);
        final nav = <bool>[];
        await tester.pumpWidget(
          MaterialApp(
            home: MediaQuery(
              data: const MediaQueryData(
                size: Size(390, 844),
                disableAnimations: true,
              ),
              child: Scaffold(
                resizeToAvoidBottomInset: false,
                body: AdhkarHorizonPage(
                  dark: dark,
                  initial: BasicWird.morning,
                  progress: const {
                    BasicWird.morning: WirdProgress(total: 27, read: 9),
                  },
                  onStart: (_) async {},
                  onStartCustom: (_) async {},
                  onSaveCustom: (_) {},
                  onFavourite: (_, _) {},
                  sections: const [],
                  duas: const [],
                  onNavBar: nav.add,
                ),
              ),
            ),
          ),
        );
        await tester.pump();
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 100)),
        );
        await tester.pump();
        expect(find.text('الأذكار'), findsOneWidget);
        final card = find.text('حصن المسلم');
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -650),
        );
        await tester.pump(const Duration(seconds: 2));
        await tester.ensureVisible(card);
        await tester.tap(card);
        await tester.pump(const Duration(seconds: 2));
        expect(find.text('المحتوى قيد الإعداد'), findsOneWidget);
        expect(nav, contains(false));
        await tester.binding.handlePopRoute();
        await tester.pump(const Duration(seconds: 2));
        expect(nav.last, isTrue);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

  testWidgets(
    'tab loads legacy storage, saves edits and queues favourite writes',
    (tester) async {
      final now = DateTime(2025);
      final legacy = CustomAdhkarCollection(
        id: 'stored',
        name: 'ورد محفوظ',
        createdAt: now,
        updatedAt: now,
        items: const [
          CustomDhikrItem(
            id: 'stored-item',
            text: 'نص اختبار',
            repeatCount: 3,
            order: 0,
          ),
        ],
      );
      SharedPreferences.setMockInitialValues({
        'adhkar.customCollections.v1': [jsonEncode(legacy.toJson())],
      });
      await tester.pumpWidget(
        MaterialApp(
          home: MediaQuery(
            data: const MediaQueryData(
              size: Size(390, 844),
              disableAnimations: true,
            ),
            child: const Scaffold(
              body: AdhkarCategoriesScreen(
                vibrationEnabled: false,
                soundEnabled: false,
                duaRepository: _TestDuaRepository(),
              ),
            ),
          ),
        ),
      );
      for (
        var i = 0;
        i < 80 && find.byType(AdhkarHorizonPage).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      expect(find.byType(AdhkarHorizonPage), findsOneWidget);
      final page = tester.widget<AdhkarHorizonPage>(
        find.byType(AdhkarHorizonPage),
      );
      expect(page.customs.single.id, legacy.id);
      expect(page.progress[BasicWird.afterPrayer]!.total, greaterThan(0));
      await tester.runAsync(() async {
        page.onSaveCustom(
          CustomWird(
            id: legacy.id,
            name: 'اسم معدل',
            adhkar: page.customs.single.adhkar,
          ),
        );
        page.onFavourite(page.duas[0], true);
        page.onFavourite(page.duas[1], true);
        await Future<void>.delayed(const Duration(milliseconds: 150));
      });
      await tester.pump();
      final saved = await CustomAdhkarCollectionsRepository.instance.load();
      expect(saved.single.name, 'اسم معدل');
      expect(saved.single.createdAt, now);
      expect(saved.single.items.single.id, 'stored-item');
      expect(await const DuaFavouritesRepository().load(), [
        'test-a',
        'test-b',
      ]);
      await tester.tap(find.text('ابدأ الورد').first);
      for (
        var i = 0;
        i < 80 && find.byType(WirdReaderScreen).evaluate().isEmpty;
        i++
      ) {
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 25)),
        );
        await tester.pump();
      }
      expect(find.byType(WirdReaderScreen), findsOneWidget);
      await tester.pump(const Duration(seconds: 1));
      await tester.binding.handlePopRoute();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump(const Duration(milliseconds: 500));
      expect(find.byType(WirdReaderScreen), findsNothing);
      expect(find.byType(AdhkarHorizonPage), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );
}

class _TestDuaRepository implements DuaRepository {
  const _TestDuaRepository();

  @override
  Future<DuaCatalog> load() async => const DuaCatalog(
    duas: [
      Dua(
        id: 'test-a',
        section: 'اختبار',
        title: 'عنوان أول',
        text: 'نص اختبار أول',
      ),
      Dua(
        id: 'test-b',
        section: 'اختبار',
        title: 'عنوان ثان',
        text: 'نص اختبار ثان',
      ),
    ],
  );
}
