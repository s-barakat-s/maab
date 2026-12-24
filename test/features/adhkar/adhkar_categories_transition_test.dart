import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/adhkar/data/repositories/adhkar_local_repository.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar/presentation/widgets/adhkar_category_grid.dart';
import 'package:tasbeh/features/adhkar/presentation/screens/wird_reader_screen.dart';

void main() {
  testWidgets('category container opens reader and reverses to its tile', (
    tester,
  ) async {
    SharedPreferences.setMockInitialValues({});
    final category = AdhkarCategory(
      id: 'morning',
      kind: AdhkarCategoryKind.morning,
      title: 'أذكار الصباح',
      subtitle: 'بداية مطمئنة ليومك',
      items: const [
        DhikrItem(
          id: 'morning-test',
          order: 1,
          category: 'morning',
          text: 'ذكر تجريبي',
          repeatCount: 1,
          entryType: DhikrEntryType.single,
        ),
      ],
    );
    // The tile intentionally re-resolves the latest category definition before
    // navigating. Warm that asynchronous asset-backed cache explicitly so the
    // navigation assertion depends only on frames, not host I/O scheduling.
    final resolvedCategory = await tester.runAsync(
      () => AdhkarLocalRepository.loadResolvedCategory(category.id),
    );
    expect(resolvedCategory, isNotNull);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: Scaffold(
            body: AdhkarCategoryGrid(
              categories: [category],
              vibrationEnabled: false,
              soundEnabled: false,
              onCustomize: (_) async {},
              onCreateCustom: () {},
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 1));
    expect(find.text('أذكار الصباح'), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('adhkar-category-morning')));
    await _pumpUntilFound(tester, find.byType(WirdReaderScreen));
    expect(tester.takeException(), isNull);

    expect(find.byType(WirdReaderScreen), findsOneWidget);
    await tester.pump(const Duration(seconds: 1));
    await tester.binding.handlePopRoute();
    await _pumpUntilAbsent(tester, find.byType(WirdReaderScreen));
    expect(tester.takeException(), isNull);
    // After the pop completes only the grid tile remains; the reader also
    // shows the category title, so assert on the tile's own widget.
    expect(find.byType(WirdReaderScreen), findsNothing);
    expect(
      find.byKey(const ValueKey('adhkar-category-morning')),
      findsOneWidget,
    );
    expect(find.text('أذكار الصباح'), findsWidgets);
  });
}

Future<void> _pumpUntilFound(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  const interval = Duration(milliseconds: 50);
  var elapsed = Duration.zero;
  while (finder.evaluate().isEmpty && elapsed < timeout) {
    await tester.runAsync(() => Future<void>.delayed(interval));
    await tester.pump(interval);
    elapsed += interval;
  }
  expect(finder, findsOneWidget);
}

Future<void> _pumpUntilAbsent(
  WidgetTester tester,
  Finder finder, {
  Duration timeout = const Duration(seconds: 5),
}) async {
  const interval = Duration(milliseconds: 50);
  var elapsed = Duration.zero;
  while (finder.evaluate().isNotEmpty && elapsed < timeout) {
    await tester.runAsync(() => Future<void>.delayed(interval));
    await tester.pump(interval);
    elapsed += interval;
  }
  expect(finder, findsNothing);
}
