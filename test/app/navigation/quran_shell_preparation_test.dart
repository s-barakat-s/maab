import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/app/navigation/main_shell_screen.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/core/theme/rafiqi_palette.dart';
import 'package:tasbeh/features/daily_wird/data/repositories/daily_wird_repository.dart';
import 'package:tasbeh/features/home/presentation/home_screen.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late List<String> messages;
  late ValueNotifier<bool> radioCabinetNotifier;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await DailyWirdRepository.instance.initialize();
    messages = [];
    radioCabinetNotifier = ValueNotifier<bool>(false);
    QuranPerformanceTrace.debugConfigure(
      isEnabled: true,
      sink: messages.add,
    );
  });

  tearDown(() {
    radioCabinetNotifier.dispose();
    QuranPerformanceTrace.debugRestoreDefaults();
  });

  Widget createShell() => MaterialApp(
    theme: buildRafiqiTheme(
      palette: RafiqiPalette.rafiqi,
      brightness: Brightness.light,
    ),
    home: MainShellScreen(
      adhkarVibrationEnabled: false,
      onAdhkarVibrationChanged: _ignoreBoolean,
      adhkarSoundEnabled: false,
      onAdhkarSoundChanged: _ignoreBoolean,
      radioCabinetNotifier: radioCabinetNotifier,
    ),
  );

  testWidgets(
    'shell schedules Quran preparation right after Home first frame',
    (tester) async {
      await tester.pumpWidget(createShell());

      // Home's first frame is presented immediately; nothing in the shell
      // awaited Quran Core initialization to build it.
      expect(find.byType(HomeScreen), findsOneWidget);

      // The preparation journey begins in the post-frame callback of that
      // same first presented frame — after Home's first frame, never before.
      final beginLines = messages
          .where((line) => line.contains('begin trigger=home-first-frame'))
          .toList();
      expect(beginLines, hasLength(1));
      expect(beginLines.single, contains('[QuranPerf][v2][prepare]'));
      expect(beginLines.single, contains('journey=background-preparation'));

      // The bounded attempt is still running and the shell never waited for
      // it: Home stays presented and interactive while it runs.
      expect(
        messages.any((line) => line.contains('finish phase=')),
        isFalse,
      );
      expect(find.byType(HomeScreen), findsOneWidget);
    },
  );

  testWidgets(
    'cold Quran Hub entry joins the still-pending background preparation',
    (tester) async {
      await tester.pumpWidget(createShell());

      // The background attempt was already requested by the first presented
      // frame of this process (the earlier shell in this test file) and is
      // still the only one: the bounded coordinator never schedules a second
      // attempt. Its real filesystem work stays suspended in the fake test
      // zone, which reproduces a user tapping the Quran tab before the
      // preparation completes.

      await tester.tap(find.text('القرآن'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      // Home has faded away by now; the next frame takes it off the stage.
      await tester.pump();

      // The Quran tab mounts immediately and awaits the SAME in-flight
      // initialization instead of starting a second one: the entry is
      // published and shows its designed pending state.
      expect(
        find.byType(CircularProgressIndicator),
        findsOneWidget,
      );
      expect(
        messages.any((line) => line.contains('journey=first-hub-open')),
        isTrue,
      );
      expect(
        messages.any((line) => line.contains('phase=quran-core-requested')),
        isTrue,
      );
      // The shared initialization never completed in this journey, so the
      // entry must not claim a ready core.
      expect(
        messages.any((line) => line.contains('quran-core-ready')),
        isFalse,
      );

      // The shell stays intact behind the pending Quran entry. Home is kept
      // alive by the IndexedStack (its inactive slot is offstage, hence the
      // explicit finder flag), so returning to it stays immediate.
      expect(
        find.byType(HomeScreen, skipOffstage: false),
        findsOneWidget,
      );
    },
  );
}

void _ignoreBoolean(bool value) {}
