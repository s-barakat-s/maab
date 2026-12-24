import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/resource_provenance.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/personal/quran_personal_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_index_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_index_widgets.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';

void main() {
  final navigation = _IndexTestNavigation();
  final repository = _IndexTestRepository(navigation.surahs);

  for (final width in [320.0, 360.0]) {
    for (final brightness in [Brightness.light, Brightness.dark]) {
      testWidgets(
        'index tiles fit ${width.toInt()}dp at 1.3x in ${brightness.name}',
        (tester) async {
          await _pumpIndex(
            tester,
            navigation: navigation,
            repository: repository,
            width: width,
            brightness: brightness,
            textScale: 1.3,
          );

          final row = find.byKey(const ValueKey('quran-surah-1'));
          expect(row, findsOneWidget);
          final ayahs = find.descendant(
            of: row,
            matching: find.text('٧ آيات'),
          );
          final page = find.descendant(
            of: row,
            matching: find.text('صفحة ١'),
          );
          final name = find.descendant(
            of: row,
            matching: find.byType(QuranSurahName),
          );
          final star = find.descendant(
            of: row,
            matching: find.byType(QuranStarNumber),
          );
          final bounds = tester.getRect(row);
          for (final part in [ayahs, page, name, star]) {
            expect(part, findsOneWidget);
            final rect = tester.getRect(part);
            expect(bounds.contains(rect.topLeft), isTrue);
            expect(bounds.contains(rect.bottomRight), isTrue);
          }
          expect(
            tester.getRect(name).overlaps(tester.getRect(ayahs)),
            isFalse,
          );
          expect(
            find.byKey(ValueKey('quran-surah-${navigation.surahs.last.number}')),
            findsOneWidget,
          );
          _expectNoFrameworkException(tester);
        },
      );
    }
  }

  testWidgets(
    'three sections hold every list without extra routes',
    (tester) async {
      await _pumpIndex(
        tester,
        navigation: navigation,
        repository: repository,
        width: 320,
        brightness: Brightness.dark,
        textScale: 1.3,
      );

      final hubTabs = find.byKey(const ValueKey('quran-hub-tabs'));
      for (final label in ['السور', 'الأجزاء', 'علاماتي']) {
        expect(
          find.descendant(of: hubTabs, matching: find.text(label)),
          findsOneWidget,
        );
      }
      expect(find.byKey(const ValueKey('quran-continue')), findsOneWidget);

      await tester.tap(
        find.descendant(of: hubTabs, matching: find.text('الأجزاء')),
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-juz-1')).hitTestable(),
        findsOneWidget,
      );
      // The quarters of a juz open under it, the first one named by its hizb.
      expect(find.bySemanticsLabel(RegExp('الحزب ١')), findsNothing);
      await tester.tap(find.byKey(const ValueKey('quran-juz-toggle-1')));
      await tester.pumpAndSettle();
      expect(find.bySemanticsLabel(RegExp('الحزب ١')), findsOneWidget);

      await tester.tap(
        find.descendant(of: hubTabs, matching: find.text('علاماتي')),
      );
      // The personal lists keep loading from storage here.
      await tester.pump(const Duration(milliseconds: 600));
      final personalTabs = find.byKey(const ValueKey('quran-personal-tabs'));
      for (final label in ['المرجعيات', 'الختمات', 'الملاحظات']) {
        expect(
          find.descendant(of: personalTabs, matching: find.text(label)),
          findsOneWidget,
        );
      }
      _expectNoFrameworkException(tester);
    },
  );

  testWidgets(
    'Surah index and loading header do not wait for inactive Hub data',
    (tester) async {
      final divisionGate = Completer<void>();
      final readingPosition = Completer<QuranReadingPosition?>();
      final lazyNavigation = _IndexTestNavigation(
        divisionGate: divisionGate.future,
      );
      final lazyRepository = _IndexTestRepository(lazyNavigation.surahs);

      await _pumpIndexFrames(
        tester,
        navigation: lazyNavigation,
        repository: lazyRepository,
        readingPositionLoader: () => readingPosition.future,
      );

      expect(find.byKey(const ValueKey('quran-surah-1')), findsOneWidget);
      expect(find.text('جارٍ تحميل موضع القراءة…'), findsOneWidget);
      expect(lazyNavigation.juzLoads, 0);
      expect(lazyNavigation.hizbLoads, 0);
      expect(lazyNavigation.rubLoads, 0);

      await tester.tap(find.text('الأجزاء'));
      await tester.pump();
      expect(lazyNavigation.juzLoads, 1);
      expect(lazyNavigation.hizbLoads, 1);
      expect(lazyNavigation.rubLoads, 1);

      await tester.tap(find.text('السور'));
      await tester.pump();
      await tester.tap(find.text('الأجزاء'));
      await tester.pump();
      expect(lazyNavigation.juzLoads, 1);
      expect(lazyNavigation.hizbLoads, 1);
      expect(lazyNavigation.rubLoads, 1);

      divisionGate.complete();
      readingPosition.complete(null);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('quran-juz-1')).hitTestable(),
        findsOneWidget,
      );
    },
  );

  testWidgets('division failure is local and retryable', (tester) async {
    final retryNavigation = _IndexTestNavigation(divisionFailuresRemaining: 1);
    final retryRepository = _IndexTestRepository(retryNavigation.surahs);
    await _pumpIndexFrames(
      tester,
      navigation: retryNavigation,
      repository: retryRepository,
    );
    expect(find.byKey(const ValueKey('quran-surah-1')), findsOneWidget);

    await tester.tap(find.text('الأجزاء'));
    await tester.pumpAndSettle();
    expect(find.text('تعذر تحميل الفهرس المحلي.'), findsOneWidget);

    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pumpAndSettle();
    expect(
        find.byKey(const ValueKey('quran-juz-1')).hitTestable(),
        findsOneWidget,
      );
    expect(retryNavigation.juzLoads, 2);
  });

  testWidgets('direct navigation controls reflow without layout exceptions', (
    tester,
  ) async {
    await _pumpIndex(
      tester,
      navigation: navigation,
      repository: repository,
      width: 320,
      brightness: Brightness.light,
      textScale: 1.3,
    );

    await tester.tap(find.byTooltip('انتقال إلى صفحة أو آية'));
    await tester.pumpAndSettle();
    expect(find.text('انتقال مباشر'), findsOneWidget);
    expect(find.textContaining('رقم الصفحة'), findsOneWidget);
    _expectNoFrameworkException(tester);

    await tester.tap(find.text('آية'));
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('quran-jump-surah')), findsOneWidget);
    expect(find.byKey(const ValueKey('quran-jump-ayah-1')), findsOneWidget);
    _expectNoFrameworkException(tester);

    for (final label in ['جزء', 'حزب', 'ربع']) {
      final segment = find.text(label);
      await tester.ensureVisible(segment);
      await tester.pumpAndSettle();
      await tester.tap(segment);
      await tester.pumpAndSettle();
      expect(find.text('الرقم'), findsOneWidget);
      _expectNoFrameworkException(tester);
    }
  });

  testWidgets('tapping Al-Fatihah still opens the Quran reader', (
    tester,
  ) async {
    await _pumpIndex(
      tester,
      navigation: navigation,
      repository: repository,
      width: 360,
      brightness: Brightness.light,
      textScale: 1.3,
    );

    await tester.tap(find.byKey(const ValueKey('quran-surah-1')));
    await tester.pumpAndSettle();
    expect(find.byType(QuranReaderScreen), findsOneWidget);
    expect(find.text('الفاتحة'), findsWidgets);
    _expectNoFrameworkException(tester);
  });

  testWidgets(
    'returning from canonical targets refreshes latest reading position safely',
    (tester) async {
      final staleRefresh = Completer<QuranReadingPosition?>();
      final latestRefresh = Completer<QuranReadingPosition?>();
      final disposedRefresh = Completer<QuranReadingPosition?>();
      var loadCount = 0;
      Future<QuranReadingPosition?> loadPosition() {
        loadCount += 1;
        return switch (loadCount) {
          1 => Future.value(
            QuranReadingPosition(
              pageNumber: 1,
              ayahKey: const AyahKey(1, 1),
              surahName: 'الفاتحة',
              updatedAt: DateTime.utc(2026),
            ),
          ),
          2 => staleRefresh.future,
          3 => latestRefresh.future,
          _ => disposedRefresh.future,
        };
      }

      await _pumpIndex(
        tester,
        navigation: navigation,
        repository: repository,
        width: 360,
        brightness: Brightness.light,
        textScale: 1,
        readingPositionLoader: loadPosition,
      );
      expect(_continuePlace(tester), 'الآية ١ · صفحة ١');

      await tester.tap(find.byKey(const ValueKey('quran-surah-1')));
      await tester.pumpAndSettle();
      expect(find.byType(QuranReaderScreen), findsOneWidget);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(loadCount, 2);

      await tester.tap(find.byKey(const ValueKey('quran-surah-1')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(loadCount, 3);

      latestRefresh.complete(
        QuranReadingPosition(
          pageNumber: 2,
          ayahKey: const AyahKey(2, 1),
          surahName: 'البقرة',
          updatedAt: DateTime.utc(2026, 1, 2),
        ),
      );
      await tester.pumpAndSettle();
      expect(_continuePlace(tester), 'الآية ١ · صفحة ٢');

      staleRefresh.complete(
        QuranReadingPosition(
          pageNumber: 1,
          ayahKey: const AyahKey(1, 1),
          surahName: 'الفاتحة',
          updatedAt: DateTime.utc(2026, 1, 1),
        ),
      );
      await tester.pumpAndSettle();
      expect(_continuePlace(tester), 'الآية ١ · صفحة ٢');

      await tester.tap(find.byKey(const ValueKey('quran-surah-1')));
      await tester.pumpAndSettle();
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(loadCount, 4);
      await tester.pumpWidget(const SizedBox.shrink());
      disposedRefresh.complete(null);
      await tester.pump();
      _expectNoFrameworkException(tester);
    },
  );
}

Future<void> _pumpIndex(
  WidgetTester tester, {
  required _IndexTestNavigation navigation,
  required QuranRepository repository,
  required double width,
  required Brightness brightness,
  required double textScale,
  Future<QuranReadingPosition?> Function()? readingPositionLoader,
}) async {
  tester.view.physicalSize = Size(width, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);

  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: brightness,
      ),
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(
          context,
        ).copyWith(textScaler: TextScaler.linear(textScale)),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: QuranIndexScreen(
        navigation: navigation,
        quranRepository: repository,
        readingPositionLoader: readingPositionLoader,
      ),
    ),
  );
  await tester.pumpAndSettle();
  _expectNoFrameworkException(tester);
}

Future<void> _pumpIndexFrames(
  WidgetTester tester, {
  required _IndexTestNavigation navigation,
  required QuranRepository repository,
  Future<QuranReadingPosition?> Function()? readingPositionLoader,
}) async {
  tester.view.physicalSize = const Size(360, 800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetDevicePixelRatio);
  await tester.pumpWidget(
    MaterialApp(
      theme: buildRafiqiTheme(
        palette: RafiqiPalette.rafiqi,
        brightness: Brightness.light,
      ),
      home: QuranIndexScreen(
        navigation: navigation,
        quranRepository: repository,
        readingPositionLoader: readingPositionLoader,
      ),
    ),
  );
  for (var frame = 0; frame < 4; frame++) {
    await tester.pump();
  }
}

String? _continuePlace(WidgetTester tester) => tester
    .widget<Text>(find.byKey(const ValueKey('quran-continue-place')))
    .data;

void _expectNoFrameworkException(WidgetTester tester) {
  expect(tester.takeException(), isNull);
}

class _IndexTestNavigation
    implements QuranNavigation, QuranPageIndexProvider {
  _IndexTestNavigation({this.divisionGate, this.divisionFailuresRemaining = 0});

  final Future<void>? divisionGate;
  int divisionFailuresRemaining;
  int juzLoads = 0;
  int hizbLoads = 0;
  int rubLoads = 0;

  static final _editionId = MushafEditionId('index-layout-test');

  final List<QuranSurah> surahs = const [
    QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7),
    QuranSurah(
      number: 2,
      nameArabic: 'سورة الاختبار ذات الاسم العربي الطويل',
      ayahCount: 286,
    ),
  ];

  @override
  final MushafEdition edition = MushafEdition(
    id: _editionId,
    displayName: 'Index test',
    internalName: 'index-test',
    riwayahId: RiwayahId.hafsAnAsim,
    editionVersion: '1',
    pageCount: 604,
    nominalLinesPerPage: 15,
    renderStrategy: MushafRenderStrategy.pageAsset,
    layoutResourceId: 'test-layout',
    scriptResourceId: 'test-script',
    provenance: QuranResourceProvenance(
      resourceId: 'index-layout-test',
      resourceType: QuranResourceType.mushafLayout,
      provider: 'Maab tests',
      sourceReference: 'synthetic',
      version: '1',
      acquiredAt: DateTime.utc(2026, 11, 8),
      sourceChecksum:
          'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
      licenseReference: 'synthetic test only',
      commercialUseStatus: CommercialUseStatus.unknown,
      redistributionStatus: RedistributionStatus.unknown,
      attribution: 'No Quran content',
      productionApprovalStatus: ProductionApprovalStatus.researchOnly,
      compatibility: ResourceCompatibility(riwayahIds: {'hafs-an-asim'}),
    ),
  );

  QuranNavigationTarget _target(AyahKey key, [int page = 1]) =>
      QuranNavigationTarget(
        ayahKey: key,
        pageKey: MushafPageKey(_editionId, page),
      );

  @override
  Future<Map<AyahKey, int>> loadAyahPageIndex() async => {
    for (final surah in surahs) AyahKey(surah.number, 1): surah.number,
    const AyahKey(1, 1): 1,
  };

  @override
  Future<List<QuranHizb>> getHizbs() async {
    hizbLoads++;
    if (divisionGate != null) await divisionGate;
    return const [QuranHizb(1, AyahKey(1, 1))];
  }

  @override
  Future<List<QuranJuz>> getJuzs() async {
    juzLoads++;
    if (divisionFailuresRemaining > 0) {
      divisionFailuresRemaining--;
      throw StateError('intentional division failure');
    }
    if (divisionGate != null) await divisionGate;
    return const [QuranJuz(1, AyahKey(1, 1))];
  }

  @override
  Future<List<QuranRubElHizb>> getRubs() async {
    rubLoads++;
    if (divisionGate != null) await divisionGate;
    return const [QuranRubElHizb(1, AyahKey(1, 1))];
  }

  @override
  Future<List<QuranSurah>> getSurahs() async => surahs;

  @override
  Future<QuranNavigationTarget?> resolveAyah(AyahKey key) async =>
      _target(key, key.surahNumber);

  @override
  Future<QuranNavigationTarget?> resolveHizbStart(int hizbNumber) async =>
      _target(const AyahKey(1, 1));

  @override
  Future<QuranNavigationTarget?> resolveJuzStart(int juzNumber) async =>
      _target(const AyahKey(1, 1));

  @override
  Future<QuranNavigationTarget?> resolvePage(MushafPageKey key) async =>
      _target(const AyahKey(1, 1), key.pageNumber);

  @override
  Future<QuranNavigationTarget?> resolveRubStart(int rubNumber) async =>
      _target(const AyahKey(1, 1));

  @override
  Future<QuranNavigationTarget?> resolveSurahStart(int surahNumber) async =>
      _target(AyahKey(surahNumber, 1), surahNumber);
}

final class _IndexTestRepository implements QuranRepository {
  const _IndexTestRepository(this.surahs);

  final List<QuranSurah> surahs;

  List<QuranAyah> _ayahs(int surahNumber) => [
    QuranAyah(
      key: AyahKey(surahNumber, 1),
      globalIndex: surahNumber,
      textUthmani: 'نص آية اختباري',
    ),
  ];

  @override
  Future<bool> containsAyah(AyahKey key) async => key.ayahNumber == 1;

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async =>
      key.ayahNumber == 1 ? _ayahs(key.surahNumber).single : null;

  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async =>
      _ayahs(start.surahNumber);

  @override
  Future<List<QuranHizb>> getHizbs() async => const [
    QuranHizb(1, AyahKey(1, 1)),
  ];

  @override
  Future<QuranHizb?> getHizb(int number) async =>
      const QuranHizb(1, AyahKey(1, 1));

  @override
  Future<List<QuranJuz>> getJuzs() async => const [QuranJuz(1, AyahKey(1, 1))];

  @override
  Future<QuranJuz?> getJuz(int number) async =>
      const QuranJuz(1, AyahKey(1, 1));

  @override
  Future<QuranCoreMetadata> getMetadata() async => QuranCoreMetadata(
    sourceProvider: 'Maab tests',
    sourceResourceName: 'index layout fixture',
    sourceReference: 'synthetic',
    sourceVersion: '1',
    sourceAcquiredAt: DateTime.utc(2026, 11, 8),
    sourceChecksum:
        'aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa',
    schemaVersion: 1,
    ingestionToolVersion: 'test',
    licenseOrUsageReference: 'synthetic test only',
    attributionNotes: 'No Quran content',
    expectedSurahCount: surahs.length,
    expectedAyahCount: surahs.length,
    datasetKind: QuranDatasetKind.syntheticTest,
  );

  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async =>
      const QuranRubElHizb(1, AyahKey(1, 1));

  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [
    QuranRubElHizb(1, AyahKey(1, 1)),
  ];

  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];

  @override
  Future<QuranSurah?> getSurah(int surahNumber) async =>
      surahs.where((surah) => surah.number == surahNumber).firstOrNull;

  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      _ayahs(surahNumber);

  @override
  Future<List<QuranSurah>> getSurahs() async => surahs;

  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async => key.surahNumber;
}
