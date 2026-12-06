import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/presentation/quran_khatmah_screen.dart';

void main() {
  late Directory root;
  late QuranAnnotationStore store;

  setUp(() async {
    sqfliteFfiInit();
    root = await Directory.systemTemp.createTemp('maab-quran-khatmah-screen-');
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  Future<void> pumpScreen(WidgetTester tester, QuranKhatmahScreen screen) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.light(), home: screen));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 200));
  }

  QuranKhatmah activeKhatmah({Set<int> completedPages = const {}}) =>
      QuranKhatmah(
        id: 'active-test',
        name: 'ختمة اختبار',
        startedAt: DateTime.utc(2026),
        completedPages: completedPages,
      );

  testWidgets(
    'the khatmah card page stays the khatmah page while Last Read differs',
    (tester) async {
      await pumpScreen(
        tester,
        QuranKhatmahScreen(
          store: store,
          dataLoader: () async => (
            activeKhatmah(completedPages: const {1, 2}),
            <QuranKhatmah>[],
            QuranReadingPosition(pageNumber: 9, updatedAt: DateTime.utc(2026)),
          ),
        ),
      );

      // The primary card and confirm action always target the khatmah's own
      // next uncompleted page — never the reader's Last Read page.
      expect(find.text('الصفحة ٣'), findsOneWidget);
      expect(find.text('تمت قراءة الصفحة').hitTestable(), findsOneWidget);
      // A differing Last Read page is offered only as a separate row.
      expect(find.text('آخر موضع قراءة: صفحة ٩'), findsOneWidget);
      expect(find.text('لا يُحتسب ضمن الختمة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'no separate Last Read row appears when both pages coincide',
    (tester) async {
      await pumpScreen(
        tester,
        QuranKhatmahScreen(
          store: store,
          dataLoader: () async => (
            activeKhatmah(completedPages: const {1, 2}),
            <QuranKhatmah>[],
            QuranReadingPosition(pageNumber: 3, updatedAt: DateTime.utc(2026)),
          ),
        ),
      );

      expect(find.text('الصفحة ٣'), findsOneWidget);
      expect(find.textContaining('آخر موضع قراءة'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'abandoning the active khatmah asks for confirmation and returns to empty',
    (tester) async {
      var deleted = false;
      await pumpScreen(
        tester,
        QuranKhatmahScreen(
          store: store,
          dataLoader: () async => (
            deleted ? null : activeKhatmah(),
            <QuranKhatmah>[],
            null,
          ),
          khatmahDeleter: (id) async {
            expect(id, 'active-test');
            deleted = true;
          },
        ),
      );

      expect(find.text('إنهاء وحذف الختمة').hitTestable(), findsOneWidget);

      // Cancelling the confirmation keeps the khatmah active.
      await tester.tap(find.text('إنهاء وحذف الختمة'));
      await tester.pump();
      expect(find.textContaining('سيُحذف هذا الختم'), findsOneWidget);
      await tester.tap(find.text('إلغاء'));
      for (var attempt = 0; attempt < 20; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('الصفحة ١').evaluate().isNotEmpty) break;
      }
      expect(deleted, isFalse);
      expect(find.text('الصفحة ١'), findsOneWidget);

      // Confirming deletes the active khatmah; the screen returns to its
      // empty state where a new khatmah can be started.
      await tester.tap(find.text('إنهاء وحذف الختمة'));
      await tester.pump();
      await tester.tap(find.text('حذف'));
      for (var attempt = 0; attempt < 20; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.text('ختمة جديدة').evaluate().isNotEmpty) break;
      }
      expect(deleted, isTrue);
      expect(find.text('ختمة جديدة'), findsOneWidget);
      expect(find.text('الصفحة ١'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );
}
