import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_khatmah_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_saved_items_screen.dart';

void main() {
  late Directory root;
  late QuranAnnotationStore store;

  setUp(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('maab-quran-phase2-layout-');
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    await root.delete(recursive: true);
  });

  for (final configuration in <({double width, Brightness brightness})>[
    (width: 320, brightness: Brightness.light),
    (width: 360, brightness: Brightness.dark),
  ]) {
    testWidgets('Saved Items is overflow-free at ${configuration.width}px '
        '${configuration.brightness.name} RTL 1.3x', (tester) async {
      await _pumpAtSize(
        tester,
        configuration: configuration,
        child: QuranSavedItemsScreen(
          store: store,
          repository: _UnusedRepository(),
          navigation: _UnusedNavigation(),
          dataLoader: () async =>
              (<AyahKey>[], <QuranPageBookmark>[], <QuranAnnotation>[]),
        ),
      );

      expect(find.text('المحفوظات'), findsOneWidget);
      for (final tab in <String>[
        'الآيات المحفوظة',
        'المرجعيات',
        'علامات الصفحات',
        'الآيات المميزة',
        'ملاحظاتي',
      ]) {
        await tester.ensureVisible(find.text(tab));
        await tester.tap(find.text(tab));
        await tester.pump(const Duration(milliseconds: 500));
        _expectNoFrameworkException(tester);
      }
    });
  }

  testWidgets('Khatmah empty state is usable at 320px RTL 1.3x', (
    tester,
  ) async {
    await _pumpAtSize(
      tester,
      configuration: (width: 320, brightness: Brightness.light),
      child: QuranKhatmahScreen(
        store: store,
        dataLoader: () async => (null, <QuranKhatmah>[], null),
      ),
    );

    expect(find.text('الختمة القرآنية'), findsOneWidget);
    expect(find.text('ختمة جديدة').hitTestable(), findsOneWidget);
    _expectNoFrameworkException(tester);
  });

  testWidgets('active Khatmah exposes exact-page continue action', (
    tester,
  ) async {
    final active = QuranKhatmah(
      id: 'active',
      name: 'ختمتي',
      startedAt: DateTime.utc(2026),
      completedPages: const {1, 2},
      dailyGoalPages: 4,
    );
    await _pumpAtSize(
      tester,
      configuration: (width: 320, brightness: Brightness.dark),
      child: QuranKhatmahScreen(
        store: store,
        dataLoader: () async => (
          active,
          <QuranKhatmah>[],
          QuranReadingPosition(pageNumber: 3, updatedAt: DateTime.utc(2026)),
        ),
      ),
    );

    expect(find.text('الصفحة ٣'), findsOneWidget);
    // The duplicate «متابعة القراءة» text button was removed by the K3
    // hero-card layout; the card tap itself opens the page.
    expect(find.text('الصفحة التالية في ختمتك'), findsOneWidget);
    expect(find.text('تمت قراءة الصفحة').hitTestable(), findsOneWidget);
    _expectNoFrameworkException(tester);
  });

  testWidgets('Khatmah completion refreshes progress without setState errors', (
    tester,
  ) async {
    var completed = false;
    var persistedPage = 0;
    QuranKhatmah active() => QuranKhatmah(
      id: 'active-test',
      name: 'ختمة اختبار',
      startedAt: DateTime.utc(2026),
      completedPages: completed ? const {1} : const {},
    );

    await _pumpAtSize(
      tester,
      configuration: (width: 360, brightness: Brightness.light),
      child: QuranKhatmahScreen(
        store: store,
        dataLoader: () async => (
          active(),
          <QuranKhatmah>[],
          QuranReadingPosition(pageNumber: 3, updatedAt: DateTime.utc(2026)),
        ),
        pageCompletionHandler: (id, page, value) async {
          expect(id, 'active-test');
          persistedPage = page;
          completed = value;
        },
      ),
    );
    for (var attempt = 0; attempt < 40; attempt++) {
      if (find.text('تمت قراءة الصفحة').evaluate().isNotEmpty) break;
      await tester.pump(const Duration(milliseconds: 50));
    }
    // The card shows the khatmah's own next uncompleted page (1), not the
    // Last Read page (3), which appears only in its separate secondary row.
    expect(find.text('الصفحة ١'), findsOneWidget);
    expect(
      find.text('آخر موضع قراءة: صفحة ٣'),
      findsOneWidget,
    );
    expect(find.text('تمت قراءة الصفحة'), findsOneWidget);

    await tester.tap(find.text('تمت قراءة الصفحة'));
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.pump(const Duration(milliseconds: 50));
      if (find.text('الصفحة ٢').evaluate().isNotEmpty) break;
    }

    // Confirming marks the khatmah's page and advances the khatmah to its
    // next uncompleted page.
    expect(find.text('الصفحة ٢'), findsOneWidget);
    expect(persistedPage, 1);
    expect(completed, isTrue);
    expect(
      find.text('آخر موضع قراءة: صفحة ٣'),
      findsOneWidget,
    );
    _expectNoFrameworkException(tester);
  });
}

Future<void> _pumpAtSize(
  WidgetTester tester, {
  required ({double width, Brightness brightness}) configuration,
  required Widget child,
}) async {
  tester.view.physicalSize = Size(configuration.width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: configuration.brightness,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: const TextScaler.linear(1.3)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: child,
    ),
  );
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 500));
  _expectNoFrameworkException(tester);
}

void _expectNoFrameworkException(WidgetTester tester) {
  final exception = tester.takeException();
  expect(exception, isNull, reason: exception?.toString());
}

final class _UnusedRepository implements QuranRepository {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _UnusedNavigation implements QuranNavigation {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
