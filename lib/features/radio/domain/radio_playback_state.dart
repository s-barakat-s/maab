/// Typed reason a radio session ended in failure.
sealed class RadioPlaybackFailure {
  const RadioPlaybackFailure();

  /// Stable diagnostic category label derived from the failure type.
  String get category => runtimeType.toString();
}

/// The station is missing from the eligible playback lookup.
final class RadioStationUnavailableFailure extends RadioPlaybackFailure {
  const RadioStationUnavailableFailure(this.stationId);

  final String stationId;
}

/// The station's stream URI failed independent revalidation.
final class RadioInvalidStreamFailure extends RadioPlaybackFailure {
  const RadioInvalidStreamFailure(this.stationId, this.streamUri);

  final String stationId;
  final Uri streamUri;
}

/// The shared player does not expose live playback support.
final class RadioLiveUnsupportedFailure extends RadioPlaybackFailure {
  const RadioLiveUnsupportedFailure();
}

/// The live start did not reach playing + ready within the startup
/// deadline.
final class RadioStartupTimeoutFailure extends RadioPlaybackFailure {
  const RadioStartupTimeoutFailure(this.stationId);

  final String stationId;
}

/// The live stream failed while loading or during playback.
final class RadioStreamFailure extends RadioPlaybackFailure {
  const RadioStreamFailure(this.stationId, {this.cause});

  final String stationId;
  final Object? cause;
}

/// The live stream completed unexpectedly instead of continuing.
final class RadioUnexpectedCompletionFailure extends RadioPlaybackFailure {
  const RadioUnexpectedCompletionFailure(this.stationId);

  final String stationId;
}

/// Continuous post-start buffering exceeded the buffering deadline.
final class RadioBufferingTimeoutFailure extends RadioPlaybackFailure {
  const RadioBufferingTimeoutFailure(this.stationId);

  final String stationId;
}

/// The shared player's native stop did not complete within its bound, so
/// no replacement source command was issued.
final class RadioPlayerStopFailure extends RadioPlaybackFailure {
  const RadioPlayerStopFailure(this.stationId, {this.cause});

  final String stationId;
  final Object? cause;
}

/// The Wi-Fi-only playback policy blocked or stopped this session because
/// the current default network is not an eligible Wi-Fi network.
final class RadioNetworkPolicyFailure extends RadioPlaybackFailure {
  const RadioNetworkPolicyFailure(this.stationId);

  final String stationId;
}

/// Live radio playback status.
enum RadioPlaybackStatus {
  /// No station was ever selected.
  idle,

  /// The live source is loading.
  connecting,

  /// Active playback intent exists but the player is buffering.
  buffering,

  /// The player reports playing with ProcessingState.ready.
  playing,

  /// Paused by the user or the interruption coordinator; the live
  /// connection is released and the station retained.
  paused,

  /// Bounded automatic recovery is pending or executing.
  reconnecting,

  /// Explicit termination or ownership takeover.
  stopped,

  /// The current session failed, timed out, or unexpectedly completed.
  error,
}

/// Immutable snapshot of one radio playback moment.
class RadioPlaybackState {
  const RadioPlaybackState({
    required this.selectedStationId,
    required this.generation,
    required this.status,
    this.failure,
    this.reconnectAttempt = 0,
    this.maximumReconnectAttempts = 0,
    this.scheduledRetryDelay,
  });

  /// Stable ID of the selected station, when one is selected.
  final String? selectedStationId;

  /// The controller playback generation that published this state.
  final int generation;

  final RadioPlaybackStatus status;

  /// Last typed failure, when present.
  final RadioPlaybackFailure? failure;

  /// Current automatic reconnect attempt within the outage; zero when no
  /// outage is pending.
  final int reconnectAttempt;

  /// Maximum automatic reconnect attempts per outage.
  final int maximumReconnectAttempts;

  /// Scheduled delay before the pending reconnect attempt, when one is
  /// scheduled.
  final Duration? scheduledRetryDelay;

  /// Whether an active playback intent exists for the retained station.
  bool get hasActivePlaybackIntent => switch (status) {
    RadioPlaybackStatus.connecting ||
    RadioPlaybackStatus.buffering ||
    RadioPlaybackStatus.playing ||
    RadioPlaybackStatus.reconnecting => true,
    RadioPlaybackStatus.idle ||
    RadioPlaybackStatus.paused ||
    RadioPlaybackStatus.stopped ||
    RadioPlaybackStatus.error => false,
  };
}

/// Read-only diagnostics for future Radio UI surfaces.
///
/// Contains only approved diagnostic fields; no signed URLs, tokens,
/// response bodies, personal data, or continuous position updates.
class RadioPlaybackDiagnostics {
  const RadioPlaybackDiagnostics({
    required this.stationId,
    required this.status,
    required this.reconnectAttempt,
    required this.failure,
    required this.connectionElapsed,
  });

  final String? stationId;
  final RadioPlaybackStatus status;
  final int reconnectAttempt;
  final RadioPlaybackFailure? failure;
  final Duration connectionElapsed;
}
