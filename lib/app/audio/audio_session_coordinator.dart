import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';

abstract interface class AudioSessionGateway {
  Stream<AudioInterruptionEvent> get interruptionEvents;
  Stream<void> get becomingNoisyEvents;

  Future<void> configureForSpokenAudio();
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
}

/// Owns the application-level audio-session listeners for the main engine.
///
/// Interruption ends never resume playback automatically. This keeps resume
/// intent with the user and avoids restarting after calls or manual pauses.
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

  bool get isActive =>
      !_disposed &&
      _interruptionSubscription != null &&
      _becomingNoisySubscription != null;

  Future<void> initialize() => _initialization ??= _initialize();

  Future<void> _initialize() async {
    await _session.configureForSpokenAudio();
    if (_disposed) return;
    _interruptionSubscription = _session.interruptionEvents.listen(
      _handleInterruption,
    );
    _becomingNoisySubscription = _session.becomingNoisyEvents.listen(
      (_) => _requestPause(),
    );
  }

  void _handleInterruption(AudioInterruptionEvent event) {
    if (!event.begin) return;
    switch (event.type) {
      case AudioInterruptionType.pause:
      case AudioInterruptionType.unknown:
        _requestPause();
        break;
      case AudioInterruptionType.duck:
        break;
    }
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
    await _interruptionSubscription?.cancel();
    await _becomingNoisySubscription?.cancel();
    await _pauseInFlight;
  }
}
