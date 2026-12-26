import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/daily_wird/presentation/widgets/daily_wird_view.dart';

void main() {
  setUpAll(() async {
    // The real faces: the test font is twice as wide and would overflow.
    for (final (family, file) in const [
      ('ThmanyahSans', 'sans/thmanyahsans-Medium.otf'),
      ('ThmanyahSerifDisplay', 'serif_display/thmanyahserifdisplay-Bold.otf'),
    ]) {
      final loader = FontLoader(family)
        ..addFont(rootBundle.load('assets/fonts/thmanyah/$file'));
      await loader.load();
    }
  });

  DailyWirdDeed deed(
    String id, {
    bool done = false,
    bool opens = true,
    bool begun = false,
  }) => DailyWirdDeed(
    id: id,
    title: 'عمل $id',
    detail: 'تفاصيل $id',
    done: done,
    opens: opens,
    begun: begun,
    planet: 'custom',
  );

  /// The stars keep moving in the dark: the page is pumped by time.
  Future<void> settle(WidgetTester tester) async {
    for (var i = 0; i < 90; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  late List<String> log;
  setUp(() => log = []);

  Future<void> show(
    WidgetTester tester,
    List<DailyWirdDeed> deeds, {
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
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: DailyWirdView(
          ready: true,
          deeds: deeds,
          onOpen: (id) => log.add('open $id'),
          onToggle: (id) => log.add('mark $id'),
          onAdd: () => log.add('add'),
        ),
      ),
    );
    await settle(tester);
  }

  testWidgets('the first deed left stands alone, the others are rows', (
    tester,
  ) async {
    await show(tester, [
      deed('a', done: true),
      deed('b', begun: true),
      deed('c', opens: false),
    ]);
    expect(find.bySemanticsLabel('أتممت 1 من 3'), findsOneWidget);
    for (final id in ['a', 'b', 'c']) {
      expect(find.text('عمل $id'), findsOneWidget);
    }
    await tester.tap(find.text('أكمل'));
    await tester.tap(find.text('سجّله منجزًا'));
    // A deed outside the app has nothing to open: a touch marks it.
    await tester.tap(find.text('عمل c'));
    await tester.tap(find.bySemanticsLabel('إلغاء الإنجاز'));
    expect(log, ['open b', 'mark b', 'mark c', 'mark a']);
  });

  testWidgets('the next deed takes the place of the finished one', (
    tester,
  ) async {
    await show(tester, [deed('a'), deed('b', opens: false)]);
    expect(find.text('ابدأ'), findsOneWidget);
    await show(tester, [deed('a', done: true), deed('b', opens: false)]);
    expect(find.text('ابدأ'), findsNothing);
    await tester.tap(find.text('تم الإنجاز'));
    expect(log, ['mark b']);
    await show(tester, [deed('a', done: true), deed('b', done: true)]);
    expect(find.text('أتممت ورد اليوم'), findsOneWidget);
    expect(find.text('عمل b'), findsOneWidget);
  });

  testWidgets('an empty day offers the first deed', (tester) async {
    await show(tester, const []);
    await tester.tap(find.text('أضف وردك الأول'));
    await tester.tap(find.bySemanticsLabel('إضافة عمل يومي'));
    expect(log, ['add', 'add']);
  });

  for (final dark in [false, true]) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.6),
      (Size(390, 844), 2.0),
      (Size(820, 1180), 1.0),
      (Size(844, 390), 1.0),
    ]) {
      testWidgets(
        'fits ${size.width.toInt()}x${size.height.toInt()} text $text '
        '${dark ? 'dark' : 'light'}',
        (tester) async {
          await show(
            tester,
            [
              deed('الصلاة على النبي صلى الله عليه وسلم بعد الفجر'),
              for (var i = 0; i < 9; i++) deed('$i', done: i.isEven),
            ],
            size: size,
            text: text,
            dark: dark,
          );
          await tester.drag(
            find.byType(Scrollable).first,
            const Offset(0, -500),
          );
          await settle(tester);
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox());
        },
      );
    }
  }
}
