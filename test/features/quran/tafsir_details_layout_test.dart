import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() => SharedPreferences.setMockInitialValues({}));

  setUpAll(() async {
    final fontBytes = await File(
      'quran_resources/single_font_comparison/fonts/uthmanic_hafs_v20.ttf',
    ).readAsBytes();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          if (message == null) return null;
          final bytes = message.buffer.asUint8List(
            message.offsetInBytes,
            message.lengthInBytes,
          );
          final assetKey = utf8.decode(bytes);
          return assetKey == KfgqpcUthmanicHafsFont.assetPath
              ? ByteData.sublistView(Uint8List.fromList(fontBytes))
              : null;
        });
    await KfgqpcUthmanicHafsFont.load();
  });

  tearDownAll(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
  });

  testWidgets('bottom actions stay fixed for short and long Tafsir', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(400, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await _pumpScreen(tester, tafsir: 'تفسير قصير.');
    final shortPrevious = tester.getRect(find.text('الآية السابقة'));
    final shortNext = tester.getRect(find.text('الآية التالية'));
    final sourceFinder = find.text(
      'المصدر: التفسير الميسر - '
      'مجمع الملك فهد لطباعة المصحف الشريف - عبر QuranEnc',
    );
    final shortSource = tester.getRect(sourceFinder);

    await _pumpScreen(
      tester,
      tafsir: List.filled(
        100,
        'هذا تفسير طويل لاختبار تمرير المحتوى مع ثبات أدوات التنقل.',
      ).join(' '),
    );
    final longPrevious = tester.getRect(find.text('الآية السابقة'));
    final longNext = tester.getRect(find.text('الآية التالية'));
    final longSource = tester.getRect(sourceFinder);

    expect(longPrevious.top, shortPrevious.top);
    expect(longNext.top, shortNext.top);
    expect(longSource.top, shortSource.top);
    expect(longSource.top, greaterThan(longPrevious.bottom));

    final source = tester.widget<Text>(sourceFinder);
    expect(source.maxLines, 1);
    expect(source.softWrap, isFalse);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump();
    expect(tester.getRect(find.text('الآية السابقة')).top, longPrevious.top);
    expect(tester.getRect(find.text('الآية التالية')).top, longNext.top);
  });

  testWidgets('RTL navigation arrows have the requested side and direction', (
    tester,
  ) async {
    await _pumpScreen(tester, tafsir: 'تفسير قصير.');

    final previousButton = find.ancestor(
      of: find.text('الآية السابقة'),
      matching: find.byType(OutlinedButton),
    );
    final nextButton = find.ancestor(
      of: find.text('الآية التالية'),
      matching: find.byType(OutlinedButton),
    );
    final previousIcon = find.descendant(
      of: previousButton,
      matching: find.byIcon(Icons.arrow_forward_rounded),
    );
    final nextIcon = find.descendant(
      of: nextButton,
      matching: find.byIcon(Icons.arrow_back_rounded),
    );

    expect(
      tester.getCenter(previousIcon).dx,
      greaterThan(tester.getCenter(find.text('الآية السابقة')).dx),
    );
    expect(
      tester.getCenter(nextIcon).dx,
      lessThan(tester.getCenter(find.text('الآية التالية')).dx),
    );
    expect(
      tester.widget<OutlinedButton>(previousButton).style?.iconAlignment,
      IconAlignment.start,
    );
    expect(
      tester.widget<OutlinedButton>(nextButton).style?.iconAlignment,
      IconAlignment.end,
    );
  });

  testWidgets(
    'long reading saves, restores and separates tafsir and ayah positions',
    (tester) async {
      final text = List.filled(
        90,
        'تفسير طويل [حاشية] (قول) للنص.',
      ).join('\n\n');
      final packs = _TestTafsirPacks();
      addTearDown(packs.dispose);
      await _pumpScreen(tester, tafsir: text, packs: packs);
      const key = 'quran.tafsir.scroll.v1.arabic_moyassar.1:2';
      final preferences = await SharedPreferences.getInstance();
      final back = find.text('العودة للآية');
      expect(back, findsNothing);
      _readingScroll(tester).jumpTo(720);
      await tester.pump();
      expect(preferences.getDouble(key), 720);
      expect(back, findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
      await _pumpScreen(tester, tafsir: text, packs: packs);
      expect(_readingScroll(tester).offset, 720);

      await tester.tap(find.text('الآية التالية'));
      await _settleReading(tester);
      expect(_readingScroll(tester).offset, 0);
      expect(back, findsNothing);
      _readingScroll(tester).jumpTo(520);
      await tester.pump();
      expect(
        preferences.getDouble('quran.tafsir.scroll.v1.arabic_moyassar.1:3'),
        520,
      );
      await tester.tap(find.text('الآية السابقة'));
      await _settleReading(tester);
      expect(_readingScroll(tester).offset, 720);

      await tester.tap(back);
      await tester.pumpAndSettle();
      expect(_readingScroll(tester).offset, 0);
      expect(back, findsNothing);
      packs.publish(TafsirPackStatus.installed);
      await _tapSelector(tester);
      await tester.tap(_packRow('تفسير السعدي'));
      await _settleReading(tester);
      expect(find.text('نص من حزمة السعدي للاختبار'), findsOneWidget);
      expect(_readingScroll(tester).offset, 0);
      expect(back, findsNothing);
      await _tapSelector(tester);
      await tester.tap(_packRow('التفسير الميسر'));
      await _settleReading(tester);
      expect(_readingScroll(tester).offset, 720);

      await tester.tap(find.text('الآية التالية'));
      await tester.pump();
      await tester.tap(find.text('الآية السابقة'));
      await _settleReading(tester);
      expect(_readingScroll(tester).offset, 720);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'restoration clamps to a shorter layout and leaves text selectable',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'quran.tafsir.scroll.v1.arabic_moyassar.1:2': 90000.0,
      });
      const text = 'أول [حاشية] (قول)\n\nثان. وقال آخر.';
      await _pumpScreen(tester, tafsir: text);
      final position = _readingScroll(tester).position;
      expect(position.pixels, position.maxScrollExtent);
      expect(find.text('العودة للآية'), findsNothing);
      final selectable = tester.widget<SelectableText>(
        find.byType(SelectableText),
      );
      expect(selectable.textSpan!.toPlainText(), text);
      expect(selectable.textDirection, TextDirection.rtl);
    },
  );

  testWidgets(
    'selector orders four packs and shows independent Mukhtasar and Baghawi states',
    (tester) async {
      final packs = await _openSelector(tester);
      expect(
        tester
            .widgetList<ListTile>(find.byType(ListTile))
            .map((tile) => (tile.title as Text).data),
        [
          'التفسير الميسر',
          'المختصر في تفسير القرآن الكريم',
          'تفسير السعدي',
          'تفسير البغوي',
          'تفسير ابن كثير',
        ],
      );
      final mukhtasar = _packRow('المختصر في تفسير القرآن الكريم');
      final baghawi = _packRow('تفسير البغوي');
      final ibnKathir = _packRow('تفسير ابن كثير');
      expect(ibnKathir, findsOneWidget);
      expect(find.textContaining('Quranpedia'), findsNothing);
      expect(_inRow(mukhtasar, find.byTooltip('تنزيل الحزمة')), findsOneWidget);
      expect(_inRow(baghawi, find.byTooltip('تنزيل الحزمة')), findsOneWidget);
      packs.publish(
        TafsirPackStatus.downloading,
        progress: .5,
        resourceId: 'tafsir.mukhtasar.ar',
      );
      packs.publish(
        TafsirPackStatus.installed,
        resourceId: 'tafsir.baghawi.ar',
      );
      await tester.pump();
      expect(
        _inRow(mukhtasar, find.byType(LinearProgressIndicator)),
        findsOneWidget,
      );
      expect(
        _inRow(baghawi, find.textContaining('منزّل · يعمل دون إنترنت')),
        findsOneWidget,
      );
      expect(_inRow(ibnKathir, find.byTooltip('تنزيل الحزمة')), findsOneWidget);
      packs.publish(TafsirPackStatus.installed);
      await tester.pump();
      expect(find.textContaining('منزّل · يعمل دون إنترنت'), findsNWidgets(4));
    },
  );

  testWidgets('legacy Ibn Kathir is readable from its single upgrade row', (
    tester,
  ) async {
    final packs = _TestTafsirPacks(hasLegacyIbnKathir: true);
    await _openSelector(tester, state: packs);
    final row = _packRow('تفسير ابن كثير');
    expect(row, findsOneWidget);
    expect(_inRow(row, find.byTooltip('تحديث الحزمة')), findsOneWidget);
    expect(
      _inRow(row, find.textContaining('النسخة السابقة تعمل دون إنترنت')),
      findsOneWidget,
    );
    expect(tester.widget<ListTile>(row).onTap, isNotNull);
  });

  testWidgets(
    'details opens the selector with the catalog Saadi download and size',
    (tester) async {
      final packs = await _openSelector(tester);
      final available = _packRow('تفسير ابن كثير');
      final saadi = _packRow('تفسير السعدي');
      expect(_inRow(available, find.byTooltip('تنزيل الحزمة')), findsOneWidget);
      expect(
        _inRow(saadi, find.byIcon(Icons.lock_outline_rounded)),
        findsNothing,
      );
      final download = _inRow(saadi, find.byTooltip('تنزيل الحزمة'));
      expect(download, findsOneWidget);
      final saadiSpec = packs.catalog.singleWhere(
        (spec) => spec.resourceId == saadiTafsirId,
      );
      final sizeMb = (saadiSpec.sizeBytes! / 1000000).toStringAsFixed(1);
      expect(_inRow(saadi, find.textContaining('$sizeMb MB')), findsOneWidget);
      expect(
        _inRow(saadi, find.textContaining('مركز تفسير للدراسات القرآنية')),
        findsOneWidget,
      );
      expect(tester.widget<ListTile>(saadi).onTap, isNull);
      await tester.tap(download);
      await tester.pump();
      expect(packs.downloadRequests, [saadiTafsirId]);
    },
  );

  testWidgets(
    'Saadi shows installed content and attribution, then offers download after deletion',
    (tester) async {
      final packs = await _openSelector(tester);
      final row = _packRow('تفسير السعدي');
      final download = _inRow(row, find.byTooltip('تنزيل الحزمة'));
      expect(download, findsOneWidget);
      expect(
        _inRow(row, find.byIcon(Icons.lock_outline_rounded)),
        findsNothing,
      );
      await tester.tap(download);
      await tester.pump();
      expect(packs.downloadRequests, [saadiTafsirId]);
      packs.publish(TafsirPackStatus.installed);
      await tester.pump();
      expect(
        _inRow(row, find.textContaining('منزّل · يعمل دون إنترنت')),
        findsOneWidget,
      );
      expect(download, findsNothing);
      await tester.tap(row);
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(packs.selectedId, saadiTafsirId);
      expect(find.text('نص من حزمة السعدي للاختبار'), findsOneWidget);
      expect(
        find.text(
          'Tafsir Center for Quranic Studies (https://tafsir.net) · CC BY 4.0',
        ),
        findsOneWidget,
      );
      await _tapSelector(tester);
      await tester.tap(_inRow(row, find.byTooltip('حذف الحزمة')));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'حذف'));
      await tester.pump();
      await tester.runAsync(() => Future<void>.delayed(Duration.zero));
      await tester.pumpAndSettle();
      expect(packs.removedRequests, [saadiTafsirId]);
      expect(download, findsOneWidget);
      expect(
        _inRow(row, find.textContaining('منزّل · يعمل دون إنترنت')),
        findsNothing,
      );
    },
  );

  testWidgets(
    'selector reflects download, verification, preparation and activation',
    (tester) async {
      final packs = await _openSelector(tester);
      final row = _packRow('تفسير السعدي');
      final progress = _inRow(row, find.byType(LinearProgressIndicator));
      for (final (status, value, message) in [
        (TafsirPackStatus.downloading, 0.5, 'جارٍ التنزيل… 50٪'),
        (TafsirPackStatus.downloading, 1.0, 'جارٍ التنزيل… 100٪'),
        (TafsirPackStatus.verifying, 1.0, 'جارٍ التحقق…'),
        (TafsirPackStatus.preparing, 1.0, 'جارٍ التجهيز…'),
        (TafsirPackStatus.installing, 1.0, 'جارٍ التثبيت…'),
      ]) {
        packs.publish(status, progress: value);
        await tester.pump();
        expect(_inRow(row, find.text(message)), findsOneWidget);
        expect(_inRow(row, find.byTooltip('تنزيل الحزمة')), findsNothing);
        expect(_inRow(row, find.byTooltip('حذف الحزمة')), findsNothing);
        expect(_inRow(row, find.textContaining('منزّل ·')), findsNothing);
        expect(tester.widget<ListTile>(row).onTap, isNull);
        if (status == TafsirPackStatus.downloading) {
          expect(tester.widget<LinearProgressIndicator>(progress).value, value);
        } else {
          expect(progress, findsNothing);
        }
      }
    },
  );

  testWidgets('selector shows the existing download action after failure', (
    tester,
  ) async {
    final packs = await _openSelector(tester);
    packs.publish(TafsirPackStatus.failed);
    await tester.pump();
    final row = _packRow('تفسير ابن كثير');
    final download = _inRow(row, find.byTooltip('تنزيل الحزمة'));
    expect(
      _inRow(row, find.textContaining('تعذر التنزيل أو التحقق')),
      findsOneWidget,
    );
    expect(_inRow(row, find.textContaining('منزّل ·')), findsNothing);
    expect(download, findsOneWidget);
    await tester.ensureVisible(download);
    await tester.tap(download);
    await tester.pump();
    expect(packs.downloadRequests, [ibnKathirTafsirId]);
  });

  testWidgets('selector selects an installed pack and closes', (tester) async {
    final packs = await _openSelector(tester);
    packs.publish(TafsirPackStatus.installed, progress: 1);
    await tester.pump();
    final row = _packRow('تفسير ابن كثير');
    expect(
      _inRow(row, find.textContaining('منزّل · يعمل دون إنترنت')),
      findsOneWidget,
    );
    expect(_inRow(row, find.byTooltip('حذف الحزمة')), findsOneWidget);
    expect(_inRow(row, find.byTooltip('تنزيل الحزمة')), findsNothing);
    expect(_inRow(row, find.byType(LinearProgressIndicator)), findsNothing);
    expect(_inRow(row, find.byType(CircularProgressIndicator)), findsNothing);
    await tester.ensureVisible(row);
    await tester.tap(row);
    await tester.pump();
    await tester.runAsync(() => Future<void>.delayed(Duration.zero));
    await tester.pumpAndSettle();
    expect(packs.selectedId, ibnKathirTafsirId);
    expect(find.text('اختيار التفسير'), findsNothing);
  });
}

ScrollController _readingScroll(WidgetTester tester) =>
    tester.widget<CustomScrollView>(find.byType(CustomScrollView)).controller!;

Future<void> _settleReading(WidgetTester tester) async {
  await tester.pump();
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  await tester.pumpAndSettle();
}

Finder _packRow(String title) =>
    find.ancestor(of: find.text(title), matching: find.byType(ListTile));

Finder _inRow(Finder row, Finder child) =>
    find.descendant(of: row, matching: child);

Future<_TestTafsirPacks> _openSelector(
  WidgetTester tester, {
  _TestTafsirPacks? state,
}) async {
  final packs = state ?? _TestTafsirPacks();
  addTearDown(packs.dispose);
  await _pumpScreen(tester, tafsir: 'تفسير قصير.', packs: packs);
  await _tapSelector(tester);
  return packs;
}

Future<void> _tapSelector(WidgetTester tester) async {
  final trigger = find.byIcon(Icons.keyboard_arrow_down_rounded);
  await tester.ensureVisible(trigger);
  await tester.tap(trigger);
  await tester.pumpAndSettle();
  expect(find.text('اختيار التفسير'), findsOneWidget);
}

Future<void> _pumpScreen(
  WidgetTester tester, {
  required String tafsir,
  _TestTafsirPacks? packs,
}) async {
  final testPacks = packs ?? _TestTafsirPacks();
  if (packs == null) addTearDown(testPacks.dispose);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: TafsirDetailsScreen(
        key: ValueKey(tafsir),
        initialAyah: const AyahKey(1, 2),
        repository: const _TafsirTestRepository(),
        tafsirProvider: _TafsirTestProvider(tafsir),
        packs: testPacks,
      ),
    ),
  );
  // Drain the font future from setUpAll before asserting on the ayah body.
  await tester.runAsync(() => Future<void>.delayed(Duration.zero));
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.text('الآية السابقة'), findsOneWidget);
  expect(find.text(tafsir), findsOneWidget);
}

final class _TestTafsirPacks extends ChangeNotifier
    implements QuranTafsirPacks {
  _TestTafsirPacks({
    List<QuranTafsirPackSpec>? specs,
    this.hasLegacyIbnKathir = false,
  }) : catalog = specs ?? quranTafsirPackCatalog;
  TafsirPackStatus _status = TafsirPackStatus.notInstalled;
  final _overrides = <String, TafsirPackStatus>{};
  @override
  final bool hasLegacyIbnKathir;
  double? _progress;
  final downloadRequests = <String>[];
  final removedRequests = <String>[];

  void publish(
    TafsirPackStatus status, {
    double? progress,
    String? resourceId,
  }) {
    if (resourceId == null) {
      _status = status;
      _overrides.clear();
    } else {
      _overrides[resourceId] = status;
    }
    _progress = progress;
    notifyListeners();
  }

  @override
  final List<QuranTafsirPackSpec> catalog;
  @override
  String selectedId = muyassarTafsirId;
  @override
  String get selectedName => selectedId == muyassarTafsirId
      ? 'التفسير الميسر'
      : catalog.singleWhere((spec) => spec.resourceId == selectedId).name;
  @override
  TafsirPackStatus statusOf(QuranTafsirPackSpec spec) => spec.approved
      ? _overrides[spec.resourceId] ?? _status
      : TafsirPackStatus.notInstalled;
  @override
  double? progressOf(QuranTafsirPackSpec spec) => _progress;
  @override
  bool isInstalled(QuranTafsirPackSpec spec) =>
      statusOf(spec) == TafsirPackStatus.installed;
  @override
  Future<void> initialize() async {}
  @override
  QuranTafsirProvider providerFor(QuranTafsirProvider muyassar) =>
      selectedId == saadiTafsirId
      ? _TafsirTestProvider('نص من حزمة السعدي للاختبار', _saadiSourceInfo)
      : muyassar;
  @override
  Future<void> select(String resourceId) async {
    selectedId = resourceId;
    notifyListeners();
  }

  @override
  Future<bool> install(QuranTafsirPackSpec spec) async {
    downloadRequests.add(spec.resourceId);
    return false;
  }

  @override
  Future<void> remove(QuranTafsirPackSpec spec) async {
    removedRequests.add(spec.resourceId);
    selectedId = muyassarTafsirId;
    publish(TafsirPackStatus.notInstalled);
  }
}

final class _TafsirTestProvider implements QuranTafsirProvider {
  const _TafsirTestProvider(this.text, [this.sourceInfo = _sourceInfo]);

  final String text;
  final QuranTafsirSourceInfo sourceInfo;

  @override
  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys) async => [
    QuranTafsirEntry(key: keys.single, translation: text),
  ];

  @override
  Future<QuranTafsirSourceInfo> getSourceInfo() async => sourceInfo;
}

final _saadiSourceInfo = () {
  final spec = quranTafsirPackCatalog.singleWhere(
    (pack) => pack.resourceId == saadiTafsirId,
  );
  return QuranTafsirSourceInfo(
    distributor: spec.attribution!,
    originalPublisher: spec.author,
    translationKey: spec.resourceId,
    sourceVersion: spec.version,
    sourceVersionStatus: spec.license,
    sourceLastModified: spec.updated,
    browseUrl: spec.sourceUri!,
    sourceChecksum: spec.sha256!,
  );
}();

final class _TafsirTestRepository implements QuranRepository {
  const _TafsirTestRepository();

  @override
  Future<List<QuranSurah>> getSurahs() async => List.generate(
    114,
    (index) => QuranSurah(
      number: index + 1,
      nameArabic: index == 0 ? 'الفاتحة' : 'سورة',
      ayahCount: index == 0 ? 7 : 1,
    ),
    growable: false,
  );

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async => QuranAyah(
    key: key,
    globalIndex: key.ayahNumber,
    textUthmani: 'ٱلْحَمْدُ لِلَّهِ رَبِّ ٱلْعَـٰلَمِينَ',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sourceInfo = QuranTafsirSourceInfo(
  distributor: 'QuranEnc',
  originalPublisher: 'مجمع الملك فهد لطباعة المصحف الشريف',
  translationKey: 'arabic_moyassar',
  sourceVersion: 'test',
  sourceVersionStatus: 'test',
  sourceLastModified: 'test',
  browseUrl: 'https://quranenc.com',
  sourceChecksum: 'test',
);
