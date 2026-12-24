import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/translation/quran_translation_controller.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation_catalog.dart';

final class _CachedDownload implements QuranTranslationDownloadClient {
  _CachedDownload(this.source);
  final File source;
  int calls = 0;

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    expect(uri.pathSegments.last, p.basename(source.path));
    calls++;
    await source.copy(destination.path);
    onProgress(1);
  }
}

void main() {
  sqfliteFfiInit();
  test(
    'launch catalog pins unique QuranEnc SQLite identities, directions and coverage',
    () {
      final specs = [
        rowwadEnglishDownloadTranslation,
        ...additionalQuranTranslations,
      ];
      expect(specs.map((s) => s.key), [
        'english_rwwad',
        'french_rashid',
        'german_rwwad',
        'spanish_garcia',
        'portuguese_nasr',
        'turkish_rwwad',
        'urdu_junagarhi',
        'persian_ih',
        'indonesian_affairs',
        'bengali_rwwad',
        'hindi_omari',
        'chinese_suliman',
        'swahili_rwwad',
        'dutch_center',
      ]);
      expect(
        specs.where((spec) => spec.isRtl).map((spec) => spec.languageCode),
        ['ur', 'fa'],
      );
      for (final spec in specs) {
        expect(spec.languageCode, matches(r'^[a-z]{2}$'));
        expect(spec.downloadUri.scheme, 'https');
        expect(spec.downloadUri.host, 'quranenc.com');
        expect(spec.downloadUri.pathSegments.last, '${spec.key}.sqlite');
        expect(spec.downloadSizeBytes, greaterThan(0));
        expect(spec.sourceSha256, matches(r'^[0-9a-f]{64}$'));
        expect(spec.publisher, isNotEmpty);
        expect(spec.expectedAyahCount, 6236);
      }
    },
  );

  final cache = Platform.environment['MAAB_QURANENC_SQLITE_CACHE'];
  for (final key in [
    'english_rwwad',
    'french_rashid',
    'urdu_junagarhi',
    'chinese_suliman',
  ]) {
    test(
      '$key opens, preserves source text and footnotes, restarts and deletes',
      () async {
        final spec = key == 'english_rwwad'
            ? rowwadEnglishDownloadTranslation
            : additionalQuranTranslations.singleWhere(
                (spec) => spec.key == key,
              );
        final file = File(p.join(cache!, '$key.sqlite'));
        final root = await Directory.systemTemp.createTemp(
          'maab_translation_library_',
        );
        addTearDown(() => root.delete(recursive: true));
        final downloader = _CachedDownload(file);
        final store = QuranTranslationStore(
          rootProvider: () async => root,
          databaseFactory: databaseFactoryFfi,
        );
        QuranTranslationController controller() => QuranTranslationController(
          spec: spec,
          store: store,
          downloader: downloader,
        );

        final source = await databaseFactoryFfi.openDatabase(
          file.path,
          options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
        );
        final Map<String, Object?> sample;
        try {
          final notes = await source.query(
            'translations',
            where: "length(footnotes) > 0",
            limit: 1,
          );
          sample = notes.isNotEmpty
              ? notes.single
              : (await source.query(
                  'translations',
                  where: 'sura = 2 AND aya = 255',
                )).single;
        } finally {
          await source.close();
        }
        final ayah = AyahKey(sample['sura']! as int, sample['aya']! as int);
        final first = controller();
        try {
          expect(await first.install(), isTrue);
          expect(first.isInstalled, isTrue);
          final entry = await first.getEntry(ayah);
          expect(entry?.translation, sample['translation']);
          expect(entry?.footnotes, sample['footnotes']);
        } finally {
          await first.close();
        }
        final reopened = controller();
        addTearDown(reopened.close);
        await reopened.initialize();
        expect(reopened.isInstalled, isTrue);
        expect(downloader.calls, 1);
        expect(
          (await reopened.getEntry(ayah))?.translation,
          sample['translation'],
        );
        await reopened.remove();
        expect(await store.openInstalled(spec), isNull);
      },
      skip: cache == null
          ? 'Set MAAB_QURANENC_SQLITE_CACHE to the verified local cache.'
          : false,
    );
  }
}
