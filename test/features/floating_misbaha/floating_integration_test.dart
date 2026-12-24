import 'package:tasbeh/features/tasbeeh/presentation/overlay/tasbeeh_overlay_app.dart';
import 'package:tasbeh/features/tasbeeh/presentation/overlay/floating_window_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/floating_misbaha/floating_misbaha.dart';
import 'package:tasbeh/features/tasbeeh/presentation/painters/misbaha_assets.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_controller.dart';
import 'package:tasbeh/features/tasbeeh/application/tasbeeh_overlay_messenger.dart';
import 'package:tasbeh/features/tasbeeh/data/repositories/tasbeeh_repository.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    for (final name in ['x-slayer/overlay_channel', 'x-slayer/overlay']) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            MethodChannel(name),
            (call) async => call.method == 'isOverlayActive' ? false : null,
          );
    }
  });

  test(
    'native windows preserve the bead anchor at both edges and all scales',
    () {
      for (final scale in [.8, 1.0, 2.2]) {
        for (final ratio in [1.0, 2.625, 3.0]) {
          for (final left in [true, false]) {
            for (final mode in FloatingMode.values) {
              final effective = FloatingWindowLayout.fitScale(
                scale,
                const Size(412, 915),
              );
              final window = FloatingWindow.of(mode) * effective;
              expect(window.width, lessThanOrEqualTo(412));
              final layout = FloatingWindowLayout(
                window: window,
                screen: const Size(412, 915),
                pixelRatio: ratio,
                beadY: 400,
                left: left,
                opened: mode == FloatingMode.open,
              );
              expect(layout.width, (window.width * ratio).round());
              expect(layout.height, (window.height * ratio).round());
              expect(layout.top + window.anchor, closeTo(400, .00001));
              expect(
                layout.x,
                ((left ? 0 : 412 - window.width) * ratio).round().clamp(
                  0,
                  10000,
                ),
              );
            }
          }
        }
      }
      for (final beadY in [0.0, 910.0]) {
        final layout = FloatingWindowLayout(
          window: FloatingWindow.open,
          screen: const Size(412, 915),
          pixelRatio: 3,
          beadY: beadY,
          left: false,
          opened: true,
        );
        expect(layout.top, greaterThanOrEqualTo(0));
        expect(layout.top + FloatingWindow.open.height, lessThanOrEqualTo(915));
        expect(layout.shift, layout.top - (beadY - FloatingWindow.open.anchor));
      }
    },
  );

  test(
    'reset and restore preserve lifetime/daily activity and operation deduplication',
    () async {
      final app = TasbeehController();
      await app.initialize();
      addTearDown(app.dispose);
      for (var i = 0; i < 5; i++) {
        await app.acceptOverlayOperation(
          TasbeehIncrementOperation(operationId: 'tap-$i'),
        );
      }
      final phrase = app.state.selectedDhikrId;
      const reset = 'reset-1';
      await app.acceptOverlayOperation(
        TasbeehIncrementOperation(
          operationId: reset,
          action: 'reset',
          phraseId: phrase,
        ),
      );
      expect(app.state.currentCount, 0);
      expect(app.state.dailyTotal, 5);
      expect(app.state.totalCount, 5);
      final restore = TasbeehIncrementOperation(
        operationId: 'restore-1',
        action: 'restore',
        phraseId: phrase,
        restoreCount: 5,
      );
      await app.acceptOverlayOperation(restore);
      final duplicate = await app.acceptOverlayOperation(restore);
      expect(duplicate.duplicate, true);
      expect(app.state.currentCount, 5);
      expect(
        (await TasbeehRepository().loadDailyRecords()).single.overlayCount,
        5,
      );
      final second = app.phrases[1];
      await app.acceptOverlayOperation(
        TasbeehIncrementOperation(
          operationId: 'phrase-1',
          action: 'phrase',
          phraseId: second.id,
        ),
      );
      expect(app.state.selectedDhikrId, second.id);
      expect(app.state.currentCount, 0);
      expect(app.state.totalCount, 5);
      await app.acceptOverlayOperation(
        TasbeehIncrementOperation(
          operationId: 'phrase-2',
          action: 'phrase',
          phraseId: phrase,
        ),
      );
      expect(app.state.currentCount, 5);
    },
  );

  for (final goal in [0, 3, 33, 100]) {
    test(
      'controller goal $goal counts each tap and ignores old acknowledgements',
      () async {
        var increments = 0;
        final c = FloatingMisbahaController(
          vsync: const TestVSync(),
          target: goal,
          manual: true,
          vibration: false,
          restAfter: Duration.zero,
          onCount: (_) => increments++,
          onWindow: (_) async => 0,
        );
        addTearDown(c.dispose);
        await c.go(FloatingMode.count);
        c.advance(1);
        for (var i = 0; i < 105; i++) {
          c.tap();
          c.advance(.2);
        }
        expect(increments, 105);
        expect(c.count, goal == 0 ? 105 : ((105 - 1) % goal) + 1);
        final last = c.count;
        c.sync(count: goal == 0 ? 90 : 1);
        expect(c.count, last);
      },
    );
  }

  testWidgets(
    'overlay host mounts the supplied widget and requests physical window pixels',
    (tester) async {
      tester.view.devicePixelRatio = 2.625;
      tester.view.display.size=Size.zero;
      addTearDown(tester.view.display.resetSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      final layouts = <Map<dynamic, dynamic>>[];
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(
            const MethodChannel('x-slayer/overlay_channel'),
            (call) async {
              if (call.method == 'getOverlayDisplayMetrics') {
                return {'width': 1080, 'height': 2400, 'pixelRatio': 2.625};
              }
              if (call.method == 'getOverlayPosition') {
                return {'x': 0.0, 'y': 200.0};
              }
              if (call.method == 'updateOverlayLayout') {
                layouts.add(call.arguments as Map);
                return true;
              }
              if (call.method == 'isOverlayActive') return false;
              return null;
            },
          );
      await tester.runAsync(MisbahaAssets.load);
      await tester.pumpWidget(const MaterialApp(home: TasbeehOverlayApp()));
      await tester.pump();
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 20)),
      );
      await tester.pumpAndSettle();
      expect(find.byType(FloatingMisbaha), findsOneWidget);
      expect(layouts, isNotEmpty);
      expect(layouts.last['width'], (40 * 2.625).round());
      expect(layouts.last['height'], (84 * 2.625).round());
      expect(layouts.last['alignment'], 'topLeft');
      expect(layouts.last['enableDrag'], true);
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets('first tap wakes, long press opens, native drag never counts', (
    tester,
  ) async {
    await tester.runAsync(MisbahaAssets.load);
    var count = 0, drags = 0;
    var position = Offset.zero;
    var window = FloatingWindow.rest;
    StateSetter? update;
    FloatingMisbahaController? c;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: StatefulBuilder(
          builder: (context, set) {
            update = set;
            return Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: window.width,
                height: window.height,
                child: FloatingMisbaha(
                  count: 0,
                  target: 3,
                  phrases: const ['الذكر'],
                  dark: false,
                  vibration: false,
                  restAfter: Duration.zero,
                  onCount: (_) => count++,
                  onReset: (_) {},
                  onUndo: (_) {},
                  onPhrase: (_) {},
                  onOpenApp: () {},
                  onClose: () {},
                  onController: (value) => c = value,
                  windowPosition: () async => position,
                  onDragEnd: () => drags++,
                  onWindow: (w) async {
                    update!(() => window = w);
                    return 0;
                  },
                ),
              ),
            );
          },
        ),
      ),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 10)),
    );
    await tester.pumpAndSettle();
    await tester.tapAt(const Offset(30, 42));
    await tester.pumpAndSettle();
    expect(count, 0);
    expect(c!.mode, FloatingMode.count);
    await tester.tapAt(const Offset(56, 56));
    await tester.pumpAndSettle();
    expect(count, 1);
    final pointer = await tester.startGesture(const Offset(56, 56));
    await tester.pump(const Duration(milliseconds: 400));
    await pointer.up();
    await tester.pumpAndSettle();
    expect(c!.mode, FloatingMode.open);
    expect(count, 1);
    await c!.go(FloatingMode.count);
    await tester.pumpAndSettle();
    final drag = await tester.startGesture(const Offset(56, 56));
    position = const Offset(30, 30);
    await drag.up();
    await tester.pumpAndSettle();
    expect(count, 1);
    expect(drags, 1);
  });
}
