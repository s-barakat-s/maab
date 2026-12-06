import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_owner.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_preparation.dart';

void main() {
  late List<String> messages;

  setUp(() {
    messages = [];
    QuranPerformanceTrace.debugConfigure(
      isEnabled: true,
      sink: messages.add,
    );
  });

  tearDown(QuranPerformanceTrace.debugRestoreDefaults);

  QuranRuntimeOwner<_FakeQuranRuntime> createOwner(
    _FakeRuntimeFactory factory,
  ) => QuranRuntimeOwner<_FakeQuranRuntime>(
    create: factory.open,
    dispose: (_) {},
  );

  test(
    'background preparation is scheduled once and stays fire-and-forget',
    () async {
      final gate = Completer<void>();
      final factory = _FakeRuntimeFactory(gate: gate.future);
      final owner = createOwner(factory);
      final preparation = QuranRuntimePreparation<_FakeQuranRuntime>(
        owner: owner,
        trigger: 'home-first-frame',
      );

      preparation.begin();
      preparation.begin();

      expect(preparation.isScheduled, isTrue);
      expect(factory.calls, 1);
      // begin() returned without awaiting anything: the initialization is
      // still pending and no preparation journey finished.
      expect(owner.isInitialized, isFalse);
      expect(
        messages.where((line) => line.contains('finish phase=')),
        isEmpty,
      );
      expect(messages.first, contains('[QuranPerf][v2][prepare]'));
      expect(messages.first, contains('[op=q1]'));
      expect(messages.first, contains('begin trigger=home-first-frame'));
      expect(
        messages.first,
        contains('journey=background-preparation'),
      );

      gate.complete();
      await owner.open();
      expect(
        messages.any(
          (line) => line.contains('finish phase=quran-core-prepared'),
        ),
        isTrue,
      );
    },
  );

  test(
    'simultaneous Quran entries join one in-flight preparation',
    () async {
      final gate = Completer<void>();
      final factory = _FakeRuntimeFactory(gate: gate.future);
      final owner = createOwner(factory);
      final preparation = QuranRuntimePreparation<_FakeQuranRuntime>(
        owner: owner,
        trigger: 'home-first-frame',
      );

      preparation.begin();
      final hubEntry = owner.open();
      final continueEntry = owner.open();

      expect(factory.calls, 1);
      gate.complete();

      final runtimes = await Future.wait([hubEntry, continueEntry]);
      expect(factory.calls, 1);
      expect(
        runtimes.every((runtime) => identical(runtime, runtimes.first)),
        isTrue,
      );
      expect(
        availabilityOf(owner),
        QuranRuntimeAvailability.alreadyPrepared,
      );
    },
  );

  test('warm reopening after preparation never reinitializes', () async {
    final factory = _FakeRuntimeFactory();
    final owner = createOwner(factory);
    final preparation = QuranRuntimePreparation<_FakeQuranRuntime>(
      owner: owner,
      trigger: 'home-first-frame',
    );

    preparation.begin();
    final prepared = await owner.open();
    final warm = await owner.open();

    expect(factory.calls, 1);
    expect(identical(prepared, warm), isTrue);
    expect(availabilityOf(owner), QuranRuntimeAvailability.alreadyPrepared);
  });

  test(
    'preparation failure is contained, traced, and retryable by the next entry',
    () async {
      final factory = _FakeRuntimeFactory(failFirst: true);
      final owner = createOwner(factory);
      final preparation = QuranRuntimePreparation<_FakeQuranRuntime>(
        owner: owner,
        trigger: 'home-first-frame',
      );

      // Must not throw: the background failure is contained, never surfaced
      // as an unhandled error to the hosting shell.
      preparation.begin();
      await Future<void>.delayed(Duration.zero);
      expect(
        messages.any(
          (line) => line.contains('finish phase=quran-core-preparation-failed'),
        ),
        isTrue,
      );

      // A background request never retries on its own.
      preparation.begin();
      expect(factory.calls, 1);

      // The next real Quran entry retries through the normal verified path.
      final recovered = await owner.open();
      expect(factory.calls, 2);
      final warm = await owner.open();
      expect(identical(recovered, warm), isTrue);
    },
  );

  test(
    'availability distinguishes cold, in-flight, and prepared states',
    () async {
      final gate = Completer<void>();
      final factory = _FakeRuntimeFactory(gate: gate.future);
      final owner = createOwner(factory);

      expect(owner.isInitialized, isFalse);
      expect(owner.isInitializing, isFalse);
      expect(availabilityOf(owner), QuranRuntimeAvailability.coldStart);
      expect(QuranRuntimeAvailability.coldStart.traceLabel, 'cold-start');

      final pending = owner.open();
      expect(
        availabilityOf(owner),
        QuranRuntimeAvailability.joinedInFlight,
      );
      expect(
        QuranRuntimeAvailability.joinedInFlight.traceLabel,
        'joined-inflight',
      );

      gate.complete();
      await pending;
      expect(
        availabilityOf(owner),
        QuranRuntimeAvailability.alreadyPrepared,
      );
      expect(
        QuranRuntimeAvailability.alreadyPrepared.traceLabel,
        'already-prepared',
      );
    },
  );
}

final class _FakeQuranRuntime {
  const _FakeQuranRuntime();
}

final class _FakeRuntimeFactory {
  _FakeRuntimeFactory({this.gate, this.failFirst = false});

  final Future<void>? gate;
  final bool failFirst;
  int calls = 0;

  Future<_FakeQuranRuntime> open() async {
    calls++;
    if (gate != null) await gate;
    if (failFirst && calls == 1) {
      throw StateError('intentional preparation failure');
    }
    return const _FakeQuranRuntime();
  }
}
