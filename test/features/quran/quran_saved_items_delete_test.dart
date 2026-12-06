import 'dart:async';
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
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_saved_items_screen.dart';

void main() {
  late Directory root;
  late QuranAnnotationStore store;

  setUp(() async {
    sqfliteFfiInit();
    SharedPreferences.setMockInitialValues({});
    root = await Directory.systemTemp.createTemp('maab-reference-delete-');
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    await store.close();
    if (await root.exists()) await root.delete(recursive: true);
  });

  testWidgets('confirmed delete persists and preserves unrelated Quran data', (
    tester,
  ) async {
    final (deleted, retained, khatmah) = await _runIo(tester, () async {
      final deleted = await _createReference(store, 'يُحذف');
      final retained = await _createReference(store, 'يبقى');
      await store.saveAyah(const AyahKey(2, 255), title: 'محفوظة');
      await store.savePage(42, title: 'صفحة محفوظة');
      final now = DateTime.utc(2026);
      await store.save([
        QuranAnnotation(
          id: 'annotation-preserved',
          editionId: qpcV4ResearchAnnotationEditionId,
          granularity: QuranAnnotationGranularity.ayah,
          startIdentity: const AyahKey(2, 255).serialize(),
          endIdentity: const AyahKey(2, 255).serialize(),
          colorId: QuranHighlightColorId.green,
          createdAt: now,
          lastModifiedAt: now,
        ),
      ]);
      final khatmah = await store.createKhatmah(name: 'ختمتي');
      return (deleted, retained, khatmah);
    });

    final deletion = Completer<bool>();
    final visibleReferences = <QuranRibbonReference>[deleted, retained];
    String? requestedId;
    int? requestedRevision;
    await _pumpScreen(
      tester,
      store: store,
      referenceLoader: () async => List.of(visibleReferences),
      referenceDeleter: (id, revision) {
        requestedId = id;
        requestedRevision = revision;
        return deletion.future;
      },
    );
    await _openReferencesTab(tester);
    await _requestDelete(tester, deleted.id);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pump();
    expect(requestedId, deleted.id);
    final deletedFromStore = await _runIo(
      tester,
      () => store.deleteRibbonReference(
        requestedId!,
        expectedRevision: requestedRevision!,
      ),
    );
    visibleReferences.removeWhere((reference) => reference.id == requestedId);
    deletion.complete(deletedFromStore);
    await _pumpUntilFound(tester, find.text('تم حذف المرجع.'));

    await _runIo(tester, () async {
      expect(await store.loadRibbonReference(deleted.id), isNull);
      expect(await store.loadRibbonReference(retained.id), isNotNull);
      expect(await store.loadAyahBookmarks(), hasLength(1));
      expect(await store.loadPageBookmarks(), hasLength(1));
      expect(await store.load(), hasLength(1));
      expect((await store.loadActiveKhatmah())?.id, khatmah.id);
    });
    expect(find.text('تم حذف المرجع.'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.pumpWidget(const SizedBox.shrink());
    await _pumpScreen(tester, store: store);
    await _openReferencesTab(tester);
    expect(find.text('يُحذف'), findsNothing);
    expect(find.text('يبقى'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await _runIo(tester, () async {
      await store.close();
      store = QuranAnnotationStore(
        rootProvider: () async => root,
        databaseFactory: databaseFactoryFfi,
      );
      expect(await store.loadRibbonReference(deleted.id), isNull);
      expect(await store.loadRibbonReference(retained.id), isNotNull);
      expect(await store.load(), hasLength(1));
    });
  });

  testWidgets('cancel leaves the reference intact', (tester) async {
    final reference = await _runIo(
      tester,
      () => _createReference(store, 'لا يُحذف'),
    );
    await _pumpScreen(tester, store: store);
    await _openReferencesTab(tester);
    await _requestDelete(tester, reference.id);

    await tester.tap(find.widgetWithText(TextButton, 'إلغاء'));
    await tester.pumpAndSettle();

    await _runIo(tester, () async {
      expect(await store.loadRibbonReference(reference.id), isNotNull);
    });
    expect(find.text('لا يُحذف'), findsOneWidget);
    expect(find.text('تم حذف المرجع.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('stale delete result is not reported as success', (tester) async {
    final reference = await _runIo(
      tester,
      () => _createReference(store, 'مرجع متغير'),
    );
    final deletion = Completer<bool>();
    var calls = 0;
    await _pumpScreen(
      tester,
      store: store,
      referenceDeleter: (id, revision) {
        calls += 1;
        return deletion.future;
      },
    );
    await _openReferencesTab(tester);
    await _requestDelete(tester, reference.id);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pump();

    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.byTooltip('إدارة المرجع'), findsNothing);
    deletion.complete(false);
    await tester.pumpAndSettle();

    await _runIo(tester, () async {
      expect(await store.loadRibbonReference(reference.id), isNotNull);
    });
    expect(
      find.text('تعذر حذف المرجع لأنه تغيّر أو حُذف بالفعل.'),
      findsOneWidget,
    );
    expect(find.text('تم حذف المرجع.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('storage failure is handled and does not remove the row', (
    tester,
  ) async {
    final reference = await _runIo(
      tester,
      () => _createReference(store, 'مرجع آمن'),
    );
    await _pumpScreen(
      tester,
      store: store,
      referenceDeleter: (_, _) => Future<bool>.error(StateError('disk failed')),
    );
    await _openReferencesTab(tester);
    await _requestDelete(tester, reference.id);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pumpAndSettle();

    await _runIo(tester, () async {
      expect(await store.loadRibbonReference(reference.id), isNotNull);
    });
    expect(find.text('تعذر حذف المرجع. حاول مرة أخرى.'), findsOneWidget);
    expect(find.text('تم حذف المرجع.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('delete completion after unmount does not call setState', (
    tester,
  ) async {
    final reference = await _runIo(
      tester,
      () => _createReference(store, 'مرجع مغلق'),
    );
    final deletion = Completer<bool>();
    await _pumpScreen(
      tester,
      store: store,
      referenceDeleter: (_, _) => deletion.future,
    );
    await _openReferencesTab(tester);
    await _requestDelete(tester, reference.id);
    await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());

    deletion.complete(true);
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  testWidgets('an older reload cannot restore stale reference UI', (
    tester,
  ) async {
    final reference = await _runIo(
      tester,
      () => _createReference(store, 'مرجع قديم'),
    );
    final firstOpen = Completer<void>();
    final secondOpen = Completer<void>();
    final oldLoad = Completer<List<QuranRibbonReference>>();
    final newLoad = Completer<List<QuranRibbonReference>>();
    var openCount = 0;
    var loadCount = 0;

    await _pumpScreen(
      tester,
      store: store,
      referenceLoader: () {
        loadCount += 1;
        if (loadCount == 1) return Future.value([reference]);
        if (loadCount == 2) return oldLoad.future;
        return newLoad.future;
      },
      onOpenRequest: (_) {
        openCount += 1;
        return openCount == 1 ? firstOpen.future : secondOpen.future;
      },
    );
    await _openReferencesTab(tester);
    final tile = find.byKey(ValueKey('quran-ribbon-reference-${reference.id}'));
    await tester.tap(tile);
    await tester.pump();
    await tester.tap(tile);
    await tester.pump();

    firstOpen.complete();
    await tester.pump();
    secondOpen.complete();
    await tester.pump();
    newLoad.complete(const []);
    await _pumpUntilFound(
      tester,
      find.text('لم تنشئ مرجعًا بعد. اسحب الشريط داخل المصحف لإنشاء مرجع.'),
    );

    oldLoad.complete([reference]);
    await tester.pump(const Duration(milliseconds: 100));
    expect(find.text('مرجع قديم'), findsNothing);
    expect(tester.takeException(), isNull);
  });
}

Future<QuranRibbonReference> _createReference(
  QuranAnnotationStore store,
  String name,
) => store.createRibbonReference(
  name: name,
  colorId: 'maabGreen',
  pageNumber: 42,
  ayahKey: const AyahKey(2, 255),
);

Future<void> _pumpScreen(
  WidgetTester tester, {
  required QuranAnnotationStore store,
  Future<List<QuranRibbonReference>> Function()? referenceLoader,
  Future<bool> Function(String, int)? referenceDeleter,
  Future<void> Function(QuranSavedNavigationRequest)? onOpenRequest,
}) async {
  final (savedAyahs, savedPages, annotations, savedReferences) = await _runIo(
    tester,
    () async => (
      await store.loadSavedAyahs(),
      await store.loadPageBookmarks(),
      await store.load(),
      await store.loadRibbonReferences(),
    ),
  );
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: Brightness.light,
      ),
      home: QuranSavedItemsScreen(
        store: store,
        repository: _ReferenceRepository(),
        navigation: _ReferenceNavigation(),
        dataLoader: () async => (savedAyahs, savedPages, annotations),
        referenceLoader: referenceLoader ?? () async => savedReferences,
        referenceDeleter: referenceDeleter ?? (_, _) async => false,
        onOpenRequest: onOpenRequest,
      ),
    ),
  );
  for (
    var attempt = 0;
    attempt < 40 &&
        find.byType(CircularProgressIndicator).evaluate().isNotEmpty;
    attempt++
  ) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.byType(CircularProgressIndicator), findsNothing);
  expect(find.text('تعذر تحميل المحفوظات.'), findsNothing);
  expect(tester.takeException(), isNull);
}

Future<void> _openReferencesTab(WidgetTester tester) async {
  await tester.tap(find.text('المرجعيات'));
  await tester.pumpAndSettle();
}

Future<void> _requestDelete(WidgetTester tester, String referenceId) async {
  final tile = find.byKey(ValueKey('quran-ribbon-reference-$referenceId'));
  expect(tile, findsOneWidget);
  await tester.tap(
    find.descendant(of: tile, matching: find.byType(IconButton)),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.text('حذف المرجع'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 300));
  expect(find.text('حذف المرجع؟'), findsOneWidget);
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 40 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsWidgets);
}

Future<T> _runIo<T>(WidgetTester tester, Future<T> Function() callback) async =>
    (await tester.runAsync(callback)) as T;

final class _ReferenceRepository implements QuranRepository {
  @override
  Future<QuranSurah?> getSurah(int surahNumber) async =>
      QuranSurah(number: surahNumber, nameArabic: 'البقرة', ayahCount: 286);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final class _ReferenceNavigation implements QuranNavigation {
  @override
  Future<QuranNavigationTarget?> resolveAyah(AyahKey key) async =>
      QuranNavigationTarget(
        ayahKey: key,
        pageKey: MushafPageKey(MushafEditionId('test'), 42),
      );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
