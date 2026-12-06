import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/application/text/quran_text_mode_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/data/sqflite_quran_repository.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/mushaf/mushaf_models.dart';
import 'package:tasbeh/features/quran/domain/navigation/quran_navigation.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_reader_screen.dart';

import '../../../tool/quran/build_quran_core.dart';

void main() {
  late Directory temporary;
  late Database database;
  late SqfliteQuranRepository repository;

  setUpAll(() async {
    sqfliteFfiInit();
    temporary = await Directory.systemTemp.createTemp('maab_quran_text_');
    final file = File('${temporary.path}/core.db');
    await buildQuranCore(
      sourceFile: File(
        'test/features/quran/fixtures/synthetic_quran_core.json',
      ),
      outputDatabase: file,
      outputManifest: File('${temporary.path}/manifest.json'),
      allowSyntheticTestFixture: true,
    );
    database = await databaseFactoryFfi.openDatabase(
      file.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    repository = SqfliteQuranRepository(database);
  });

  tearDownAll(() async {
    await database.close();
    await temporary.delete(recursive: true);
  });

  test('loads canonical display text in deterministic Ayah order', () async {
    final controller = QuranTextModeController(repository);
    await controller.loadSurah(1);
    expect(controller.ayahs.map((ayah) => ayah.key), const [
      AyahKey(1, 1),
      AyahKey(1, 2),
    ]);
    expect(controller.ayahs.last.textUthmani, 'SYNTHETIC TOKEN B');
    expect(controller.surah?.number, 1);
    controller.dispose();
  });

  test('preserves semantic scroll target and selection identity', () async {
    final controller = QuranTextModeController(repository);
    await controller.loadSurah(1, target: const AyahKey(1, 2));
    expect(controller.scrollTarget, const AyahKey(1, 2));
    expect(controller.scrollTargetIndex, 1);
    expect(controller.selectedAyah, const AyahKey(1, 2));
    controller.selectAyah(const AyahKey(1, 1));
    expect(controller.selectedAyah, const AyahKey(1, 1));
    controller.dispose();
  });

  test('enforces Surah boundaries and rejects missing targets', () async {
    final controller = QuranTextModeController(repository);
    await expectLater(
      controller.loadSurah(1, target: const AyahKey(2, 1)),
      throwsArgumentError,
    );
    await expectLater(
      controller.loadSurah(1, target: const AyahKey(1, 99)),
      throwsStateError,
    );
    controller.dispose();
  });

  testWidgets('Text Mode opens on the requested semantic Ayah', (tester) async {
    final target = QuranNavigationTarget(
      ayahKey: const AyahKey(1, 2),
      pageKey: MushafPageKey(MushafEditionId('synthetic-edition'), 2),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: QuranReaderScreen(
            repository: const _TextFixtureRepository(),
            target: target,
            initialMode: QuranReadingMode.text,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('SYNTHETIC TOKEN B'), findsOneWidget);
    expect(find.text('النص'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('selected Ayah Listen action starts the exact semantic Ayah', (
    tester,
  ) async {
    final action = _FakeAudioAction();
    final target = QuranNavigationTarget(
      ayahKey: AyahKey(1, 2),
      pageKey: MushafPageKey(MushafEditionId('synthetic-edition'), 2),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: QuranReaderScreen(
            repository: const _TextFixtureRepository(),
            target: target,
            audioAction: action,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    await tester.tap(find.byKey(const ValueKey('quran-listen-1:2')));
    await tester.pump();

    expect(action.requested, const AyahKey(1, 2));
    expect(find.text('استماع'), findsOneWidget);
  });

  testWidgets('Listen action shows bounded loading and clear inline error', (
    tester,
  ) async {
    final action = _FakeAudioAction()..loadingAyah = const AyahKey(1, 2);
    final target = QuranNavigationTarget(
      ayahKey: AyahKey(1, 2),
      pageKey: MushafPageKey(MushafEditionId('synthetic-edition'), 2),
    );
    await tester.pumpWidget(
      MaterialApp(
        theme: buildRafiqiTheme(
          palette: RafiqiPalette.rafiqi,
          brightness: Brightness.light,
        ),
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: QuranReaderScreen(
            repository: const _TextFixtureRepository(),
            target: target,
            audioAction: action,
          ),
        ),
      ),
    );
    for (
      var attempt = 0;
      attempt < 10 && find.text('جارٍ تحميل التلاوة…').evaluate().isEmpty;
      attempt++
    ) {
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(find.text('جارٍ تحميل التلاوة…'), findsOneWidget);

    action
      ..loadingAyah = null
      ..errorAyah = const AyahKey(1, 2)
      ..errorMessage = 'التلاوة غير متاحة دون اتصال.'
      ..publish();
    await tester.pump();

    expect(find.text('التلاوة غير متاحة دون اتصال.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  test('release configuration disables the prototype audio entry point', () {
    expect(quranPrototypeAudioEnabled(isReleaseMode: true), isFalse);
    expect(
      quranPrototypeAudioEnabled(isReleaseMode: true, privateQuranQa: true),
      isTrue,
    );
    expect(quranPrototypeAudioEnabled(isReleaseMode: false), isTrue);
  });
}

final class _FakeAudioAction extends ChangeNotifier
    implements QuranAyahAudioAction {
  AyahKey? requested;
  QuranRepository? _repository;
  @override
  AyahKey? loadingAyah;
  @override
  AyahKey? errorAyah;
  @override
  String? errorMessage;

  @override
  int get preparationTotalCount => 1;

  @override
  int get preparationReadyCount => loadingAyah == null ? 1 : 0;

  @override
  int get preparationReceivedBytes => 0;

  @override
  void cancelDownload() {
    loadingAyah = null;
    notifyListeners();
  }

  @override
  Future<bool> playAyah(QuranRepository repository, AyahKey ayahKey) async {
    requested = ayahKey;
    return true;
  }

  @override
  Future<bool> playRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) => playAyah(repository, request.start);

  @override
  Future<QuranAudioPreflight> prepareRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    _repository = repository;
    final sequence = await const QuranPlaybackRequestResolver().resolve(
      repository,
      request,
    );
    return QuranAudioPreflight(
      requestId: 'text-widget-test',
      sequence: sequence,
      cachedRecordings: {
        for (var index = 0; index < sequence.items.length; index++)
          index: CachedQuranAudioRecording(
            recording: QuranAudioRecording(
              ayahKey: sequence.items[index].ayahKey,
              globalAyahNumber: sequence.items[index].globalAyahNumber,
            ),
            fileUri: Uri.file('text-cached.mp3'),
            sha256: 'test',
            sizeBytes: 2048,
          ),
      },
      knownMissingBytes: const {},
    );
  }

  @override
  Future<bool> playPrepared(
    QuranAudioPreflight preflight, {
    QuranDownloadAuthorization? authorization,
  }) => playAyah(_repository!, preflight.sequence.items.first.ayahKey);

  void publish() => notifyListeners();
}

final class _TextFixtureRepository implements QuranRepository {
  const _TextFixtureRepository();

  static const _surah = QuranSurah(
    number: 1,
    nameArabic: 'SYNTHETIC-SURAH-A',
    ayahCount: 2,
  );
  static const _ayahs = [
    QuranAyah(
      key: AyahKey(1, 1),
      globalIndex: 1,
      textUthmani: 'SYNTHETIC TOKEN A',
    ),
    QuranAyah(
      key: AyahKey(1, 2),
      globalIndex: 2,
      textUthmani: 'SYNTHETIC TOKEN B',
    ),
  ];

  @override
  Future<bool> containsAyah(AyahKey key) async =>
      _ayahs.any((a) => a.key == key);
  @override
  Future<QuranAyah?> getAyah(AyahKey key) async =>
      _ayahs.where((ayah) => ayah.key == key).firstOrNull;
  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async =>
      _ayahs
          .where(
            (ayah) =>
                ayah.key.compareTo(start) >= 0 && ayah.key.compareTo(end) <= 0,
          )
          .toList();
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => const [];
  @override
  Future<QuranJuz?> getJuz(int number) async => null;
  @override
  Future<List<QuranJuz>> getJuzs() async => const [];
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];
  @override
  Future<QuranSurah?> getSurah(int surahNumber) async =>
      surahNumber == 1 ? _surah : null;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      surahNumber == 1 ? _ayahs : const [];
  @override
  Future<List<QuranSurah>> getSurahs() async => const [_surah];
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async =>
      (await getAyah(key))?.globalIndex;
}
