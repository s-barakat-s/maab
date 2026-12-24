import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';

final class _Downloader implements QuranTranslationDownloadClient {
  _Downloader(this.bytes);
  final List<int> bytes;
  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    await destination.writeAsBytes(bytes);
    onProgress(1);
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  test(
    'tafsir controller publishes identity failure without installation',
    () async {
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp('tafsir_controller_');
      addTearDown(() => root.delete(recursive: true));
      final bytes = [1, 2, 3];
      final spec = QuranTafsirPackSpec(
        resourceId: 'test',
        name: 'test',
        author: 'test',
        language: 'ar',
        source: 'test',
        license: 'test',
        version: '1',
        ayahCoverage: 'test',
        updated: 'test',
        approved: true,
        downloadUri: Uri.parse('https://example.invalid'),
        sizeBytes: bytes.length,
        sha256: 'incorrect',
        expectedEntries: 114,
      );
      final controller = QuranTafsirPacksController(
        store: QuranTafsirPackStore(rootProvider: () async => root),
        downloader: _Downloader(bytes),
      );
      final statuses = <TafsirPackStatus>[];
      controller.addListener(() => statuses.add(controller.statusOf(spec)));
      expect(await controller.install(spec), isFalse);
      expect(statuses, contains(TafsirPackStatus.verifying));
      expect(statuses, isNot(contains(TafsirPackStatus.installed)));
      expect(controller.statusOf(spec), TafsirPackStatus.failed);
      expect(
        (controller.failureOf(spec)!.cause! as QuranContentPackException).kind,
        QuranContentPackFailure.identity,
      );
      expect(await Directory('${root.path}/.test.staging').exists(), isFalse);
      controller.dispose();
    },
  );
  test(
    'legacy gzip pipeline installs, reopens and resolves passages',
    () async {
      final root = await Directory.systemTemp.createTemp('tafsir_pack_');
      addTearDown(() => root.delete(recursive: true));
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
                    {'text': '<p>Surah $n</p>'},
                  ],
                },
            ],
          }),
        ),
      );
      final spec = QuranTafsirPackSpec(
        resourceId: 'test',
        name: 'test',
        author: 'test',
        language: 'ar',
        source: 'test',
        license: 'test',
        version: '1',
        ayahCoverage: 'test',
        updated: 'test',
        approved: true,
        downloadUri: Uri.parse('https://example.invalid/pack'),
        sizeBytes: bytes.length,
        sha256: sha256.convert(bytes).toString(),
        expectedEntries: 114,
      );
      final store = QuranTafsirPackStore(rootProvider: () async => root);
      await store.install(spec, _Downloader(bytes), onProgress: (_) {});
      final reopened = await store.openInstalled(spec);
      expect(reopened?.textFor(const AyahKey(1, 5)), 'Surah 1');
    },
  );

  test(
    'Saadi catalog pins the Maab pack and honours hosting configuration',
    () {
      final saadi = quranTafsirPackCatalog.singleWhere(
        (p) => p.resourceId == saadiTafsirId,
      );
      expect(saadi.approved, isTrue);
      expect(saadi.canOpenInstalled, isTrue);
      expect(saadi.format, QuranTafsirPackFormat.maabSqlite);
      expect(saadi.downloadable, saadi.downloadUri != null);
    },
  );
}
