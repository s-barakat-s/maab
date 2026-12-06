import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_owner.dart';
import 'package:tasbeh/features/quran/data/quran_core_store.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

import '../../../tool/quran/build_quran_core.dart';

void main() {
  late Directory temporary;
  late File databaseFile;
  late QuranCoreArtifact artifact;

  setUpAll(() async {
    sqfliteFfiInit();
    temporary = await Directory.systemTemp.createTemp(
      'maab_quran_core_lifecycle_',
    );
    final source = File('${temporary.path}/lifecycle_source.json');
    final decoded =
        jsonDecode(
              await File(
                'test/features/quran/fixtures/synthetic_quran_core.json',
              ).readAsString(),
            )
            as Map<String, dynamic>;
    final metadata = decoded['metadata'] as Map<String, dynamic>;
    metadata['expected_surah_count'] = 4;
    metadata['expected_ayah_count'] = 5;
    (decoded['surahs'] as List<dynamic>).addAll([
      {'number': 3, 'name_arabic': 'SYNTHETIC-SURAH-THREE', 'ayah_count': 1},
      {'number': 4, 'name_arabic': 'SYNTHETIC-AN-NISA', 'ayah_count': 1},
    ]);
    (decoded['ayahs'] as List<dynamic>).addAll([
      {
        'surah_number': 3,
        'ayah_number': 1,
        'global_index': 4,
        'text_uthmani': 'SYNTHETIC SURAH THREE',
        'text_search': 'synthetic surah three',
      },
      {
        'surah_number': 4,
        'ayah_number': 1,
        'global_index': 5,
        'text_uthmani': 'SYNTHETIC SURAH FOUR',
        'text_search': 'synthetic surah four',
      },
    ]);
    await source.writeAsString(jsonEncode(decoded));
    databaseFile = File('${temporary.path}/quran_core.db');
    final build = await buildQuranCore(
      sourceFile: source,
      outputDatabase: databaseFile,
      outputManifest: File('${temporary.path}/manifest.json'),
      allowSyntheticTestFixture: true,
    );
    artifact = QuranCoreArtifact(
      assetPath: 'unused',
      sha256Checksum: build.databaseChecksum,
      contentVersion: 'lifecycle-test',
    );
  });

  tearDownAll(() => temporary.delete(recursive: true));

  QuranRuntimeOwner<_CoreRuntime> createOwner({
    Future<void>? initializationGate,
    bool failFirst = false,
  }) {
    var attempts = 0;
    return QuranRuntimeOwner<_CoreRuntime>(
      create: () async {
        attempts++;
        if (initializationGate != null) await initializationGate;
        if (failFirst && attempts == 1) {
          throw StateError('intentional initialization failure');
        }
        return _CoreRuntime.open(databaseFile, artifact);
      },
      dispose: (runtime) => runtime.close(),
    );
  }

  test(
    'concurrent consumers share one initialized Quran Core handle',
    () async {
      final owner = createOwner();
      addTearDown(owner.shutdown);

      final runtimes = await Future.wait([
        for (var index = 0; index < 20; index++) owner.open(),
      ]);

      expect(
        runtimes.every((runtime) => identical(runtime, runtimes.first)),
        isTrue,
      );
      expect((await runtimes.first.repository.getSurah(4))?.number, 4);
    },
  );

  test(
    'screen-specific disposal cannot close the application runtime',
    () async {
      final owner = createOwner();
      addTearDown(owner.shutdown);

      final indexConsumer = await owner.open();
      final readerConsumer = await owner.open();
      expect(identical(indexConsumer, readerConsumer), isTrue);

      // A route consumer is discarded without owning or closing the runtime.
      expect((await indexConsumer.repository.getSurah(1))?.number, 1);
      expect((await readerConsumer.repository.getSurah(4))?.number, 4);
    },
  );

  test('Home to Quran to Home to Quran reuses a live repository', () async {
    final owner = createOwner();
    addTearDown(owner.shutdown);

    final firstVisit = await owner.open();
    expect((await firstVisit.repository.getSurah(2))?.number, 2);
    final secondVisit = await owner.open();
    expect(identical(firstVisit, secondVisit), isTrue);
    expect((await secondVisit.repository.getSurah(4))?.number, 4);
  });

  test('rapid repeated navigation keeps all shared queries valid', () async {
    final owner = createOwner();
    addTearDown(owner.shutdown);
    final runtime = await owner.open();

    final results = await Future.wait([
      for (var index = 0; index < 30; index++)
        runtime.repository.getSurah(switch (index % 3) {
          0 => 1,
          1 => 2,
          _ => 4,
        }),
    ]);
    expect(results.whereType<Object>(), hasLength(30));
  });

  test('shutdown waits for pending initialization before closing', () async {
    final gate = Completer<void>();
    final owner = createOwner(initializationGate: gate.future);
    final pending = owner.open();
    final secondConsumer = owner.open();
    final shutdown = owner.shutdown();
    gate.complete();

    final initialized = await pending;
    expect(identical(initialized, await secondConsumer), isTrue);
    await shutdown;
    expect(
      initialized.repository.getSurah(4),
      throwsA(isA<DatabaseException>()),
    );

    final reopened = await owner.open();
    addTearDown(owner.shutdown);
    expect(identical(reopened, initialized), isFalse);
    expect((await reopened.repository.getSurah(4))?.number, 4);
  });

  test('legitimate initialization failure is not cached', () async {
    final owner = createOwner(failFirst: true);
    addTearDown(owner.shutdown);

    await expectLater(owner.open(), throwsStateError);
    final recovered = await owner.open();
    expect((await recovered.repository.getSurah(4))?.number, 4);
  });

  test('explicit shutdown never reuses the stale closed repository', () async {
    final owner = createOwner();
    final first = await owner.open();
    await owner.shutdown();
    await expectLater(
      first.repository.getSurah(4),
      throwsA(isA<DatabaseException>()),
    );

    final second = await owner.open();
    addTearDown(owner.shutdown);
    expect(identical(first, second), isFalse);
    expect((await second.repository.getSurah(4))?.number, 4);
  });

  test('QuranCoreStore concurrent initialization opens only once', () async {
    final installer = _CountingFileInstaller(databaseFile);
    final store = QuranCoreStore(
      installer: installer,
      databaseFactory: databaseFactoryFfi,
    );
    addTearDown(store.close);

    final repositories = await Future.wait([
      for (var index = 0; index < 12; index++) store.initialize(artifact),
    ]);
    expect(installer.calls, 1);
    expect(
      repositories.every(
        (repository) => identical(repository, repositories.first),
      ),
      isTrue,
    );
  });

  test('QuranCoreStore retries after an installer failure', () async {
    final installer = _CountingFileInstaller(databaseFile, failFirst: true);
    final store = QuranCoreStore(
      installer: installer,
      databaseFactory: databaseFactoryFfi,
    );
    addTearDown(store.close);

    await expectLater(store.initialize(artifact), throwsStateError);
    final repository = await store.initialize(artifact);
    expect(installer.calls, 2);
    expect((await repository.getSurah(4))?.number, 4);
  });

  test(
    'QuranCoreStore close coordinates with pending initialization',
    () async {
      final gate = Completer<void>();
      final installer = _CountingFileInstaller(databaseFile, gate: gate.future);
      final store = QuranCoreStore(
        installer: installer,
        databaseFactory: databaseFactoryFfi,
      );
      final pending = store.initialize(artifact);
      final closing = store.close();
      gate.complete();
      final staleRepository = await pending;
      await closing;
      await expectLater(
        staleRepository.getSurah(4),
        throwsA(isA<DatabaseException>()),
      );

      final reopened = await store.initialize(artifact);
      addTearDown(store.close);
      expect((await reopened.getSurah(4))?.number, 4);
      expect(installer.calls, 2);
    },
  );
}

final class _CoreRuntime {
  const _CoreRuntime(this.store, this.repository);

  final QuranCoreStore store;
  final QuranRepository repository;

  static Future<_CoreRuntime> open(
    File databaseFile,
    QuranCoreArtifact artifact,
  ) async {
    final store = QuranCoreStore(
      installer: _FileInstaller(databaseFile),
      databaseFactory: databaseFactoryFfi,
    );
    return _CoreRuntime(store, await store.initialize(artifact));
  }

  Future<void> close() => store.close();
}

final class _FileInstaller implements QuranCoreInstaller {
  const _FileInstaller(this.file);

  final File file;

  @override
  Future<File> install(QuranCoreArtifact artifact) async => file;
}

final class _CountingFileInstaller implements QuranCoreInstaller {
  _CountingFileInstaller(this.file, {this.failFirst = false, this.gate});

  final File file;
  final bool failFirst;
  final Future<void>? gate;
  int calls = 0;

  @override
  Future<File> install(QuranCoreArtifact artifact) async {
    calls++;
    if (gate != null) await gate;
    if (failFirst && calls == 1) {
      throw StateError('intentional installer failure');
    }
    return file;
  }
}
