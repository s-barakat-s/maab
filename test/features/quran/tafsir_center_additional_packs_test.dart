import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';

final class _FixtureDownloader implements QuranTranslationDownloadClient {
  int calls = 0;
  bool truncate = false;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    expect(uri.scheme, 'file');
    calls++;
    if (truncate) {
      await destination.writeAsString('truncated fixture');
    } else {
      await File.fromUri(uri).copy(destination.path);
    }
    onProgress(1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();
  const packs = [
    (
      'mukhtasar',
      'tafsir.mukhtasar.ar',
      'QuranTafseer',
      'surahNo',
      'ayahNo',
      'Mukhtasarar',
    ),
    ('baghawi', 'tafsir.baghawi.ar', 'tafsir_baghawy', 'sura', 'aya', 'tafsir'),
    (
      'ibn-kathir',
      'tafsir.ibn_kathir.ar',
      'tafsir_katheer',
      'sura',
      'aya',
      'tafsir',
    ),
  ];
  final root = Platform.environment['MAAB_TAFSIR_CENTER_BUILD_ROOT'];
  const knownKeys = [
    AyahKey(1, 1),
    AyahKey(2, 255),
    AyahKey(18, 1),
    AyahKey(36, 1),
    AyahKey(112, 1),
    AyahKey(114, 6),
  ];

  test(
    'catalog exposes only the new Ibn Kathir and preserves the legacy storage identity',
    () {
      final ids = quranTafsirPackCatalog.map((pack) => pack.resourceId);
      for (final (_, id, _, _, _, _) in packs) {
        expect(ids, contains(id));
      }
      final legacy = legacyIbnKathirPack;
      expect(ids, isNot(contains(legacy.resourceId)));
      expect(legacy.format, QuranTafsirPackFormat.quranpediaJsonGzip);
      expect(legacy.downloadable, isFalse);
      expect(legacy.canOpenInstalled, isTrue);
      expect(legacy.sizeBytes, 8335420);
      expect(
        legacy.sha256,
        '26749df050617a92fb12e871395dcf1228a475e008d29035d71e61f75ed4f230',
      );
    },
  );

  for (final (folder, id, table, surah, ayah, text) in packs) {
    test(
      '$id installs from local artifact, reopens, matches source and deletes',
      () async {
        SharedPreferences.setMockInitialValues({});
        final temporary = await Directory.systemTemp.createTemp(
          'maab_tafsir_pack_',
        );
        addTearDown(() => temporary.delete(recursive: true));
        final packRoot = p.join(root!, folder);
        final manifest =
            jsonDecode(
                  await File(
                    p.join(packRoot, '$id-v1-manifest.json'),
                  ).readAsString(),
                )
                as Map<String, dynamic>;
        expect(manifest['resourceId'], id);
        expect(manifest['schemaVersion'], 1);
        expect(
          manifest['sourceVersion'],
          'dbbfa77518a724a10e72d8d7fd48d2d36a50fa9e',
        );
        final artifact = File(p.join(packRoot, manifest['artifact'] as String));
        final production = quranTafsirPackCatalog.singleWhere(
          (spec) => spec.resourceId == id,
        );
        expect(production.sha256, manifest['sha256']);
        expect(production.sizeBytes, manifest['downloadSizeBytes']);
        expect(production.bookTitle, manifest['title']);
        expect(production.author, manifest['author']);
        final spec = QuranTafsirPackSpec(
          resourceId: id,
          name: manifest['title'] as String,
          author: manifest['author'] as String,
          language: manifest['languageCode'] as String,
          source: manifest['sourceName'] as String,
          license: manifest['license'] as String,
          version: manifest['packVersion'] as String,
          ayahCoverage: '6236',
          updated: manifest['sourceRevisionDate'] as String,
          approved: true,
          downloadUri: artifact.absolute.uri,
          sizeBytes: manifest['downloadSizeBytes'] as int,
          sha256: manifest['sha256'] as String,
          expectedEntries: manifest['ayahCount'] as int,
          format: QuranTafsirPackFormat.maabSqlite,
          sourceRevision: manifest['sourceVersion'] as String,
        );
        final downloader = _FixtureDownloader();
        final isUpgrade = id == ibnKathirTafsirId;
        var legacySpec = legacyIbnKathirPack;
        File? legacyFile;
        if (isUpgrade) {
          final bytes = gzip.encode(
            utf8.encode(
              jsonEncode({
                'license': {},
                'book': {},
                'ayahs': [
                  for (var n = 1; n <= 114; n++)
                    {
                      'surah': n,
                      'ayah': 1,
                      'content': [
                        {'text': 'Legacy fixture $n'},
                      ],
                    },
                ],
              }),
            ),
          );
          legacySpec = QuranTafsirPackSpec(
            resourceId: legacyIbnKathirPack.resourceId,
            name: legacyIbnKathirPack.name,
            author: legacyIbnKathirPack.author,
            language: 'ar',
            source: legacyIbnKathirPack.source,
            license: legacyIbnKathirPack.license,
            version: legacyIbnKathirPack.version,
            ayahCoverage: '114 fixture passages',
            updated: legacyIbnKathirPack.updated,
            approved: true,
            sizeBytes: bytes.length,
            sha256: sha256.convert(bytes).toString(),
            expectedEntries: 114,
          );
          final oldPath = Directory(
            p.join(temporary.path, legacySpec.resourceId),
          );
          await oldPath.create();
          legacyFile = await File(
            p.join(oldPath.path, 'pack.json.gz'),
          ).writeAsBytes(bytes);
          await File(p.join(oldPath.path, 'metadata.json')).writeAsString(
            jsonEncode({
              'schema_version': 1,
              'resource_id': legacySpec.resourceId,
              'size_bytes': legacySpec.sizeBytes,
              'sha256': legacySpec.sha256,
            }),
          );
          SharedPreferences.setMockInitialValues({
            'quran.tafsir.selected_id': legacySpec.resourceId,
          });
        }
        QuranTafsirPackStore makeStore() => QuranTafsirPackStore(
          rootProvider: () async => temporary,
          databaseFactory: databaseFactoryFfi,
        );
        QuranTafsirPacksController makeController(QuranTafsirPackStore store) {
          final controller = QuranTafsirPacksController(
            store: store,
            downloader: downloader,
            catalog: [spec],
            legacyIbnKathirSpec: legacySpec,
          );
          addTearDown(controller.dispose);
          return controller;
        }

        final first = makeController(makeStore());
        final fallback = QuranEncMuyassarTafsirProvider();
        if (isUpgrade) {
          await first.initialize();
          expect(first.hasLegacyIbnKathir, isTrue);
          expect(first.selectedId, ibnKathirTafsirId);
          expect(downloader.calls, 0);
          Future<String?> legacyText() async =>
              (await first.providerFor(fallback).getEntries([
                const AyahKey(1, 5),
              ]))?.single.translation;
          expect(await legacyText(), 'Legacy fixture 1');
          downloader.truncate = true;
          expect(await first.install(spec), isFalse);
          expect(await legacyText(), 'Legacy fixture 1');
          expect(await legacyFile!.exists(), isTrue);
          downloader.truncate = false;
        }
        expect(
          await first.install(spec),
          isTrue,
          reason: first.failureOf(spec)?.toString(),
        );
        expect(first.statusOf(spec), TafsirPackStatus.installed);
        if (isUpgrade) {
          expect(first.hasLegacyIbnKathir, isFalse);
          final preferences = await SharedPreferences.getInstance();
          expect(preferences.getString('quran.tafsir.selected_id'), id);
          expect(await legacyFile!.exists(), isTrue);
        } else {
          await first.select(id);
        }

        final reopenedStore = makeStore();
        final reopened = makeController(reopenedStore);
        await reopened.initialize();
        expect(reopened.isInstalled(spec), isTrue);
        expect(reopened.selectedId, id);
        expect(downloader.calls, isUpgrade ? 2 : 1);
        final provider = reopened.providerFor(fallback);
        expect(provider, isA<QuranTafsirPackProvider>());

        final source = await databaseFactoryFfi.openDatabase(
          p.join(root, 'quran.db'),
          options: OpenDatabaseOptions(readOnly: true),
        );
        final expected = <AyahKey, String>{};
        try {
          final rows = await source.query(
            table,
            columns: [surah, ayah, text],
            orderBy: '$surah, $ayah',
          );
          for (final row in rows) {
            final raw = row[text] as String;
            expected[AyahKey(
              row[surah] as int,
              row[ayah] as int,
            )] = folder == 'ibn-kathir'
                ? raw
                      .replaceAll('<br>', '\n')
                      .replaceAll('&nbsp;', '\u00a0')
                      .replaceFirst(RegExp(r'</div>(?=\s*$)'), '')
                : raw;
          }
        } finally {
          await source.close();
        }
        expect(expected.length, 6236);
        final actual = (await provider.getEntries(expected.keys.toList()))!;
        expect(actual.map((entry) => entry.key), orderedEquals(expected.keys));
        expect(
          actual.map((entry) => entry.translation),
          orderedEquals(expected.values),
        );
        final samples = (await provider.getEntries(knownKeys))!;
        expect(
          samples.map((entry) => entry.translation),
          orderedEquals(knownKeys.map((key) => expected[key])),
        );
        await reopened.remove(spec);
        expect(reopened.statusOf(spec), TafsirPackStatus.notInstalled);
        expect(reopened.providerFor(fallback), same(fallback));
        expect(await reopenedStore.openInstalled(spec), isNull);
        expect(downloader.calls, isUpgrade ? 2 : 1);
        if (isUpgrade) {
          expect(await legacyFile!.exists(), isFalse);
          final afterDelete = makeController(makeStore());
          await afterDelete.initialize();
          expect(afterDelete.hasLegacyIbnKathir, isFalse);
        }
      },
      skip: root == null
          ? 'Build the official local packs and set MAAB_TAFSIR_CENTER_BUILD_ROOT.'
          : false,
    );
  }
}
