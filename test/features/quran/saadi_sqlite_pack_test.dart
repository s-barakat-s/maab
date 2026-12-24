import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

final class _LocalDownloader implements QuranTranslationDownloadClient {
  _LocalDownloader(this.input);
  final File input;
  int calls = 0;
  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    calls++;
    await input.copy(destination.path);
    onProgress(1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  final catalog = quranTafsirPackCatalog.singleWhere(
    (spec) => spec.resourceId == saadiTafsirId,
  );
  final reference = <AyahKey, String>{
    for (final (index, count)
        in rowwadEnglishTranslation.expectedAyahCounts.indexed)
      for (var ayah = 1; ayah <= count; ayah++)
        AyahKey(index + 1, ayah): 'Fixture ${index + 1}:$ayah',
  };
  late Directory root;
  late File artifact;
  late QuranTafsirPackStore store;

  Future<QuranTafsirPackSpec> specFor(
    File file, {
    String? sha,
    int? size,
    String? resourceId,
  }) async => QuranTafsirPackSpec(
    resourceId: resourceId ?? catalog.resourceId,
    name: catalog.name,
    author: catalog.author,
    language: catalog.language,
    source: catalog.source,
    license: catalog.license,
    version: catalog.version,
    ayahCoverage: catalog.ayahCoverage,
    updated: catalog.updated,
    approved: true,
    format: catalog.format,
    sourceRevision: catalog.sourceRevision,
    downloadUri: Uri.parse('https://example.invalid/fixture.sqlite'),
    sizeBytes: size ?? await file.length(),
    sha256: sha ?? (await file.openRead().transform(sha256).first).toString(),
    expectedEntries: 6236,
  );

  setUp(() async {
    root = await Directory.systemTemp.createTemp('saadi_pack_');
    addTearDown(() => root.delete(recursive: true));
    SharedPreferences.setMockInitialValues({});
    store = QuranTafsirPackStore(
      rootProvider: () async => root,
      databaseFactory: databaseFactoryFfi,
    );
    artifact = File(p.join(root.path, 'fixture.sqlite'));
    final db = await databaseFactoryFfi.openDatabase(artifact.path);
    try {
      await db.execute('PRAGMA user_version = 1');
      await db.execute(
        'CREATE TABLE pack_info (resource_id TEXT, source_revision TEXT)',
      );
      await db.insert('pack_info', {
        'resource_id': saadiTafsirId,
        'source_revision': catalog.sourceRevision,
      });
      await db.execute(
        'CREATE TABLE tafsir (surah INTEGER, ayah INTEGER, text TEXT, PRIMARY KEY(surah, ayah)) WITHOUT ROWID',
      );
      final batch = db.batch();
      for (final entry in reference.entries) {
        batch.insert('tafsir', {
          'surah': entry.key.surahNumber,
          'ayah': entry.key.ayahNumber,
          'text': entry.value,
        });
      }
      await batch.commit(noResult: true);
    } finally {
      await db.close();
    }
  });

  test(
    'installs and selects Saadi, reopens offline, resolves exact keys and deletes',
    () async {
      final spec = await specFor(artifact);
      final downloader = _LocalDownloader(artifact);
      QuranTafsirPacksController controller() => QuranTafsirPacksController(
        store: store,
        downloader: downloader,
        catalog: [spec],
      );
      final first = controller();
      addTearDown(first.dispose);
      expect(await first.install(spec), isTrue);
      expect(first.statusOf(spec), TafsirPackStatus.installed);
      await first.select(saadiTafsirId);
      final second = controller();
      addTearDown(second.dispose);
      await second.initialize();
      expect(second.selectedId, saadiTafsirId);
      expect(second.isInstalled(spec), isTrue);
      expect(downloader.calls, 1);
      final installed = (await store.openInstalled(spec))!;
      final provider = QuranTafsirPackProvider(installed);
      final selectedProvider = second.providerFor(provider);
      expect(selectedProvider, isNot(same(provider)));
      final keys = [
        const AyahKey(1, 1),
        const AyahKey(2, 255),
        const AyahKey(4, 100),
        const AyahKey(112, 1),
        const AyahKey(114, 6),
      ];
      final entries = await selectedProvider.getEntries(keys);
      expect(
        entries!.map((entry) => entry.translation),
        keys.map((key) => reference[key]),
      );
      expect(await provider.getEntries([const AyahKey(1, 8)]), isNull);
      await second.remove(spec);
      expect(await store.openInstalled(spec), isNull);
      expect(second.selectedId, muyassarTafsirId);
    },
  );

  test(
    'rejects wrong size, wrong SHA, wrong resource and corrupt SQLite without activation',
    () async {
      final wrongSha = await specFor(artifact, sha: 'incorrect');
      final wrongSize = await specFor(
        artifact,
        size: (await artifact.length()) + 1,
      );
      final wrongIdentity = await specFor(
        artifact,
        resourceId: ibnKathirTafsirId,
      );
      for (final spec in [wrongSha, wrongSize, wrongIdentity]) {
        await expectLater(
          store.install(spec, _LocalDownloader(artifact), onProgress: (_) {}),
          throwsA(isA<QuranTranslationException>()),
        );
        expect(await store.openInstalled(spec), isNull);
      }
      final corrupt = await File(
        p.join(root.path, 'corrupt.sqlite'),
      ).writeAsString('not SQLite');
      final corruptSpec = await specFor(corrupt);
      await expectLater(
        store.install(
          corruptSpec,
          _LocalDownloader(corrupt),
          onProgress: (_) {},
        ),
        throwsA(isA<QuranTranslationException>()),
      );
      expect(await store.openInstalled(corruptSpec), isNull);
    },
  );

  final officialPath = Platform.environment['MAAB_SAADI_TEST_ARTIFACT'];
  final officialSource = Platform.environment['MAAB_SAADI_TEST_SOURCE'];
  if (officialPath != null && officialSource != null) {
    test(
      'official artifact matches the catalog and exact source lookup',
      () async {
        final file = File(officialPath);
        final spec = await specFor(file);
        expect(spec.sizeBytes, catalog.sizeBytes);
        expect(spec.sha256, catalog.sha256);
        final installed = await store.install(
          spec,
          _LocalDownloader(file),
          onProgress: (_) {},
        );
        final provider = QuranTafsirPackProvider(installed);
        final keys = reference.keys.toList();
        final source = await databaseFactoryFfi.openDatabase(
          officialSource,
          options: OpenDatabaseOptions(readOnly: true),
        );
        try {
          final rows = await source.query('tafsir_saadi', orderBy: 'sura, aya');
          final entries = await provider.getEntries(keys);
          expect(entries!.length, 6236);
          expect(
            entries.map((entry) => entry.translation),
            rows.map((row) => row['tafsir']),
          );
        } finally {
          await source.close();
        }
      },
    );
  }
}
