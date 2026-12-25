import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_catalogue.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_parts.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_scene.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_stage.dart';
import 'package:tasbeh/features/radio/presentation/radio_feature_scope.dart';
import 'package:tasbeh/features/radio/presentation/screens/radio_home_screen.dart';

import 'support/fake_radio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final radio = FakeRadio();
  final scope = RadioFeatureScope.instance;

  // The radio lives as long as the app and its queues belong to the test that
  // first used them, so the steps share one test and each starts from home.
  final steps = <String, WidgetTesterCallback>{};

  setUpAll(() async {
    // The real faces: the test font is twice as wide and would overflow.
    for (final (family, files) in const [
      (
        'ThmanyahSans',
        ['sans/thmanyahsans-Medium.otf', 'sans/thmanyahsans-Bold.otf'],
      ),
      ('ThmanyahSerifDisplay', ['serif_display/thmanyahserifdisplay-Bold.otf']),
    ]) {
      final loader = FontLoader(family);
      for (final file in files) {
        loader.addFont(rootBundle.load('assets/fonts/thmanyah/$file'));
      }
      await loader.load();
    }
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    radio
      ..install()
      ..offline = false;
  });

  /// Lets real work (assets, storage) and test time move together.
  Future<void> until(WidgetTester tester, bool Function() done) async {
    for (var i = 0; i < 300 && !done(); i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 5)),
      );
      await tester.pump(const Duration(milliseconds: 20));
    }
    expect(done(), isTrue, reason: 'still waiting');
  }

  Future<void> rest(WidgetTester tester, [int ms = 1400]) async {
    for (var i = 0; i < ms ~/ 20; i++) {
      await tester.pump(const Duration(milliseconds: 20));
    }
  }

  Finder label(Pattern text) => find.bySemanticsLabel(text).hitTestable();
  Finder words(String text) => find.text(text).hitTestable();
  bool playing() => scope.playbackState.status == RadioPlaybackStatus.playing;

  Future<void> open(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double text = 1,
    bool dark = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (_, child) =>
            Directionality(textDirection: TextDirection.rtl, child: child!),
        home: RadioHomeScreen(scope: scope),
      ),
    );
    await until(tester, () => find.byType(RadioStage).evaluate().isNotEmpty);
    await rest(tester, 2200);
  }

  Future<void> close(WidgetTester tester) async {
    scope.sleepTimer.cancel();
    var stopped = false;
    // ignore: unawaited_futures
    scope.runtime.stopPlayback().whenComplete(() => stopped = true);
    await until(tester, () => stopped);
    await tester.pumpWidget(const SizedBox());
    await tester.pump(const Duration(seconds: 20));
  }

  Future<void> back(WidgetTester tester) async {
    await tester.binding.handlePopRoute();
    await rest(tester);
  }

  steps['the first visit is ready to play, one touch plays'] = (tester) async {
    await open(tester);
    expect(scope.selectedStation!.reciterCode, 'mahmoud-husary');
    expect(find.text('جاهز للاستماع'), findsWidgets);

    await tester.tap(label('تشغيل'));
    await until(tester, playing);
    await rest(tester, 400);
    expect(find.text('بث مباشر'), findsWidgets);

    final first = scope.selectedStation;
    await tester.tap(label('التالي'));
    await until(
      tester,
      () => playing() && scope.selectedStation?.stationId != first?.stationId,
    );
    // The same reciter, another recording: the line under the name says so.
    await rest(tester, 400);
    expect(radioRecording(scope.selectedStation!), 'مجود');
    expect(find.text('مجود، بث مباشر'), findsWidgets);

    await tester.tap(label('إيقاف مؤقت'));
    await until(tester, () => !scope.playbackState.hasActivePlaybackIntent);
    await close(tester);
  };

  steps['back closes one page at a time and then the radio'] = (tester) async {
    await open(tester);
    await tester.tap(label('استكشف الإذاعات'));
    await rest(tester);
    await tester.tap(words('التفسير'));
    await rest(tester);
    expect(words('التفسير وعلوم القرآن'), findsOneWidget);
    await back(tester);
    expect(words('استكشف'), findsOneWidget);
    await back(tester);
    expect(words('استكشف'), findsNothing);
    expect(words('الإذاعة'), findsOneWidget);
    await close(tester);
  };

  steps['the reciters card opens the list, its button plays'] = (tester) async {
    await open(tester);
    await tester.tap(label('استكشف الإذاعات'));
    await rest(tester);
    final before = scope.selectedStation?.stationId;
    await tester.tap(label(RegExp('^شغّل ')));
    await until(
      tester,
      () => playing() && scope.selectedStation?.stationId != before,
    );
    expect(words('استكشف'), findsOneWidget);
    await rest(tester, 400);
    expect(find.textContaining('تسمع الآن: '), findsOneWidget);

    await tester.tap(words('القراء'));
    await rest(tester);
    expect(find.text('ابحث باسم القارئ'), findsOneWidget);
    await tester.enterText(find.byType(TextField), 'منشاوي');
    await rest(tester, 500);
    expect(find.text('محمد صديق المنشاوي'), findsWidgets);
    expect(find.text('مرتل ومجود، حفص عن عاصم'), findsOneWidget);
    await close(tester);
  };

  steps['the library keeps hearts, quick stations and history'] =
      (tester) async {
        await open(tester);
        await tester.tap(label('أضف إلى المفضلة'));
        await until(tester, () => scope.repository.favoriteStations.isNotEmpty);
        final kept = scope.repository.favoriteStations.single;
        await tester.drag(
          find.byType(SingleChildScrollView).first,
          const Offset(0, -900),
        );
        await rest(tester, 800);
        await tester.tap(words('مكتبتي'));
        await rest(tester);
        expect(find.text('محطات سريعة'), findsOneWidget);
        expect(find.text('أضف محطة'), findsNWidgets(5));

        // The heart is taken back: the row waits, so it can be given again.
        final row = find.bySemanticsLabel(RegExp('^احذف ${kept.name}'));
        await tester.ensureVisible(row.last);
        await rest(tester, 300);
        await tester.tap(row.last);
        await until(tester, () => scope.repository.favoriteStations.isEmpty);
        await rest(tester, 500);
        final again = find.bySemanticsLabel(RegExp('^أضف ${kept.name}'));
        expect(again, findsOneWidget);
        await tester.tap(again);
        await until(tester, () => scope.repository.favoriteStations.isNotEmpty);

        await tester.tap(words('مجموعاتي'));
        await rest(tester, 500);
        expect(find.text('مجموعة جديدة'), findsOneWidget);
        await tester.tap(words('السجل'));
        await rest(tester, 500);
        expect(find.text(kept.name), findsWidgets);
        await close(tester);
      };

  steps['the sleep timer starts and shows on the first page'] = (tester) async {
    await open(tester);
    await tester.tap(label('تشغيل'));
    await until(tester, playing);
    await tester.tap(label('مؤقت النوم'));
    await rest(tester);
    await tester.tap(words('ابدأ المؤقت'));
    await tester.pump(const Duration(milliseconds: 60));
    // The page leaves as it was, without turning into the running timer.
    expect(find.text('أوقف المؤقت'), findsNothing);
    await rest(tester);
    expect(scope.sleepTimer.isActive, isTrue);
    expect(label(RegExp('^يتوقف بعد ')), findsWidgets);
    await close(tester);
  };

  for (final dark in [false, true]) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.6),
      (Size(390, 844), 2.0),
      (Size(820, 1180), 1.0),
      (Size(844, 390), 1.0),
    ]) {
      steps['every page fits ${size.width.toInt()}x${size.height.toInt()} '
          'text $text ${dark ? 'dark' : 'light'}'] = (tester) async {
        await open(tester, size: size, text: text, dark: dark);
        for (final place in RadioPlace.values) {
          if (place == RadioPlace.home) continue;
          tester
              .state<State<RadioStage>>(find.byType(RadioStage))
              .asHost
              .open(
                place,
                shelf: place == RadioPlace.stations
                    ? radioEverything(scope, searching: false)
                    : null,
              );
          await rest(tester);
          expect(tester.takeException(), isNull, reason: '$place');
          final lists = find.byType(Scrollable).hitTestable();
          if (lists.evaluate().isNotEmpty) {
            await tester.drag(lists.first, const Offset(0, -400));
            await rest(tester, 600);
          }
          expect(tester.takeException(), isNull, reason: '$place scrolled');
          await back(tester);
        }
        await close(tester);
      };
    }
  }

  steps['a reciter with two recordings is one row'] = (tester) async {
    final reciters = radioListings(
      radioCategoryShelf(scope, _reciters(scope).category).stations(),
      byReciter: true,
    );
    final husary = reciters.singleWhere(
      (l) => l.first.reciterCode == 'mahmoud-husary',
    );
    expect(husary.stations.map(husary.variant), ['مرتل', 'مجود']);
    expect(reciters.map((l) => l.letter).toSet().length, lessThanOrEqualTo(28));
  };

  testWidgets('the radio, page by page', (tester) async {
    for (final MapEntry(key: name, value: step) in steps.entries) {
      debugPrint(name);
      await step(tester);
      expect(tester.takeException(), isNull, reason: name);
    }
  }, timeout: const Timeout(Duration(minutes: 8)));

  test('counts are worded in correct Arabic', () {
    expect([0, 1, 2, 3, 10, 11, 109].map(radioCountLabel), [
      'لا إذاعات',
      'إذاعة واحدة',
      'إذاعتان',
      '3 إذاعات',
      '10 إذاعات',
      '11 إذاعة',
      '109 إذاعة',
    ]);
  });
}

extension on State<RadioStage> {
  RadioStageHost get asHost => this as RadioStageHost;
}

RadioStation _reciters(RadioFeatureScope scope) => radioFirstStation(scope)!;
