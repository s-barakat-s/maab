import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';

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

  test('one journey keeps one operation id from begin through painted finish', () {
    QuranPerformanceTrace.beginReader(pageNumber: 42, trigger: 'surah');
    QuranPerformanceTrace.reader('requested-page-published', pageNumber: 42);
    QuranPerformanceTrace.finishReader(
      'first-useful-mushaf-frame',
      pageNumber: 42,
    );

    expect(messages, hasLength(3));
    expect(messages.every((line) => line.contains('[op=q1]')), isTrue);
    expect(messages.first, contains('begin trigger=surah'));
    expect(messages[1], contains('phase=requested-page-published'));
    expect(messages.last, contains('finish phase=first-useful-mushaf-frame'));
    expect(messages.last, contains('total='));
    expect(messages.last, contains('delta='));
  });

  test('first and subsequent Hub and reader journeys are distinguishable', () {
    QuranPerformanceTrace.beginIndex('home');
    QuranPerformanceTrace.finishIndex('first-useful-index-frame');
    QuranPerformanceTrace.beginIndex('tab');
    QuranPerformanceTrace.finishIndex('warm-hub-visible-frame');
    QuranPerformanceTrace.beginReader(trigger: 'first-surah');
    QuranPerformanceTrace.finishReader('first-useful-mushaf-frame');
    QuranPerformanceTrace.beginReader(trigger: 'another-surah');
    QuranPerformanceTrace.finishReader('first-useful-mushaf-frame');

    expect(messages[0], contains('journey=first-hub-open'));
    expect(messages[2], contains('journey=warm-hub-reopen'));
    expect(messages[4], contains('journey=first-reader-open'));
    expect(messages[6], contains('journey=subsequent-reader-open'));
    expect(messages[0], contains('[op=q1]'));
    expect(messages[2], contains('[op=q2]'));
    expect(messages[4], contains('[op=q3]'));
    expect(messages[6], contains('[op=q4]'));
  });

  test('superseded attempts are explicitly paired before replacement', () {
    QuranPerformanceTrace.beginReader(trigger: 'first');
    QuranPerformanceTrace.beginReader(trigger: 'replacement');

    expect(messages, hasLength(3));
    expect(messages[1], contains('[op=q1] finish phase=superseded'));
    expect(messages[2], contains('[op=q2] begin trigger=replacement'));
  });

  test(
    'background preparation keeps one operation id from begin to finish',
    () {
      QuranPerformanceTrace.beginPreparation('home-first-frame');
      QuranPerformanceTrace.preparation('quran-core-database-ready');
      QuranPerformanceTrace.finishPreparation('quran-core-prepared');

      expect(messages, hasLength(3));
      expect(messages.every((line) => line.contains('[op=q1]')), isTrue);
      expect(messages.first, contains('[QuranPerf][v2][prepare]'));
      expect(messages.first, contains('begin trigger=home-first-frame'));
      expect(messages.first, contains('journey=background-preparation'));
      expect(messages[1], contains('phase=quran-core-database-ready'));
      expect(messages.last, contains('finish phase=quran-core-prepared'));
      expect(messages.last, contains('total='));
      expect(messages.last, contains('delta='));
    },
  );

  test('failed background preparation records an explicit failure finish', () {
    QuranPerformanceTrace.beginPreparation('home-first-frame');
    QuranPerformanceTrace.finishPreparation('quran-core-preparation-failed');

    expect(messages, hasLength(2));
    expect(
      messages.last,
      contains('finish phase=quran-core-preparation-failed'),
    );
  });

  test('preparation and navigation journeys keep separate operation ids', () {
    QuranPerformanceTrace.beginPreparation('home-first-frame');
    QuranPerformanceTrace.beginIndex('quran-tab-selected');
    QuranPerformanceTrace.preparation('quran-core-database-ready');
    QuranPerformanceTrace.index('quran-core-ready source=joined-inflight');
    QuranPerformanceTrace.finishIndex('first-useful-index-frame');
    QuranPerformanceTrace.finishPreparation('quran-core-prepared');

    final preparationLines = messages
        .where((line) => line.contains('[prepare]'))
        .toList();
    final hubLines = messages.where((line) => line.contains('[hub]')).toList();
    expect(preparationLines, isNotEmpty);
    expect(
      preparationLines.every((line) => line.contains('[op=q1]')),
      isTrue,
    );
    expect(hubLines, isNotEmpty);
    expect(hubLines.every((line) => line.contains('[op=q2]')), isTrue);
  });

  test('debugConfigure resets an active preparation journey', () {
    QuranPerformanceTrace.beginPreparation('home-first-frame');
    expect(QuranPerformanceTrace.hasActivePreparation, isTrue);

    QuranPerformanceTrace.debugConfigure(isEnabled: true, sink: messages.add);

    expect(QuranPerformanceTrace.hasActivePreparation, isFalse);
  });

  test('disabled diagnostics perform no output or active-run bookkeeping', () {
    QuranPerformanceTrace.debugConfigure(
      isEnabled: false,
      sink: messages.add,
    );
    QuranPerformanceTrace.beginIndex('disabled');
    QuranPerformanceTrace.index('phase');
    QuranPerformanceTrace.finishIndex('finish');
    QuranPerformanceTrace.beginPreparation('disabled');
    QuranPerformanceTrace.preparation('phase');
    QuranPerformanceTrace.finishPreparation('finish');

    expect(messages, isEmpty);
    expect(QuranPerformanceTrace.hasActiveIndex, isFalse);
    expect(QuranPerformanceTrace.hasActivePreparation, isFalse);
  });
}
