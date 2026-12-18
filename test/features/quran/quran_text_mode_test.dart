import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/quran/application/meanings/offline_seraj_meanings.dart';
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
import 'package:tasbeh/features/quran/presentation/quran_word_meaning_popup.dart';
import 'package:tasbeh/features/settings/data/repositories/app_preferences_repository.dart';

import '../../../tool/quran/build_quran_core.dart';

void main() {
  late Directory temporary;
  late Database database;
  late SqfliteQuranRepository repository;
  late Database meaningDatabase;
  late SqfliteQuranRepository meaningRepository;

  setUpAll(() async {
    sqfliteFfiInit();
    databaseFactory = databaseFactoryFfi;
    SharedPreferences.setMockInitialValues({});
    await AppPreferencesRepository.instance.initialize();
    await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(false);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', (message) async {
          if (message == null) return null;
          final key = utf8.decode(
            message.buffer.asUint8List(
              message.offsetInBytes,
              message.lengthInBytes,
            ),
          );
          final file = switch (key) {
            'quran_research/quranenc_arabic_seraj/arabic_seraj.sqlite' => File(
              'quran_resources/quranenc_arabic_seraj/source/arabic_seraj.sqlite',
            ),
            'quran_research/quranenc_arabic_seraj/quranenc_arabic_seraj_manifest.json' =>
              File(
                'quran_resources/quranenc_arabic_seraj/quranenc_arabic_seraj_manifest.json',
              ),
            _ => null,
          };
          if (file == null) return null;
          return ByteData.sublistView(await file.readAsBytes());
        });
    temporary = await Directory.systemTemp.createTemp('maab_quran_text_');
    await databaseFactoryFfi.setDatabasesPath(temporary.path);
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
    meaningDatabase = await databaseFactoryFfi.openDatabase(
      File('quran_resources/qpc_research_core/quran_core.db').absolute.path,
      options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
    );
    meaningRepository = SqfliteQuranRepository(meaningDatabase);
  });

  tearDownAll(() async {
    await database.close();
    await meaningDatabase.close();
    await databaseFactoryFfi.deleteDatabase(
      '${temporary.path}/arabic_seraj_v1.db',
    );
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMessageHandler('flutter/assets', null);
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

  test('Text Mode resolves Seraj matches through the shared policy', () async {
    final ayah = await meaningRepository.getAyah(const AyahKey(1, 1));

    final matches = await OfflineSerajMeaningsRepository.instance.resolveAyah(
      ayah!,
    );

    expect(matches, hasLength(2));
    expect(matches.first.startWord, 1);
    expect(matches.first.endWord, 2);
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

  testWidgets(
    'production reader defaults to Paper without a Text Mode action',
    (tester) async {
      const target = QuranNavigationTarget(
        ayahKey: AyahKey(1, 1),
        pageKey: MushafPageKey(MushafEditionId('synthetic-edition'), 1),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: QuranReaderScreen(
              repository: _TextFixtureRepository(),
              target: target,
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('المصحف الدلالي محدد تقنيًا'), findsOneWidget);
      expect(find.text('وضع النص'), findsNothing);
      expect(find.text('النص'), findsNothing);
      expect(find.byType(SegmentedButton<QuranReadingMode>), findsNothing);
    },
  );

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

  testWidgets('Text Mode keeps only one meaning popup across Ayahs', (
    tester,
  ) async {
    await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(true);
    final primedMatches = await tester.runAsync(() async {
      final first = await meaningRepository.getAyah(const AyahKey(1, 1));
      return OfflineSerajMeaningsRepository.instance.resolveAyah(first!);
    });
    expect(primedMatches, isNotEmpty);
    await _pumpMeaningReader(tester, meaningRepository);
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    const secondAyah = 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ';

    await _waitForMeaningRecognizers(tester, firstAyah);
    await _tapAyahWord(tester, firstAyah, 1);
    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsOneWidget,
    );
    final firstSource = tester
        .widget<QuranAnchoredMeaningPopup>(
          find.byType(QuranAnchoredMeaningPopup),
        )
        .match
        .entry
        .sourceText;

    await _waitForMeaningRecognizers(tester, secondAyah);
    await _tapAyahWord(tester, secondAyah, 3);

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsOneWidget,
    );
    expect(
      tester
          .widget<QuranAnchoredMeaningPopup>(
            find.byType(QuranAnchoredMeaningPopup),
          )
          .match
          .entry
          .sourceText,
      isNot(firstSource),
    );
  });

  testWidgets('Text Mode opens a compact popup for an eligible word', (
    tester,
  ) async {
    await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(true);
    final primedMatches = await tester.runAsync(() async {
      final first = await meaningRepository.getAyah(const AyahKey(1, 1));
      return OfflineSerajMeaningsRepository.instance.resolveAyah(first!);
    });
    expect(primedMatches, isNotEmpty);
    await _pumpMeaningReader(tester, meaningRepository);
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _waitForMeaningRecognizers(tester, firstAyah);

    await _tapAyahWord(tester, firstAyah, 1);

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsOneWidget,
    );
  });

  testWidgets('Text Mode toggles the active word popup off', (tester) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await _tapAyahWord(tester, firstAyah, 1);

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsNothing,
    );
  });

  testWidgets('Text Mode dismisses the meaning popup on outside tap', (
    tester,
  ) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await tester.tapAt(const Offset(4, 400));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsNothing,
    );
  });

  testWidgets('Text Mode dismisses the meaning popup when toggled off', (
    tester,
  ) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await tester.tap(
      find.byKey(const ValueKey('quran-text-word-meanings-toggle')),
    );
    await tester.pump();

    expect(
      tester
          .widget<IconButton>(
            find.byKey(const ValueKey('quran-text-word-meanings-toggle')),
          )
          .isSelected,
      isFalse,
    );
    await tester.pump();
    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsNothing,
    );
  });

  testWidgets('Text Mode consumes Back to dismiss the meaning popup', (
    tester,
  ) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await tester.binding.handlePopRoute();
    await tester.pump();

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsNothing,
    );
    expect(
      find.byKey(const ValueKey('quran-text-word-meanings-toggle')),
      findsOneWidget,
    );
  });

  testWidgets('Text Mode dismisses the meaning popup when scrolling', (
    tester,
  ) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await tester.drag(find.byType(CustomScrollView), const Offset(0, -160));
    await tester.pump();

    expect(
      find.byKey(const ValueKey('quran-word-meaning-popup')),
      findsNothing,
    );
  });

  testWidgets('Text Mode safely disposes an active meaning popup', (
    tester,
  ) async {
    const firstAyah = 'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ';
    await _openMeaningPopup(tester, meaningRepository, firstAyah, 1);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();

    expect(tester.takeException(), isNull);
  });

  testWidgets('Text Mode persists the meanings toggle preference', (
    tester,
  ) async {
    await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(false);
    await _pumpMeaningReader(tester, meaningRepository);
    final toggle = find.byKey(
      const ValueKey('quran-text-word-meanings-toggle'),
    );
    expect(tester.widget<IconButton>(toggle).isSelected, isFalse);

    await tester.tap(toggle);
    await tester.pump();

    final stored = await SharedPreferences.getInstance();
    expect(
      AppPreferencesRepository.instance.value.quranWordMeaningsEnabled,
      isTrue,
    );
    expect(stored.getBool('quran_word_meanings'), isTrue);
    await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(false);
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

Future<void> _pumpMeaningReader(
  WidgetTester tester,
  QuranRepository repository,
) async {
  final target = QuranNavigationTarget(
    ayahKey: const AyahKey(1, 1),
    pageKey: MushafPageKey(MushafEditionId('text-meaning-test'), 1),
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
          repository: repository,
          target: target,
          initialMode: QuranReadingMode.text,
        ),
      ),
    ),
  );
  for (var attempt = 0; attempt < 50; attempt++) {
    if (_ayahRichText(
      'بِسۡمِ ٱللَّهِ ٱلرَّحۡمَٰنِ ٱلرَّحِيمِ',
    ).evaluate().isNotEmpty) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  final visibleText = tester
      .widgetList<Text>(find.byType(Text))
      .map((widget) => widget.data ?? widget.textSpan?.toPlainText() ?? '')
      .where((text) => text.isNotEmpty)
      .join(' | ');
  fail('Text Mode did not render the requested Surah: $visibleText');
}

Future<void> _openMeaningPopup(
  WidgetTester tester,
  QuranRepository repository,
  String ayahText,
  int wordNumber,
) async {
  await AppPreferencesRepository.instance.setQuranWordMeaningsEnabled(true);
  await _pumpMeaningReader(tester, repository);
  await _waitForMeaningRecognizers(tester, ayahText);
  await _tapAyahWord(tester, ayahText, wordNumber);
  expect(
    find.byKey(const ValueKey('quran-word-meaning-popup')),
    findsOneWidget,
  );
}

Finder _ayahRichText(String ayahText) => find.byWidgetPredicate(
  (widget) => widget is RichText && widget.text.toPlainText() == ayahText,
);

Future<void> _waitForMeaningRecognizers(
  WidgetTester tester,
  String ayahText,
) async {
  for (var attempt = 0; attempt < 50; attempt++) {
    final richText = tester.widget<RichText>(_ayahRichText(ayahText));
    var hasRecognizer = false;
    richText.text.visitChildren((child) {
      if (child is TextSpan && child.recognizer != null) {
        hasRecognizer = true;
      }
      return !hasRecognizer;
    });
    if (hasRecognizer) {
      return;
    }
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump();
  }
  final toggle = tester.widget<IconButton>(
    find.byKey(const ValueKey('quran-text-word-meanings-toggle')),
  );
  fail(
    'Meaning recognizers did not resolve for $ayahText; '
    'toggle selected=${toggle.isSelected}',
  );
}

Future<void> _tapAyahWord(
  WidgetTester tester,
  String ayahText,
  int wordNumber,
) async {
  final word = ayahText.split(' ')[wordNumber - 1];
  final richText = tester.widget<RichText>(_ayahRichText(ayahText));
  TapGestureRecognizer? recognizer;
  richText.text.visitChildren((child) {
    if (child is TextSpan &&
        child.text == word &&
        child.recognizer is TapGestureRecognizer) {
      recognizer = child.recognizer! as TapGestureRecognizer;
      return false;
    }
    return true;
  });
  expect(recognizer, isNotNull);
  recognizer!.onTap!();
  await tester.pump();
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
