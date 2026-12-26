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

    await _settle(tester);
    expect(find.text('خطة الختمة'), findsOneWidget);
    expect(find.text('ستختم يوم'), findsOneWidget);
    expect(find.text('ابدأ').hitTestable(), findsOneWidget);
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

    await _settle(tester);
    expect(find.text('وصلت إلى صفحة'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('أكمل القراءة').hitTestable(), findsOneWidget);
    expect(find.text('سجّل ما قرأته').hitTestable(), findsOneWidget);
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
    await _settle(tester);
    // The page shows the khatmah's own next uncompleted page (1), not the
    // Last Read page (3).
    expect(find.text('وصلت إلى صفحة'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);

    await tester.tap(find.text('سجّل ما قرأته'));
    await _settle(tester);
    // The reader stopped at page 3: that is only the suggested answer.
    expect(find.text('3 صفحات'), findsOneWidget);
    for (var i = 0; i < 2; i++) {
      await tester.tap(find.byTooltip('صفحة أقل'));
      await _settle(tester);
    }
    await tester.tap(find.text('سجّل القراءة'));
    await _settle(tester);

    // Confirming marks the khatmah's page and advances the khatmah to its
    // next uncompleted page.
    expect(find.text('2'), findsOneWidget);
    expect(persistedPage, 1);
    expect(completed, isTrue);
    _expectNoFrameworkException(tester);
  });
}

/// The page never rests in a fixed number of frames; it is pumped by time.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 40; i++) {
    await tester.pump(const Duration(milliseconds: 40));
  }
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
