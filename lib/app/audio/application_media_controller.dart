import 'package:flutter/foundation.dart';

class ApplicationMediaMetadata {
  const ApplicationMediaMetadata({
    required this.id,
    required this.title,
    required this.album,
    required this.duration,
    this.artist,
    this.contextLabel,
    this.isLive = false,
  });

  final String id;
  final String title;
  final String album;
  final Duration duration;
  final String? artist;
  final String? contextLabel;

  /// Whether this media is a live stream with no finite recording
  /// duration.
  ///
  /// Live metadata keeps the internal non-null [duration] contract at
  /// [Duration.zero], and the platform media handler must not publish a
  /// finite MediaItem duration for it.
  final bool isLive;
}

class ApplicationMediaCapabilities {
  const ApplicationMediaCapabilities({
    this.canPlay = false,
    this.canPause = false,
    this.canStop = false,
    this.canSkipToPrevious = false,
    this.canSkipToNext = false,
    this.canSeek = false,
    this.canSetSpeed = false,
  });

  final bool canPlay;
  final bool canPause;
  final bool canStop;
  final bool canSkipToPrevious;
  final bool canSkipToNext;
  final bool canSeek;
  final bool canSetSpeed;
}

const applicationPlaybackSpeeds = <double>[0.75, 1.0, 1.25, 1.5, 2.0];

bool isSupportedApplicationPlaybackSpeed(double speed) =>
    speed.isFinite && applicationPlaybackSpeeds.contains(speed);

/// Feature-neutral commands and state exposed to the platform media session.
abstract interface class ApplicationMediaController implements Listenable {
  bool get isActive;
  bool get isPlaying;
  Duration get position;
  ValueListenable<Duration> get positionListenable;
  double get speed;
  ApplicationMediaMetadata? get metadata;
  List<ApplicationMediaMetadata> get queue;
  int? get queueIndex;
  ApplicationMediaCapabilities get capabilities;

  Future<void> play();
  Future<void> pause();
  Future<void> seek(Duration position);
  Future<void> setSpeed(double speed);
  Future<void> skipToPrevious();
  Future<void> skipToNext();
  Future<void> stop();
}

/// Optional feature-owned controls surfaced by the active media controller.
///
/// The shared player/router treats the value as opaque; feature-aware
/// presentation adapters may recognize their own supplement type.
abstract interface class ApplicationMediaSupplementProvider {
  Object? get mediaSupplement;
}

/// Optional distinction between an active session and audible media output.
abstract interface class ApplicationMediaAudibilityProvider {
  bool get isAudible;
}

/// Application-neutral processing state for the platform media session.
enum ApplicationMediaProcessingState { idle, loading, buffering, ready }

/// Optional processing-state precision for controllers that stream live
/// media.
///
/// Absent implementations keep the existing ready/idle publication.
abstract interface class ApplicationMediaProcessingStateProvider {
  ApplicationMediaProcessingState get processingState;
}

/// Optional capability: the controller allows automatic resume after a
/// temporary audio interruption that the system itself ended.
///
/// Only controllers that opt in are resumed; every other feature keeps
/// the pause-and-wait-for-the-user behavior. [playbackIntentRevision]
/// changes whenever the user's playback intent changes (manual play,
/// pause, stop, selection change, session end), so an interruption
/// resume can prove the user did not intervene while interrupted.
abstract interface class ApplicationMediaAutoResumeProvider {
  bool get allowsInterruptionAutoResume;
  int get playbackIntentRevision;
}
