import 'package:flutter/foundation.dart';

/// Opt-in, low-volume Quran startup diagnostics.
///
/// Enable in a private-QA build with `--dart-define=MAAB_QURAN_PERF=true`.
/// Durations are monotonic. Every line carries the same operation id for one
/// perceived navigation journey, so interleaved Hub/reader work stays clear.
abstract final class QuranPerformanceTrace {
  static const enabled = bool.fromEnvironment('MAAB_QURAN_PERF');
  static const schemaVersion = 2;

  static _QuranPerformanceRun? _index;
  static _QuranPerformanceRun? _reader;
  static _QuranPerformanceRun? _preparation;
  static var _nextOperation = 0;
  static var _hasOpenedIndex = false;
  static var _hasOpenedReader = false;
  static bool? _enabledOverride;
  static void Function(String) _sink = debugPrint;

  static bool get _isEnabled => _enabledOverride ?? enabled;
  static bool get hasActiveIndex => _index != null;
  static bool get hasActiveReader => _reader != null;
  static bool get hasActivePreparation => _preparation != null;

  static void beginIndex(String trigger) {
    if (!_isEnabled) return;
    _index?.finish('superseded');
    final journey = _hasOpenedIndex ? 'warm-hub-reopen' : 'first-hub-open';
    _hasOpenedIndex = true;
    _index = _QuranPerformanceRun(
      flow: 'hub',
      operationId: _newOperationId(),
      trigger: trigger,
      journey: journey,
      sink: _sink,
    );
  }

  static void index(String phase) => _index?.mark(phase);

  static void finishIndex(String phase) {
    _index?.finish(phase);
    _index = null;
  }

  static void beginReader({int? pageNumber, String? trigger}) {
    if (!_isEnabled) return;
    _reader?.finish('superseded');
    final journey = _hasOpenedReader
        ? 'subsequent-reader-open'
        : 'first-reader-open';
    _hasOpenedReader = true;
    _reader = _QuranPerformanceRun(
      flow: 'reader',
      operationId: _newOperationId(),
      trigger: trigger ?? 'navigation',
      journey: journey,
      pageNumber: pageNumber,
      sink: _sink,
    );
  }

  /// Starts a reader journey only for paths which did not already start one
  /// at the user's tap (for example a reference or quick-jump route).
  static void ensureReader({int? pageNumber, required String trigger}) {
    if (!_isEnabled || _reader != null) return;
    beginReader(pageNumber: pageNumber, trigger: trigger);
  }

  static void reader(String phase, {int? pageNumber}) {
    _reader?.mark(phase, pageNumber: pageNumber);
  }

  static void finishReader(String phase, {int? pageNumber}) {
    _reader?.finish(phase, pageNumber: pageNumber);
    _reader = null;
  }

  static String _newOperationId() => 'q${++_nextOperation}';

  /// Starts one background Quran Core preparation journey. The begin line
  /// doubles as the Home first-frame marker: the caller schedules preparation
  /// right after the hosting shell presented its first frame, so the
  /// preparation begin timestamp is the first post-Home-frame moment.
  static void beginPreparation(String trigger) {
    if (!_isEnabled) return;
    _preparation?.finish('superseded');
    _preparation = _QuranPerformanceRun(
      flow: 'prepare',
      operationId: _newOperationId(),
      trigger: trigger,
      journey: 'background-preparation',
      sink: _sink,
    );
  }

  static void preparation(String phase) => _preparation?.mark(phase);

  static void finishPreparation(String phase) {
    _preparation?.finish(phase);
    _preparation = null;
  }

  @visibleForTesting
  static void debugConfigure({
    required bool isEnabled,
    void Function(String)? sink,
  }) {
    _index = null;
    _reader = null;
    _preparation = null;
    _nextOperation = 0;
    _hasOpenedIndex = false;
    _hasOpenedReader = false;
    _enabledOverride = isEnabled;
    _sink = sink ?? debugPrint;
  }

  @visibleForTesting
  static void debugRestoreDefaults() {
    _index = null;
    _reader = null;
    _preparation = null;
    _enabledOverride = null;
    _sink = debugPrint;
  }
}

final class _QuranPerformanceRun {
  _QuranPerformanceRun({
    required this.flow,
    required this.operationId,
    required this.trigger,
    required this.journey,
    required this.sink,
    this.pageNumber,
  }) : _watch = Stopwatch()..start() {
    _write(
      'begin trigger=$trigger journey=$journey'
      '${pageNumber == null ? '' : ' page=$pageNumber'} total=0.0ms',
    );
  }

  final String flow;
  final String operationId;
  final String trigger;
  final String journey;
  final int? pageNumber;
  final void Function(String) sink;
  final Stopwatch _watch;
  int _lastMicros = 0;
  bool _finished = false;

  void mark(String phase, {int? pageNumber}) {
    if (_finished) return;
    final elapsed = _watch.elapsedMicroseconds;
    final delta = elapsed - _lastMicros;
    _lastMicros = elapsed;
    _write(
      'phase=$phase${pageNumber == null ? '' : ' page=$pageNumber'} '
      'total=${_ms(elapsed)}ms delta=${_ms(delta)}ms',
    );
  }

  void finish(String phase, {int? pageNumber}) {
    if (_finished) return;
    final elapsed = _watch.elapsedMicroseconds;
    final delta = elapsed - _lastMicros;
    _lastMicros = elapsed;
    _finished = true;
    _watch.stop();
    _write(
      'finish phase=$phase${pageNumber == null ? '' : ' page=$pageNumber'} '
      'total=${_ms(elapsed)}ms delta=${_ms(delta)}ms',
    );
  }

  void _write(String message) => sink(
    '[QuranPerf][v${QuranPerformanceTrace.schemaVersion}]'
    '[$flow][op=$operationId] $message',
  );

  static String _ms(int micros) => (micros / 1000).toStringAsFixed(1);
}
