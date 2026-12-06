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

  Future<Duration?> play(ApplicationMediaSource source);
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

/// The disposable player engine owned by the application media runtime.
abstract interface class ApplicationMediaPlayer
    implements ApplicationMediaPlayback {
  Future<void> dispose();
}

final class JustAudioApplicationMediaPlayer
    implements ApplicationMediaPlayer, ApplicationMediaSequencePlayback {
  JustAudioApplicationMediaPlayer()
    : _player = AudioPlayer(handleInterruptions: false);

  final AudioPlayer _player;
  Completer<Duration?>? _completion;
  Completer<bool>? _sequenceCompletion;
  StreamSubscription<ProcessingState>? _stateSubscription;
  bool _hasPlayableSource = false;

  @override
  Stream<Duration> get positionStream => _player.positionStream;

  @override
  Stream<Duration?> get durationStream => _player.durationStream;

  @override
  Stream<int?> get currentSequenceIndexStream => _player.currentIndexStream;

  @override
  Future<Duration?> play(ApplicationMediaSource source) async {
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
    final loadedDuration = await _player.setAudioSource(audioSource);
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
    _hasPlayableSource = false;
    if (!(_completion?.isCompleted ?? true)) _completion!.complete(null);
    _completion = null;
    if (!(_sequenceCompletion?.isCompleted ?? true)) {
      _sequenceCompletion!.complete(false);
    }
    _sequenceCompletion = null;
    await _stateSubscription?.cancel();
    _stateSubscription = null;
    await _player.stop();
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _player.dispose();
  }
}
