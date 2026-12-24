import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/tasbeeh/presentation/widgets/bead_style_sheet.dart';
import 'package:tasbeh/features/tasbeeh/presentation/widgets/misbaha_motion.dart';
import 'package:tasbeh/features/tasbeeh/presentation/painters/misbaha_assets.dart';
import 'package:tasbeh/features/tasbeeh/presentation/painters/misbaha_painter.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_controller.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_counter_logic.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_overlay_messenger.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_appearance_repository.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_repository.dart';
import 'package:tasbeh/features/tasbeeh/domain/models/tasbeeh_state.dart';
import 'package:tasbeh/features/tasbeeh/presentation/screens/tasbeeh_home_screen.dart';
import 'package:tasbeh/features/tasbeeh/domain/misbaha_geometry.dart';
import 'package:tasbeh/features/tasbeeh/domain/bead_style.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const overlay = MethodChannel('x-slayer/overlay_channel');
  const messages = MethodChannel('x-slayer/overlay_message');
  const plugin = MethodChannel('x-slayer/overlay');
  final appearance = TasbeehAppearanceRepository.instance;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    for (final channel in [overlay, messages, plugin]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            channel,
            (call) async => call.method == 'isOverlayActive' ? false : null,
          );
    }
    await appearance.initialize();
    await appearance.setAppearance(TasbeehBeadStyle.emerald, 33);
    await appearance.setGoal('subhan_allah', null);
  });

  tearDown(() {
    for (final channel in [overlay, messages, plugin]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
  });

  Future<TasbeehController> controller() async {
    final result = TasbeehController();
    await result.initialize();
    await result.enableContinuousCounting();
    addTearDown(result.dispose);
    return result;
  }

  MisbahaPainter painter(WidgetTester tester) => tester
      .widgetList<CustomPaint>(find.byType(CustomPaint))
      .map((w) => w.painter)
      .whereType<MisbahaPainter>()
      .single;
  Future<void> pumpScreen(
    WidgetTester tester,
    TasbeehController counter, {
    bool dark = false,
    bool reduce = false,
    double scale = 1,
    Size size = const Size(390, 844),
    EdgeInsets padding = EdgeInsets.zero,
  }) async {
    await tester.runAsync(MisbahaAssets.load);
    await tester.binding.setSurfaceSize(size);
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            padding: padding,
            disableAnimations: reduce,
            textScaler: TextScaler.linear(scale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        ),
        home: TasbeehHomeScreen(
          state: counter.state,
          onIncrement: () => unawaited(counter.increment()),
          onResetSession: counter.resetSession,
          onDecrement: counter.decrement,
          onOpenSettings: () {},
          phrases: counter.phrases,
          onSelectDhikr: counter.selectDhikr,
          onAddCustomPhrase: (text) async {
            await counter.addCustomPhrase(text);
          },
          onOpenStatistics: () {},
          onOpenManualLog: () {},
          focusController: counter,
          hapticEnabled: false,
          onHapticChanged: (_) {},
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  testWidgets('completion and appearance share the safe horizontal center', (
    tester,
  ) async {
    final counter = await controller();
    for (final (size, padding) in const [
      (Size(412, 915), EdgeInsets.zero),
      (Size(360, 640), EdgeInsets.zero),
      (Size(390, 844), EdgeInsets.zero),
      (Size(430, 932), EdgeInsets.only(left: 28, right: 8)),
      (Size(844, 390), EdgeInsets.only(right: 44)),
    ]) {
      await pumpScreen(tester, counter, size: size, padding: padding);
      final axis = (size.width + padding.left - padding.right) / 2;
      void centered(Finder finder) => expect(
        tester.getCenter(finder).dx,
        closeTo(axis, .01),
        reason: '$finder on $size',
      );
      Finder key(String name) => find.byKey(ValueKey(name));
      await tester.tap(key('tasbeeh-appearance'));
      await tester.pumpAndSettle();
      centered(find.byType(BeadStyleSheet));
      centered(
        find.descendant(
          of: key('tasbeeh-top-chrome'),
          matching: find.text('شكل السبحة'),
        ),
      );
      centered(key('save-bead-appearance'));
      for (final style in ['amber', 'pearl']) {
        centered(key('bead-style-$style'));
      }
      final counts = find.ancestor(
        of: find.text('99'),
        matching: find.byType(Row),
      );
      centered(counts.last);
      expect(
        tester.getCenter(counts.first).dx,
        closeTo(tester.getCenter(find.text('99')).dx, .01),
      );
      await tester.tap(key('save-bead-appearance'));
      await tester.pumpAndSettle();
      await appearance.setGoal('subhan_allah', 1);
      await counter.increment();
      await tester.pumpAndSettle();
      centered(find.text('تقبّل الله منك'));
      centered(key('tasbeeh-completion-next'));
      centered(key('tasbeeh-completion-again'));
      final paint = tester.renderObject<RenderBox>(
        find.byWidgetPredicate(
          (w) => w is CustomPaint && w.painter is MisbahaPainter,
        ),
      );
      final engine = painter(tester);
      for (final x in [Misbaha.centerX, engine.frame.imam!.x]) {
        expect(
          paint.localToGlobal(Offset(x + engine.dx, 0)).dx,
          closeTo(axis, .01),
        );
      }
      await counter.resetSession();
      await appearance.setGoal('subhan_allah', null);
      await tester.pumpAndSettle();
    }
  });

  test(
    'no-goal counts remain unlimited through 33, 99 and 100 bead cycles',
    () {
      for (final beads in [33, 99, 100]) {
        var state = TasbeehState.initial();
        for (var i = 1; i <= 330; i++) {
          state = TasbeehCounterLogic.increment(state);
          expect(state.currentCount, i);
          expect(MisbahaMotion.position(i, beads), i % beads);
        }
        expect(state.dailyTotal, 330);
        expect(state.totalCount, 330);
      }
    },
  );

  testWidgets('unlimited strands pass the imam and continue without a reveal', (
    tester,
  ) async {
    final counter = await controller();
    await pumpScreen(tester, counter);
    for (final beads in [33, 99, 100]) {
      await counter.resetSession();
      await appearance.setAppearance(TasbeehBeadStyle.lapis, beads);
      for (var cycle = 1; cycle <= 2; cycle++) {
        while (counter.state.currentCount < beads * cycle - 1) {
          unawaited(counter.increment());
        }
        await tester.pumpAndSettle();
        expect(painter(tester).style, BeadStyle.sapphire);
        expect(painter(tester).frame.imam!.x, greaterThan(Misbaha.centerX));
        await counter.increment();
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 180));
        final crossing = painter(tester).frame.imam!.x;
        await tester.pumpAndSettle();
        final frame = painter(tester).frame;
        expect(frame.imam!.x, lessThan(crossing));
        expect(frame.imam!.x, lessThan(Misbaha.centerX));
        expect(frame.radius, closeTo(Misbaha.arcRadius, .001));
        expect(find.text('تقبّل الله منك'), findsNothing);
        await counter.increment();
        await tester.pumpAndSettle();
        expect(counter.state.currentCount, beads * cycle + 1);
      }
    }
  });

  testWidgets('drag counts once and overlay can finish a non-cycle goal', (
    tester,
  ) async {
    final counter = await controller();
    await appearance.setGoal('subhan_allah', 2);
    await pumpScreen(tester, counter);
    await tester.dragFrom(const Offset(270, 350), const Offset(-140, 0));
    await tester.pumpAndSettle();
    expect(counter.state.currentCount, 1);
    await counter.acceptOverlayOperation(
      TasbeehIncrementOperation(operationId: 'goal-overlay'),
    );
    await tester.pumpAndSettle();
    expect(counter.state.currentCount, 2);
    expect(painter(tester).frame.beads, hasLength(33));
    expect(painter(tester).frame.radius, closeTo(Misbaha.fullRadius, .001));
    expect(find.text('تقبّل الله منك'), findsOneWidget);
  });

  test(
    'legacy adaptation preserves progress, finite metadata and overlay deduplication',
    () async {
      final legacy = TasbeehState.initial().copyWith(
        continuousSession: false,
        currentCount: 33,
        totalCount: 150,
        dailyTotal: 60,
        sessionCounts: {'subhan_allah': 33},
      );
      final oldJson = legacy.toJson()..remove('continuousSession');
      final restored = TasbeehState.fromJson(oldJson);
      expect(restored.continuousSession, isFalse);
      expect(TasbeehCounterLogic.increment(restored).currentCount, 1);
      await TasbeehRepository().save(restored, revision: 10);
      final counter = await controller();
      expect(counter.state.currentCount, 33);
      expect(counter.state.totalCount, 150);
      expect(counter.state.dailyTotal, 60);
      expect(counter.state.targetMode, '33');
      expect(counter.state.continuousSession, isTrue);
      await counter.increment();
      final operation = TasbeehIncrementOperation(
        operationId: 'phase1-overlay',
      );
      await counter.acceptOverlayOperation(operation);
      final duplicate = await counter.acceptOverlayOperation(operation);
      expect(duplicate.duplicate, isTrue);
      final saved = await TasbeehRepository().load();
      expect(saved.currentCount, 35);
      expect(saved.totalCount, 152);
      expect(saved.dailyTotal, 62);
      expect(saved.continuousSession, isTrue);
      expect(TasbeehState.fromJson(saved.toJson()).currentCount, 35);
    },
  );

  test(
    'style/count and optional goals persist without changing any counter activity',
    () async {
      final counter = await controller();
      await Future.wait(List.generate(8, (_) => counter.increment()));
      final before = counter.state.toJson();
      final prefs = TasbeehAppearanceRepository();
      await prefs.setAppearance(TasbeehBeadStyle.amber, 100);
      await prefs.setGoal('subhan_allah', 100);
      final reopened = TasbeehAppearanceRepository();
      await reopened.initialize();
      expect(reopened.style, TasbeehBeadStyle.amber);
      expect(reopened.beadCount, 100);
      expect(reopened.goalFor('subhan_allah'), 100);
      expect(counter.state.toJson(), before);
      expect((await TasbeehRepository().load()).toJson(), before);
      expect(
        (await TasbeehRepository().loadDailyRecords()).single.inAppCount,
        8,
      );
    },
  );

  test(
    'a tap accepted while legacy migration is pending stays at 34',
    () async {
      final state = TasbeehState.initial().copyWith(
        continuousSession: false,
        currentCount: 33,
        totalCount: 80,
        dailyTotal: 40,
        sessionCounts: {'subhan_allah': 33},
      );
      await TasbeehRepository().save(state);
      final counter = TasbeehController();
      await counter.initialize();
      addTearDown(counter.dispose);
      final migration = counter.enableContinuousCounting();
      final increment = counter.increment();
      expect(counter.state.currentCount, 34);
      await migration;
      await increment;
      expect(counter.state.currentCount, 34);
      expect((await TasbeehRepository().load()).currentCount, 34);
      expect(counter.state.totalCount, 81);
      expect(counter.state.dailyTotal, 41);
    },
  );

  testWidgets(
    'rapid taps count once; buttons, drags and cancellations never count',
    (tester) async {
      final counter = await controller();
      await pumpScreen(tester, counter);
      final countFinder = find.byKey(const ValueKey('tasbeeh-focus-count'));
      final countPoint = tester.getCenter(countFinder);
      for (var i = 0; i < 20; i++) {
        await tester.tapAt(countPoint);
        expect(counter.state.currentCount, i + 1);
      }
      await tester.pumpAndSettle();
      await counter.flushPendingIncrements();
      expect(
        (await TasbeehRepository().loadDailyRecords()).single.inAppCount,
        20,
      );

      await tester.tap(find.byTooltip('الإحصائيات'));
      await tester.tap(find.byTooltip('الاهتزاز'));
      await tester.tap(find.byKey(const ValueKey('tasbeeh-next-phrase')));
      await tester.pumpAndSettle();
      expect(counter.state.totalCount, 20);
      await tester.dragFrom(countPoint, const Offset(100, 60));
      final canceled = await tester.startGesture(countPoint);
      await canceled.cancel();
      await tester.pumpAndSettle();
      expect(counter.state.totalCount, 20);
      await tester.tap(find.byKey(const ValueKey('tasbeeh-appearance')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('bead-style-amber')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('100'));
      await tester.pumpAndSettle();
      expect(
        tester.widget<BeadStyleSheet>(find.byType(BeadStyleSheet)).target,
        100,
      );
      await tester.tap(find.byKey(const ValueKey('save-bead-appearance')));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('save-bead-appearance')), findsNothing);
      expect(counter.state.totalCount, 20);
      expect(appearance.beadCount, 100);
      expect(appearance.style, TasbeehBeadStyle.amber);
    },
  );

  testWidgets('background, dhikr text and bead area all count', (tester) async {
    final counter = await controller();
    await pumpScreen(tester, counter);
    await tester.tapAt(const Offset(6, 220));
    await tester.tap(find.text(counter.state.selectedDhikrText).first);
    await tester.tapAt(
      tester.getCenter(find.byKey(const ValueKey('tasbeeh-strand'))),
    );
    await tester.pumpAndSettle();
    expect(counter.state.currentCount, 3);
  });

  testWidgets(
    'goal 100 with 33 beads pauses only at the goal; again retains activity',
    (tester) async {
      final counter = await controller();
      await appearance.setGoal('subhan_allah', 100);
      await pumpScreen(tester, counter);
      final point = tester.getCenter(
        find.byKey(const ValueKey('tasbeeh-focus-count')),
      );
      for (var i = 0; i < 100; i++) {
        await tester.tapAt(point);
        if ([33, 66, 99].contains(i + 1)) {
          await tester.pump();
          expect(find.text('تقبّل الله منك'), findsNothing);
        }
      }
      await tester.pumpAndSettle();
      expect(find.text('تقبّل الله منك'), findsOneWidget);
      expect(counter.state.currentCount, 100);
      await tester.tapAt(const Offset(6, 220));
      expect(counter.state.currentCount, 100);
      await tester.tap(find.byKey(const ValueKey('tasbeeh-completion-again')));
      await tester.pumpAndSettle();
      expect(counter.state.currentCount, 0);
      expect(counter.state.totalCount, 100);
      expect(counter.state.dailyTotal, 100);
      expect(find.text('تقبّل الله منك'), findsNothing);
    },
  );

  testWidgets(
    'goal keeps the final count through zoom before text and actions',
    (tester) async {
      final counter = await controller();
      await appearance.setGoal('subhan_allah', 33);
      await pumpScreen(tester, counter);
      for (var i = 0; i < 32; i++) {
        unawaited(counter.increment());
      }
      await tester.pumpAndSettle();
      final label = find.byKey(const ValueKey('tasbeeh-focus-count'));
      final next = find.byKey(const ValueKey('tasbeeh-completion-next'));
      final message = find.text('تقبّل الله منك');
      double opacity(Finder child) => tester
          .widget<Opacity>(
            find.ancestor(of: child, matching: find.byType(Opacity)).first,
          )
          .opacity;

      await tester.tap(label);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 730));
      expect(tester.widget<Text>(label).data, '33');
      expect(opacity(label), 1);
      expect(opacity(message), 0);
      await tester.pump(const Duration(milliseconds: 1300));
      expect(opacity(label), 0);
      expect(opacity(message), 0);
      await tester.pump(const Duration(milliseconds: 700));
      expect(opacity(message), inExclusiveRange(0, 1));
      expect(next.hitTestable(), findsNothing);
      await tester.pumpAndSettle();
      expect(next.hitTestable(), findsOneWidget);
      expect(counter.state.currentCount, 33);
    },
  );

  testWidgets('reduced motion settles long strands and actions immediately', (
    tester,
  ) async {
    final counter = await controller();
    for (final beads in [99, 100]) {
      await counter.resetSession();
      await appearance.setAppearance(TasbeehBeadStyle.lapis, beads);
      await appearance.setGoal('subhan_allah', beads + 1);
      await pumpScreen(tester, counter, reduce: true);
      for (var i = 0; i < beads; i++) {
        unawaited(counter.increment());
      }
      await tester.pump();
      expect(find.text('تقبّل الله منك'), findsNothing);
      await counter.increment();
      await tester.pump();
      expect(
        find.byKey(const ValueKey('tasbeeh-completion-next')).hitTestable(),
        findsOneWidget,
      );
      expect(counter.state.currentCount, beads + 1);
      expect(painter(tester).frame.beads, hasLength(beads));
    }
  });

  testWidgets(
    'simultaneous goal/cycle renders one completion and next changes phrase',
    (tester) async {
      final counter = await controller();
      await appearance.setGoal('subhan_allah', 33);
      await pumpScreen(tester, counter);
      for (var i = 0; i < 33; i++) {
        unawaited(counter.increment());
      }
      await tester.pumpAndSettle();
      expect(find.text('تقبّل الله منك'), findsOneWidget);
      expect(painter(tester).frame.beads, hasLength(33));
      await tester.tap(find.byKey(const ValueKey('tasbeeh-completion-next')));
      await tester.pumpAndSettle();
      expect(counter.state.selectedDhikrId, 'alhamdulillah');
      expect(counter.state.totalCount, 33);
    },
  );

  testWidgets('global light/dark and enlarged text retain progress', (
    tester,
  ) async {
    final counter = await controller();
    await counter.increment();
    await pumpScreen(tester, counter);
    final light = tester
        .widget<Text>(find.byKey(const ValueKey('tasbeeh-focus-count')))
        .style!
        .color;
    await pumpScreen(tester, counter, dark: true, scale: 2);
    final dark = tester
        .widget<Text>(find.byKey(const ValueKey('tasbeeh-focus-count')))
        .style!
        .color;
    expect(dark, isNot(light));
    expect(find.text('1'), findsWidgets);
    expect(counter.state.currentCount, 1);
    expect(tester.takeException(), isNull);
    await tester.runAsync(MisbahaAssets.load);
    await tester.binding.setSurfaceSize(const Size(844, 390));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
