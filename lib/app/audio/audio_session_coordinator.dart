import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';

abstract interface class AudioSessionGateway {
  Stream<AudioInterruptionEvent> get interruptionEvents;
  Stream<void> get becomingNoisyEvents;

  Future<void> configureForSpokenAudio();

  /// Live radio must duck briefly for notification sounds instead of
  /// pausing for several seconds. Spoken features keep pause-on-duck.
  Future<void> configureForLiveRadio();
}

final class PlatformAudioSessionGateway implements AudioSessionGateway {
  PlatformAudioSessionGateway(this._session);

  final AudioSession _session;

  @override
  Stream<AudioInterruptionEvent> get interruptionEvents =>
      _session.interruptionEventStream;

  @override
  Stream<void> get becomingNoisyEvents => _session.becomingNoisyEventStream;

  @override
  Future<void> configureForSpokenAudio() =>
      _session.configure(const AudioSessionConfiguration.speech());

  @override
  Future<void> configureForLiveRadio() => _session.configure(
    AudioSessionConfiguration.speech().copyWith(
      androidWillPauseWhenDucked: false,
    ),
  );
}

/// Owns the application-level audio-session listeners for the main engine.
///
/// A temporary interruption pauses playback. Playback resumes on its own
/// only when the active controller explicitly allows interruption
/// auto-resume (Radio), the interruption was temporary, and the user did
/// not change playback intent while interrupted. Every other feature
/// keeps the pause-and-wait-for-the-user behavior.
final class AudioSessionCoordinator {
  AudioSessionCoordinator({
    required AudioSessionGateway session,
    required ApplicationMediaController playback,
  }) : _session = session,
       _playback = playback;

  final AudioSessionGateway _session;
  final ApplicationMediaController _playback;
  Future<void>? _initialization;
  Future<void>? _pauseInFlight;
  StreamSubscription<AudioInterruptionEvent>? _interruptionSubscription;
  StreamSubscription<void>? _becomingNoisySubscription;
  bool _disposed = false;
  bool _liveRadioDuckMode = false;
  bool _configuringSession = false;

  /// The interruption pause awaiting a possible automatic resume: the
  /// media id that was playing and the user-intent revision captured
  /// after our own pause landed. Any later revision change means the
  /// user intervened and the resume is cancelled.
  ({String? mediaId, int intentRevision})? _pendingAutoResume;

  bool get isActive =>
      !_disposed &&
      _interruptionSubscription != null &&
      _becomingNoisySubscription != null;

  Future<void> initialize() => _initialization ??= _initialize();

  /// Explicit capture takeover must not retain an interruption auto-resume.
  Future<void> stopForMicrophoneCapture() async {
    _pendingAutoResume = null;
    await _pauseInFlight;
    await _playback.stop();
  }

  Future<void> _initialize() async {
    await _session.configureForSpokenAudio();
    if (_disposed) return;
    _playback.addListener(_syncDuckMode);
    _syncDuckMode();
    _interruptionSubscription = _session.interruptionEvents.listen(
      _handleInterruption,
    );
    _becomingNoisySubscription = _session.becomingNoisyEvents.listen((_) {
      // Headphones unplugged: pause and never auto-resume.
      _pendingAutoResume = null;
      _requestPause();
    });
  }

  /// Radio (the auto-resume controller) ducks for transient sounds;
  /// Quran/adhkar keep the spoken pause-on-duck behavior. Reconfigure
  /// only when the active feature actually changes mode.
  void _syncDuckMode() {
    if (_disposed || _configuringSession) return;
    final wantDuck = _autoResumeProvider?.allowsInterruptionAutoResume ?? false;
    if (wantDuck == _liveRadioDuckMode) return;
    _liveRadioDuckMode = wantDuck;
    _configuringSession = true;
    unawaited(
      (wantDuck
              ? _session.configureForLiveRadio()
              : _session.configureForSpokenAudio())
          .whenComplete(() {
            _configuringSession = false;
            _syncDuckMode();
          }),
    );
  }

  void _handleInterruption(AudioInterruptionEvent event) {
    if (event.begin) {
      switch (event.type) {
        case AudioInterruptionType.pause:
          _pauseForInterruption();
          break;
        case AudioInterruptionType.unknown:
          // Permanent or unknown loss: pause, never auto-resume.
          _pendingAutoResume = null;
          _requestPause();
          break;
        case AudioInterruptionType.duck:
          // Android lowers the volume itself in live-radio duck mode;
          // never pause the stream for a notification sound.
          break;
      }
      return;
    }
    if (event.type == AudioInterruptionType.pause) {
      _resumeAfterInterruption();
    }
  }

  ApplicationMediaAutoResumeProvider? get _autoResumeProvider {
    final playback = _playback;
    return playback is ApplicationMediaAutoResumeProvider
        ? playback as ApplicationMediaAutoResumeProvider
        : null;
  }

  void _pauseForInterruption() {
    final provider = _autoResumeProvider;
    final mayResume =
        provider != null &&
        provider.allowsInterruptionAutoResume &&
        _playback.isPlaying &&
        _pendingAutoResume == null;
    final mediaId = _playback.metadata?.id;
    unawaited(
      _pauseIfPlaying().then((_) {
        if (!mayResume || _disposed) return;
        // Capture intent after our own pause landed; any change from
        // here is the user (or a session end) intervening.
        _pendingAutoResume = (
          mediaId: mediaId,
          intentRevision: provider.playbackIntentRevision,
        );
      }),
    );
  }

  void _resumeAfterInterruption() {
    final pending = _pendingAutoResume;
    _pendingAutoResume = null;
    if (pending == null || _disposed) return;
    final provider = _autoResumeProvider;
    if (provider == null || !provider.allowsInterruptionAutoResume) return;
    if (provider.playbackIntentRevision != pending.intentRevision) return;
    if (!_playback.isActive || _playback.isPlaying) return;
    if (_playback.metadata?.id != pending.mediaId) return;
    unawaited(_playback.play());
  }

  void _requestPause() {
    unawaited(_pauseIfPlaying());
  }

  Future<void> _pauseIfPlaying() {
    final pending = _pauseInFlight;
    if (pending != null) return pending;
    if (!_playback.isPlaying) return Future<void>.value();

    late final Future<void> operation;
    operation = _playback.pause().whenComplete(() {
      if (identical(_pauseInFlight, operation)) _pauseInFlight = null;
    });
    _pauseInFlight = operation;
    return operation;
  }

  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _playback.removeListener(_syncDuckMode);
    await _interruptionSubscription?.cancel();
    await _becomingNoisySubscription?.cancel();
    await _pauseInFlight;
  }
}
