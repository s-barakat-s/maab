import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

void main() {
  late Directory fixtureRoot;
  late File sourceDatabase;
  late QuranTranslationPackageSpec testSpec;

  setUpAll(() async {
    sqfliteFfiInit();
    fixtureRoot = await Directory.systemTemp.createTemp(
      'maab_translation_test_',
    );
    sourceDatabase = File('${fixtureRoot.path}/source.sqlite');
    await _createCompleteFixture(sourceDatabase);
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
          return utf8.decode(bytes) == KfgqpcUthmanicHafsFont.assetPath
              ? ByteData.sublistView(fontBytes)
              : null;
        });
    testSpec = QuranTranslationPackageSpec(
      key: 'english_rwwad_test',
      languageCode: 'en',
      title: rowwadEnglishTranslation.title,
      publisher: rowwadEnglishTranslation.publisher,
      sourceName: rowwadEnglishTranslation.sourceName,
      sourceVersion: 'test-1',
      sourceLastUpdatedUtc: DateTime.utc(2026),
      downloadUri: Uri.parse('https://example.invalid/translation.sqlite'),
      downloadSizeBytes: await sourceDatabase.length(),
      sourceSha256: await _checksum(sourceDatabase),
      expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
    );
  });

  tearDownAll(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
    if (await fixtureRoot.exists()) {
      await fixtureRoot.delete(recursive: true);
    }
  });

  test('installs all 6236 Ayahs and reads required samples by key', () async {
    final root = Directory('${fixtureRoot.path}/complete');
    final store = _store(root);
    final metadata = await store.install(
      testSpec,
      _FileDownloader(sourceDatabase),
      onProgress: (_) {},
    );

    expect(metadata.sourceSizeBytes, await sourceDatabase.length());
    expect(metadata.installedSizeBytes, greaterThan(metadata.sourceSizeBytes));
    final installed = await store.openInstalled(testSpec);
    expect(installed, isNotNull);
    addTearDown(() => installed?.repository.close());
    expect(
      (await installed!.repository.getEntry(const AyahKey(1, 5)))?.translation,
      'You alone we worship, and You alone we ask for help.',
    );
    expect(
      (await installed.repository.getEntry(const AyahKey(2, 255)))?.footnotes,
      '[143] Preserved test footnote.',
    );
    expect(
      (await installed.repository.getEntry(const AyahKey(114, 6)))?.translation,
      'from among jinn and mankind[3].”',
    );
  });

  test('rejects corruption and removes an interrupted staging file', () async {
    final root = Directory('${fixtureRoot.path}/corrupt');
    final store = _store(root);
    final corrupt = File('${fixtureRoot.path}/corrupt.sqlite');
    await corrupt.writeAsBytes(List<int>.filled(128, 0x51));
    final corruptSpec = _copySpec(
      testSpec,
      size: await corrupt.length(),
      checksum: await _checksum(corrupt),
    );

    await expectLater(
      store.install(corruptSpec, _FileDownloader(corrupt), onProgress: (_) {}),
      throwsA(
        isA<QuranTranslationException>().having(
          (error) => error.kind,
          'kind',
          QuranTranslationFailureKind.integrity,
        ),
      ),
    );
    expect(await store.openInstalled(corruptSpec), isNull);

    await expectLater(
      store.install(
        testSpec,
        const _FailingDownloader(FileSystemException('connection interrupted')),
        onProgress: (_) {},
      ),
      throwsA(isA<QuranTranslationException>()),
    );
    expect(
      root.listSync().whereType<Directory>().any(
        (directory) => directory.path.endsWith('.staging'),
      ),
      isFalse,
    );

    await store.install(
      testSpec,
      _FileDownloader(sourceDatabase),
      onProgress: (_) {},
    );
    final retried = await store.openInstalled(testSpec);
    expect(retried, isNotNull);
    await retried?.repository.close();
  });

  test(
    'reports low storage and preserves a previously installed copy',
    () async {
      final root = Directory('${fixtureRoot.path}/low-storage');
      final store = _store(root);
      await store.install(
        testSpec,
        _FileDownloader(sourceDatabase),
        onProgress: (_) {},
      );

      await expectLater(
        store.install(
          testSpec,
          const _FailingDownloader(
            FileSystemException(
              'write failed',
              '',
              OSError('No space left on device', 28),
            ),
          ),
          onProgress: (_) {},
        ),
        throwsA(
          isA<QuranTranslationException>().having(
            (error) => error.kind,
            'kind',
            QuranTranslationFailureKind.insufficientStorage,
          ),
        ),
      );
      final installed = await store.openInstalled(testSpec);
      expect(installed, isNotNull);
      addTearDown(() => installed?.repository.close());
    },
  );

  test('relaunch stays offline, then removal and re-download work', () async {
    final root = Directory('${fixtureRoot.path}/offline');
    final store = _store(root);
    final first = QuranTranslationController(
      spec: testSpec,
      store: store,
      downloader: _FileDownloader(sourceDatabase),
    );
    expect(await first.install(), isTrue);
    await first.close();

    final offlineDownloader = _CountingFailingDownloader();
    final relaunched = QuranTranslationController(
      spec: testSpec,
      store: _store(root),
      downloader: offlineDownloader,
    );
    await relaunched.initialize();
    expect(relaunched.isInstalled, isTrue);
    expect(offlineDownloader.calls, 0);
    expect(
      (await relaunched.getEntry(const AyahKey(1, 5)))?.translation,
      isNotEmpty,
    );
    await relaunched.remove();
    expect(relaunched.isInstalled, isFalse);
    expect(await _store(root).openInstalled(testSpec), isNull);
    await relaunched.close();

    final redownload = QuranTranslationController(
      spec: testSpec,
      store: _store(root),
      downloader: _FileDownloader(sourceDatabase),
    );
    expect(await redownload.install(), isTrue);
    await redownload.close();
  });

  testWidgets('English translation text remains selectable and LTR', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: SizedBox(
            width: 220,
            child: EnglishQuranTranslationText(
              text: 'A naturally wrapping English translation sentence.',
            ),
          ),
        ),
      ),
    );

    final text = tester.widget<SelectableText>(find.byType(SelectableText));
    expect(text.textDirection, TextDirection.ltr);
    expect(text.maxLines, isNull);
  });

  testWidgets('translation footer stays fixed for short and long LTR content', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    final shortController = (await tester.runAsync(
      () => _installedController(
        root: Directory('${fixtureRoot.path}/layout-short'),
        source: sourceDatabase,
        spec: testSpec,
      ),
    ))!;
    var shortControllerClosed = false;
    addTearDown(() async {
      if (!shortControllerClosed) await shortController.close();
    });
    await _pumpTranslationScreen(tester, shortController);

    final shortPrevious = tester.getRect(find.text('الآية السابقة'));
    final shortNext = tester.getRect(find.text('الآية التالية'));
    final sourceFinder = find.text(
      'المصدر: مركز رواد الترجمة · عبر QuranEnc · الإصدار test-1',
    );
    final shortSource = tester.getRect(sourceFinder);

    // Dispose the first screen before closing its SQLite-backed controller.
    // Keeping the old controller mounted while installing the next fixture can
    // leave a pending read contending with the copy/validation operation.
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    await tester.runAsync(shortController.close);
    shortControllerClosed = true;

    final longTranslation = List.filled(
      20,
      'This is a long English translation used to verify independent scrolling.',
    ).join(' ');
    final longFootnotes = List.filled(
      12,
      '[1] This preserved footnote remains left-to-right and scrollable.',
    ).join('\n');
    final longController = (await tester.runAsync(() async {
      final longDatabase = File('${fixtureRoot.path}/long-source.sqlite');
      await sourceDatabase.copy(longDatabase.path);
      final database = await databaseFactoryFfi.openDatabase(
        longDatabase.path,
        options: OpenDatabaseOptions(singleInstance: false),
      );
      await database.update(
        'translations',
        {'translation': longTranslation, 'footnotes': longFootnotes},
        where: 'sura = ? AND aya = ?',
        whereArgs: const [1, 5],
      );
      await database.close();
      final longSpec = _copySpec(
        testSpec,
        size: await longDatabase.length(),
        checksum: await _checksum(longDatabase),
      );
      return _installedController(
        root: Directory('${fixtureRoot.path}/layout-long'),
        source: longDatabase,
        spec: longSpec,
      );
    }))!;
    addTearDown(longController.close);
    await _pumpTranslationScreen(tester, longController);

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
    final translation = tester.widget<SelectableText>(
      find.widgetWithText(SelectableText, longTranslation),
    );
    final footnotes = tester.widget<SelectableText>(
      find.widgetWithText(SelectableText, longFootnotes),
    );
    expect(translation.textDirection, TextDirection.ltr);
    expect(footnotes.textDirection, TextDirection.ltr);

    final translationTop = tester.getTopLeft(
      find.widgetWithText(SelectableText, longTranslation),
    );
    await tester.drag(find.byType(CustomScrollView), const Offset(0, -300));
    await tester.pump();
    expect(
      tester
          .getTopLeft(find.widgetWithText(SelectableText, longTranslation))
          .dy,
      lessThan(translationTop.dy),
    );
    expect(tester.getRect(find.text('الآية السابقة')).top, longPrevious.top);
    expect(tester.getRect(find.text('الآية التالية')).top, longNext.top);
  });

  testWidgets('translation navigation uses physical RTL arrow placement', (
    tester,
  ) async {
    final controller = (await tester.runAsync(
      () => _installedController(
        root: Directory('${fixtureRoot.path}/layout-arrows'),
        source: sourceDatabase,
        spec: testSpec,
      ),
    ))!;
    addTearDown(controller.close);
    await _pumpTranslationScreen(tester, controller);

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
}

Future<QuranTranslationController> _installedController({
  required Directory root,
  required File source,
  required QuranTranslationPackageSpec spec,
}) async {
  final controller = QuranTranslationController(
    spec: spec,
    store: _store(root),
    downloader: _FileDownloader(source),
  );
  if (!await controller.install()) {
    throw StateError('Unable to install the translation test fixture');
  }
  return controller;
}

Future<void> _pumpTranslationScreen(
  WidgetTester tester,
  QuranTranslationController controller,
) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: QuranTranslationDetailsScreen(
        initialAyah: const AyahKey(1, 5),
        repository: const _TranslationTestRepository(),
        translationController: controller,
      ),
    ),
  );
  // sqflite_common_ffi completes on a real isolate rather than FakeAsync's
  // clock, so give the repository read a bounded real-time turn before
  // rendering the resulting translation content.
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  for (var frame = 0; frame < 10; frame++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(find.text('الآية السابقة'), findsOneWidget);
}

QuranTranslationStore _store(Directory root) => QuranTranslationStore(
  rootProvider: () async => root,
  databaseFactory: databaseFactoryFfi,
);

Future<void> _createCompleteFixture(File file) async {
  final database = await databaseFactoryFfi.openDatabase(
    file.path,
    options: OpenDatabaseOptions(singleInstance: false),
  );
  await database.execute(
    'CREATE TABLE translations ('
    'id INTEGER NOT NULL, sura INTEGER, aya INTEGER, '
    'translation TEXT, footnotes TEXT, PRIMARY KEY(id))',
  );
  var id = 0;
  for (var surah = 1; surah <= 114; surah++) {
    final batch = database.batch();
    for (
      var ayah = 1;
      ayah <= rowwadEnglishTranslation.expectedAyahCounts[surah - 1];
      ayah++
    ) {
      id++;
      final sample = switch ((surah, ayah)) {
        (1, 5) => ('You alone we worship, and You alone we ask for help.', ''),
        (2, 255) => (
          'Allah: none has the right to be worshiped except Him[143].',
          '[143] Preserved test footnote.',
        ),
        (114, 6) => (
          'from among jinn and mankind[3].”',
          '[3] Preserved test footnote.',
        ),
        _ => ('Translation $surah:$ayah', ''),
      };
      batch.insert('translations', {
        'id': id,
        'sura': surah,
        'aya': ayah,
        'translation': sample.$1,
        'footnotes': sample.$2,
      });
    }
    await batch.commit(noResult: true);
  }
  await database.close();
}

QuranTranslationPackageSpec _copySpec(
  QuranTranslationPackageSpec source, {
  required int size,
  required String checksum,
}) => QuranTranslationPackageSpec(
  key: source.key,
  languageCode: source.languageCode,
  title: source.title,
  publisher: source.publisher,
  sourceName: source.sourceName,
  sourceVersion: source.sourceVersion,
  sourceLastUpdatedUtc: source.sourceLastUpdatedUtc,
  downloadUri: source.downloadUri,
  downloadSizeBytes: size,
  sourceSha256: checksum,
  expectedAyahCounts: source.expectedAyahCounts,
);

Future<String> _checksum(File file) =>
    file.openRead().transform(sha256).first.then((digest) => digest.toString());

final class _FileDownloader implements QuranTranslationDownloadClient {
  const _FileDownloader(this.source);

  final File source;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    await destination.parent.create(recursive: true);
    await source.openRead().pipe(destination.openWrite());
    onProgress(1);
  }
}

final class _FailingDownloader implements QuranTranslationDownloadClient {
  const _FailingDownloader(this.error);

  final Object error;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    await destination.parent.create(recursive: true);
    await destination.writeAsString('partial');
    throw error;
  }
}

final class _CountingFailingDownloader
    implements QuranTranslationDownloadClient {
  var calls = 0;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    calls++;
    throw const QuranTranslationException(
      QuranTranslationFailureKind.network,
      'Offline',
    );
  }
}

final class _TranslationTestRepository implements QuranRepository {
  const _TranslationTestRepository();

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
    textUthmani: 'إِيَّاكَ نَعۡبُدُ وَإِيَّاكَ نَسۡتَعِينُ',
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
