import 'dart:async';

import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/app/audio/audio_session_coordinator.dart';
import 'package:tasbeh/features/adhkar_audio/application/audio_playback_adapter.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';

void main() {
  late _FakeApplicationMediaPlayer player;
  late _FakeAudioSessionGateway session;
  late ApplicationMediaRuntime runtime;
  late BaseAudioHandler platformHandler;
  var handlerInitializationCount = 0;

  setUp(() {
    handlerInitializationCount = 0;
    player = _FakeApplicationMediaPlayer();
    session = _FakeAudioSessionGateway();
    runtime = ApplicationMediaRuntime.test(
      player: player,
      session: session,
      handlerInitializer: (handler) async {
        handlerInitializationCount++;
        platformHandler = handler;
        return handler;
      },
    );
  });

  tearDown(() async {
    await runtime.disposeForTesting();
    await session.dispose();
  });

  test(
    'owns one player and initializes platform infrastructure once',
    () async {
      expect(runtime.playback, same(player));

      await Future.wait([
        runtime.initialize(),
        runtime.initialize(),
        runtime.initialize(),
      ]);
      await runtime.initialize();

      expect(handlerInitializationCount, 1);
      expect(session.configureCalls, 1);
      expect(session.interruptionListenCount, 1);
      expect(session.becomingNoisyListenCount, 1);
      expect(runtime.isInitialized, isTrue);
    },
  );

  test('media handler commands remain routed to the active owner', () async {
    final owner = _FakeMediaController();
    await runtime.activate(owner);

    await platformHandler.play();
    await platformHandler.pause();
    await platformHandler.seek(const Duration(seconds: 3));
    await platformHandler.setSpeed(1.25);
    await platformHandler.skipToPrevious();
    await platformHandler.skipToNext();
    await platformHandler.stop();

    expect(owner.playCalls, 1);
    expect(owner.pauseCalls, 1);
    expect(owner.seekCalls, 1);
    expect(owner.speedCalls, 1);
    expect(owner.previousCalls, 1);
    expect(owner.skipCalls, 1);
    expect(owner.stopCalls, 1);
  });

  test('handler publishes active owner state and metadata', () async {
    final owner = _FakeMediaController()..playing = true;
    await runtime.activate(owner);

    expect(platformHandler.playbackState.value.playing, isTrue);
    expect(
      platformHandler.playbackState.value.processingState,
      AudioProcessingState.ready,
    );
    expect(platformHandler.mediaItem.value?.id, 'item');
    expect(platformHandler.mediaItem.value?.title, 'title');
    expect(platformHandler.mediaItem.value?.album, 'album');
    expect(
      platformHandler.mediaItem.value?.duration,
      const Duration(seconds: 5),
    );
    expect(platformHandler.queue.value.single.id, 'item');
    expect(platformHandler.playbackState.value.queueIndex, 0);
    expect(platformHandler.playbackState.value.speed, 1.0);
    expect(
      platformHandler.playbackState.value.systemActions,
      containsAll([MediaAction.seek, MediaAction.setSpeed]),
    );
  });

  test('owner switch and stop clear stale media state', () async {
    final first = _FakeMediaController(id: 'first')..playing = true;
    final second = _FakeMediaController(id: 'second')..playing = true;
    await runtime.activate(first);
    await runtime.activate(second);

    expect(platformHandler.mediaItem.value?.id, 'second');
    expect(platformHandler.queue.value.map((item) => item.id), ['second']);

    await platformHandler.stop();

    expect(platformHandler.mediaItem.value, isNull);
    expect(platformHandler.queue.value, isEmpty);
    expect(platformHandler.playbackState.value.controls, isEmpty);
    expect(platformHandler.playbackState.value.systemActions, isEmpty);
  });

  test(
    'activating a new owner stops and detaches the previous owner',
    () async {
      final adhkar = _FakeMediaController();
      final futureFeature = _FakeMediaController();
      await runtime.activate(adhkar);

      await runtime.activate(futureFeature);
      await platformHandler.play();

      expect(adhkar.stopCalls, 1);
      expect(adhkar.playCalls, 0);
      expect(futureFeature.playCalls, 1);
      expect(handlerInitializationCount, 1);
      expect(session.configureCalls, 1);
    },
  );

  test('audio-session interruption pauses only the active owner', () async {
    final owner = _FakeMediaController()..playing = true;
    await runtime.activate(owner);

    session.interrupt(begin: true, type: AudioInterruptionType.pause);
    await Future<void>.delayed(Duration.zero);

    expect(owner.pauseCalls, 1);
    expect(owner.playing, isFalse);
  });

  test('Adhkar adapter uses but does not dispose the shared player', () async {
    final adapter = DhikrAudioPlaybackAdapter(player: runtime.playback);
    const source = ResolvedDhikrAudio(
      dhikrId: 'd1',
      sourceType: DhikrAudioSourceType.collectionClip,
      bundledAssetPath: 'assets/audio/morning.m4a',
      clipStart: Duration(seconds: 2),
      clipEnd: Duration(seconds: 4),
    );

    await adapter.play(source);
    await adapter.dispose();

    expect(player.playCalls, 1);
    expect(player.lastSource?.assetPath, 'assets/audio/morning.m4a');
    expect(player.lastSource?.clipStart, const Duration(seconds: 2));
    expect(player.lastSource?.clipEnd, const Duration(seconds: 4));
    expect(player.disposeCalls, 0);
    expect(player.stopCalls, 1);
  });
}

final class _FakeApplicationMediaPlayer implements ApplicationMediaPlayer {
  final StreamController<Duration> _positions = StreamController.broadcast();
  final StreamController<Duration?> _durations = StreamController.broadcast();
  int playCalls = 0;
  int stopCalls = 0;
  int disposeCalls = 0;
  ApplicationMediaSource? lastSource;

  @override
  Stream<Duration> get positionStream => _positions.stream;

  @override
  Stream<Duration?> get durationStream => _durations.stream;

  @override
  Future<Duration?> play(ApplicationMediaSource source, {Duration initialPosition = Duration.zero}) async {
    playCalls++;
    lastSource = source;
    return source.clipDuration;
  }

  @override
  Future<void> pause() async {}

  @override
  Future<void> resume() async {}

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> stop() async {
    stopCalls++;
  }

  @override
  Future<void> dispose() async {
    disposeCalls++;
    await _positions.close();
    await _durations.close();
  }
}

final class _FakeMediaController extends ChangeNotifier
    implements ApplicationMediaController {
  _FakeMediaController({this.id = 'item'});

  final String id;
  int playCalls = 0;
  int pauseCalls = 0;
  int seekCalls = 0;
  int skipCalls = 0;
  int previousCalls = 0;
  int speedCalls = 0;
  int stopCalls = 0;
  bool active = true;
  bool playing = false;
  final ValueNotifier<Duration> positionValue = ValueNotifier(Duration.zero);

  @override
  ApplicationMediaCapabilities get capabilities => ApplicationMediaCapabilities(
    canPlay: active && !playing,
    canPause: active && playing,
    canStop: active,
    canSkipToPrevious: active,
    canSkipToNext: active,
    canSeek: active,
    canSetSpeed: active,
  );

  @override
  List<ApplicationMediaMetadata> get queue => active ? [metadata!] : const [];

  @override
  int? get queueIndex => active ? 0 : null;

  @override
  double get speed => 1.0;

  @override
  bool get isActive => active;

  @override
  bool get isPlaying => playing;

  @override
  ApplicationMediaMetadata? get metadata => active
      ? ApplicationMediaMetadata(
          id: id,
          title: 'title',
          album: 'album',
          duration: const Duration(seconds: 5),
        )
      : null;

  @override
  Duration get position => Duration.zero;

  @override
  ValueListenable<Duration> get positionListenable => positionValue;

  @override
  Future<void> pause() async {
    pauseCalls++;
    playing = false;
    notifyListeners();
  }

  @override
  Future<void> play() async {
    playCalls++;
    active = true;
    playing = true;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration position) async {
    seekCalls++;
  }

  @override
  Future<void> setSpeed(double speed) async {
    speedCalls++;
  }

  @override
  Future<void> skipToPrevious() async {
    previousCalls++;
  }

  @override
  Future<void> skipToNext() async {
    skipCalls++;
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    active = false;
    playing = false;
    notifyListeners();
  }
}

final class _FakeAudioSessionGateway implements AudioSessionGateway {
  _FakeAudioSessionGateway() {
    _interruptions = StreamController<AudioInterruptionEvent>.broadcast(
      sync: true,
      onListen: () => interruptionListenCount++,
    );
    _becomingNoisy = StreamController<void>.broadcast(
      sync: true,
      onListen: () => becomingNoisyListenCount++,
    );
  }

  late final StreamController<AudioInterruptionEvent> _interruptions;
  late final StreamController<void> _becomingNoisy;
  int configureCalls = 0;
  int interruptionListenCount = 0;
  int becomingNoisyListenCount = 0;

  @override
  Stream<AudioInterruptionEvent> get interruptionEvents =>
      _interruptions.stream;

  @override
  Stream<void> get becomingNoisyEvents => _becomingNoisy.stream;

  @override
  Future<void> configureForLiveRadio() async {}

  Future<void> configureForSpokenAudio() async {
    configureCalls++;
  }

  void interrupt({required bool begin, required AudioInterruptionType type}) =>
      _interruptions.add(AudioInterruptionEvent(begin, type));

  Future<void> dispose() async {
    await _interruptions.close();
    await _becomingNoisy.close();
  }
}
