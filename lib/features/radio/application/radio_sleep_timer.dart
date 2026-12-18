import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';

/// Approved sleep-timer preset durations, in minutes.
const radioSleepPresetMinutes = [15, 30, 45, 60, 90, 120];

/// Custom-duration bounds in minutes, in five-minute increments.
const radioSleepCustomMinimumMinutes = 5;
const radioSleepCustomMaximumMinutes = 120;

/// Application-lifetime Radio sleep timer with optional fade-out.
///
/// Exactly one timer may exist and it is owned by the audio runtime, never
/// by a presentation route. The countdown is deadline-based: a monotonic
/// stopwatch measures the active session and a wall-clock deadline
/// reconciles elapsed time when the application resumes, so no integer is
/// blindly decremented every second. UI countdowns derive from
/// [remaining].
///
/// The timer continues across manual station changes and automatic
/// reconnects, survives route changes, and keeps running through temporary
/// pauses while Radio remains the retained owner. Explicit stop, ownership
/// takeover, terminal playback failure, and controller disposal cancel it.
/// Expiry stops Radio only while the timer still belongs to the
/// authorized Radio session — it can never stop Quran or Adhkar and never
/// reacquires audio ownership. No exact-alarm permission, service, or
/// background-execution guarantee is involved.
final class RadioSleepTimer extends ChangeNotifier {
  RadioSleepTimer({
    required RadioMediaController controller,
    required ApplicationMediaRuntime mediaRuntime,
    required Future<void> Function() onAuthorizedExpiry,
    ApplicationLiveVolumePlayback? volumePlayback,
    double Function()? baseVolume,
  }) : _controller = controller,
       _mediaRuntime = mediaRuntime,
       _onAuthorizedExpiry = onAuthorizedExpiry,
       _volumePlayback = volumePlayback,
       _baseVolume = baseVolume {
    controller.addListener(_onControllerChanged);
  }

  static const Duration _fadeWindow = Duration(seconds: 30);

  final RadioMediaController _controller;
  final ApplicationMediaRuntime _mediaRuntime;
  final Future<void> Function() _onAuthorizedExpiry;
  final ApplicationLiveVolumePlayback? _volumePlayback;
  final double Function()? _baseVolume;

  Duration _duration = Duration.zero;
  Stopwatch? _elapsed;
  DateTime? _wallDeadline;
  bool _fadeOut = false;
  bool _fadeApplied = false;
  Timer? _tick;

  /// Whether a timer is armed for the current Radio session.
  bool get isActive => _elapsed != null;

  /// Armed duration, when active.
  Duration get duration => _duration;

  /// Absolute wall-clock deadline, when active.
  DateTime? get deadline => _wallDeadline;

  /// Whether the optional fade-out is armed for this timer.
  bool get fadeOutEnabled => _fadeOut;

  /// Whether the fade window is currently applying.
  bool get isFading =>
      isActive &&
      _fadeOut &&
      remaining <= _fadeWindow &&
      remaining > Duration.zero;

  /// Authoritative remaining time. Deadline-based: the monotonic
  /// in-session source bounds the value and the wall-clock deadline
  /// reconciles elapsed time after application suspension.
  Duration get remaining {
    final elapsed = _elapsed;
    final deadline = _wallDeadline;
    if (elapsed == null || deadline == null) return Duration.zero;
    final monotonicLeft = _duration - elapsed.elapsed;
    final wallLeft = deadline.difference(DateTime.now());
    var left = monotonicLeft < wallLeft ? monotonicLeft : wallLeft;
    if (left < Duration.zero) left = Duration.zero;
    return left;
  }

  /// Arms the sleep timer.
  ///
  /// Permitted only while Radio owns an active listening session with
  /// playback intent; the one active timer is replaced by calling
  /// [cancel] first.
  bool start({required Duration duration, required bool fadeOut}) {
    if (duration <= Duration.zero) return false;
    if (!_mediaRuntime.isActiveController(_controller)) return false;
    if (!_controller.playbackState.hasActivePlaybackIntent) return false;
    _cancelInternal(restoreVolume: true);
    _duration = duration;
    _fadeOut = fadeOut;
    _elapsed = Stopwatch()..start();
    _wallDeadline = DateTime.now().add(duration);
    _tick?.cancel();
    _tick = Timer.periodic(const Duration(seconds: 1), (_) => _onTick());
    notifyListeners();
    return true;
  }

  /// Cancels the timer, restoring the configured base volume when a fade
  /// was applied and Radio still owns playback.
  void cancel() {
    if (!isActive) return;
    _cancelInternal(restoreVolume: true);
    notifyListeners();
  }

  /// Reconciles elapsed time against the wall-clock deadline; used when
  /// the application resumes and before starting another Radio transport.
  void reconcileElapsed() {
    if (!isActive) return;
    _onTick();
  }

  void _cancelInternal({required bool restoreVolume}) {
    _tick?.cancel();
    _tick = null;
    _elapsed?.stop();
    _elapsed = null;
    _wallDeadline = null;
    if (restoreVolume) {
      _restoreBaseVolume();
    }
    _fadeApplied = false;
  }

  void _onControllerChanged() {
    final status = _controller.playbackState.status;
    switch (status) {
      // The timer continues through temporary pauses while Radio remains
      // the retained owner/session, and across station changes and
      // automatic reconnects.
      case RadioPlaybackStatus.connecting:
      case RadioPlaybackStatus.buffering:
      case RadioPlaybackStatus.playing:
      case RadioPlaybackStatus.paused:
      case RadioPlaybackStatus.reconnecting:
        if (isActive && !_mediaRuntime.isActiveController(_controller)) {
          // Ownership was lost; the timer no longer belongs to an
          // authorized Radio session.
          _cancelInternal(restoreVolume: false);
          notifyListeners();
        }
        return;
      // Explicit stop, idle, and terminal playback failure cancel the
      // timer. Volume restoration is not required once the session ended;
      // the shared player restores the preserved volume before any other
      // feature issues its source commands.
      case RadioPlaybackStatus.idle:
      case RadioPlaybackStatus.stopped:
      case RadioPlaybackStatus.error:
        if (isActive) {
          _cancelInternal(restoreVolume: false);
          notifyListeners();
        }
        return;
    }
  }

  void _onTick() {
    if (!isActive) return;
    if (_fadeOut && remaining <= _fadeWindow) {
      _applyFadeStep();
    }
    if (remaining <= Duration.zero) {
      // Expire only while the timer still belongs to the authorized
      // Radio session.
      _cancelInternal(restoreVolume: false);
      if (_mediaRuntime.isActiveController(_controller) &&
          _controller.playbackState.hasActivePlaybackIntent) {
        notifyListeners();
        unawaited(_onAuthorizedExpiry());
      } else {
        notifyListeners();
      }
      return;
    }
    notifyListeners();
  }

  /// One bounded update sequence drives the fade: the one-second tick
  /// during the final 30 seconds, at most 30 steps, each derived from the
  /// authoritative remaining time and the persisted base volume.
  void _applyFadeStep() {
    final volumePlayback = _volumePlayback;
    if (volumePlayback == null) return;
    if (!_mediaRuntime.isActiveController(_controller)) return;
    if (!_controller.playbackState.hasActivePlaybackIntent) return;
    final base = _baseVolume?.call() ?? 1.0;
    final fraction = remaining.inMilliseconds / _fadeWindow.inMilliseconds;
    final effective = base * (fraction < 0 ? 0 : fraction);
    _fadeApplied = true;
    volumePlayback.setLiveVolume(effective).ignore();
  }

  /// Applies a user-selected base-volume preview without persisting it.
  /// During the fade window the same fade fraction remains authoritative.
  Future<void> applyBaseVolume(double baseVolume) async {
    final volumePlayback = _volumePlayback;
    if (volumePlayback == null) return;
    if (!_mediaRuntime.isActiveController(_controller)) return;
    if (!_controller.playbackState.hasActivePlaybackIntent) return;
    var effective = baseVolume.clamp(0.0, 1.0).toDouble();
    if (isFading) {
      final fraction = remaining.inMilliseconds / _fadeWindow.inMilliseconds;
      effective *= fraction.clamp(0.0, 1.0);
      _fadeApplied = true;
    }
    await volumePlayback.setLiveVolume(effective);
  }

  /// Cancels obsolete fade synchronously and restores the configured base
  /// volume while Radio still owns playback. The persisted base volume is
  /// never overwritten by fade steps.
  void _restoreBaseVolume() {
    if (!_fadeApplied) return;
    final volumePlayback = _volumePlayback;
    if (volumePlayback == null) return;
    if (!_mediaRuntime.isActiveController(_controller)) return;
    if (!_controller.playbackState.hasActivePlaybackIntent) return;
    volumePlayback.setLiveVolume(_baseVolume?.call() ?? 1.0).ignore();
  }

  /// Production lifecycle shutdown: cancels the timer, restores the base
  /// volume if a fade was applied and Radio still owns playback, removes
  /// the controller listener, and releases the ChangeNotifier. Idempotent
  /// and safe to call from any lifecycle owner, including test teardown.
  void shutdown() {
    _cancelInternal(restoreVolume: false);
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }
}
