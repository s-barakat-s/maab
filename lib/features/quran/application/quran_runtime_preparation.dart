import 'package:tasbeh/features/quran/application/quran_performance_trace.dart';
import 'package:tasbeh/features/quran/application/quran_runtime_owner.dart';

/// How a Quran entry found the application-scoped runtime when it asked.
enum QuranRuntimeAvailability {
  /// The runtime was already initialized (for example by background
  /// preparation) and the entry paid no initialization wait.
  alreadyPrepared,

  /// An initialization attempt was already in flight (typically the bounded
  /// background preparation) and the entry joined it instead of starting
  /// another one.
  joinedInFlight,

  /// No initialization attempt existed; the entry itself started the only
  /// initialization.
  coldStart,
}

extension QuranRuntimeAvailabilityTraceLabel on QuranRuntimeAvailability {
  /// Stable label used inside QuranPerf phase lines.
  String get traceLabel => switch (this) {
    QuranRuntimeAvailability.alreadyPrepared => 'already-prepared',
    QuranRuntimeAvailability.joinedInFlight => 'joined-inflight',
    QuranRuntimeAvailability.coldStart => 'cold-start',
  };
}

/// Classifies an owner for one navigation journey. Callers must capture this
/// before awaiting [QuranRuntimeOwner.open] so the label reflects the state
/// at the user's navigation moment, not the moment the await resolved.
QuranRuntimeAvailability availabilityOf<T>(QuranRuntimeOwner<T> owner) {
  if (owner.isInitialized) return QuranRuntimeAvailability.alreadyPrepared;
  if (owner.isInitializing) return QuranRuntimeAvailability.joinedInFlight;
  return QuranRuntimeAvailability.coldStart;
}

/// One bounded, idempotent background preparation against an
/// application-scoped Quran runtime owner.
///
/// [begin] is fire-and-forget and returns synchronously: it must only be
/// called after the hosting shell presented its first frame, and it must
/// never be awaited by any UI. The preparation reuses the owner's
/// single-flight initialization, so a Quran entry tapped while the
/// preparation is still running joins the exact same future instead of
/// creating a second initialization. A failed preparation is contained here
/// and never cached by the owner, so the next real entry request retries
/// initialization through the normal, fully verified path. Only one
/// background attempt is made per process; retries belong to real entries.
final class QuranRuntimePreparation<T> {
  QuranRuntimePreparation({
    required QuranRuntimeOwner<T> owner,
    required this.trigger,
  }) : _owner = owner;

  final QuranRuntimeOwner<T> _owner;

  /// Recorded in the QuranPerf preparation begin line.
  final String trigger;

  bool _began = false;

  /// True once [begin] was requested in this process.
  bool get isScheduled => _began;

  /// Requests one opportunistic preparation. Safe to call repeatedly; only
  /// the first call schedules work.
  void begin() {
    if (_began) return;
    _began = true;
    QuranPerformanceTrace.beginPreparation(trigger);
    _owner.open().then(
      (_) => QuranPerformanceTrace.finishPreparation('quran-core-prepared'),
      onError: (Object error, StackTrace stackTrace) {
        QuranPerformanceTrace.finishPreparation('quran-core-preparation-failed');
      },
    );
  }
}
