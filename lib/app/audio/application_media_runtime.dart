import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/audio_session_coordinator.dart';

typedef AudioHandlerInitializer =
    Future<AudioHandler> Function(BaseAudioHandler handler);
typedef AudioSessionGatewayFactory = Future<AudioSessionGateway> Function();

/// Process-lifetime owner of playback and platform media infrastructure.
///
/// This singleton is reached only from the main app's feature runtimes. The
/// Tasbeeh overlay entry point does not import or initialize it.
final class ApplicationMediaRuntime {
  ApplicationMediaRuntime._({
    required ApplicationMediaPlayer player,
    required AudioSessionGatewayFactory sessionGatewayFactory,
    required AudioHandlerInitializer handlerInitializer,
  }) : _player = player,
       _sessionGatewayFactory = sessionGatewayFactory,
       _handlerInitializer = handlerInitializer;

  static final ApplicationMediaRuntime instance = ApplicationMediaRuntime._(
    player: JustAudioApplicationMediaPlayer(),
    sessionGatewayFactory: () async =>
        PlatformAudioSessionGateway(await AudioSession.instance),
    handlerInitializer: _initializePlatformHandler,
  );

  @visibleForTesting
  factory ApplicationMediaRuntime.test({
    required ApplicationMediaPlayer player,
    required AudioSessionGateway session,
    required AudioHandlerInitializer handlerInitializer,
  }) => ApplicationMediaRuntime._(
    player: player,
    sessionGatewayFactory: () async => session,
    handlerInitializer: handlerInitializer,
  );

  final ApplicationMediaPlayer _player;
  final AudioSessionGatewayFactory _sessionGatewayFactory;
  final AudioHandlerInitializer _handlerInitializer;
  final _MediaControllerRouter _router = _MediaControllerRouter();

  Future<void>? _initialization;
  bool _isInitialized = false;
  AudioSessionCoordinator? _sessionCoordinator;
  AudioHandler? _handler;
  int _activationGeneration = 0;

  bool get isInitialized =>
      _isInitialized && (_sessionCoordinator?.isActive ?? false);

  ApplicationMediaPlayback get playback => _player;

  /// Feature-neutral observable state for app-level playback surfaces.
  ///
  /// Reading this value does not initialize audio infrastructure.
  ApplicationMediaController get controller => _router;

  Future<void> stopForDebugMicrophoneCapture() async {
    if (!kDebugMode) throw StateError('Debug microphone capture only');
    reserveActivation();
    await initialize();
    await _sessionCoordinator!.stopForMicrophoneCapture();
  }

  /// Whether [controller] currently owns the shared application media session.
  bool isActiveController(ApplicationMediaController controller) =>
      identical(_router.activeController, controller);

  @visibleForTesting
  AudioHandler? get handler => _handler;

  Future<void> initialize() {
    if (_isInitialized) return Future<void>.value();
    final pending = _initialization;
    if (pending != null) return pending;

    late final Future<void> initialization;
    initialization = _initialize().then(
      (_) => _isInitialized = true,
      onError: (Object error, StackTrace stackTrace) {
        if (identical(_initialization, initialization)) {
          _initialization = null;
        }
        Error.throwWithStackTrace(error, stackTrace);
      },
    );
    _initialization = initialization;
    return initialization;
  }

  Future<void> _initialize() async {
    AudioSessionCoordinator? coordinator;
    try {
      coordinator = AudioSessionCoordinator(
        session: await _sessionGatewayFactory(),
        playback: _router,
      );
      await coordinator.initialize();
      final handler = _ApplicationAudioHandler(_router);
      _handler = await _handlerInitializer(handler);
      _sessionCoordinator = coordinator;
    } catch (_) {
      await coordinator?.dispose();
      _handler = null;
      rethrow;
    }
  }

  /// Makes [controller] the sole feature controller receiving media commands.
  /// A future feature takeover stops the previous owner before switching.
  Future<void> activate(ApplicationMediaController controller) async {
    final request = reserveActivation();
    await activateIfCurrent(controller, request);
  }

  /// Reserves the right to activate a feature controller for the newest user
  /// playback request. Slow source resolution may finish later, but it cannot
  /// replace a controller requested after this reservation was created.
  ApplicationMediaActivationRequest reserveActivation() =>
      ApplicationMediaActivationRequest._(++_activationGeneration);

  /// Activates [controller] only while [request] is still the newest request.
  Future<bool> activateIfCurrent(
    ApplicationMediaController controller,
    ApplicationMediaActivationRequest request,
  ) async {
    if (!_isCurrent(request)) return false;
    await initialize();
    if (!_isCurrent(request)) return false;
    return _router.activate(controller, isCurrent: () => _isCurrent(request));
  }

  bool _isCurrent(ApplicationMediaActivationRequest request) =>
      request._generation == _activationGeneration;

  @visibleForTesting
  Future<void> disposeForTesting() async {
    await _router.clear();
    await _sessionCoordinator?.dispose();
    await _player.dispose();
    _isInitialized = false;
  }

  static Future<AudioHandler> _initializePlatformHandler(
    BaseAudioHandler handler,
  ) => AudioService.init(
    builder: () => handler,
    config: const AudioServiceConfig(
      // Kept stable for existing Android notification-channel compatibility.
      androidNotificationChannelId: 'com.mahmoudelnahrawy.tasbeh.adhkar',
      androidNotificationChannelName: 'تشغيل الأذكار',
      // Keep the media foreground service (and its notification) alive
      // while paused/reconnecting so Samsung background limits cannot
      // kill a live radio session the user left playing.
      androidNotificationOngoing: false,
      androidStopForegroundOnPause: false,
    ),
  );
}

/// Opaque ordering token for a user-initiated media ownership request.
final class ApplicationMediaActivationRequest {
  const ApplicationMediaActivationRequest._(this._generation);

  final int _generation;
}

final class _MediaControllerRouter extends ChangeNotifier
    implements
        ApplicationMediaController,
        ApplicationMediaSupplementProvider,
        ApplicationMediaAudibilityProvider,
        ApplicationMediaAutoResumeProvider {
  ApplicationMediaController? _active;
  Future<bool>? _activation;
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);

  bool get hasActiveController => _active != null;
  ApplicationMediaController? get activeController => _active;

  @override
  bool get isAudible {
    final active = _active;
    return active is ApplicationMediaAudibilityProvider
        ? (active as ApplicationMediaAudibilityProvider).isAudible
        : active?.isPlaying ?? false;
  }

  @override
  bool get allowsInterruptionAutoResume {
    final active = _active;
    return active is ApplicationMediaAutoResumeProvider &&
        (active as ApplicationMediaAutoResumeProvider)
            .allowsInterruptionAutoResume;
  }

  @override
  int get playbackIntentRevision {
    final active = _active;
    return active is ApplicationMediaAutoResumeProvider
        ? (active as ApplicationMediaAutoResumeProvider).playbackIntentRevision
        : -1;
  }

  @override
  Object? get mediaSupplement {
    final active = _active;
    return active is ApplicationMediaSupplementProvider
        ? (active as ApplicationMediaSupplementProvider).mediaSupplement
        : null;
  }

  Future<bool> activate(
    ApplicationMediaController controller, {
    required bool Function() isCurrent,
  }) {
    final pending = _activation;
    if (pending != null) {
      return pending.then((_) => activate(controller, isCurrent: isCurrent));
    }
    if (!isCurrent()) return Future<bool>.value(false);
    if (identical(_active, controller)) return Future<bool>.value(true);

    late final Future<bool> operation;
    operation = _switchTo(controller, isCurrent: isCurrent).whenComplete(() {
      if (identical(_activation, operation)) _activation = null;
    });
    _activation = operation;
    return operation;
  }

  Future<bool> _switchTo(
    ApplicationMediaController controller, {
    required bool Function() isCurrent,
  }) async {
    final previous = _active;
    if (previous != null) {
      await previous.stop();
      if (!isCurrent()) return false;
      previous.removeListener(_relayChange);
      previous.positionListenable.removeListener(_relayPosition);
    }
    if (!isCurrent()) return false;
    _active = controller;
    controller.addListener(_relayChange);
    controller.positionListenable.addListener(_relayPosition);
    _position.value = controller.position;
    notifyListeners();
    return true;
  }

  Future<void> clear() async {
    await _activation;
    final previous = _active;
    if (previous == null) return;
    await previous.stop();
    previous.removeListener(_relayChange);
    previous.positionListenable.removeListener(_relayPosition);
    _active = null;
    _position.value = Duration.zero;
    notifyListeners();
  }

  void _relayChange() => notifyListeners();

  void _relayPosition() => _position.value = _active?.position ?? Duration.zero;

  @override
  bool get isActive => _active?.isActive ?? false;

  @override
  bool get isPlaying => _active?.isPlaying ?? false;

  @override
  double get speed => _active?.speed ?? 1.0;

  @override
  ApplicationMediaCapabilities get capabilities =>
      _active?.capabilities ?? const ApplicationMediaCapabilities();

  @override
  ApplicationMediaMetadata? get metadata => _active?.metadata;

  @override
  List<ApplicationMediaMetadata> get queue =>
      _active?.queue ?? const <ApplicationMediaMetadata>[];

  @override
  int? get queueIndex => _active?.queueIndex;

  @override
  Duration get position => _active?.position ?? Duration.zero;

  @override
  ValueListenable<Duration> get positionListenable => _position;

  @override
  Future<void> pause() => _active?.pause() ?? Future<void>.value();

  @override
  Future<void> play() => _active?.play() ?? Future<void>.value();

  @override
  Future<void> seek(Duration position) =>
      _active?.seek(position) ?? Future<void>.value();

  @override
  Future<void> setSpeed(double speed) =>
      _active?.setSpeed(speed) ?? Future<void>.value();

  @override
  Future<void> skipToPrevious() =>
      _active?.skipToPrevious() ?? Future<void>.value();

  @override
  Future<void> skipToNext() => _active?.skipToNext() ?? Future<void>.value();

  @override
  Future<void> stop() => _active?.stop() ?? Future<void>.value();
}

final class _ApplicationAudioHandler extends BaseAudioHandler {
  _ApplicationAudioHandler(this.controller) {
    controller.addListener(_publish);
    _publish();
  }

  final _MediaControllerRouter controller;

  void _publish() {
    final capabilities = controller.capabilities;
    final playing = controller.isAudible;
    final sessionRunning = controller.isPlaying;
    final controls = <MediaControl>[
      if (capabilities.canSkipToPrevious) MediaControl.skipToPrevious,
      if (sessionRunning && capabilities.canPause)
        MediaControl.pause
      else if (!sessionRunning && capabilities.canPlay)
        MediaControl.play,
      if (capabilities.canSkipToNext) MediaControl.skipToNext,
      if (capabilities.canStop) MediaControl.stop,
    ];
    playbackState.add(
      PlaybackState(
        controls: controls,
        systemActions: {
          if (capabilities.canSeek) MediaAction.seek,
          if (capabilities.canSetSpeed) MediaAction.setSpeed,
        },
        androidCompactActionIndices: controls.isEmpty
            ? null
            : List<int>.generate(
                controls.length < 3 ? controls.length : 3,
                (index) => index,
              ),
        processingState: _processingStateFor(controller.activeController),
        playing: playing,
        updatePosition: controller.position,
        speed: controller.speed,
        queueIndex: controller.queueIndex,
      ),
    );
    final metadata = controller.metadata;
    mediaItem.add(metadata == null ? null : _toMediaItem(metadata));
    queue.add(controller.queue.map(_toMediaItem).toList(growable: false));
  }

  /// Live-aware controllers publish connecting/buffering precision;
  /// everything else keeps the existing ready/idle mapping.
  AudioProcessingState _processingStateFor(ApplicationMediaController? active) {
    if (active is ApplicationMediaProcessingStateProvider) {
      return switch ((active as ApplicationMediaProcessingStateProvider)
          .processingState) {
        ApplicationMediaProcessingState.idle => AudioProcessingState.idle,
        ApplicationMediaProcessingState.loading => AudioProcessingState.loading,
        ApplicationMediaProcessingState.buffering =>
          AudioProcessingState.buffering,
        ApplicationMediaProcessingState.ready => AudioProcessingState.ready,
      };
    }
    return controller.isActive
        ? AudioProcessingState.ready
        : AudioProcessingState.idle;
  }

  MediaItem _toMediaItem(ApplicationMediaMetadata metadata) => MediaItem(
    id: metadata.id,
    title: metadata.title,
    album: metadata.album,
    artist: metadata.artist,
    // Live streams have no recording duration; the internal non-null
    // contract keeps Duration.zero while the platform item stays
    // unbounded.
    duration: metadata.isLive ? null : metadata.duration,
  );

  @override
  Future<void> play() => controller.play();

  @override
  Future<void> pause() => controller.pause();

  @override
  Future<void> seek(Duration position) => controller.seek(position);

  @override
  Future<void> setSpeed(double speed) => controller.setSpeed(speed);

  @override
  Future<void> skipToPrevious() => controller.skipToPrevious();

  @override
  Future<void> skipToNext() => controller.skipToNext();

  @override
  Future<void> stop() => controller.stop();
}
