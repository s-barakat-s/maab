import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_packs_controller.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/tafsir/quran_tafsir_pack_store.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';

final class _LiveHttp extends HttpOverrides {}

final class _OfflineHttp extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => throw StateError(
    'Offline verification attempted to create an HTTP client',
  );
}

final class _ObservedDownloader implements QuranTranslationDownloadClient {
  final requested = <Uri>[];

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) {
    requested.add(uri);
    return const HttpQuranTranslationDownloadClient().download(
      uri,
      destination,
      onProgress: onProgress,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test(
    'R2 library installs, switches, persists and deletes packs independently',
    () async {
      sqfliteFfiInit();
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp('maab_tafsir_r2_');
      addTearDown(() => root.delete(recursive: true));
      final downloader = _ObservedDownloader();
      final specs = quranTafsirPackCatalog;
      const keys = [
        AyahKey(1, 1),
        AyahKey(2, 255),
        AyahKey(18, 1),
        AyahKey(36, 1),
        AyahKey(112, 1),
        AyahKey(114, 6),
      ];
      final fallback = QuranEncMuyassarTafsirProvider();
      QuranTafsirPacksController controller() {
        final result = QuranTafsirPacksController(
          store: QuranTafsirPackStore(
            rootProvider: () async => root,
            databaseFactory: databaseFactoryFfi,
          ),
          downloader: downloader,
        );
        addTearDown(result.dispose);
        return result;
      }

      Future<List<String>> read(
        QuranTafsirPacksController packs,
        QuranTafsirPackSpec spec,
      ) async {
        await packs.select(spec.resourceId);
        final provider = packs.providerFor(fallback);
        expect(
          (await provider.getSourceInfo()).translationKey,
          spec.resourceId,
        );
        final entries = (await provider.getEntries(keys))!;
        expect(entries.map((entry) => entry.key), keys);
        final texts = entries.map((entry) => entry.translation).toList();
        expect(texts.every((text) => text.trim().isNotEmpty), isTrue);
        return texts;
      }

      Future<void> install(
        QuranTafsirPacksController packs,
        QuranTafsirPackSpec spec,
      ) async {
        final states = <TafsirPackStatus>[];
        void observe() {
          final state = packs.statusOf(spec);
          if (states.isEmpty || states.last != state) states.add(state);
        }

        packs.addListener(observe);
        try {
          final result = await HttpOverrides.runWithHttpOverrides(
            () => packs.install(spec),
            _LiveHttp(),
          );
          expect(
            result,
            isTrue,
            reason: '${spec.resourceId}: ${packs.failureOf(spec)?.cause}',
          );
        } finally {
          packs.removeListener(observe);
        }
        expect(states, [
          TafsirPackStatus.downloading,
          TafsirPackStatus.verifying,
          TafsirPackStatus.preparing,
          TafsirPackStatus.installing,
          TafsirPackStatus.installed,
        ]);
      }

      expect(specs.map((spec) => spec.resourceId), [
        'tafsir.mukhtasar.ar',
        saadiTafsirId,
        'tafsir.baghawi.ar',
        ibnKathirTafsirId,
      ]);
      final first = controller();
      await first.initialize();
      for (final spec in specs) {
        await install(first, spec);
      }
      final texts = <String, List<String>>{};
      final reopened = controller();
      await HttpOverrides.runWithHttpOverrides(() async {
        for (final spec in specs) {
          texts[spec.resourceId] = await read(first, spec);
        }
        expect(
          texts.values.map((values) => values.first).toSet(),
          hasLength(4),
        );
        await reopened.initialize();
        expect(reopened.selectedId, ibnKathirTafsirId);
        expect(specs.every(reopened.isInstalled), isTrue);
        for (final spec in specs.reversed) {
          expect(await read(reopened, spec), texts[spec.resourceId]);
        }
        expect(downloader.requested, specs.map((spec) => spec.downloadUri));
        final remaining = specs.toSet();
        for (final spec in specs) {
          await reopened.remove(spec);
          remaining.remove(spec);
          expect(reopened.statusOf(spec), TafsirPackStatus.notInstalled);
          expect(spec.downloadable, isTrue);
          expect(specs.where(reopened.isInstalled).toSet(), remaining);
        }
      }, _OfflineHttp());
      final baghawi = specs.singleWhere(
        (spec) => spec.resourceId == 'tafsir.baghawi.ar',
      );
      await install(reopened, baghawi);
      expect(
        await HttpOverrides.runWithHttpOverrides(
          () => read(reopened, baghawi),
          _OfflineHttp(),
        ),
        texts[baghawi.resourceId],
      );
      expect(downloader.requested, [
        ...specs.map((spec) => spec.downloadUri),
        baghawi.downloadUri,
      ]);
    },
    skip: Platform.environment['MAAB_TEST_LIVE_TAFSIR_R2'] != '1',
    timeout: const Timeout(Duration(minutes: 5)),
  );

  test(
    'R2 Saadi installs, survives offline restart and redownloads after delete',
    () async {
      sqfliteFfiInit();
      SharedPreferences.setMockInitialValues({});
      final root = await Directory.systemTemp.createTemp('maab_saadi_r2_');
      addTearDown(() => root.delete(recursive: true));
      final spec = quranTafsirPackCatalog.singleWhere(
        (pack) => pack.resourceId == saadiTafsirId,
      );
      expect(spec.downloadable, isTrue);
      expect(
        spec.downloadUri.toString(),
        'https://pub-df0b4fb6aa354e23bd61003b73dbdf77.r2.dev/tafsir.saadi.ar-v2.sqlite',
      );
      const keys = [
        AyahKey(1, 1),
        AyahKey(2, 255),
        AyahKey(18, 1),
        AyahKey(112, 1),
        AyahKey(114, 6),
      ];
      final downloader = _ObservedDownloader();
      final muyassar = QuranEncMuyassarTafsirProvider();
      QuranTafsirPackStore newStore() => QuranTafsirPackStore(
        rootProvider: () async => root,
        databaseFactory: databaseFactoryFfi,
      );
      QuranTafsirPacksController newController(QuranTafsirPackStore store) {
        final controller = QuranTafsirPacksController(
          store: store,
          downloader: downloader,
        );
        addTearDown(controller.dispose);
        return controller;
      }

      Future<void> install(QuranTafsirPacksController controller) async {
        await controller.initialize();
        final states = <TafsirPackStatus>[];
        var sawCompleteBytesBeforeInstall = false;
        void observe() {
          final status = controller.statusOf(spec);
          if (states.isEmpty || states.last != status) states.add(status);
          if (status == TafsirPackStatus.downloading &&
              controller.progressOf(spec) == 1) {
            sawCompleteBytesBeforeInstall = true;
            expect(controller.isInstalled(spec), isFalse);
          }
        }

        controller.addListener(observe);
        try {
          final success = await HttpOverrides.runWithHttpOverrides(
            () => controller.install(spec),
            _LiveHttp(),
          );
          final failure = controller.failureOf(spec);
          expect(success, isTrue, reason: '$failure | ${failure?.cause}');
        } finally {
          controller.removeListener(observe);
        }
        expect(sawCompleteBytesBeforeInstall, isTrue);
        expect(states, [
          TafsirPackStatus.downloading,
          TafsirPackStatus.verifying,
          TafsirPackStatus.preparing,
          TafsirPackStatus.installing,
          TafsirPackStatus.installed,
        ]);
      }

      Future<List<String>> readSaadi(
        QuranTafsirPacksController controller,
      ) async {
        final provider = controller.providerFor(muyassar);
        expect(provider, isA<QuranTafsirPackProvider>());
        expect((await provider.getSourceInfo()).distributor, spec.attribution);
        final entries = (await provider.getEntries(keys))!;
        expect(entries.map((entry) => entry.key), keys);
        final texts = entries.map((entry) => entry.translation).toList();
        expect(texts.every((text) => text.trim().isNotEmpty), isTrue);
        return texts;
      }

      final first = newController(newStore());
      await install(first);
      final reopenedStore = newStore();
      final reopened = newController(reopenedStore);
      final originalTexts = await HttpOverrides.runWithHttpOverrides(() async {
        await first.select(saadiTafsirId);
        final texts = await readSaadi(first);
        await reopened.initialize();
        expect(reopened.isInstalled(spec), isTrue);
        expect(reopened.selectedId, saadiTafsirId);
        expect(await readSaadi(reopened), texts);
        expect(downloader.requested, [spec.downloadUri]);
        await reopened.remove(spec);
        expect(reopened.statusOf(spec), TafsirPackStatus.notInstalled);
        expect(reopened.providerFor(muyassar), same(muyassar));
        expect(await reopenedStore.openInstalled(spec), isNull);
        return texts;
      }, _OfflineHttp());

      await install(reopened);
      await HttpOverrides.runWithHttpOverrides(() async {
        await reopened.select(saadiTafsirId);
        expect(await readSaadi(reopened), originalTexts);
      }, _OfflineHttp());
      expect(downloader.requested, [spec.downloadUri, spec.downloadUri]);
    },
    skip: Platform.environment['MAAB_TEST_LIVE_SAADI_R2'] != '1',
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
