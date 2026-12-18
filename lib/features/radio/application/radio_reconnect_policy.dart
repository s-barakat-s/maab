import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';

/// Bounded automatic reconnect policy for live radio transport failures.
///
/// Every window is enforced with cancellable one-shot Dart timers. There
/// is no periodic network polling, no connectivity probing, no recursive
/// or unbounded retrying, and no background catalog refresh.
final class RadioReconnectPolicy {
  const RadioReconnectPolicy({
    this.initialStartupDeadline = defaultInitialStartupDeadline,
    this.bufferingDeadline = defaultBufferingDeadline,
    this.maximumAttempts = defaultMaximumAttempts,
    this.delays = defaultDelays,
    this.stablePlaybackResetInterval = defaultStablePlaybackResetInterval,
  });

  /// Initial startup deadline for explicit and reconnect attempts,
  /// enforced by the shared player's live startup deadline.
  static const Duration defaultInitialStartupDeadline = Duration(seconds: 15);

  /// Post-start continuous buffering deadline.
  static const Duration defaultBufferingDeadline = Duration(seconds: 45);

  /// Maximum automatic reconnect attempts per outage.
  static const int defaultMaximumAttempts = 16;

  /// Reconnect delays back off to a 30-second cap. Sixteen attempts
  /// keep a background live session recoverable through several
  /// minutes of network/Samsung background restriction instead of
  /// giving up after four attempts (<6 minutes reported on device).
  static const List<Duration> defaultDelays = [
    Duration(seconds: 1),
    Duration(seconds: 3),
    Duration(seconds: 7),
    Duration(seconds: 15),
    Duration(seconds: 30),
  ];

  /// Uninterrupted stable playback required to restore the outage budget.
  static const Duration defaultStablePlaybackResetInterval = Duration(
    seconds: 30,
  );

  final Duration initialStartupDeadline;
  final Duration bufferingDeadline;
  final int maximumAttempts;
  final List<Duration> delays;
  final Duration stablePlaybackResetInterval;

  /// Delay before the reconnect attempt at zero-based index [attempt].
  ///
  /// Indices beyond the delay list reuse the final delay.
  Duration delayForAttempt(int attempt) {
    if (delays.isEmpty) return Duration.zero;
    final index = attempt < 0
        ? 0
        : (attempt >= delays.length ? delays.length - 1 : attempt);
    return delays[index];
  }

  /// Whether [failure] is a recoverable live transport condition eligible
  /// for bounded automatic reconnection.
  ///
  /// The specification permits retries only for recoverable live
  /// transport failures, unexpected stream completion, and post-start
  /// buffering timeouts. Unavailable stations, invalid URIs, unsupported
  /// capabilities, and native-stop completion failures are never retried.
  /// Startup deadline timeouts are deliberately excluded: they are not a
  /// transport-reported failure, and an unclassified condition keeps its
  /// original typed failure instead of being retried.
  static bool isRecoverable(RadioPlaybackFailure failure) =>
      failure is RadioStreamFailure ||
      failure is RadioUnexpectedCompletionFailure ||
      failure is RadioBufferingTimeoutFailure;
}
