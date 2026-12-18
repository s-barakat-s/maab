import 'dart:async';

import 'package:just_audio/just_audio.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';

class ApplicationMediaSource {
  const ApplicationMediaSource.asset(
    this.assetPath, {
    this.clipStart,
    this.clipEnd,
  }) : fileUri = null;

  const ApplicationMediaSource.file(
    this.fileUri, {
    this.clipStart,
    this.clipEnd,
  }) : assetPath = null;

  /// A remote (https) source, streamed by the shared player.
  const ApplicationMediaSource.uri(this.fileUri, {this.clipStart, this.clipEnd})
    : assetPath = null;

  final String? assetPath;
  final Uri? fileUri;
  final Duration? clipStart;
  final Duration? clipEnd;

  Duration? get clipDuration {
    final start = clipStart;
    final end = clipEnd;
    return start == null || end == null ? null : end - start;
  }
}

/// Non-owning playback access granted to feature-specific source adapters.
abstract interface class ApplicationMediaPlayback {
  Stream<Duration> get positionStream;
  Stream<Duration?> get durationStream;

  Future<Duration?> play(
    ApplicationMediaSource source, {
    Duration initialPosition = Duration.zero,
  });
  Future<void> pause();
  Future<void> resume();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> stop();
}

/// Optional native queue support for features that have already prepared every
/// local source. Implementations must use the same player engine as [play].
abstract interface class ApplicationMediaSequencePlayback {
  Stream<int?> get currentSequenceIndexStream;

  /// Starts a native sequence and completes with `true` only after its final
  /// source completes naturally. A stop or replacement completes with `false`.
  Future<bool> playSequence(
    List<ApplicationMediaSource> sources, {
    int initialIndex = 0,
  });

  Future<void> seekToSequenceIndex(int index);
}

/// Why a live operation ended.
enum ApplicationLiveMediaEnd {
  /// Cancelled by an explicit [ApplicationLiveMediaPlayback.stopLive].
  stopped,

  /// Superseded by another playback source on the shared player.
  replaced,

  /// The source failed while loading or during playback.
  failed,

  /// The startup deadline elapsed before playing + ready.
  timedOut,

  /// The stream completed instead of continuing.
  unexpectedlyCompleted,
}

/// Progression of the active live operation.
sealed class ApplicationLiveMediaEvent {
  const ApplicationLiveMediaEvent();
}

/// The live source began loading.
final class ApplicationLiveMediaConnectingEvent
    extends ApplicationLiveMediaEvent {
  const ApplicationLiveMediaConnectingEvent();
}

/// The player is buffering while live playback intent is active.
final class ApplicationLiveMediaBufferingEvent
    extends ApplicationLiveMediaEvent {
  const ApplicationLiveMediaBufferingEvent();
}

/// The live stream is playing with ProcessingState.ready.
final class ApplicationLiveMediaPlayingEvent extends ApplicationLiveMediaEvent {
  const ApplicationLiveMediaPlayingEvent();
}

/// The live operation ended before or during playback.
final class ApplicationLiveMediaEndedEvent extends ApplicationLiveMediaEvent {
  const ApplicationLiveMediaEndedEvent(this.outcome, {this.error});

  final ApplicationLiveMediaEnd outcome;

  /// Underlying error for [ApplicationLiveMediaEnd.failed] and
  /// [ApplicationLiveMediaEnd.timedOut], when available.
  final Object? error;
}

/// A live start did not reach playing + ready within the startup deadline.
final class ApplicationLiveStartupTimeoutException implements Exception {
  const ApplicationLiveStartupTimeoutException(this.uri);

  final Uri uri;

  @override
  String toString() =>
      'ApplicationLiveStartupTimeoutException: live start for $uri did not '
      'reach playing + ready within the startup deadline.';
}

/// A live stream completed instead of continuing.
final class ApplicationLiveUnexpectedCompletionException implements Exception {
  const ApplicationLiveUnexpectedCompletionException(this.uri);

  final Uri uri;

  @override
  String toString() =>
      'ApplicationLiveUnexpectedCompletionException: live stream for $uri '
      'completed unexpectedly.';
}

/// The native stop preceding a live start did not complete within the
/// bounded wait; no replacement source command was issued.
final class ApplicationLiveStopCompletionException implements Exception {
  const ApplicationLiveStopCompletionException([this.cause]);

  final Object? cause;

  @override
  String toString() =>
      'ApplicationLiveStopCompletionException: the native stop did not '
      'settle within the bounded wait'
      '${cause == null ? '' : ': $cause'}.';
}

/// Optional live-stream playback for the shared player.
///
/// Implementations use the same player engine as
/// [ApplicationMediaPlayback.play] and must not alter the completion
/// semantics of local-file, asset, or sequence playback. A live stream is
/// never treated as an ordinary completed recording.
abstract interface class ApplicationLiveMediaPlayback {
  /// Starts the live stream at [uri].
  ///
  /// The returned future completes when the stream first reaches playing
  /// and ready; it never awaits the indefinite broadcast itself. It fails
  /// with [ApplicationLiveStartupTimeoutException] when the startup
  /// deadline is exceeded and with the underlying error when the source
  /// fails. Cancelling through [stopLive] or a replacement completes the
  /// future normally.
  Future<void> startLive(Uri uri);

  /// Cancels the active live operation and releases its stream connection.
  ///
  /// Never serialized behind a pending source load or playback future of
  /// the cancelled operation.
  Future<void> stopLive();

  /// Events of the most recent live operation only; stale operations
  /// cannot publish here.
  Stream<ApplicationLiveMediaEvent> get liveEvents;
}

/// Optional owner-safe live-stream volume support.
///
/// Implementations preserve the shared player's pre-live volume exactly
/// once before the first live mutation and restore it inside [stop],
/// which every non-live source activation runs first, so a delayed live
/// mutation can never affect Quran or Adhkar playback.
abstract interface class ApplicationLiveVolumePlayback {
  /// Applies a live-session volume in the range 0.0–1.0.
  Future<void> setLiveVolume(double volume);
}

/// The disposable player engine owned by the application media runtime.
abstract interface class ApplicationMediaPlayer
    implements ApplicationMediaPlayback {
  Future<void> dispose();
}

final class JustAudioApplicationMediaPlayer
    implements
        ApplicationMediaPlayer,
        ApplicationMediaSequencePlayback,
        ApplicationLiveMediaPlayback,
        ApplicationLiveVolumePlayback {
  JustAudioApplicationMediaPlayer()
    : _player = AudioPlayer(handleInterruptions: false);

  final AudioPlayer _player;
  Completer<Duration?>? _completion;
  Completer<bool>? _sequenceCompletion;
  StreamSubscription<ProcessingState>? _stateSubscription;
  bool _hasPlayableSource = false;
  _LiveOperation? _liveOperation;
  Future<void>? _pendingNativeStop;
  int _liveCommandGeneration = 0;

  /// Pre-live shared-player volume, captured exactly once before the first
  /// live volume mutation and restored when any non-live source takes over.
  double? _preservedNonLiveVolume;
  bool _liveVolumeActive = false;
  Future<void> _liveVolumeOperations = Future<void>.value();
  int _liveVolumeGeneration = 0;
  final StreamController<ApplicationLiveMediaEvent> _liveEvents =
      StreamController<ApplicationLiveMediaEvent>.broadcast();

  /// Startup deadline covering source loading and reaching playing +
  /// ready for one live start.
  static const liveStartupDeadline = Duration(seconds: 15);

  /// Upper bound for observing native stop completion before issuing a
  /// replacement source command.
  static const _stopCompletionBound = Duration(seconds: 5);

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<int?> get currentSequenceIndexStream => _player.currentIndexStream;

  @override
  Future<Duration?> play(
    ApplicationMediaSource source, {
    Duration initialPosition = Duration.zero,
  }) async {
    await stop();
    final baseSource = source.assetPath != null
        ? AudioSource.asset(source.assetPath!)
        : AudioSource.uri(source.fileUri!);
    final audioSource = source.clipStart != null || source.clipEnd != null
        ? ClippingAudioSource(
            child: baseSource,
            start: source.clipStart,
            end: source.clipEnd,
          )
        : baseSource;
    final loadedDuration = await _player.setAudioSource(
      audioSource,
      initialPosition: initialPosition,
    );
    _hasPlayableSource = true;
    final completion = Completer<Duration?>();
    _completion = completion;
    _stateSubscription = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !completion.isCompleted) {
        completion.complete(source.clipDuration ?? loadedDuration);
        _stateSubscription?.cancel();
        _stateSubscription = null;
      }
    });
    unawaited(_player.play());
    return completion.future;
  }

  @override
  Future<bool> playSequence(
    List<ApplicationMediaSource> sources, {
    int initialIndex = 0,
  }) async {
    if (sources.isEmpty) return false;
    if (initialIndex < 0 || initialIndex >= sources.length) {
      throw RangeError.index(initialIndex, sources, 'initialIndex');
    }
    await stop();
    final audioSources = [for (final source in sources) _audioSource(source)];
    await _player.setAudioSources(
      audioSources,
      initialIndex: initialIndex,
      initialPosition: Duration.zero,
    );
    _hasPlayableSource = true;
    final completion = Completer<bool>();
    _sequenceCompletion = completion;
    _stateSubscription = _player.processingStateStream.listen((state) {
      if (state == ProcessingState.completed && !completion.isCompleted) {
        completion.complete(true);
        _stateSubscription?.cancel();
        _stateSubscription = null;
      }
    });
    unawaited(_player.play());
    return completion.future;
  }

  AudioSource _audioSource(ApplicationMediaSource source) {
    final baseSource = source.assetPath != null
        ? AudioSource.asset(source.assetPath!)
        : AudioSource.uri(source.fileUri!);
    return source.clipStart != null || source.clipEnd != null
        ? ClippingAudioSource(
            child: baseSource,
            start: source.clipStart,
            end: source.clipEnd,
          )
        : baseSource;
  }

  @override
  Stream<ApplicationLiveMediaEvent> get liveEvents => _liveEvents.stream;

  @override
  Future<void> startLive(Uri uri) async {
    final commandGeneration = ++_liveCommandGeneration;
    _cancelLiveOperation(ApplicationLiveMediaEnd.stopped);
    final nativeStop = _issueNativeStop();
    // Observe native stop completion before issuing any replacement
    // source or transport command, so a subsequent source activation
    // cannot race an unfinished earlier stop. The wait is bounded so a
    // stalled stop never blocks the new start indefinitely.
    await _awaitNativeStop(nativeStop);
    // An explicit stop or replacement may have arrived while the native
    // stop was settling. Such an obsolete start must never load Radio over
    // the newer owner's source.
    if (commandGeneration != _liveCommandGeneration) return;
    // Neutralize transport settings that have no meaning for a live
    // stream before loading the source. Quran and Adhkar re-apply their
    // own speed at playback start, so this reset cannot regress them.
    await _player.setSpeed(1.0);
    await _player.setLoopMode(LoopMode.off);
    await _player.setShuffleModeEnabled(false);
    final operation = _LiveOperation(uri);
    _liveOperation = operation;
    _liveEvents.add(const ApplicationLiveMediaConnectingEvent());
    operation.startupDeadline = Timer(liveStartupDeadline, () {
      // Only the operation that still owns the player may cancel it.
      if (!identical(_liveOperation, operation) || operation.ended) return;
      _finishLive(
        operation,
        ApplicationLiveMediaEnd.timedOut,
        error: ApplicationLiveStartupTimeoutException(uri),
      );
      _issueNativeStop();
    });
    operation.playerStateSubscription = _player.playerStateStream.listen(
      (state) => _handleLivePlayerState(operation, state),
      onError: (Object error) {
        if (!identical(_liveOperation, operation) || operation.ended) return;
        _finishLive(operation, ApplicationLiveMediaEnd.failed, error: error);
      },
    );
    operation.errorSubscription = _player.errorStream.listen((Object error) {
      if (!identical(_liveOperation, operation) || operation.ended) return;
      _finishLive(operation, ApplicationLiveMediaEnd.failed, error: error);
    });
    try {
      await _player.setAudioSource(AudioSource.uri(uri));
    } on Object catch (error) {
      if (!operation.ended) {
        if (identical(_liveOperation, operation)) {
          _finishLive(operation, ApplicationLiveMediaEnd.failed, error: error);
        } else if (!operation.startup.isCompleted) {
          // Superseded while loading; the canceller already completed the
          // startup future normally.
          operation.startup.complete();
        }
      }
      return operation.startup.future;
    }
    if (!identical(_liveOperation, operation) || operation.ended) {
      // Superseded while loading; never start another owner's stream.
      return operation.startup.future;
    }
    // Never await play() to complete the live-start command; the broadcast
    // itself may run indefinitely.
    _player.play().ignore();
    return operation.startup.future;
  }

  void _handleLivePlayerState(_LiveOperation operation, PlayerState state) {
    if (!identical(_liveOperation, operation) || operation.ended) return;
    switch (state.processingState) {
      case ProcessingState.idle:
        // Pre-load idle emissions are part of starting; an idle player
        // after startup means the live connection is gone.
        if (operation.reachedPlayingReady) {
          _finishLive(
            operation,
            ApplicationLiveMediaEnd.failed,
            error: StateError('The live stream became idle unexpectedly.'),
          );
        }
        break;
      case ProcessingState.loading:
        // Still connecting; the Connecting event was emitted at start.
        break;
      case ProcessingState.buffering:
        _liveEvents.add(const ApplicationLiveMediaBufferingEvent());
        break;
      case ProcessingState.ready:
        if (!state.playing) break;
        if (!operation.reachedPlayingReady) {
          operation.reachedPlayingReady = true;
          operation.startupDeadline?.cancel();
          operation.startupDeadline = null;
        }
        _liveEvents.add(const ApplicationLiveMediaPlayingEvent());
        if (!operation.startup.isCompleted) operation.startup.complete();
        break;
      case ProcessingState.completed:
        // A live stream is never an ordinary completed recording.
        _finishLive(
          operation,
          ApplicationLiveMediaEnd.unexpectedlyCompleted,
          error: ApplicationLiveUnexpectedCompletionException(operation.uri),
        );
        break;
    }
  }

  @override
  Future<void> stopLive() async {
    _liveCommandGeneration++;
    final operation = _liveOperation;
    if (operation != null) {
      _finishLive(operation, ApplicationLiveMediaEnd.stopped);
    }
    // Release the stream connection without waiting for any pending load
    // or playback future of the cancelled operation.
    await _awaitNativeStop(_issueNativeStop());
  }

  @override
  Future<void> setLiveVolume(double volume) async {
    final clamped = volume < 0 ? 0.0 : (volume > 1 ? 1.0 : volume);
    final generation = _liveVolumeGeneration;
    final operation = _liveVolumeOperations.then((_) async {
      if (generation != _liveVolumeGeneration) return;
      if (!_liveVolumeActive) {
        // Preserve the pre-live shared-player volume exactly once, before
        // the first Radio-specific mutation.
        _preservedNonLiveVolume = _player.volume;
        _liveVolumeActive = true;
      }
      await _player.setVolume(clamped);
    });
    _liveVolumeOperations = operation.onError((_, _) {});
    await operation;
  }

  /// Restores the preserved pre-live volume before another feature issues
  /// its playback/source commands. Serialized with the existing
  /// native-player ownership ordering because callers invoke this inside
  /// [stop], which precedes every non-live source load.
  Future<void> _restoreNonLiveVolume() async {
    _liveVolumeGeneration++;
    await _liveVolumeOperations;
    if (!_liveVolumeActive) return;
    _liveVolumeActive = false;
    final preserved = _preservedNonLiveVolume;
    _preservedNonLiveVolume = null;
    if (preserved != null) {
      await _player.setVolume(preserved);
    }
  }

  /// Issues the native stop and records it so the next source activation
  /// can observe its completion. The recorded future stays error-observable
  /// for that observation while never surfacing an unhandled asynchronous
  /// error when no observation follows.
  Future<void> _issueNativeStop() {
    final previousStop = _pendingNativeStop;
    final nativeStop = previousStop == null
        ? _player.stop()
        : previousStop.then((_) => _player.stop());
    _pendingNativeStop = nativeStop;
    nativeStop.then(
      (_) {
        if (identical(_pendingNativeStop, nativeStop)) {
          _pendingNativeStop = null;
        }
      },
      onError: (Object _) {
        if (identical(_pendingNativeStop, nativeStop)) {
          _pendingNativeStop = null;
        }
      },
    );
    nativeStop.ignore();
    return nativeStop;
  }

  Future<void> _awaitNativeStop(Future<void> nativeStop) async {
    try {
      await nativeStop.timeout(_stopCompletionBound);
    } on Object catch (error) {
      // Never issue an overlapping source command after a failed or
      // indeterminate native stop.
      throw ApplicationLiveStopCompletionException(error);
    }
  }

  void _cancelLiveOperation(ApplicationLiveMediaEnd outcome) {
    final operation = _liveOperation;
    if (operation == null) return;
    _finishLive(operation, outcome);
  }

  void _finishLive(
    _LiveOperation operation,
    ApplicationLiveMediaEnd outcome, {
    Object? error,
  }) {
    if (operation.ended) return;
    operation.ended = true;
    operation.startupDeadline?.cancel();
    operation.startupDeadline = null;
    unawaited(
      operation.playerStateSubscription?.cancel() ?? Future<void>.value(),
    );
    unawaited(operation.errorSubscription?.cancel() ?? Future<void>.value());
    if (identical(_liveOperation, operation)) _liveOperation = null;
    _liveEvents.add(ApplicationLiveMediaEndedEvent(outcome, error: error));
    if (!operation.startup.isCompleted) {
      switch (outcome) {
        case ApplicationLiveMediaEnd.stopped:
        case ApplicationLiveMediaEnd.replaced:
          operation.startup.complete();
          break;
        case ApplicationLiveMediaEnd.failed:
          operation.startup.completeError(
            error ?? StateError('The live stream failed.'),
          );
          break;
        case ApplicationLiveMediaEnd.timedOut:
          operation.startup.completeError(
            error ?? ApplicationLiveStartupTimeoutException(operation.uri),
          );
          break;
        case ApplicationLiveMediaEnd.unexpectedlyCompleted:
          operation.startup.completeError(
            error ??
                ApplicationLiveUnexpectedCompletionException(operation.uri),
          );
          break;
      }
    }
  }

  @override
  Future<void> seekToSequenceIndex(int index) =>
      _player.seek(Duration.zero, index: index);

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> resume() => _player.play();

  @override
  Future<void> seek(Duration position) async {
    if (!_hasPlayableSource) return;
    final duration = _player.duration;
    if (duration == null) return;
    final clamped = position < Duration.zero
        ? Duration.zero
        : (position > duration ? duration : position);
    await _player.seek(clamped);
  }

  @override
  Future<void> setSpeed(double speed) async {
    if (!isSupportedApplicationPlaybackSpeed(speed)) return;
    await _player.setSpeed(speed);
  }

  @override
  Future<void> stop() async {
    // A local playback takeover ends any live operation first so its
    // deadlines and listeners cannot touch the newer source, and restores
    // the preserved pre-live volume ahead of the replacement source.
    _liveCommandGeneration++;
    _cancelLiveOperation(ApplicationLiveMediaEnd.replaced);
    await _restoreNonLiveVolume();
    _hasPlayableSource = false;
    if (!(_completion?.isCompleted ?? true)) _completion!.complete(null);
    _completion = null;
    if (!(_sequenceCompletion?.isCompleted ?? true)) {
      _sequenceCompletion!.complete(false);
    }
    _sequenceCompletion = null;
    await _stateSubscription?.cancel();
    _stateSubscription = null;
    await _awaitNativeStop(_issueNativeStop());
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player.dispose();
    await _liveEvents.close();
  }
}

/// One live operation's owned resources. The startup deadline and stream
/// listeners are released as soon as the operation ends.
class _LiveOperation {
  _LiveOperation(this.uri);

  final Uri uri;
  final Completer<void> startup = Completer<void>();
  StreamSubscription<PlayerState>? playerStateSubscription;
  StreamSubscription<Object>? errorSubscription;
  Timer? startupDeadline;
  bool reachedPlayingReady = false;
  bool ended = false;
}
