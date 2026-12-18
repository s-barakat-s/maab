import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/radio/application/radio_reconnect_policy.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Resolves a station ID through the eligible playback lookup and
/// revalidates its stream URI. Returns null when the station is missing,
/// excluded, or no longer eligible. Never throws.
typedef RadioStationResolver =
    Future<RadioStation?> Function(String stationId);

/// Radio's feature controller on the shared application media session.
///
/// Ownership flows through [ApplicationMediaRuntime.reserveActivation] and
/// [ApplicationMediaRuntime.activateIfCurrent]. Every station selection
/// and every transport attempt bumps a playback generation, and every
/// asynchronous boundary rechecks session, generation, and ownership, so
/// stale loads, errors, and completions can never stop, pause, or replace
/// a newer owner's audio. The controller never disposes the shared
/// AudioPlayer.
final class RadioMediaController extends ChangeNotifier
    implements
        ApplicationMediaController,
        ApplicationMediaProcessingStateProvider,
        ApplicationMediaSupplementProvider,
        ApplicationMediaAutoResumeProvider {
  RadioMediaController({
    required ApplicationMediaPlayback playback,
    required ApplicationMediaRuntime mediaRuntime,
    required RadioStationResolver resolveStation,
    RadioReconnectPolicy reconnectPolicy = const RadioReconnectPolicy(),
    Future<bool> Function()? transportPermitted,
    Future<void> Function(String stationId)? onPlaybackEstablished,
  }) : _livePlayback =
           playback is ApplicationLiveMediaPlayback
           ? playback as ApplicationLiveMediaPlayback
           : null,
       _mediaRuntime = mediaRuntime,
       _resolveStation = resolveStation,
       _reconnectPolicy = reconnectPolicy,
       _transportPermitted = transportPermitted,
       _onPlaybackEstablished = onPlaybackEstablished;

  final ApplicationLiveMediaPlayback? _livePlayback;
  final ApplicationMediaRuntime _mediaRuntime;
  final RadioStationResolver _resolveStation;
  final RadioReconnectPolicy _reconnectPolicy;
  final Future<bool> Function()? _transportPermitted;
  final Future<void> Function(String stationId)? _onPlaybackEstablished;
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  StreamSubscription<ApplicationLiveMediaEvent>? _liveEventSubscription;

  _RadioSelection? _selection;
  int _generation = 0;

  /// Changes on every user-intent change (station selection, manual
  /// play/pause/stop, session end) so an interruption auto-resume can
  /// prove the user did not intervene while interrupted.
  int _intentRevision = 0;

  @override
  bool get allowsInterruptionAutoResume => true;

  @override
  int get playbackIntentRevision => _intentRevision;
  RadioPlaybackState _state = const RadioPlaybackState(
    selectedStationId: null,
    generation: 0,
    status: RadioPlaybackStatus.idle,
  );

  // One cancellable timer per lifecycle role; never more than one of each
  // pending at a time.
  Timer? _reconnectTimer;
  Timer? _bufferingWatchdog;
  Timer? _stablePlaybackTimer;

  /// Zero-based index of the upcoming automatic reconnect attempt within
  /// the current outage; restored to zero after stable playback.
  int _nextReconnectAttempt = 0;
  RadioPlaybackFailure? _lastFailure;
  bool _transportIsReconnectAttempt = false;
  bool _transportReachedPlaying = false;
  DateTime? _transportStartedAt;

  /// Immutable live playback snapshot.
  RadioPlaybackState get playbackState => _state;

  /// Feature-owned supplement recognized by the shared player's Radio
  /// presentation branch; the shared router treats the value as opaque.
  @override
  Object get mediaSupplement => this;

  /// The station of the retained selection, when present.
  RadioStation? get selectedStation => _selection?.station;

  /// Typed diagnostics for future Radio UI surfaces.
  RadioPlaybackDiagnostics get diagnostics => RadioPlaybackDiagnostics(
    stationId: _state.selectedStationId,
    status: _state.status,
    reconnectAttempt: _state.reconnectAttempt,
    failure: _state.failure,
    connectionElapsed:
        _transportStartedAt == null
        ? Duration.zero
        : DateTime.now().difference(_transportStartedAt!),
  );

  // ------------------------------------------------------- shared contract

  @override
  bool get isActive => switch (_state.status) {
    RadioPlaybackStatus.connecting ||
    RadioPlaybackStatus.buffering ||
    RadioPlaybackStatus.playing ||
    RadioPlaybackStatus.paused ||
    RadioPlaybackStatus.reconnecting => true,
    RadioPlaybackStatus.idle ||
    RadioPlaybackStatus.stopped ||
    RadioPlaybackStatus.error => false,
  };

  /// Session intent flag: a live session is running once a connection has
  /// been requested, so the interruption coordinator can pause it during
  /// connecting, buffering, and reconnecting, and the notification
  /// surfaces the active session early. This is never published as the
  /// [RadioPlaybackStatus.playing] status: playing is only set when the
  /// player reports playing with ProcessingState.ready.
  @override
  bool get isPlaying => switch (_state.status) {
    RadioPlaybackStatus.connecting ||
    RadioPlaybackStatus.buffering ||
    RadioPlaybackStatus.playing ||
    RadioPlaybackStatus.reconnecting => true,
    RadioPlaybackStatus.idle ||
    RadioPlaybackStatus.paused ||
    RadioPlaybackStatus.stopped ||
    RadioPlaybackStatus.error => false,
  };

  @override
  Duration get position => Duration.zero;

  @override
  ValueListenable<Duration> get positionListenable => _position;

  @override
  double get speed => 1.0;

  @override
  ApplicationMediaMetadata? get metadata {
    final selection = _selection;
    if (!isActive || selection == null) return null;
    final station = selection.station;
    return ApplicationMediaMetadata(
      id: station.stationId,
      title: station.name,
      album: station.category.arabicLabel,
      // Internal non-null duration contract; the shared handler keeps the
      // platform MediaItem unbounded for live media.
      duration: Duration.zero,
      isLive: true,
    );
  }

  @override
  List<ApplicationMediaMetadata> get queue => const [];

  @override
  int? get queueIndex => null;

  /// Radio publishes play, pause, and stop only; never seek, speed, or
  /// skip actions.
  @override
  ApplicationMediaCapabilities get capabilities =>
      switch (_state.status) {
        RadioPlaybackStatus.connecting ||
        RadioPlaybackStatus.buffering ||
        RadioPlaybackStatus.playing ||
        RadioPlaybackStatus.reconnecting => const ApplicationMediaCapabilities(
          canPause: true,
          canStop: true,
        ),
        RadioPlaybackStatus.paused => const ApplicationMediaCapabilities(
          canPlay: true,
          canStop: true,
        ),
        // A failed session with a retained station allows manual retry.
        RadioPlaybackStatus.error => ApplicationMediaCapabilities(
          canPlay: _selection != null,
          canStop: _selection != null,
        ),
        RadioPlaybackStatus.idle ||
        RadioPlaybackStatus.stopped => const ApplicationMediaCapabilities(),
      };

  @override
  ApplicationMediaProcessingState get processingState =>
      switch (_state.status) {
        RadioPlaybackStatus.idle => ApplicationMediaProcessingState.idle,
        RadioPlaybackStatus.connecting =>
          ApplicationMediaProcessingState.loading,
        // Pending automatic recovery publishes buffering with active
        // playback intent.
        RadioPlaybackStatus.buffering ||
        RadioPlaybackStatus.reconnecting =>
          ApplicationMediaProcessingState.buffering,
        RadioPlaybackStatus.playing ||
        RadioPlaybackStatus.paused => ApplicationMediaProcessingState.ready,
        // audio_service 0.18 exposes no error state; a failed session is
        // published as a terminated (idle) session.
        RadioPlaybackStatus.stopped ||
        RadioPlaybackStatus.error => ApplicationMediaProcessingState.idle,
      };

  // -------------------------------------------------------------- commands

  /// Starts an explicit station selection on the shared player.
  void playStation(RadioStation station) {
    _intentRevision++;
    if (_livePlayback == null) {
      reportRejectedStation(
        station.stationId,
        const RadioLiveUnsupportedFailure(),
      );
      return;
    }
    _cancelRadioTimers();
    _nextReconnectAttempt = 0;
    _lastFailure = null;
    _selection = _RadioSelection(station);
    _connectLive();
  }

  /// Manual resume or retry of the retained selection through a fresh
  /// authorized operation.
  ///
  /// Resumes reconnect to the live broadcast; retries start a new outage
  /// budget within the same logical listening session, so history stays
  /// single-write.
  @override
  Future<void> play() async {
    _intentRevision++;
    if (!capabilities.canPlay) return;
    final livePlayback = _livePlayback;
    if (livePlayback == null) return;
    final stationId = _selection?.station.stationId;
    if (stationId == null) return;
    // A fresh activation orders this manual operation against newer user
    // requests; automatic reconnects never claim one.
    final activation = _mediaRuntime.reserveActivation();
    final activated = await _mediaRuntime.activateIfCurrent(
      this,
      activation,
    );
    if (!activated) return;
    if (!capabilities.canPlay) return;
    // Resolve the retained station afresh through the eligible lookup
    // and revalidate its URI.
    RadioStation? station;
    try {
      station = await _resolveStation(stationId);
    } on Object {
      station = null;
    }
    if (!capabilities.canPlay) return;
    if (station == null) {
      reportRejectedStation(
        stationId,
        RadioStationUnavailableFailure(stationId),
      );
      return;
    }
    // Playback-policy gate (Wi-Fi-only): every explicit manual
    // resume/retry rechecks eligibility before starting a transport.
    if (!await _isTransportPermitted()) return;
    if (!capabilities.canPlay) return;
    final selection = _selection;
    if (selection == null) return;
    // The retained logical session continues; a manual action opens a
    // fresh outage budget.
    selection.station = station;
    _cancelRadioTimers();
    _nextReconnectAttempt = 0;
    _lastFailure = null;
    _connectLive();
  }

  /// Evaluates the playback-policy gate; when the policy blocks the
  /// transport the session enters a terminal policy failure that retains
  /// the station for explicit manual resume.
  Future<bool> _isTransportPermitted() async {
    final gate = _transportPermitted;
    if (gate == null) return true;
    bool permitted = false;
    try {
      permitted = await gate();
    } on Object {
      permitted = false;
    }
    if (permitted) return true;
    final stationId = _selection?.station.stationId;
    if (stationId != null) {
      reportPolicyBlocked(stationId, RadioNetworkPolicyFailure(stationId));
    }
    return false;
  }

  /// Alias of [play] matching the radio command surface.
  Future<void> resume() => play();

  /// Pauses by releasing the live connection while retaining the selected
  /// station. Cancels pending start, reconnect, watchdog, and stability
  /// operations.
  @override
  Future<void> pause() async {
    _intentRevision++;
    if (!capabilities.canPause) return;
    _generation++;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _publishStatus(RadioPlaybackStatus.paused);
    await _livePlayback?.stopLive();
  }

  /// Stops the session: releases the stream and terminates pending
  /// operations.
  @override
  Future<void> stop() async {
    _intentRevision++;
    _generation++;
    _selection = null;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _publishStatus(RadioPlaybackStatus.stopped);
    await _livePlayback?.stopLive();
  }

  /// Records a rejected station without ever claiming audio ownership.
  void reportRejectedStation(String stationId, RadioPlaybackFailure failure) {
    _generation++;
    _selection = null;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _lastFailure = failure;
    _state = RadioPlaybackState(
      selectedStationId: stationId,
      generation: _generation,
      status: RadioPlaybackStatus.error,
      failure: failure,
      maximumReconnectAttempts: _reconnectPolicy.maximumAttempts,
    );
    notifyListeners();
  }

  /// Clears stale radio state without touching shared playback owned
  /// elsewhere.
  void abandonStaleSession() {
    _generation++;
    _selection = null;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _publishStatus(RadioPlaybackStatus.stopped);
  }

  // -------------------------------------------------- unsupported surface

  // Live radio has no seek, speed, or skip semantics; the inherited
  // commands stay harmless no-ops.

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> skipToPrevious() async {}

  @override
  Future<void> skipToNext() async {}

  // -------------------------------------------------------------- internals

  /// Issues a fresh transport attempt for the current selection.
  void _connectLive({bool reconnectAttempt = false}) {
    final livePlayback = _livePlayback;
    final selection = _selection;
    if (livePlayback == null || selection == null) return;
    _cancelRadioTimers();
    selection.generation = ++_generation;
    _transportIsReconnectAttempt = reconnectAttempt;
    _transportReachedPlaying = false;
    _transportStartedAt = DateTime.now();
    if (reconnectAttempt) {
      // Reconnect attempts keep publishing the reconnecting status with
      // active playback intent while recovery executes.
      _publishReconnecting();
    } else {
      _publishStatus(RadioPlaybackStatus.connecting);
    }
    // A fresh subscription receives only events added after it
    // subscribes; events queued by a superseded operation are discarded
    // together with the cancelled subscription, so stale completions can
    // never update this newer session.
    _endLiveEventSubscription();
    _liveEventSubscription = livePlayback.liveEvents.listen(_handleLiveEvent);
    final token = selection.generation;
    final stationId = selection.station.stationId;
    // The start command never waits for the broadcast: startup outcome and
    // mid-playback transitions arrive through the typed event stream, and
    // the guarded future below only converts startup failures.
    unawaited(
      livePlayback.startLive(selection.station.streamUri).catchError((
        Object error,
      ) {
        if (token != _generation) return;
        final status = _state.status;
        if (status == RadioPlaybackStatus.connecting ||
            status == RadioPlaybackStatus.buffering ||
            status == RadioPlaybackStatus.reconnecting) {
          _handleTransportFailure(stationId, _failureFromError(error, stationId));
        }
      }),
    );
  }

  void _handleLiveEvent(ApplicationLiveMediaEvent event) {
    final selection = _selection;
    if (selection == null || selection.generation != _generation) return;
    switch (event) {
      case ApplicationLiveMediaConnectingEvent():
        // Reconnect attempts keep the published reconnecting status.
        if (!_transportIsReconnectAttempt) {
          _publishStatus(RadioPlaybackStatus.connecting);
        }
      case ApplicationLiveMediaBufferingEvent():
        // Leaving the ready + playing condition cancels the stability
        // window.
        _cancelStablePlaybackTimer();
        if (!_transportIsReconnectAttempt) {
          _publishStatus(RadioPlaybackStatus.buffering);
        }
        _armBufferingWatchdog(selection.station.stationId);
      case ApplicationLiveMediaPlayingEvent():
        _transportReachedPlaying = true;
        _cancelBufferingWatchdog();
        _armStablePlaybackTimer();
        _publishStatus(RadioPlaybackStatus.playing);
        selection.reachedPlayingReady = true;
        if (!selection.historyRecorded) {
          // History is written once per successful selection session when
          // it first reaches playing + ready; buffering transitions and
          // reconnects never re-write it.
          selection.historyRecorded = true;
          _notifyPlaybackEstablished(selection.station.stationId);
        }
      case ApplicationLiveMediaEndedEvent(:final outcome, :final error):
        switch (outcome) {
          case ApplicationLiveMediaEnd.stopped:
          case ApplicationLiveMediaEnd.replaced:
            // Command-driven transitions already applied.
            break;
          case ApplicationLiveMediaEnd.failed:
            _handleTransportFailure(
              selection.station.stationId,
              RadioStreamFailure(selection.station.stationId, cause: error),
            );
          case ApplicationLiveMediaEnd.timedOut:
            _handleTransportFailure(
              selection.station.stationId,
              RadioStartupTimeoutFailure(selection.station.stationId),
            );
          case ApplicationLiveMediaEnd.unexpectedlyCompleted:
            _handleTransportFailure(
              selection.station.stationId,
              RadioUnexpectedCompletionFailure(selection.station.stationId),
            );
        }
    }
  }

  /// Classifies a transport failure and either enters the bounded
  /// reconnect policy or a terminal error.
  void _handleTransportFailure(
    String stationId,
    RadioPlaybackFailure failure,
  ) {
    final selection = _selection;
    if (selection == null) return;
    // Ownership loss never triggers retries and must not touch playback
    // owned elsewhere.
    if (!_mediaRuntime.isActiveController(this)) {
      abandonStaleSession();
      return;
    }
    _lastFailure = failure;
    final isRecoverableReconnectTimeout =
        _transportIsReconnectAttempt &&
        failure is RadioStartupTimeoutFailure;
    // Automatic reconnection is permitted only after this logical session
    // previously reached playing + ready. An explicit startup timeout stays
    // terminal, while a timeout inside an automatic reconnect consumes that
    // attempt and continues the remaining bounded retry budget.
    if (!selection.reachedPlayingReady ||
        (!RadioReconnectPolicy.isRecoverable(failure) &&
            !isRecoverableReconnectTimeout)) {
      _enterTerminalFailure(stationId, failure);
      return;
    }
    if (_nextReconnectAttempt >= _reconnectPolicy.maximumAttempts) {
      _enterTerminalFailure(stationId, failure);
      return;
    }
    _scheduleReconnect(stationId, failure);
  }

  /// Cancels the obsolete transport attempt, releases its connection, and
  /// schedules the next bounded reconnect delay.
  void _scheduleReconnect(String stationId, RadioPlaybackFailure failure) {
    final livePlayback = _livePlayback;
    if (livePlayback == null) {
      _enterTerminalFailure(stationId, failure);
      return;
    }
    // Steps 1-3: cancel the obsolete transport attempt and release its
    // stream connection; the generation bump makes its remaining events
    // and duplicate error notifications inert.
    _generation++;
    _endLiveEventSubscription();
    _cancelBufferingWatchdog();
    _cancelStablePlaybackTimer();
    unawaited(livePlayback.stopLive());
    // Step 4: one scheduled delay per outage step; duplicate errors from
    // the same attempt cannot queue a second timer.
    _cancelReconnectTimer();
    final upcomingAttempt = _nextReconnectAttempt;
    final delay = _reconnectPolicy.delayForAttempt(upcomingAttempt);
    _nextReconnectAttempt = upcomingAttempt + 1;
    final timerToken = _generation;
    _reconnectTimer = Timer(delay, () {
      _reconnectTimer = null;
      _runScheduledReconnect(timerToken, stationId);
    });
    _state = RadioPlaybackState(
      selectedStationId: stationId,
      generation: _generation,
      status: RadioPlaybackStatus.reconnecting,
      failure: failure,
      reconnectAttempt: _nextReconnectAttempt,
      maximumReconnectAttempts: _reconnectPolicy.maximumAttempts,
      scheduledRetryDelay: delay,
    );
    notifyListeners();
  }

  /// Step 5: rechecks session, ownership, generation, and playback intent
  /// when the reconnect timer fires.
  void _runScheduledReconnect(int timerToken, String stationId) {
    if (timerToken != _generation) return;
    if (_state.status != RadioPlaybackStatus.reconnecting) return;
    if (!_mediaRuntime.isActiveController(this)) {
      abandonStaleSession();
      return;
    }
    final selection = _selection;
    if (selection == null) return;
    unawaited(_executeReconnectAttempt(timerToken, stationId));
  }

  /// Steps 6-8: resolves the same station through the eligible lookup,
  /// revalidates its URI, and starts a fresh transport attempt without
  /// claiming a new ownership activation.
  Future<void> _executeReconnectAttempt(
    int token,
    String stationId,
  ) async {
    RadioStation? station;
    try {
      station = await _resolveStation(stationId);
    } on Object {
      station = null;
    }
    if (token != _generation) return;
    if (_state.status != RadioPlaybackStatus.reconnecting) return;
    if (!_mediaRuntime.isActiveController(this)) {
      abandonStaleSession();
      return;
    }
    if (station == null) {
      // The station left the eligible catalog during the outage; it is
      // unavailable and never retried automatically.
      _enterTerminalFailure(
        stationId,
        RadioStationUnavailableFailure(stationId),
      );
      return;
    }
    // Playback-policy gate (Wi-Fi-only): eligibility is rechecked before
    // every reconnect transport attempt.
    if (!await _isTransportPermitted()) return;
    if (token != _generation) return;
    if (_state.status != RadioPlaybackStatus.reconnecting) return;
    final selection = _selection;
    if (selection == null) return;
    selection.station = station;
    // The same logical listening session continues; this transport
    // attempt gets its own generation.
    _connectLive(reconnectAttempt: true);
  }

  /// Terminal playback-policy block: the Wi-Fi-only policy stopped this
  /// session. The stream is released and the station is retained for
  /// explicit manual resume; recovery attempts are cancelled through the
  /// existing terminal path. Never called for another feature's audio.
  void reportPolicyBlocked(String stationId, RadioPlaybackFailure failure) {
    if (!_mediaRuntime.isActiveController(this)) {
      abandonStaleSession();
      return;
    }
    _enterTerminalFailure(stationId, failure);
  }

  /// Terminal failure: error status, released connection, cancelled
  /// timers, cleared playback intent; the station stays retained for
  /// manual retry.
  void _enterTerminalFailure(String stationId, RadioPlaybackFailure failure) {
    _generation++;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _lastFailure = failure;
    unawaited(_livePlayback?.stopLive());
    _state = RadioPlaybackState(
      selectedStationId: _selection?.station.stationId ?? stationId,
      generation: _generation,
      status: RadioPlaybackStatus.error,
      failure: failure,
      reconnectAttempt: _nextReconnectAttempt,
      maximumReconnectAttempts: _reconnectPolicy.maximumAttempts,
    );
    notifyListeners();
  }

  /// Arms the single post-start buffering watchdog. Duplicate buffering
  /// events never restart the deadline, and startup attempts stay under
  /// the 15-second startup deadline instead.
  void _armBufferingWatchdog(String stationId) {
    if (!_transportReachedPlaying) return;
    if (_bufferingWatchdog != null) return;
    final token = _generation;
    _bufferingWatchdog = Timer(_reconnectPolicy.bufferingDeadline, () {
      _bufferingWatchdog = null;
      // Verify session identity, transport generation, ownership, and
      // playback intent before acting.
      if (token != _generation) return;
      if (_state.status != RadioPlaybackStatus.buffering) return;
      if (!_mediaRuntime.isActiveController(this)) {
        abandonStaleSession();
        return;
      }
      // On expiry the current transport attempt is terminated by the
      // reconnect policy's cancellation steps.
      _handleTransportFailure(
        stationId,
        RadioBufferingTimeoutFailure(stationId),
      );
    });
  }

  /// Arms the stability window: 30 uninterrupted seconds of playing +
  /// ready restore the outage budget. Leaving the condition cancels it,
  /// and duplicate playing events never restart the window.
  void _armStablePlaybackTimer() {
    if (_stablePlaybackTimer != null) return;
    final token = _generation;
    _stablePlaybackTimer = Timer(
      _reconnectPolicy.stablePlaybackResetInterval,
      () {
        _stablePlaybackTimer = null;
        if (token != _generation) return;
        if (_state.status != RadioPlaybackStatus.playing) return;
        _nextReconnectAttempt = 0;
        _publishStatus(RadioPlaybackStatus.playing);
      },
    );
  }

  RadioPlaybackFailure _failureFromError(Object error, String stationId) =>
      switch (error) {
        ApplicationLiveStartupTimeoutException() =>
          RadioStartupTimeoutFailure(stationId),
        ApplicationLiveUnexpectedCompletionException() =>
          RadioUnexpectedCompletionFailure(stationId),
        // A failed or timed-out native stop is never retried: issuing
        // overlapping replacement source commands is prohibited.
        ApplicationLiveStopCompletionException() =>
          RadioPlayerStopFailure(stationId, cause: error),
        _ => RadioStreamFailure(stationId, cause: error),
      };

  void _publishStatus(RadioPlaybackStatus status) {
    final stationId = _selection?.station.stationId;
    if (_state.status == status &&
        _state.selectedStationId == stationId &&
        _state.generation == _generation &&
        _state.reconnectAttempt == _nextReconnectAttempt &&
        _state.scheduledRetryDelay == null &&
        identical(_state.failure, _lastFailure)) {
      return;
    }
    _state = RadioPlaybackState(
      selectedStationId: stationId,
      generation: _generation,
      status: status,
      failure: _lastFailure,
      reconnectAttempt: _nextReconnectAttempt,
      maximumReconnectAttempts: _reconnectPolicy.maximumAttempts,
    );
    notifyListeners();
  }

  void _publishReconnecting() {
    final stationId = _selection?.station.stationId;
    if (_state.status == RadioPlaybackStatus.reconnecting &&
        _state.selectedStationId == stationId &&
        _state.generation == _generation &&
        _state.scheduledRetryDelay == null &&
        identical(_state.failure, _lastFailure)) {
      return;
    }
    _state = RadioPlaybackState(
      selectedStationId: stationId,
      generation: _generation,
      status: RadioPlaybackStatus.reconnecting,
      failure: _lastFailure,
      reconnectAttempt: _nextReconnectAttempt,
      maximumReconnectAttempts: _reconnectPolicy.maximumAttempts,
    );
    notifyListeners();
  }

  void _notifyPlaybackEstablished(String stationId) {
    final callback = _onPlaybackEstablished;
    if (callback == null) return;
    // Preference persistence is best-effort and never interrupts
    // otherwise successful audio playback.
    callback(stationId).ignore();
  }

  void _cancelRadioTimers() {
    _cancelReconnectTimer();
    _cancelBufferingWatchdog();
    _cancelStablePlaybackTimer();
  }

  void _cancelReconnectTimer() {
    _reconnectTimer?.cancel();
    _reconnectTimer = null;
  }

  void _cancelBufferingWatchdog() {
    _bufferingWatchdog?.cancel();
    _bufferingWatchdog = null;
  }

  void _cancelStablePlaybackTimer() {
    _stablePlaybackTimer?.cancel();
    _stablePlaybackTimer = null;
  }

  void _endLiveEventSubscription() {
    unawaited(_liveEventSubscription?.cancel());
    _liveEventSubscription = null;
  }

  @override
  void dispose() {
    _generation++;
    _selection = null;
    _cancelRadioTimers();
    _endLiveEventSubscription();
    _position.dispose();
    super.dispose();
  }
}

/// One explicit station selection session, retained across pauses and
/// automatic reconnects so the same live broadcast can be resumed or
/// retried.
class _RadioSelection {
  _RadioSelection(this.station);

  /// The latest eligible resolution of the selected station.
  RadioStation station;

  /// Controller playback generation that owns the active transport
  /// attempt.
  int generation = 0;

  /// Whether this logical session ever reached playing + ready.
  bool reachedPlayingReady = false;

  /// Whether listening history was already recorded for this selection.
  bool historyRecorded = false;
}
