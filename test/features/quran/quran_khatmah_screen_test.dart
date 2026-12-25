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

  late List<int> opened;

  /// The page never rests in a fixed number of frames; it is pumped by time.
  Future<void> settle(WidgetTester tester, [int ms = 1800]) async {
    for (var i = 0; i < ms ~/ 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  setUp(() => opened = []);

  QuranKhatmah khatmah(int upTo, {int? goal = 12, Set<int> more = const {}}) =>
      QuranKhatmah(
        id: 'active-test',
        name: 'ختمة اختبار',
        startedAt: DateTime.now().subtract(const Duration(days: 9)),
        dailyGoalPages: goal,
        completedPages: {for (var i = 1; i <= upTo; i++) i, ...more},
      );

  /// A khatmah kept in memory, marked page by page like the real store.
  QuranKhatmahScreen screen(
    _Shelf shelf, {
    bool embedded = false,
    Future<void> Function(String id)? deleter,
  }) => QuranKhatmahScreen(
    store: store,
    embedded: embedded,
    dataLoader: () async => (shelf.active, shelf.history, shelf.position),
    pageCompletionHandler: (id, page, read) async => shelf.mark(page, read),
    khatmahDeleter: deleter,
    onOpenPage: (page) async => opened.add(page),
  );

  Future<void> pumpScreen(
    WidgetTester tester,
    Widget child, {
    Size size = const Size(390, 844),
    double text = 1,
    bool dark = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Material(child: child),
      ),
    );
    await settle(tester, 2400);
  }

  testWidgets('the page follows the khatmah, never the last read position', (
    tester,
  ) async {
    final shelf = _Shelf(khatmah(296))
      ..position = QuranReadingPosition(
        pageNumber: 9,
        updatedAt: DateTime.utc(2026),
      );
    await pumpScreen(tester, screen(shelf));
    expect(find.text('وصلت إلى صفحة'), findsOneWidget);
    expect(find.text('297'), findsOneWidget);
    expect(find.text('سورة الكهف'), findsOneWidget);
    expect(find.text('الجزء 15 من 30'), findsOneWidget);

    await tester.tap(find.text('أكمل القراءة'));
    await settle(tester);
    expect(opened, [297]);

    // The last read position is offered apart, and says it does not count.
    await tester.tap(find.byTooltip('ختماتي'));
    await settle(tester, 600);
    expect(find.text('آخر موضع قراءة: صفحة 9'), findsOneWidget);
    expect(find.textContaining('لا يُحتسب ضمن الختمة'), findsOneWidget);
    await tester.tap(find.text('آخر موضع قراءة: صفحة 9'));
    await settle(tester);
    expect(opened, [297, 9]);
  });

  testWidgets('logging marks every page once, and can be taken back', (
    tester,
  ) async {
    final shelf = _Shelf(khatmah(296, more: {300}));
    await pumpScreen(tester, screen(shelf));
    await tester.tap(find.text('سجّل ما قرأته'));
    await settle(tester);
    expect(find.text('308'), findsOneWidget);
    expect(find.text('12 صفحة'), findsOneWidget);
    expect(find.text('سورة مريم'), findsOneWidget);
    await tester.tap(find.byTooltip('صفحة أكثر'));
    await settle(tester, 400);
    expect(find.text('309'), findsOneWidget);

    await tester.tap(find.text('سجّل القراءة'));
    await settle(tester);
    expect(find.text('310'), findsOneWidget);
    expect(shelf.active!.completedPages.length, 309);
    // Page 300 was read before and is not written again.
    expect(shelf.marked.length, 12);

    // One page too many: the same page takes it back.
    await tester.tap(find.text('سجّل ما قرأته'));
    await settle(tester);
    for (var i = 0; i < 13; i++) {
      await tester.tap(find.byTooltip('صفحة أقل'));
      await settle(tester, 200);
    }
    expect(find.text('أقل بـصفحة واحدة'), findsOneWidget);
    await tester.tap(find.text('عدّل القراءة'));
    await settle(tester);
    expect(shelf.active!.completedPages.length, 308);
    expect(find.text('309'), findsOneWidget);
  });

  testWidgets('the bead follows the finger along the horizon', (tester) async {
    await pumpScreen(tester, screen(_Shelf(khatmah(296))));
    await tester.tap(find.text('سجّل ما قرأته'));
    await settle(tester);
    final finger = await tester.startGesture(const Offset(194, 452));
    for (var i = 0; i < 20; i++) {
      await finger.moveBy(const Offset(-5, 0));
      await tester.pump(const Duration(milliseconds: 16));
    }
    await finger.up();
    await settle(tester, 600);
    final slider = tester.getSemantics(
      find.bySemanticsLabel('قرأت حتى صفحة').last,
    );
    expect(int.parse(slider.value), inInclusiveRange(440, 500));
    // Leaving without saving changes nothing.
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('297'), findsOneWidget);
  });

  testWidgets('the strip opens into the thirty juz and back', (tester) async {
    await pumpScreen(tester, screen(_Shelf(khatmah(296))));
    await tester.dragFrom(const Offset(195, 700), const Offset(0, -300));
    await settle(tester);
    expect(find.text('باقي 5 صفحات ويكتمل الجزء'), findsOneWidget);
    expect(find.text('أكمل من سورة الكهف').hitTestable(), findsOneWidget);
    // The first square is the first juz: read already, it opens at its start.
    await tester.tapAt(const Offset(330, 270));
    await settle(tester);
    expect(opened, [1]);
    await tester.binding.handlePopRoute();
    await settle(tester);
    expect(find.text('297'), findsOneWidget);
    expect(find.byType(QuranKhatmahScreen), findsOneWidget);
  });

  testWidgets('the last page ends the khatmah and offers a new one', (
    tester,
  ) async {
    final shelf = _Shelf(khatmah(600));
    await pumpScreen(tester, screen(shelf));
    await tester.tap(find.text('سجّل ما قرأته'));
    await settle(tester);
    expect(find.text('604'), findsOneWidget);
    await tester.tap(find.text('سجّل القراءة'));
    await settle(tester, 3000);
    expect(find.text('تقبّل الله منك'), findsOneWidget);
    expect(find.text('ختمت القرآن في 10 أيام'), findsOneWidget);
    expect(shelf.history, hasLength(1));
    await tester.tap(find.text('ابدأ ختمة جديدة'));
    await settle(tester);
    expect(find.text('خطة الختمة'), findsOneWidget);
  });

  testWidgets('giving the khatmah up asks first and returns to the plan', (
    tester,
  ) async {
    final shelf = _Shelf(khatmah(3));
    var deleted = '';
    await pumpScreen(
      tester,
      screen(
        shelf,
        deleter: (id) async {
          deleted = id;
          shelf.active = null;
        },
      ),
    );
    Future<void> ask() async {
      await tester.tap(find.byTooltip('ختماتي'));
      await settle(tester, 600);
      await tester.tap(find.text('إنهاء وحذف الختمة'));
      await settle(tester, 600);
      expect(find.textContaining('ستُحذف هذه الختمة'), findsOneWidget);
    }

    await ask();
    await tester.tap(find.text('إلغاء'));
    await settle(tester);
    expect(deleted, isEmpty);
    expect(find.text('4'), findsOneWidget);

    await ask();
    await tester.tap(find.text('حذف'));
    await settle(tester);
    expect(deleted, 'active-test');
    expect(find.text('خطة الختمة'), findsOneWidget);
  });

  testWidgets('the tab shows the card, the finished ones, and opens the page', (
    tester,
  ) async {
    final shelf = _Shelf(khatmah(296))
      ..history = [
        QuranKhatmah(
          id: 'done',
          name: 'ختمة رمضان',
          startedAt: DateTime(2026, 2, 18, 12),
          completedAt: DateTime(2026, 3, 19, 12),
          completedPages: const {},
        ),
      ];
    await pumpScreen(tester, screen(shelf, embedded: true));
    expect(find.text('297'), findsOneWidget);
    expect(find.text('ختمة رمضان'), findsOneWidget);
    expect(find.text('19 مارس 2026، في 30 يومًا'), findsOneWidget);
    await tester.tap(find.text('أكمل القراءة'));
    await settle(tester);
    expect(opened, [297]);
    await tester.tap(find.text('297'));
    await settle(tester, 2600);
    expect(find.text('سجّل ما قرأته').hitTestable(), findsOneWidget);
  });

  for (final dark in [false, true]) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.6),
      (Size(430, 932), 2.0),
      (Size(820, 1180), 1.0),
      (Size(844, 390), 1.0),
    ]) {
      testWidgets(
        'fits ${size.width.toInt()}x${size.height.toInt()} text $text '
        '${dark ? 'dark' : 'light'}',
        (tester) async {
          for (final shelf in [_Shelf(null), _Shelf(khatmah(296))]) {
            for (final embedded in [true, false]) {
              await tester.pumpWidget(const SizedBox());
              await pumpScreen(
                tester,
                screen(shelf, embedded: embedded),
                size: size,
                text: text,
                dark: dark,
              );
              expect(tester.takeException(), isNull);
            }
          }
          await tester.tap(find.text('سجّل ما قرأته'));
          await settle(tester);
          await tester.binding.handlePopRoute();
          await settle(tester);
          await tester.tap(find.byTooltip('ختماتي'));
          await settle(tester, 600);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}

class _Shelf {
  _Shelf(this.active);

  QuranKhatmah? active;
  List<QuranKhatmah> history = [];
  QuranReadingPosition? position;
  final marked = <int>[];

  void mark(int page, bool read) {
    marked.add(page);
    final pages = {...active!.completedPages};
    read ? pages.add(page) : pages.remove(page);
    final next = QuranKhatmah(
      id: active!.id,
      name: active!.name,
      startedAt: active!.startedAt,
      dailyGoalPages: active!.dailyGoalPages,
      completedPages: pages,
      completedAt: pages.length == 604 ? DateTime.now() : null,
    );
    if (pages.length == 604) {
      history = [next, ...history];
      active = null;
    } else {
      active = next;
    }
  }
}
