import 'dart:async';

import 'package:audio_session/audio_session.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/app/audio/audio_session_coordinator.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar_audio/application/audio_playback_adapter.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_audio_controller.dart';
import 'package:tasbeh/features/adhkar_audio/application/dhikr_media_controller.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_file_store.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_manifest_repository.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_repository.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late _FakeAudioSessionGateway session;
  late _FakePlayer player;
  late DhikrAudioController playback;
  late AudioSessionCoordinator coordinator;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    session = _FakeAudioSessionGateway();
    player = _FakePlayer();
    playback = _controller(player);
    await playback.initialize();
    coordinator = AudioSessionCoordinator(
      session: session,
      playback: DhikrMediaController(playback),
    );
    await coordinator.initialize();
  });

  tearDown(() async {
    await coordinator.dispose();
    playback.dispose();
    await session.dispose();
  });

  test('pause-required interruption pauses active playback', () async {
    await _startPlayback(playback, player);

    session.interrupt(begin: true, type: AudioInterruptionType.pause);
    await _flushAudioEvents();

    expect(player.pauseCalls, 1);
    expect(playback.status, DhikrPlaybackStatus.paused);
    expect(playback.currentDhikrId, 'd1');
  });

  test(
    'pause-required interruption does nothing when already paused',
    () async {
      await _startPlayback(playback, player);
      await playback.pause();

      session.interrupt(begin: true, type: AudioInterruptionType.pause);
      await _flushAudioEvents();

      expect(player.pauseCalls, 1);
      expect(playback.status, DhikrPlaybackStatus.paused);
    },
  );

  test('manual pause during an interruption is not undone', () async {
    await _startPlayback(playback, player);
    session.interrupt(begin: true, type: AudioInterruptionType.duck);

    await playback.pause();
    session.interrupt(begin: false, type: AudioInterruptionType.duck);
    await _flushAudioEvents();

    expect(player.pauseCalls, 1);
    expect(player.resumeCalls, 0);
    expect(playback.status, DhikrPlaybackStatus.paused);
  });

  test('interruption end never restarts interrupted playback', () async {
    await _startPlayback(playback, player);
    session.interrupt(begin: true, type: AudioInterruptionType.pause);
    await _flushAudioEvents();
    expect(playback.status, DhikrPlaybackStatus.paused);

    session.interrupt(begin: false, type: AudioInterruptionType.pause);
    await _flushAudioEvents();

    expect(player.resumeCalls, 0);
    expect(playback.status, DhikrPlaybackStatus.paused);
  });

  test('becoming noisy pauses active playback', () async {
    await _startPlayback(playback, player);

    session.becomeNoisy();
    await _flushAudioEvents();

    expect(player.pauseCalls, 1);
    expect(playback.status, DhikrPlaybackStatus.paused);
  });

  test('becoming noisy does nothing when already paused', () async {
    await _startPlayback(playback, player);
    await playback.pause();

    session.becomeNoisy();
    await _flushAudioEvents();

    expect(player.pauseCalls, 1);
    expect(playback.status, DhikrPlaybackStatus.paused);
  });

  test(
    'repeated initialization installs session listeners only once',
    () async {
      await coordinator.initialize();
      await coordinator.initialize();
      await _startPlayback(playback, player);

      session.becomeNoisy();
      await _flushAudioEvents();

      expect(session.configureCalls, 1);
      expect(session.interruptionListenCount, 1);
      expect(session.becomingNoisyListenCount, 1);
      expect(player.pauseCalls, 1);
    },
  );

  test('Adhkar media adapter preserves playback state and metadata', () {
    playback
      ..currentDhikrId = 'd1'
      ..currentRepeatNumber = 2
      ..totalRepeatCount = 3
      ..duration = const Duration(seconds: 5)
      ..position = const Duration(seconds: 1)
      ..phase = DhikrPlaybackPhase.repeatSilence
      ..status = DhikrPlaybackStatus.playing;
    final media = DhikrMediaController(playback);

    expect(media.isActive, isTrue);
    expect(media.isPlaying, isTrue);
    expect(media.position, const Duration(seconds: 1));
    expect(media.metadata?.id, 'd1');
    expect(media.metadata?.title, 'ذكر 2 من 3');
    expect(media.metadata?.album, 'حان وقت الترديد');
    expect(media.metadata?.duration, const Duration(seconds: 5));
    expect(media.metadata?.artist, 'قارئ');
  });

  test(
    'Adhkar media adapter exposes its real queue and current item',
    () async {
      await _startPlayback(playback, player);
      final media = DhikrMediaController(playback);

      expect(media.queue, hasLength(1));
      expect(media.queue.single.id, 'd1');
      expect(media.queue.single.title, 'ذكر');
      expect(media.queue.single.artist, 'قارئ');
      expect(media.queueIndex, 0);
      expect(media.metadata?.id, 'd1');
      expect(media.metadata?.title, 'ذكر');
      expect(media.metadata?.duration, const Duration(seconds: 1));
      expect(media.capabilities.canSeek, isTrue);
    },
  );
}

DhikrAudioController _controller(_FakePlayer player) {
  final collection = ReciterCollectionAudio(
    collectionId: 'morning',
    sources: [
      CollectionAudio.bundledDevelopment(
        id: 'morning',
        bundledAssetPath: 'assets/audio/morning.m4a',
      ),
    ],
    playbackSequence: [
      DhikrAudioSegment(
        step: 1,
        mappingKey: 'd1',
        sourceRepetition: 1,
        source: DhikrAudioClip(
          dhikrId: 'd1',
          collectionAudio: CollectionAudio.bundledDevelopment(
            id: 'morning',
            bundledAssetPath: 'assets/audio/morning.m4a',
          ),
          start: Duration.zero,
          end: Duration(seconds: 1),
        ),
      ),
    ],
  );
  final manifests = DhikrAudioManifestRepository(
    manifests: [
      DhikrReciterManifest(
        reciter: DhikrReciter(
          id: 'reciter',
          nameAr: 'قارئ',
          coverage: ReciterCoverage.partial,
        ),
        collections: {'morning': collection},
      ),
    ],
  );
  return DhikrAudioController(
    repository: DhikrAudioRepository(
      manifests: manifests,
      files: DhikrAudioFileStore(),
    ),
    manifests: manifests,
    player: player,
  );
}

Future<void> _startPlayback(
  DhikrAudioController playback,
  _FakePlayer player,
) async {
  final started = await playback.playOne(
    collectionId: 'morning',
    item: const DhikrItem(
      id: 'd1',
      order: 1,
      category: 'morning',
      text: 'ذكر',
      repeatCount: 1,
      entryType: DhikrEntryType.single,
    ),
  );
  expect(started, isTrue);
  await Future<void>.delayed(Duration.zero);
  expect(player.playCalls, 1);
  expect(playback.status, DhikrPlaybackStatus.playing);
}

Future<void> _flushAudioEvents() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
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

  void becomeNoisy() => _becomingNoisy.add(null);

  Future<void> dispose() async {
    await _interruptions.close();
    await _becomingNoisy.close();
  }
}

final class _FakePlayer implements AudioPlaybackAdapter {
  final StreamController<Duration> _positions = StreamController.broadcast();
  final StreamController<Duration?> _durations = StreamController.broadcast();
  Completer<Duration?>? _completion;
  int playCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;

  @override
  Stream<Duration> get positionStream => _positions.stream;

  @override
  Stream<Duration?> get durationStream => _durations.stream;

  @override
  Future<Duration?> play(ResolvedDhikrAudio source) {
    playCalls++;
    _completion = Completer<Duration?>();
    return _completion!.future;
  }

  @override
  Future<void> pause() async {
    pauseCalls++;
  }

  @override
  Future<void> resume() async {
    resumeCalls++;
  }

  @override
  Future<void> seek(Duration position) async {}

  @override
  Future<void> setSpeed(double speed) async {}

  @override
  Future<void> stop() async {
    if (!(_completion?.isCompleted ?? true)) _completion!.complete(null);
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _positions.close();
    await _durations.close();
  }
}
