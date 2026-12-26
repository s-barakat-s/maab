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
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_index_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_khatmah_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_reflections_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_saved_items_screen.dart';

void main() {
  late Directory root;
  late QuranAnnotationStore store;
  late QuranAnnotationStore externalStore;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    sqfliteFfiInit();
    root = await Directory.systemTemp.createTemp('maab-quran-hub-refresh-');
    store = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
    externalStore = QuranAnnotationStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
  });

  tearDown(() async {
    // Tests that finished real store IO close their handles inside their
    // final IO window. A store whose open never settled under the fake
    // async zone can only be dropped; awaiting it would never complete.
    unawaited(store.close());
    unawaited(externalStore.close());
    if (await root.exists()) await root.delete(recursive: true);
  });

  Widget buildHub() => MaterialApp(
    theme: buildRafiqiTheme(
      palette: RafiqiPalette.rafiqi,
      brightness: Brightness.light,
    ),
    builder: (context, child) => Directionality(
      textDirection: TextDirection.rtl,
      child: child ?? const SizedBox.shrink(),
    ),
    home: QuranIndexScreen(
      navigation: _HubNavigation(),
      quranRepository: _HubRepository(),
      annotationStore: store,
    ),
  );

  testWidgets(
    'hub bumps each personal tab activation on every tab visit',
    (tester) async {
      // The Surah index data is served by fakes and settles with plain
      // pumps. The personal screens themselves keep loading (their real
      // store IO cannot settle under the fake async zone), which is
      // irrelevant here: this test verifies the Hub's activation-token
      // wiring through the constructed widget configurations.
      await tester.pumpWidget(buildHub());
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byKey(const ValueKey('quran-surah-1')), findsOneWidget);

      QuranReflectionsScreen notesScreen() => tester.widget(
        find.byType(QuranReflectionsScreen),
      );

      // The reader's own tabs live together under one section.
      await tester.tap(find.text('علاماتي'));
      await tester.pump();
      expect(find.byType(QuranReflectionsScreen), findsNothing);

      // First visit constructs the notes screen with its first token.
      await tester.tap(find.text('الملاحظات'));
      await tester.pump();
      expect(notesScreen().activation, 1);

      // Re-tapping the already-active personal tab refreshes it again.
      await tester.tap(find.text('الملاحظات'));
      await tester.pump();
      expect(notesScreen().activation, 2);

      // Switching to the Surah index tab never bumps personal tokens, so
      // exactly one further bump comes from the return visit, which lands on
      // the tab that was left.
      await tester.tap(find.text('السور'));
      await tester.pump();
      await tester.tap(find.text('علاماتي'));
      await tester.pump();
      expect(notesScreen().activation, 3);

      // Khatmah and References tabs carry their own independent tokens.
      await tester.tap(find.text('الختمات'));
      await tester.pump();
      expect(
        tester.widget<QuranKhatmahScreen>(
          find.byType(QuranKhatmahScreen),
        ).activation,
        1,
      );
      await tester.tap(find.text('المرجعيات').first);
      await tester.pump();
      expect(
        tester.widget<QuranSavedItemsScreen>(
          find.byType(QuranSavedItemsScreen),
        ).activation,
        2,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'a revisited notes screen reloads externally stored reflections',
    (tester) async {
      await tester.runAsync(() async {
        await store.load();
      });

      var entries = <QuranReflectionEntry>[];
      Widget buildScreen({required int activation}) => MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: QuranReflectionsScreen(
          repository: _HubRepository(),
          store: store,
          notesOnly: true,
          activation: activation,
          entryLoader: () async => entries,
        ),
      );

      await tester.pumpWidget(buildScreen(activation: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('لا توجد ملاحظات محفوظة بعد.'), findsOneWidget);

      // Reader-like edits through a different store instance over the same
      // database — exactly how a pushed reader route writes personal data —
      // followed by a fresh read-back, all inside the real IO window.
      await tester.runAsync(() async {
        await externalStore.upsert(
          _annotation(const AyahKey(1, 5), color: QuranHighlightColorId.green),
        );
        await externalStore.upsert(
          _annotation(const AyahKey(1, 6), note: 'تأمل'),
        );
        final annotations = await store.load();
        entries = [
          for (final annotation in annotations)
            QuranReflectionEntry(
              annotation: annotation,
              surahName: 'الفاتحة',
              ayahText: 'آية اختبار',
            ),
        ];
      });

      // The Hub's re-activation bump is simulated exactly as the Hub does
      // it: the same screen is rebuilt with a changed activation token,
      // which triggers exactly one reload of current data.
      await tester.pumpWidget(buildScreen(activation: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.byKey(const ValueKey('reflection-1:5')), findsOneWidget);
      expect(find.byKey(const ValueKey('reflection-1:6')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('reflection-color-1:5')),
        findsOneWidget,
      );
      expect(find.text('تأمل'), findsOneWidget);
      expect(find.text('لا توجد ملاحظات محفوظة بعد.'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        await store.close();
        await externalStore.close();
      });
    },
  );

  testWidgets(
    'a revisited khatmah screen reloads an externally created khatmah',
    (tester) async {
      await tester.runAsync(() async {
        await store.load();
      });

      QuranKhatmah? activeKhatmah;
      Widget buildScreen({required int activation}) => MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: QuranKhatmahScreen(
          store: store,
          activation: activation,
          dataLoader: () async => (activeKhatmah, <QuranKhatmah>[], null),
        ),
      );

      await tester.pumpWidget(buildScreen(activation: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('خطة الختمة'), findsOneWidget);

      await tester.runAsync(() async {
        await externalStore.createKhatmah();
        activeKhatmah = await store.loadActiveKhatmah();
      });

      await tester.pumpWidget(buildScreen(activation: 1));
      await tester.pump();
      for (var i = 0; i < 40; i++) {
        await tester.pump(const Duration(milliseconds: 50));
      }

      // The revisited screen shows the externally created khatmah with its
      // own next uncompleted page.
      expect(find.text('وصلت إلى صفحة'), findsOneWidget);
      expect(find.text('1'), findsWidgets);
      expect(find.text('خطة الختمة'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        await store.close();
        await externalStore.close();
      });
    },
  );

  testWidgets(
    'a revisited references screen reloads an externally saved ayah',
    (tester) async {
      await tester.runAsync(() async {
        await store.load();
      });

      var savedAyahs = <AyahKey>[];
      Widget buildScreen({required int activation}) => MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: QuranSavedItemsScreen(
          store: store,
          repository: _HubRepository(),
          navigation: _HubNavigation(),
          activation: activation,
          dataLoader: () async => (savedAyahs, <QuranPageBookmark>[], <QuranAnnotation>[]),
        ),
      );

      await tester.pumpWidget(buildScreen(activation: 0));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.text('لم تحفظ أي آية بعد.'), findsOneWidget);

      await tester.runAsync(() async {
        await externalStore.saveAyah(const AyahKey(1, 5));
        savedAyahs = await store.loadSavedAyahs();
      });

      await tester.pumpWidget(buildScreen(activation: 1));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 100));

      expect(find.text('الفاتحة · الآية ٥'), findsOneWidget);
      expect(find.text('لم تحفظ أي آية بعد.'), findsNothing);
      expect(tester.takeException(), isNull);

      await tester.runAsync(() async {
        await store.close();
        await externalStore.close();
      });
    },
  );
}

QuranAnnotation _annotation(
  AyahKey key, {
  QuranHighlightColorId? color,
  String? note,
}) => QuranAnnotation(
  id: 'ayah-${key.serialize()}',
  editionId: qpcV4ResearchAnnotationEditionId,
  granularity: QuranAnnotationGranularity.ayah,
  startIdentity: key.serialize(),
  endIdentity: key.serialize(),
  colorId: color,
  comment: note,
  createdAt: DateTime.utc(2026),
  lastModifiedAt: DateTime.utc(2026),
);

final class _HubRepository extends Fake implements QuranRepository {
  static const surahs = [
    QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7),
    QuranSurah(number: 2, nameArabic: 'البقرة', ayahCount: 3),
  ];

  @override
  Future<List<QuranSurah>> getSurahs() async => surahs;

  @override
  Future<QuranSurah?> getSurah(int number) async =>
      surahs.where((surah) => surah.number == number).firstOrNull;

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async => QuranAyah(
    key: key,
    globalIndex: 5,
    textUthmani: 'آية اختبار',
  );
}

final class _HubNavigation extends Fake implements QuranNavigation {
  @override
  Future<List<QuranSurah>> getSurahs() async => _HubRepository.surahs;

  @override
  Future<QuranNavigationTarget?> resolveAyah(AyahKey key) async =>
      QuranNavigationTarget(
        ayahKey: key,
        pageKey: MushafPageKey(MushafEditionId('hub-refresh-test'), 1),
      );
}
