import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/presentation/quran_reading_source_selector.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_details_screen.dart';
import 'package:tasbeh/features/quran/presentation/quran_translation_download_sheet.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

void main() {
  late Directory fixtureRoot;
  late File sourceDatabase;
  late QuranTranslationPackageSpec testSpec;
  setUp(() => SharedPreferences.setMockInitialValues({}));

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

  test('opens legacy installed translation without downloading', () async {
    final testSpec = rowwadEnglishTranslation;
    final root = Directory('${fixtureRoot.path}/legacy');
    final active = Directory('${root.path}/${testSpec.key}');
    await active.create(recursive: true);
    final dbFile = await sourceDatabase.copy(
      '${active.path}/translation.sqlite',
    );
    final database = await databaseFactoryFfi.openDatabase(dbFile.path);
    await database.execute(
      'CREATE UNIQUE INDEX translations_sura_aya_uq ON translations(sura, aya)',
    );
    await database.close();
    final metadata = QuranTranslationInstallMetadata(
      key: testSpec.key,
      languageCode: testSpec.languageCode,
      title: testSpec.title,
      publisher: testSpec.publisher,
      sourceName: testSpec.sourceName,
      downloadUri: testSpec.downloadUri,
      sourceVersion: testSpec.sourceVersion,
      sourceLastUpdatedUtc: testSpec.sourceLastUpdatedUtc,
      sourceSha256: testSpec.sourceSha256,
      sourceSizeBytes: testSpec.downloadSizeBytes,
      installedSha256: await _checksum(dbFile),
      installedSizeBytes: await dbFile.length(),
      installedAtUtc: DateTime.utc(2026),
    );
    await File(
      '${active.path}/metadata.json',
    ).writeAsString(jsonEncode(metadata.toJson()));
    final downloader = _CountingFailingDownloader();
    final controller = QuranTranslationController(
      spec: rowwadEnglishDownloadTranslation,
      store: _store(root),
      downloader: downloader,
    );
    await controller.initialize();
    expect(controller.isInstalled, isTrue);
    expect(controller.metadata?.sourceVersion, testSpec.sourceVersion);
    expect(await controller.install(), isTrue);
    expect(downloader.calls, 0);
    expect(
      (await controller.getEntry(const AyahKey(1, 5)))?.translation,
      'You alone we worship, and You alone we ask for help.',
    );
    await controller.close();
  });

  test('controller publishes install stages in order', () async {
    final controller = QuranTranslationController(
      spec: testSpec,
      store: _store(Directory('${fixtureRoot.path}/states')),
      downloader: _FileDownloader(sourceDatabase),
    );
    final statuses = <QuranTranslationPackageStatus>[];
    controller.addListener(() => statuses.add(controller.status));
    expect(await controller.install(), isTrue);
    final expected = [
      QuranTranslationPackageStatus.downloading,
      QuranTranslationPackageStatus.verifying,
      QuranTranslationPackageStatus.preparing,
      QuranTranslationPackageStatus.installing,
      QuranTranslationPackageStatus.installed,
    ];
    var cursor = 0;
    for (final status in statuses) {
      if (cursor < expected.length && status == expected[cursor]) cursor++;
    }
    expect(cursor, expected.length);
    await controller.close();
  });

  testWidgets('translation download sheet displays network failure', (
    tester,
  ) async {
    final controller = QuranTranslationController(
      spec: testSpec,
      store: _store(Directory('${fixtureRoot.path}/sheet')),
      downloader: _CountingFailingDownloader(),
    );
    await tester.runAsync(controller.initialize);
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () =>
                  showQuranTranslationDownloadSheet(context, controller),
              child: const Text('Open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('Open'));
    await tester.runAsync(() async {
      await Future<void>.delayed(const Duration(milliseconds: 100));
    });
    await tester.pumpAndSettle();
    expect(find.text('تنزيل وحفظ'), findsOneWidget);
    await tester.runAsync(controller.install);
    await tester.pumpAndSettle();
    expect(controller.status, QuranTranslationPackageStatus.failed);
    expect(
      find.text('تعذر التنزيل. تحقق من الاتصال بالإنترنت ثم حاول مجددًا.'),
      findsOneWidget,
    );
    await controller.close();
  });

  test(
    'controller reports each install failure and preserves prior install',
    () async {
      final invalidDb = File('${fixtureRoot.path}/invalid-schema.sqlite');
      final db = await databaseFactoryFfi.openDatabase(invalidDb.path);
      await db.execute('CREATE TABLE unrelated (id INTEGER)');
      await db.close();
      final invalidFile = File('${fixtureRoot.path}/not-sqlite');
      await invalidFile.writeAsBytes(List.filled(200, 42));
      for (final scenario in [
        'download',
        'size',
        'hash',
        'validation',
        'preparation',
        'storage',
      ]) {
        final root = Directory('${fixtureRoot.path}/failure-$scenario');
        final store = _store(root);
        await store.install(
          testSpec,
          _FileDownloader(sourceDatabase),
          onProgress: (_) {},
        );
        var source = sourceDatabase;
        if (scenario == 'validation') source = invalidDb;
        if (scenario == 'preparation') source = invalidFile;
        final actualSize = await source.length();
        final spec = _copySpec(
          testSpec,
          size: actualSize + (scenario == 'size' ? 1 : 0),
          checksum: scenario == 'hash' ? 'bad' : await _checksum(source),
          version: 'next',
        );
        final downloader = scenario == 'download'
            ? const _FailingDownloader(FileSystemException('network failed'))
            : _FileDownloader(source);
        final controller = QuranTranslationController(
          spec: spec,
          store: store,
          downloader: downloader,
        );
        final statuses = <QuranTranslationPackageStatus>[];
        controller.addListener(() {
          statuses.add(controller.status);
          if (scenario == 'storage' &&
              controller.status == QuranTranslationPackageStatus.installing) {
            Directory(
              '${root.path}/.${spec.key}.staging',
            ).deleteSync(recursive: true);
          }
        });
        expect(await controller.install(), isFalse, reason: scenario);
        expect(
          controller.status,
          QuranTranslationPackageStatus.failed,
          reason: scenario,
        );
        expect(
          statuses,
          isNot(contains(QuranTranslationPackageStatus.installed)),
          reason: scenario,
        );
        final cause = controller.failure?.cause;
        expect(cause, isA<QuranContentPackException>(), reason: scenario);
        final expected = switch (scenario) {
          'download' => QuranContentPackFailure.download,
          'size' || 'hash' => QuranContentPackFailure.identity,
          'validation' => QuranContentPackFailure.validation,
          'preparation' => QuranContentPackFailure.preparation,
          _ => QuranContentPackFailure.storage,
        };
        expect(
          (cause! as QuranContentPackException).kind,
          expected,
          reason: scenario,
        );
        expect(
          await Directory('${root.path}/.${spec.key}.staging').exists(),
          isFalse,
          reason: scenario,
        );
        final previous = await store.openInstalled(testSpec);
        expect(previous, isNotNull, reason: scenario);
        expect(
          (await previous!.repository.getEntry(
            const AyahKey(1, 5),
          ))?.translation,
          isNotEmpty,
        );
        await previous.repository.close();
        await controller.close();
      }
    },
  );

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

  test(
    'restores a saved installed language without invoking the downloader',
    () async {
      final store = _store(Directory('${fixtureRoot.path}/restore-library'));
      final french = QuranTranslationPackageSpec(
        key: 'french_fixture',
        languageCode: 'fr',
        title: 'French fixture',
        publisher: testSpec.publisher,
        sourceName: testSpec.sourceName,
        sourceVersion: testSpec.sourceVersion,
        sourceLastUpdatedUtc: testSpec.sourceLastUpdatedUtc,
        downloadUri: testSpec.downloadUri,
        downloadSizeBytes: testSpec.downloadSizeBytes,
        sourceSha256: testSpec.sourceSha256,
        expectedAyahCounts: testSpec.expectedAyahCounts,
      );
      await store.install(
        testSpec,
        _FileDownloader(sourceDatabase),
        onProgress: (_) {},
      );
      await store.install(
        french,
        _FileDownloader(sourceDatabase),
        onProgress: (_) {},
      );
      SharedPreferences.setMockInitialValues({
        'quran.translation.selected_key': french.key,
      });
      final downloader = _CountingFailingDownloader();
      final english = QuranTranslationController(
        spec: testSpec,
        store: store,
        downloader: downloader,
      );
      addTearDown(english.close);
      final restored = await restoreQuranTranslation(
        english,
        catalog: [french],
      );
      addTearDown(restored.close);
      expect(restored.spec.key, french.key);
      expect(await restored.getEntry(const AyahKey(1, 5)), isNotNull);
      expect(downloader.calls, 0);
      await restored.remove();
      final fallback = await restoreQuranTranslation(
        english,
        catalog: [french],
      );
      expect(fallback, same(english));
      expect(fallback.isInstalled, isTrue);
      expect(downloader.calls, 0);
    },
  );

  testWidgets('translation opens the ayah before showing the library', (
    tester,
  ) async {
    final controller = (await tester.runAsync(
      () => _installedController(
        root: Directory('${fixtureRoot.path}/inline-library'),
        source: sourceDatabase,
        spec: testSpec,
      ),
    ))!;
    addTearDown(controller.close);
    await _pumpTranslationScreen(tester, controller);
    final translation = find.text(
      'You alone we worship, and You alone we ask for help.',
    );
    await _waitForTranslationWidget(tester, translation);
    expect(translation, findsOneWidget);
    expect(find.byType(BottomSheet), findsNothing);
    final selector = find.byType(QuranReadingSourceSelector);
    expect(
      tester.getTopLeft(selector).dy,
      greaterThan(tester.getBottomLeft(find.byType(UthmanicAyahText)).dy),
    );
    expect(
      tester.getBottomLeft(selector).dy,
      lessThan(tester.getTopLeft(translation).dy),
    );
    expect(
      find.descendant(of: selector, matching: find.text('الترجمة الإنجليزية')),
      findsOneWidget,
    );
    await tester.tap(selector);
    await _waitForTranslationWidget(tester, find.byType(BottomSheet));
    await tester.pumpAndSettle();
    expect(find.byType(BottomSheet), findsOneWidget);
    expect(find.text('الفرنسية'), findsOneWidget);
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

Future<void> _waitForTranslationWidget(
  WidgetTester tester,
  Finder finder,
) async {
  for (var attempt = 0; attempt < 10 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 30)),
    );
  }
  await tester.pump();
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
  String? version,
}) => QuranTranslationPackageSpec(
  key: source.key,
  languageCode: source.languageCode,
  title: source.title,
  publisher: source.publisher,
  sourceName: source.sourceName,
  sourceVersion: version ?? source.sourceVersion,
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
