import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/presentation/application_player.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/quran_routes.dart';

void main() {
  test(
    'Navigator route state is committed before listeners are published',
    () async {
      final observer = ApplicationPlayerNavigatorObserver();
      addTearDown(observer.dispose);
      var notifications = 0;
      observer.addListener(() => notifications++);

      observer.didPush(
        MaterialPageRoute<void>(builder: (_) => const SizedBox.shrink()),
        null,
      );

      expect(observer.pageDepth, 1);
      expect(notifications, 0);

      await Future<void>.microtask(() {});
      expect(notifications, 1);
    },
  );

  testWidgets('root Navigator bootstrap does not notify during build', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    final observer = ApplicationPlayerNavigatorObserver();
    addTearDown(controller.dispose);
    addTearDown(observer.dispose);

    await tester.pumpWidget(_navigationTestApp(controller, observer));
    await tester.pump();

    expect(tester.takeException(), isNull);
    expect(observer.pageDepth, 1);
    expect(find.byKey(applicationMiniPlayerKey), findsOneWidget);
  });

  testWidgets('Mini Player is hidden with no active media', (tester) async {
    final controller = _FakeMediaController(active: false);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_testApp(controller));

    expect(find.byKey(applicationMiniPlayerKey), findsNothing);
  });

  testWidgets('Mini Player is visible with loaded media', (tester) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);

    await tester.pumpWidget(_testApp(controller));

    expect(find.byKey(applicationMiniPlayerKey), findsOneWidget);
    expect(find.text('ذكر الصباح الأول'), findsOneWidget);
    expect(find.text('مشاري العفاسي'), findsOneWidget);
  });

  testWidgets('paused media keeps Mini Player visible', (tester) async {
    final controller = _FakeMediaController(playing: false);
    addTearDown(controller.dispose);

    await tester.pumpWidget(_testApp(controller));

    expect(find.byKey(applicationMiniPlayerKey), findsOneWidget);
    expect(find.bySemanticsLabel('تشغيل'), findsOneWidget);
  });

  testWidgets('Mini Player play and pause control real shared state', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));

    await tester.tap(find.byKey(const ValueKey('mini-play-pause')));
    await tester.pump();
    expect(controller.pauseCalls, 1);
    expect(controller.isPlaying, isFalse);
    expect(find.byKey(applicationFullPlayerKey), findsNothing);

    await tester.tap(find.byKey(const ValueKey('mini-play-pause')));
    await tester.pump();
    expect(controller.playCalls, 1);
    expect(controller.isPlaying, isTrue);
  });

  testWidgets('previous and next respect command capabilities', (tester) async {
    final controller = _FakeMediaController(
      canSkipToPrevious: false,
      canSkipToNext: true,
    );
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));

    final previousFinder = _transportButton('mini-previous');
    final nextFinder = _transportButton('mini-next');
    final previous = tester.widget<IconButton>(previousFinder);
    final next = tester.widget<IconButton>(nextFinder);
    expect(previous.onPressed, isNull);
    expect(next.onPressed, isNotNull);

    await tester.tap(previousFinder);
    await tester.tap(nextFinder);
    await tester.pump();
    expect(controller.nextCalls, 1);
    expect(controller.previousCalls, 0);
    expect(find.byKey(applicationFullPlayerKey), findsNothing);
  });

  testWidgets('tapping Mini Player opens Full Player', (tester) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));

    await _openFullPlayer(tester);

    expect(find.byKey(applicationFullPlayerKey), findsOneWidget);
    expect(find.text('مشغل maab'), findsOneWidget);
  });

  testWidgets('closing Full Player keeps playback alive', (tester) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);

    final close = find.byKey(const ValueKey('full-player-close'));
    await tester.ensureVisible(close);
    await tester.tap(close);
    await tester.pumpAndSettle();

    expect(find.byKey(applicationFullPlayerKey), findsNothing);
    expect(find.byKey(applicationMiniPlayerKey), findsOneWidget);
    expect(controller.isActive, isTrue);
    expect(controller.isPlaying, isTrue);
    expect(controller.stopCalls, 0);
  });

  testWidgets('seek slider handles valid and unavailable durations', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);

    var slider = tester.widget<Slider>(
      find.byKey(const ValueKey('full-player-seek')),
    );
    expect(slider.onChanged, isNotNull);
    expect(slider.max, const Duration(minutes: 2).inMicroseconds.toDouble());

    controller.setDuration(Duration.zero);
    await tester.pump();
    slider = tester.widget<Slider>(
      find.byKey(const ValueKey('full-player-seek')),
    );
    expect(slider.onChanged, isNull);
    expect(slider.value, 0);
    expect(slider.max, 1);
  });

  testWidgets('seek drag commits exactly once on release', (tester) async {
    final controller = _FakeMediaController()
      ..setPosition(const Duration(seconds: 20));
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    final sliderFinder = find.byKey(const ValueKey('full-player-seek'));
    await tester.ensureVisible(sliderFinder);

    final gesture = await tester.startGesture(tester.getCenter(sliderFinder));
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(40, 0));
    expect(controller.seekCalls, 0);
    await gesture.up();
    await tester.pump();

    expect(controller.seekCalls, 1);
    expect(controller.lastSeek, isNotNull);
    expect(controller.lastSeek, lessThanOrEqualTo(controller.duration));
  });

  testWidgets('speed selector updates shared controller state', (tester) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    final speed = find.byKey(const ValueKey('speed-1.5'));
    await tester.ensureVisible(speed);

    await tester.tap(speed);
    await tester.pump();

    expect(controller.speedCalls, 1);
    expect(controller.speed, 1.5);
    expect(tester.widget<ChoiceChip>(speed).selected, isTrue);
  });

  testWidgets('queue renders and marks the active item', (tester) async {
    final controller = _FakeMediaController(queueIndex: 1);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);

    expect(find.byKey(const ValueKey('queue-item-first')), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-item-second')), findsOneWidget);
    final activeSemantics = find.ancestor(
      of: find.byKey(const ValueKey('queue-item-second')),
      matching: find.byType(Semantics),
    );
    expect(
      tester.widget<Semantics>(activeSemantics.first).properties.selected,
      isTrue,
    );
    expect(find.byIcon(Icons.graphic_eq_rounded), findsOneWidget);
  });

  testWidgets('Full Player renders RTL on a small screen without overflow', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));

    await _openFullPlayer(tester);

    expect(
      Directionality.of(tester.element(find.byKey(applicationFullPlayerKey))),
      TextDirection.rtl,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'Mini Player is suppressed on Quran reader and stays suppressed after sheet',
    (tester) async {
      final controller = _FakeMediaController();
      final observer = ApplicationPlayerNavigatorObserver();
      addTearDown(controller.dispose);
      addTearDown(observer.dispose);
      await tester.pumpWidget(_navigationTestApp(controller, observer));

      expect(find.byKey(applicationMiniPlayerKey), findsOneWidget);
      await tester.tap(find.text('فتح قارئ القرآن'));
      await tester.pumpAndSettle();

      expect(find.text('مسار قارئ القرآن'), findsOneWidget);
      expect(find.byKey(applicationMiniPlayerKey), findsNothing);

      await tester.tap(find.byKey(const ValueKey('quran-open-full-player')));
      await tester.pumpAndSettle();
      expect(find.byKey(applicationFullPlayerKey), findsOneWidget);
      expect(find.byKey(applicationMiniPlayerKey), findsNothing);

      await tester.tap(find.byKey(const ValueKey('full-player-close')));
      await tester.pumpAndSettle();
      expect(find.byKey(applicationFullPlayerKey), findsNothing);
      expect(find.text('مسار قارئ القرآن'), findsOneWidget);
      expect(find.byKey(applicationMiniPlayerKey), findsNothing);
    },
  );

  testWidgets('repeated sheet opening does not accumulate listeners', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    final controllerBaseline = controller.listenerCount;
    final positionBaseline = controller.positionValue.listenerCount;

    for (var index = 0; index < 3; index++) {
      await _openFullPlayer(tester);
      await tester.tap(find.byKey(const ValueKey('full-player-close')));
      await tester.pumpAndSettle();
      expect(controller.listenerCount, controllerBaseline);
      expect(controller.positionValue.listenerCount, positionBaseline);
    }
  });

  testWidgets('stop clears both Full Player and Mini Player UI', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    final stop = find.byKey(const ValueKey('full-player-stop'));
    await tester.ensureVisible(stop);

    await tester.tap(stop);
    await tester.pumpAndSettle();

    expect(controller.stopCalls, 1);
    expect(find.byKey(applicationFullPlayerKey), findsNothing);
    expect(find.byKey(applicationMiniPlayerKey), findsNothing);
  });

  testWidgets('Quran Full Player exposes real memorization controls', (
    tester,
  ) async {
    final controller = _FakeMediaController(quran: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);

    expect(find.text('تكرار كل آية'), findsOneWidget);
    expect(find.text('تكرار المقطع'), findsOneWidget);
    expect(find.text('وضع ردّد معي'), findsOneWidget);
    final section = find.byKey(const ValueKey('quran-memorization-section'));
    await tester.ensureVisible(section);
    await tester.tap(find.byKey(const ValueKey('quran-ayah-repeat-2')));
    await tester.pump();
    await tester.tap(find.byKey(const ValueKey('quran-range-repeat-1')));
    await tester.pump();

    expect(controller.memorization!.repeatState.ayahAdditionalRepeats, 2);
    expect(controller.memorization!.repeatState.rangeAdditionalRepeats, 1);
    expect(find.text('الآية ١ من ٢'), findsOneWidget);
    expect(find.text('التكرار ١ من ٣'), findsOneWidget);
    expect(find.text('الدورة ١ من ٢'), findsOneWidget);
    expect(find.byKey(const ValueKey('queue-item-first')), findsNothing);
  });

  testWidgets('memorization section is absent for Adhkar playback', (
    tester,
  ) async {
    final controller = _FakeMediaController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    expect(find.text('تكرار كل آية'), findsNothing);
  });

  testWidgets('custom repeat validates and persists across reopen', (
    tester,
  ) async {
    final controller = _FakeMediaController(quran: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    final custom = find.byKey(const ValueKey('quran-ayah-repeat-custom'));
    await tester.ensureVisible(custom);
    await tester.tap(custom);
    await tester.pumpAndSettle();
    final input = find.byKey(const ValueKey('quran-custom-repeat-input'));
    await tester.enterText(input, '1.5');
    await tester.tap(find.byKey(const ValueKey('quran-custom-repeat-apply')));
    await tester.pump();
    expect(find.text('أدخل عددًا صحيحًا من ١ إلى ٩٩'), findsOneWidget);
    await tester.enterText(input, '7');
    await tester.tap(find.byKey(const ValueKey('quran-custom-repeat-apply')));
    await tester.pumpAndSettle();
    expect(controller.memorization!.repeatState.ayahAdditionalRepeats, 7);
    expect(find.text('مخصص · ٧'), findsOneWidget);
    final customClose = find.byKey(const ValueKey('full-player-close'));
    await tester.ensureVisible(customClose);
    await tester.tap(customClose);
    await tester.pumpAndSettle();
    await _openFullPlayer(tester);
    expect(find.text('مخصص · ٧'), findsOneWidget);
  });

  testWidgets('Quran repeat state survives Full Player close and reopen', (
    tester,
  ) async {
    final controller = _FakeMediaController(quran: true);
    addTearDown(controller.dispose);
    await controller.memorization!.configureRepeat(
      QuranRepeatMode.activeRange,
      3,
    );
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    expect(find.text('الدورة ١ من ٣'), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('full-player-close')));
    await tester.pumpAndSettle();
    await _openFullPlayer(tester);
    expect(find.text('الدورة ١ من ٣'), findsOneWidget);
  });

  testWidgets('Quran memorization section has no narrow RTL overflow', (
    tester,
  ) async {
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.binding.setSurfaceSize(const Size(320, 640));
    final controller = _FakeMediaController(quran: true);
    addTearDown(controller.dispose);
    await tester.pumpWidget(_testApp(controller));
    await _openFullPlayer(tester);
    final section = find.byKey(const ValueKey('quran-memorization-section'));
    await tester.ensureVisible(section);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}

Future<void> _openFullPlayer(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('application-mini-player-open')));
  await tester.pumpAndSettle();
}

Widget _testApp(_FakeMediaController controller) => MaterialApp(
  theme: AppTheme.light(),
  darkTheme: AppTheme.dark(),
  home: Directionality(
    textDirection: TextDirection.rtl,
    child: Scaffold(
      body: Column(
        children: [
          const Expanded(child: SizedBox()),
          ApplicationMiniPlayer(controller: controller),
        ],
      ),
    ),
  ),
);

Finder _transportButton(String key) => find.descendant(
  of: find.byKey(ValueKey(key)),
  matching: find.byType(IconButton),
);

Widget _navigationTestApp(
  _FakeMediaController controller,
  ApplicationPlayerNavigatorObserver observer,
) => MaterialApp(
  theme: AppTheme.light(),
  navigatorObservers: [observer],
  builder: (context, child) => Directionality(
    textDirection: TextDirection.rtl,
    child: ApplicationPlayerOverlay(
      controller: controller,
      navigationObserver: observer,
      child: child ?? const SizedBox.shrink(),
    ),
  ),
  home: _NavigationTestShell(controller: controller),
);

class _NavigationTestShell extends StatelessWidget {
  const _NavigationTestShell({required this.controller});

  final ApplicationMediaController controller;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: TextButton(
          onPressed: () => Navigator.of(context).push<void>(
            MaterialPageRoute(
              settings: const RouteSettings(name: quranReaderRouteName),
              builder: (readerContext) => Scaffold(
                body: SafeArea(
                  child: Column(
                    children: [
                      const Expanded(
                        child: Center(child: Text('مسار قارئ القرآن')),
                      ),
                      const TextButton(
                        key: ValueKey('quran-bottom-control'),
                        onPressed: null,
                        child: Text('أداة القارئ'),
                      ),
                      TextButton(
                        key: const ValueKey('quran-open-full-player'),
                        onPressed: () => showApplicationFullPlayer(
                          context: readerContext,
                          controller: controller,
                        ),
                        child: const Text('فتح المشغل الكامل'),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
          child: const Text('فتح قارئ القرآن'),
        ),
      ),
    );
  }
}

final class _FakeMediaController extends ChangeNotifier
    implements ApplicationMediaController, ApplicationMediaSupplementProvider {
  _FakeMediaController({
    this.active = true,
    this.playing = true,
    this.canSkipToPrevious = true,
    this.canSkipToNext = true,
    this.queueIndex = 0,
    bool quran = false,
  }) {
    if (quran) memorization = _FakeQuranMemorizationControls(notifyListeners);
  }

  _FakeQuranMemorizationControls? memorization;

  @override
  Object? get mediaSupplement => memorization;

  bool active;
  bool playing;
  bool canSkipToPrevious;
  bool canSkipToNext;
  Duration duration = const Duration(minutes: 2);
  @override
  int? queueIndex;
  double currentSpeed = 1;
  int playCalls = 0;
  int pauseCalls = 0;
  int previousCalls = 0;
  int nextCalls = 0;
  int seekCalls = 0;
  int speedCalls = 0;
  int stopCalls = 0;
  int listenerCount = 0;
  Duration? lastSeek;
  final _CountingValueNotifier positionValue = _CountingValueNotifier(
    Duration.zero,
  );

  final List<ApplicationMediaMetadata> _items = const [
    ApplicationMediaMetadata(
      id: 'first',
      title: 'ذكر الصباح الأول',
      album: 'maab — الأذكار',
      artist: 'مشاري العفاسي',
      duration: Duration(minutes: 2),
    ),
    ApplicationMediaMetadata(
      id: 'second',
      title: 'ذكر الصباح الثاني',
      album: 'maab — الأذكار',
      artist: 'مشاري العفاسي',
      duration: Duration(seconds: 48),
    ),
  ];

  @override
  void addListener(VoidCallback listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listenerCount--;
    super.removeListener(listener);
  }

  @override
  ApplicationMediaCapabilities get capabilities => ApplicationMediaCapabilities(
    canPlay: active && !playing,
    canPause: active && playing,
    canStop: active,
    canSkipToPrevious: active && canSkipToPrevious,
    canSkipToNext: active && canSkipToNext,
    canSeek: active && duration > Duration.zero,
    canSetSpeed: active,
  );

  @override
  bool get isActive => active;

  @override
  bool get isPlaying => playing;

  @override
  ApplicationMediaMetadata? get metadata => active
      ? ApplicationMediaMetadata(
          id: queueIndex == 1 ? 'second' : 'first',
          title: queueIndex == 1 ? 'ذكر الصباح الثاني' : 'ذكر الصباح الأول',
          album: 'maab — الأذكار',
          artist: 'مشاري العفاسي',
          duration: duration,
        )
      : null;

  @override
  Duration get position => positionValue.value;

  @override
  ValueListenable<Duration> get positionListenable => positionValue;

  @override
  List<ApplicationMediaMetadata> get queue => active ? _items : const [];

  @override
  double get speed => currentSpeed;

  void setDuration(Duration value) {
    duration = value;
    if (position > value) positionValue.value = value;
    notifyListeners();
  }

  void setPosition(Duration value) => positionValue.value = value;

  @override
  Future<void> pause() async {
    pauseCalls++;
    playing = false;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    playCalls++;
    playing = true;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls++;
    lastSeek = position;
    positionValue.value = position;
  }

  @override
  Future<void> setSpeed(double speed) async {
    speedCalls++;
    currentSpeed = speed;
    notifyListeners();
  }

  @override
  Future<void> skipToPrevious() async {
    previousCalls++;
  }

  @override
  Future<void> skipToNext() async {
    nextCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    active = false;
    playing = false;
    queueIndex = null;
    positionValue.value = Duration.zero;
    notifyListeners();
  }

  @override
  void dispose() {
    positionValue.dispose();
    super.dispose();
  }
}

final class _FakeQuranMemorizationControls
    implements QuranMemorizationControls {
  _FakeQuranMemorizationControls(this._notify);

  final VoidCallback _notify;

  @override
  QuranRepeatState repeatState = const QuranRepeatState();

  @override
  Future<void> setAyahAdditionalRepeats(int value) async {
    repeatState = repeatState.copyWith(
      ayahAdditionalRepeats: value,
      customAyahAdditionalRepeats: value > 3 ? value : null,
    );
    _notify();
  }

  @override
  Future<void> setRangeAdditionalRepeats(int value) async {
    repeatState = repeatState.copyWith(
      rangeAdditionalRepeats: value,
      customRangeAdditionalRepeats: value > 3 ? value : null,
    );
    _notify();
  }

  @override
  Future<void> setRepeatAfterMe(bool enabled) async {
    repeatState = repeatState.copyWith(repeatAfterMe: enabled);
    _notify();
  }

  @override
  Future<void> configureRepeat(QuranRepeatMode mode, int totalPlayCount) async {
    repeatState = mode == QuranRepeatMode.none
        ? const QuranRepeatState()
        : QuranRepeatState(
            mode: mode,
            totalPlayCount: totalPlayCount,
            currentIteration: 1,
            currentAyah: mode == QuranRepeatMode.eachAyah
                ? const AyahKey(1, 1)
                : null,
          );
    _notify();
  }
}

final class _CountingValueNotifier extends ValueNotifier<Duration> {
  _CountingValueNotifier(super.value);

  int listenerCount = 0;

  @override
  void addListener(VoidCallback listener) {
    listenerCount++;
    super.addListener(listener);
  }

  @override
  void removeListener(VoidCallback listener) {
    listenerCount--;
    super.removeListener(listener);
  }
}
