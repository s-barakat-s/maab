import 'dart:async';
import 'dart:io';

import 'package:audio_session/audio_session.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/app/audio/audio_session_coordinator.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/quran_live_highlight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_media_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/audio/data/quran_audio_repository.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

void main() {
  test('verified reciters have distinct edition URLs and cache identities', () {
    expect(QuranAudioReciter.available, hasLength(4));
    final identities = <String>{};
    for (final reciter in QuranAudioReciter.available) {
      final recording = QuranAudioRecording(
        ayahKey: const AyahKey(1, 1),
        globalAyahNumber: 1,
        reciter: reciter,
      );
      expect(recording.sourceUri.path, contains('/${reciter.editionId}/1.mp3'));
      identities.add(recording.identity);
    }
    expect(identities, hasLength(4));
  });

  test(
    'single-Ayah controller publishes queue metadata and capabilities',
    () async {
      final playback = _FakePlayer();
      final controller = QuranMediaController(playback: playback);
      const recording = QuranAudioRecording(
        ayahKey: AyahKey(1, 1),
        globalAyahNumber: 1,
      );
      final cached = CachedQuranAudioRecording(
        recording: recording,
        fileUri: Uri.file('ayah.mp3'),
        sha256: 'a' * 64,
        sizeBytes: 2048,
      );

      final sequence = _sequence([recording]);
      await controller.start(sequence, cached, loader: (_) async => cached);

      expect(controller.queue, hasLength(1));
      expect(controller.queueIndex, 0);
      expect(controller.metadata?.title, 'الآية 1');
      expect(controller.metadata?.album, 'الفاتحة');
      expect(
        controller.metadata?.artist,
        QuranAudioRecording.reciterNameArabic,
      );
      expect(controller.capabilities.canSkipToPrevious, isFalse);
      expect(controller.capabilities.canSkipToNext, isFalse);
      expect(controller.capabilities.canSeek, isFalse);

      playback.emitDuration(const Duration(seconds: 7));
      await Future<void>.delayed(Duration.zero);
      expect(controller.capabilities.canSeek, isTrue);
      await controller.seek(const Duration(seconds: 99));
      expect(playback.lastSeek, const Duration(seconds: 7));

      await controller.setSpeed(1.25);
      expect(playback.lastSpeed, 1.25);
      await controller.stop();
      expect(controller.isActive, isFalse);
      expect(controller.queue, isEmpty);
      controller.dispose();
      await playback.dispose();
    },
  );

  test('natural completion stops without advancing', () async {
    final playback = _FakePlayer();
    final controller = QuranMediaController(playback: playback);
    final cached = CachedQuranAudioRecording(
      recording: const QuranAudioRecording(
        ayahKey: AyahKey(1, 1),
        globalAyahNumber: 1,
      ),
      fileUri: Uri.file('ayah.mp3'),
      sha256: 'a' * 64,
      sizeBytes: 2048,
    );
    await controller.start(
      _sequence([cached.recording]),
      cached,
      loader: (_) async => cached,
    );

    playback.complete(const Duration(seconds: 4));
    await Future<void>.delayed(Duration.zero);

    expect(controller.isActive, isFalse);
    expect(controller.queueIndex, isNull);
    expect(playback.playCalls, 1);
    controller.dispose();
    await playback.dispose();
  });

  test('stop during initial player reset prevents a late start', () async {
    final playback = _FakePlayer()..stopGate = Completer<void>();
    final controller = QuranMediaController(playback: playback);
    final cached = CachedQuranAudioRecording(
      recording: const QuranAudioRecording(
        ayahKey: AyahKey(1, 1),
        globalAyahNumber: 1,
      ),
      fileUri: Uri.file('ayah.mp3'),
      sha256: 'a' * 64,
      sizeBytes: 2048,
    );

    final starting = controller.start(
      _sequence([cached.recording]),
      cached,
      loader: (_) async => cached,
    );
    await Future<void>.delayed(Duration.zero);
    await controller.stop();
    playback.stopGate!.complete();
    await starting;

    expect(controller.isActive, isFalse);
    expect(controller.queue, isEmpty);
    expect(playback.playCalls, 0);
    controller.dispose();
    await playback.dispose();
  });

  test(
    'ordinary multi-Ayah playback uses one native prepared sequence',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        for (var number = 1; number <= 3; number++)
          QuranAudioRecording(
            ayahKey: AyahKey(1, number),
            globalAyahNumber: number,
          ),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];

      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );
      expect(playback.sequencePlayCalls, 1);
      expect(playback.playCalls, 0);
      expect(playback.sequenceSourceCount, 3);

      playback.emitSequenceIndex(1);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      await controller.skipToNext();
      expect(playback.lastSequenceSeek, 2);

      playback.completeSequence(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isActive, isFalse);
      controller.dispose();
      await playback.dispose();
    },
  );

  test(
    'repeat settings rebuild the native sequence instead of per-file playback',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        const QuranAudioRecording(ayahKey: AyahKey(1, 1), globalAyahNumber: 1),
        const QuranAudioRecording(ayahKey: AyahKey(1, 2), globalAyahNumber: 2),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );

      // Each-Ayah repetition stays on the gapless native sequence: the
      // playlist is rebuilt with the expanded play order (A,A,B,B) rather
      // than falling back to one stop/load/play cycle per file.
      await controller.setAyahAdditionalRepeats(1);
      expect(playback.sequencePlayCalls, 2);
      expect(playback.sequenceSourceCount, 4);
      expect(
        playback.sequenceSources.last
            .map((source) => source.fileUri?.pathSegments.last),
        ['1.mp3', '1.mp3', '2.mp3', '2.mp3'],
      );
      expect(playback.playCalls, 0);
      expect(controller.repeatState.ayahAdditionalRepeats, 1);
      expect(controller.repeatState.currentAyahIteration, 1);
      expect(controller.currentAyahKey, const AyahKey(1, 1));
      controller.dispose();
      await playback.dispose();
    },
  );

  test(
    'each-Ayat repeats expand the native playlist in exact play order',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        for (var number = 1; number <= 3; number++)
          QuranAudioRecording(
            ayahKey: AyahKey(1, number),
            globalAyahNumber: number,
          ),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );
      expect(playback.sequenceSourceCount, 3);

      await controller.setAyahAdditionalRepeats(2);
      expect(playback.sequencePlayCalls, 2);
      expect(playback.sequenceSourceCount, 9);
      expect(
        playback.sequenceSources.last
            .map((source) => source.fileUri?.pathSegments.last),
        [
          '1.mp3',
          '1.mp3',
          '1.mp3',
          '2.mp3',
          '2.mp3',
          '2.mp3',
          '3.mp3',
          '3.mp3',
          '3.mp3',
        ],
      );

      // Native index events map to logical Ayah, iteration, and cycle.
      playback.emitSequenceIndex(1);
      expect(controller.currentAyahKey, const AyahKey(1, 1));
      expect(controller.repeatState.currentAyahIteration, 2);
      playback.emitSequenceIndex(3);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      expect(controller.repeatState.currentAyahIteration, 1);
      expect(controller.queueIndex, 1);
      playback.emitSequenceIndex(8);
      expect(controller.currentAyahKey, const AyahKey(1, 3));
      expect(controller.repeatState.currentAyahIteration, 3);

      playback.completeSequence(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isActive, isFalse);
      controller.dispose();
      await playback.dispose();
    },
  );

  test(
    'range repeats expand the native playlist with complete cycles',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        for (var number = 1; number <= 3; number++)
          QuranAudioRecording(
            ayahKey: AyahKey(1, number),
            globalAyahNumber: number,
          ),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );

      await controller.setRangeAdditionalRepeats(1);
      expect(playback.sequencePlayCalls, 2);
      expect(playback.sequenceSourceCount, 6);
      expect(
        playback.sequenceSources.last
            .map((source) => source.fileUri?.pathSegments.last),
        ['1.mp3', '2.mp3', '3.mp3', '1.mp3', '2.mp3', '3.mp3'],
      );

      playback.emitSequenceIndex(4);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      expect(controller.queueIndex, 1);
      expect(controller.repeatState.currentRangeCycle, 2);

      playback.completeSequence(true);
      await Future<void>.delayed(Duration.zero);
      expect(controller.isActive, isFalse);
      controller.dispose();
      await playback.dispose();
    },
  );

  test('combined repeats expand within every range cycle', () async {
    final playback = _FakeSequencePlayer();
    final controller = QuranMediaController(playback: playback);
    final recordings = [
      for (var number = 1; number <= 3; number++)
        QuranAudioRecording(
          ayahKey: AyahKey(1, number),
          globalAyahNumber: number,
        ),
    ];
    final cached = [
      for (final recording in recordings)
        CachedQuranAudioRecording(
          recording: recording,
          fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
          sha256: 'a' * 64,
          sizeBytes: 2048,
        ),
    ];
    await controller.start(
      _sequence(recordings),
      cached.first,
      loader: (index) async => cached[index],
    );

    await controller.setAyahAdditionalRepeats(1);
    await controller.setRangeAdditionalRepeats(1);
    expect(
      playback.sequenceSources.last
          .map((source) => source.fileUri?.pathSegments.last),
      [
        '1.mp3',
        '1.mp3',
        '2.mp3',
        '2.mp3',
        '3.mp3',
        '3.mp3',
        '1.mp3',
        '1.mp3',
        '2.mp3',
        '2.mp3',
        '3.mp3',
        '3.mp3',
      ],
    );

    playback.emitSequenceIndex(7);
    expect(controller.currentAyahKey, const AyahKey(1, 1));
    expect(controller.repeatState.currentAyahIteration, 2);
    expect(controller.repeatState.currentRangeCycle, 2);
    controller.dispose();
    await playback.dispose();
  });

  test(
    'manual skip moves one logical Ayah within the current cycle',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        for (var number = 1; number <= 3; number++)
          QuranAudioRecording(
            ayahKey: AyahKey(1, number),
            globalAyahNumber: number,
          ),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );
      await controller.setAyahAdditionalRepeats(2);
      // Native position 4 is logical Ayah 2, iteration 2, cycle 1.
      playback.emitSequenceIndex(4);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      expect(controller.repeatState.currentAyahIteration, 2);

      await controller.skipToNext();
      expect(playback.lastSequenceSeek, 6);
      playback.emitSequenceIndex(6);
      expect(controller.currentAyahKey, const AyahKey(1, 3));
      expect(controller.repeatState.currentAyahIteration, 1);

      // One logical Ayah back lands on the first play of the previous Ayah.
      await controller.skipToPrevious();
      expect(playback.lastSequenceSeek, 3);
      playback.emitSequenceIndex(3);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      expect(controller.repeatState.currentAyahIteration, 1);

      await controller.skipToPrevious();
      expect(playback.lastSequenceSeek, 0);
      playback.emitSequenceIndex(0);
      expect(controller.currentAyahKey, const AyahKey(1, 1));
      expect(controller.repeatState.currentAyahIteration, 1);
      controller.dispose();
      await playback.dispose();
    },
  );

  test(
    'Ayah transitions keep a provisional duration so the bar never stalls',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        for (var number = 1; number <= 3; number++)
          QuranAudioRecording(
            ayahKey: AyahKey(1, number),
            globalAyahNumber: number,
          ),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );

      playback.emitDuration(const Duration(seconds: 2));
      await Future<void>.delayed(Duration.zero);
      expect(controller.metadata?.duration, const Duration(seconds: 2));

      // The next Ayah starts immediately: the previous duration remains a
      // provisional maximum while audio keeps playing, so the Full Player
      // progress bar keeps painting instead of freezing on a zero duration.
      playback.emitSequenceIndex(1);
      playback.emitPosition(const Duration(milliseconds: 120));
      await Future<void>.delayed(Duration.zero);
      expect(controller.currentAyahKey, const AyahKey(1, 2));
      expect(controller.metadata?.duration, const Duration(seconds: 2));
      expect(
        controller.position,
        const Duration(milliseconds: 120),
      );
      expect(controller.capabilities.canSeek, isTrue);

      playback.emitDuration(const Duration(seconds: 3));
      await Future<void>.delayed(Duration.zero);
      expect(controller.metadata?.duration, const Duration(seconds: 3));
      controller.dispose();
      await playback.dispose();
    },
  );

  test(
    'repeatAfterMe still exits to per-file playback for the response phase',
    () async {
      final playback = _FakeSequencePlayer();
      final controller = QuranMediaController(playback: playback);
      final recordings = [
        const QuranAudioRecording(ayahKey: AyahKey(1, 1), globalAyahNumber: 1),
        const QuranAudioRecording(ayahKey: AyahKey(1, 2), globalAyahNumber: 2),
      ];
      final cached = [
        for (final recording in recordings)
          CachedQuranAudioRecording(
            recording: recording,
            fileUri: Uri.file('${recording.globalAyahNumber}.mp3'),
            sha256: 'a' * 64,
            sizeBytes: 2048,
          ),
      ];
      await controller.start(
        _sequence(recordings),
        cached.first,
        loader: (index) async => cached[index],
      );

      await controller.setRepeatAfterMe(true);
      expect(playback.sequencePlayCalls, 1);
      expect(playback.playCalls, 1);
      expect(controller.currentAyahKey, const AyahKey(1, 1));
      controller.dispose();
      await playback.dispose();
    },
  );

  group('Quran audio runtime', () {
    late Directory temporary;
    late _FakePlayer player;
    late _FakeSession session;
    late ApplicationMediaRuntime mediaRuntime;
    late _FakeDownloader downloader;
    late QuranAudioRuntime runtime;
    var handlerInitializations = 0;

    setUp(() async {
      handlerInitializations = 0;
      temporary = await Directory.systemTemp.createTemp('maab_quran_runtime_');
      player = _FakePlayer();
      session = _FakeSession();
      mediaRuntime = ApplicationMediaRuntime.test(
        player: player,
        session: session,
        handlerInitializer: (handler) async {
          handlerInitializations++;
          return handler;
        },
      );
      downloader = _FakeDownloader();
      runtime = QuranAudioRuntime.test(
        recordings: QuranAudioRepository(
          rootProvider: () async => temporary,
          downloader: downloader,
        ),
        mediaRuntime: mediaRuntime,
      );
    });

    tearDown(() async {
      await runtime.disposeForTesting();
      await mediaRuntime.disposeForTesting();
      await session.dispose();
      for (
        var attempt = 0;
        attempt < 20 && await temporary.exists();
        attempt++
      ) {
        try {
          await temporary.delete(recursive: true);
        } on FileSystemException {
          if (attempt == 19) rethrow;
          await Future<void>.delayed(const Duration(milliseconds: 10));
        }
      }
    });

    test(
      'uses canonical repository mapping for documented boundary examples',
      () async {
        const repository = _CanonicalFixtureRepository();
        for (final entry in <AyahKey, int>{
          const AyahKey(1, 1): 1,
          const AyahKey(2, 255): 262,
          const AyahKey(114, 6): 6236,
        }.entries) {
          expect(
            await _playAuthorized(
              runtime,
              repository,
              QuranPlaybackRequest.singleAyah(entry.key),
            ),
            isTrue,
          );
          expect(downloader.uris.last.path, endsWith('/${entry.value}.mp3'));
        }
        expect(handlerInitializations, 1);
        expect(mediaRuntime.controller.queue, hasLength(1));
        expect(mediaRuntime.controller.queueIndex, 0);
      },
    );

    test(
      'newer Adhkar ownership request defeats a late Quran download',
      () async {
        downloader.gate = Completer<void>();
        final preflight = await runtime.prepareRequest(
          const _CanonicalFixtureRepository(),
          const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
        );
        final quran = runtime.playPrepared(
          preflight,
          authorization: preflight.authorize(),
        );
        await Future<void>.delayed(Duration.zero);
        final adhkar = _FakeOwner('adhkar');
        final request = mediaRuntime.reserveActivation();
        expect(await mediaRuntime.activateIfCurrent(adhkar, request), isTrue);

        downloader.gate!.complete();
        expect(await quran, isFalse);
        expect(mediaRuntime.controller.metadata?.id, 'adhkar');
        expect(player.playCalls, 0);
        expect(runtime.loadingAyah, isNull);
      },
    );

    test('Quran then Adhkar switches one shared owner and player', () async {
      expect(
        await _playAuthorized(
          runtime,
          const _CanonicalFixtureRepository(),
          const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
        ),
        isTrue,
      );
      await runtime.controller.configureRepeat(QuranRepeatMode.activeRange, 10);
      expect(
        runtime.liveHighlightListenable.value,
        const QuranLiveHighlight(
          ayahKey: AyahKey(1, 1),
          memorizationPhase: QuranMemorizationPhase.listening,
          paused: false,
        ),
      );
      await runtime.controller.pause();
      expect(runtime.liveHighlightListenable.value?.paused, isTrue);
      await runtime.controller.play();
      expect(runtime.liveHighlightListenable.value?.paused, isFalse);
      expect(
        (mediaRuntime.controller as ApplicationMediaSupplementProvider)
            .mediaSupplement,
        same(runtime.controller),
      );
      final adhkar = _FakeOwner('adhkar');
      await mediaRuntime.activate(adhkar);

      expect(mediaRuntime.controller.metadata?.id, 'adhkar');
      expect(runtime.controller.repeatState.mode, QuranRepeatMode.none);
      expect(runtime.liveHighlightListenable.value, isNull);
      expect(
        (mediaRuntime.controller as ApplicationMediaSupplementProvider)
            .mediaSupplement,
        isNull,
      );
      expect(player.stopCalls, greaterThanOrEqualTo(1));
      expect(handlerInitializations, 1);
    });

    test('pause retains session while Stop clears Quran state', () async {
      expect(
        await _playAuthorized(
          runtime,
          const _CanonicalFixtureRepository(),
          const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
        ),
        isTrue,
      );
      player.emitDuration(const Duration(seconds: 9));
      player.emitPosition(const Duration(seconds: 3));
      await Future<void>.delayed(Duration.zero);

      await runtime.controller.pause();
      expect(runtime.controller.isActive, isTrue);
      expect(runtime.controller.position, const Duration(seconds: 3));
      expect(runtime.liveHighlightListenable.value?.paused, isTrue);

      await runtime.stopPlayback();
      expect(runtime.controller.isActive, isFalse);
      expect(runtime.controller.queue, isEmpty);
      expect(runtime.controller.position, Duration.zero);
      expect(runtime.liveHighlightListenable.value, isNull);
    });

    test('Stop cancels pending preparation before it can activate', () async {
      downloader.gate = Completer<void>();
      final preflight = await runtime.prepareRequest(
        const _CanonicalFixtureRepository(),
        const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
      );
      final preparing = runtime.playPrepared(
        preflight,
        authorization: preflight.authorize(),
      );
      await Future<void>.delayed(Duration.zero);

      await runtime.stopPlayback();
      downloader.gate!.complete();

      expect(await preparing, isFalse);
      expect(runtime.controller.isActive, isFalse);
      expect(mediaRuntime.controller.isActive, isFalse);
      expect(player.playCalls, 0);
    });

    test('stale Quran Stop does not stop the active Adhkar owner', () async {
      expect(
        await _playAuthorized(
          runtime,
          const _CanonicalFixtureRepository(),
          const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
        ),
        isTrue,
      );
      final adhkar = _FakeOwner('adhkar');
      await mediaRuntime.activate(adhkar);
      final stopsAfterTakeover = player.stopCalls;

      await runtime.stopPlayback();

      expect(mediaRuntime.controller.metadata?.id, 'adhkar');
      expect(adhkar.active, isTrue);
      expect(player.stopCalls, stopsAfterTakeover);
    });

    test('ownership guard is rechecked after an awaited owner stop', () async {
      final previous = _FakeOwner('previous');
      await mediaRuntime.activate(previous);
      previous.stopGate = Completer<void>();
      final stale = _FakeOwner('stale-quran');
      final staleRequest = mediaRuntime.reserveActivation();
      final staleActivation = mediaRuntime.activateIfCurrent(
        stale,
        staleRequest,
      );
      await previous.stopStarted.future;

      final newer = _FakeOwner('newer-adhkar');
      final newerRequest = mediaRuntime.reserveActivation();
      previous.stopGate!.complete();

      expect(await staleActivation, isFalse);
      expect(mediaRuntime.controller.metadata?.id, isNot('stale-quran'));
      expect(await mediaRuntime.activateIfCurrent(newer, newerRequest), isTrue);
      expect(mediaRuntime.controller.metadata?.id, 'newer-adhkar');
    });

    test(
      'offline miss exposes a clear Arabic error without activation',
      () async {
        final offline = QuranAudioRuntime.test(
          recordings: QuranAudioRepository(
            rootProvider: () async => Directory('${temporary.path}/offline'),
            downloader: _FakeDownloader(
              error: const SocketException('offline'),
            ),
          ),
          mediaRuntime: mediaRuntime,
        );
        addTearDown(offline.disposeForTesting);

        expect(
          await _playAuthorized(
            offline,
            const _CanonicalFixtureRepository(),
            const QuranPlaybackRequest.singleAyah(AyahKey(1, 1)),
          ),
          isFalse,
        );
        expect(offline.errorMessage, contains('دون اتصال'));
        expect(mediaRuntime.controller.isActive, isFalse);
      },
    );

    test(
      'preflight performs bounded metadata probes and no MP3 download',
      () async {
        final preflight = await runtime.prepareRequest(
          const _ThreeAyahRepository(),
          const QuranPlaybackRequest.selectedRange(
            AyahKey(1, 1),
            AyahKey(1, 3),
          ),
        );

        expect(preflight.cachedCount, 0);
        expect(preflight.missingCount, 3);
        expect(preflight.knownNewDownloadBytes, 6144);
        expect(downloader.probeCalls, 3);
        expect(downloader.uris, isEmpty);
      },
    );

    test(
      'seven missing Al-Fatihah Ayahs receive an exact HEAD total',
      () async {
        downloader.probeSizes.addAll(const {
          1: 146830,
          2: 89988,
          3: 74523,
          4: 74941,
          5: 107960,
          6: 89988,
          7: 212450,
        });

        final preflight = await runtime.prepareRequest(
          const _SizedSurahRepository(7),
          const QuranPlaybackRequest.fullSurah(AyahKey(1, 1)),
        );

        expect(preflight.missingCount, 7);
        expect(preflight.hasExactMissingSize, isTrue);
        expect(preflight.knownNewDownloadBytes, 796680);
        expect(downloader.probeCalls, 7);
        expect(downloader.maximumConcurrentProbes, lessThanOrEqualTo(3));
        expect(downloader.uris, isEmpty);
      },
    );

    test('HEAD-unavailable metadata remains honestly unknown', () async {
      downloader.unavailableProbeGlobals.addAll(
        List<int>.generate(7, (index) => index + 1),
      );

      final preflight = await runtime.prepareRequest(
        const _SizedSurahRepository(7),
        const QuranPlaybackRequest.fullSurah(AyahKey(1, 1)),
      );

      expect(preflight.knownMissingBytes, isEmpty);
      expect(preflight.knownNewDownloadBytes, isNull);
      expect(preflight.hasExactMissingSize, isFalse);
      expect(downloader.probeCalls, 7);
      expect(downloader.uris, isEmpty);
    });

    test(
      'partial metadata stays unknown instead of inventing an estimate',
      () async {
        downloader.unavailableProbeGlobals.add(4);

        final preflight = await runtime.prepareRequest(
          const _SizedSurahRepository(7),
          const QuranPlaybackRequest.fullSurah(AyahKey(1, 1)),
        );

        expect(preflight.knownMissingBytes, hasLength(6));
        expect(preflight.hasExactMissingSize, isFalse);
        expect(preflight.knownNewDownloadBytes, 12288);
        expect(downloader.probeCalls, 7);
        expect(downloader.uris, isEmpty);
      },
    );

    test(
      'large ranges probe only first, middle, and last recordings',
      () async {
        final preflight = await runtime.prepareRequest(
          const _SizedSurahRepository(30),
          const QuranPlaybackRequest.fullSurah(AyahKey(1, 1)),
        );

        expect(preflight.missingCount, 30);
        expect(preflight.hasExactMissingSize, isFalse);
        expect(downloader.probeCalls, 3);
        expect(downloader.probedGlobals, [1, 16, 30]);
        expect(downloader.uris, isEmpty);
      },
    );

    test(
      'downloads and verifies the complete range before playback starts',
      () async {
        downloader.gates[1] = Completer<void>();
        downloader.gates[2] = Completer<void>();
        downloader.gates[3] = Completer<void>();
        addTearDown(() {
          for (final gate in downloader.gates.values) {
            if (!gate.isCompleted) gate.complete();
          }
        });

        final playing = _playAuthorized(
          runtime,
          const _ThreeAyahRepository(),
          const QuranPlaybackRequest.selectedRange(
            AyahKey(1, 1),
            AyahKey(1, 3),
          ),
        );
        for (
          var attempt = 0;
          attempt < 1000 && downloader.uris.length < 3;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }

        expect(
          downloader.uris.map((uri) => uri.pathSegments.last),
          containsAll(<String>['1.mp3', '2.mp3', '3.mp3']),
        );
        expect(downloader.maximumConcurrent, 3);
        expect(mediaRuntime.controller.queue, isEmpty);
        expect(runtime.controller.isActive, isFalse);

        for (final gate in downloader.gates.values) {
          if (!gate.isCompleted) gate.complete();
        }
        expect(await playing, isTrue);
        expect(mediaRuntime.controller.queue, hasLength(3));
        for (
          var attempt = 0;
          attempt < 1000 && downloader.activeDownloads > 0;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }
        await Future<void>.delayed(const Duration(milliseconds: 20));
        player.complete(const Duration(seconds: 3));
        await Future<void>.delayed(Duration.zero);
        for (
          var attempt = 0;
          attempt < 1000 && runtime.controller.queueIndex != 1;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 1));
        }

        expect(mediaRuntime.controller.queueIndex, 1);
        expect(mediaRuntime.controller.metadata?.title, 'الآية 2');
        expect(runtime.controller.isLoading, isFalse);
      },
    );

    test(
      'six cached Fatihah Ayahs download only the missing seventh',
      () async {
        for (var ayah = 1; ayah <= 6; ayah++) {
          expect(
            await _playAuthorized(
              runtime,
              const _SizedSurahRepository(7),
              QuranPlaybackRequest.singleAyah(AyahKey(1, ayah)),
            ),
            isTrue,
          );
        }
        downloader.uris.clear();

        final preflight = await runtime.prepareRequest(
          const _SizedSurahRepository(7),
          const QuranPlaybackRequest.fullSurah(AyahKey(1, 1)),
        );
        expect(preflight.cachedCount, 6);
        expect(preflight.missingCount, 1);
        expect(
          await runtime.playPrepared(
            preflight,
            authorization: preflight.authorize(),
          ),
          isTrue,
        );
        expect(downloader.uris.map((uri) => uri.pathSegments.last), ['7.mp3']);
        expect(runtime.controller.queue, hasLength(7));
      },
    );

    test('cancelling preparation never starts the partial range', () async {
      downloader.gate = Completer<void>();
      final playing = _playAuthorized(
        runtime,
        const _ThreeAyahRepository(),
        const QuranPlaybackRequest.selectedRange(AyahKey(1, 1), AyahKey(1, 3)),
      );
      for (
        var attempt = 0;
        attempt < 100 && downloader.activeDownloads < 3;
        attempt++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      runtime.cancelDownload();
      downloader.gate!.complete();

      expect(await playing, isFalse);
      expect(runtime.controller.isActive, isFalse);
      expect(mediaRuntime.controller.queue, isEmpty);
    });

    test(
      'a failed recording preserves completed files and retry gets only missing',
      () async {
        downloader.errorsByGlobal[3] = const SocketException('offline');
        final first = await _playAuthorized(
          runtime,
          const _ThreeAyahRepository(),
          const QuranPlaybackRequest.selectedRange(
            AyahKey(1, 1),
            AyahKey(1, 3),
          ),
        );
        expect(first, isFalse);
        expect(runtime.controller.isActive, isFalse);

        downloader.errorsByGlobal.clear();
        downloader.uris.clear();
        final retryPreflight = await runtime.prepareRequest(
          const _ThreeAyahRepository(),
          const QuranPlaybackRequest.selectedRange(
            AyahKey(1, 1),
            AyahKey(1, 3),
          ),
        );
        expect(retryPreflight.cachedCount, 2);
        expect(retryPreflight.missingCount, 1);
        expect(
          await runtime.playPrepared(
            retryPreflight,
            authorization: retryPreflight.authorize(),
          ),
          isTrue,
        );
        expect(downloader.uris.map((uri) => uri.pathSegments.last), ['3.mp3']);
      },
    );

    test('one range consent has no 10/25/50 MB renewal policy', () async {
      final preflight = await runtime.prepareRequest(
        const _ThreeAyahRepository(),
        const QuranPlaybackRequest.selectedRange(AyahKey(1, 1), AyahKey(1, 3)),
      );
      expect(
        await runtime.playPrepared(
          preflight,
          authorization: preflight.authorize(),
        ),
        isTrue,
      );
      expect(downloader.uris, hasLength(3));
      expect(runtime.controller.currentAyahKey, const AyahKey(1, 1));
    });
  });
}

Future<bool> _playAuthorized(
  QuranAudioRuntime runtime,
  QuranRepository repository,
  QuranPlaybackRequest request,
) async {
  final preflight = await runtime.prepareRequest(repository, request);
  return runtime.playPrepared(
    preflight,
    authorization: preflight.isFullyCached ? null : preflight.authorize(),
  );
}

QuranPlaybackSequence _sequence(List<QuranAudioRecording> recordings) =>
    QuranPlaybackSequence(
      request: QuranPlaybackRequest.singleAyah(recordings.first.ayahKey),
      items: recordings
          .map(
            (recording) => QuranPlaybackItem(
              ayahKey: recording.ayahKey,
              globalAyahNumber: recording.globalAyahNumber,
              surahName: 'الفاتحة',
            ),
          )
          .toList(),
    );

class _FakePlayer implements ApplicationMediaPlayer {
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _durations = StreamController<Duration?>.broadcast(sync: true);
  Completer<Duration?>? _completion;
  Completer<void>? stopGate;
  int playCalls = 0;
  int stopCalls = 0;
  Duration? lastSeek;
  double lastSpeed = 1;

  @override
  Stream<Duration?> get durationStream => _durations.stream;
  @override
  Stream<Duration> get positionStream => _positions.stream;

  void emitDuration(Duration value) => _durations.add(value);
  void emitPosition(Duration value) => _positions.add(value);
  void complete(Duration? value) {
    if (!(_completion?.isCompleted ?? true)) _completion!.complete(value);
  }

  @override
  Future<Duration?> play(ApplicationMediaSource source, {Duration initialPosition = Duration.zero}) {
    playCalls++;
    _completion = Completer<Duration?>();
    return _completion!.future;
  }

  @override
  Future<void> pause() async {}
  @override
  Future<void> resume() async {}
  @override
  Future<void> seek(Duration position) async => lastSeek = position;
  @override
  Future<void> setSpeed(double speed) async => lastSpeed = speed;
  @override
  Future<void> stop() async {
    stopCalls++;
    complete(null);
    await stopGate?.future;
  }

  @override
  Future<void> dispose() async {
    complete(null);
    await _positions.close();
    await _durations.close();
  }
}

final class _FakeSequencePlayer extends _FakePlayer
    implements ApplicationMediaSequencePlayback {
  final _indices = StreamController<int?>.broadcast(sync: true);
  Completer<bool>? _sequenceCompletion;
  int sequencePlayCalls = 0;
  int sequenceSourceCount = 0;
  int? lastSequenceSeek;
  final List<List<ApplicationMediaSource>> sequenceSources = [];

  @override
  Stream<int?> get currentSequenceIndexStream => _indices.stream;

  void emitSequenceIndex(int index) => _indices.add(index);
  void completeSequence(bool completed) {
    if (!(_sequenceCompletion?.isCompleted ?? true)) {
      _sequenceCompletion!.complete(completed);
    }
  }

  @override
  Future<bool> playSequence(
    List<ApplicationMediaSource> sources, {
    int initialIndex = 0,
  }) {
    sequencePlayCalls++;
    sequenceSourceCount = sources.length;
    sequenceSources.add(List.unmodifiable(sources));
    _sequenceCompletion = Completer<bool>();
    _indices.add(initialIndex);
    return _sequenceCompletion!.future;
  }

  @override
  Future<void> seekToSequenceIndex(int index) async {
    lastSequenceSeek = index;
    _indices.add(index);
  }

  @override
  Future<void> stop() async {
    completeSequence(false);
    await super.stop();
  }

  @override
  Future<void> dispose() async {
    completeSequence(false);
    await _indices.close();
    await super.dispose();
  }
}

final class _FakeDownloader implements QuranAudioDownloadClient {
  _FakeDownloader({this.error});
  final Object? error;
  final List<Uri> uris = [];
  Completer<void>? gate;
  final Map<int, Completer<void>> gates = {};
  int activeDownloads = 0;
  int maximumConcurrent = 0;
  int probeCalls = 0;
  int activeProbes = 0;
  int maximumConcurrentProbes = 0;
  final Map<int, int> probeSizes = {};
  final Set<int> unavailableProbeGlobals = {};
  final Map<int, Object> errorsByGlobal = {};
  final List<int> probedGlobals = [];

  @override
  Future<int?> probeSize(
    Uri uri, {
    required Duration timeout,
    String? diagnosticRequestId,
  }) async {
    probeCalls++;
    activeProbes++;
    if (activeProbes > maximumConcurrentProbes) {
      maximumConcurrentProbes = activeProbes;
    }
    final global = int.parse(uri.pathSegments.last.split('.').first);
    probedGlobals.add(global);
    await Future<void>.delayed(Duration.zero);
    try {
      if (unavailableProbeGlobals.contains(global)) return null;
      return probeSizes[global] ?? 2048;
    } finally {
      activeProbes--;
    }
  }

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required Duration timeout,
    required int maximumBytes,
    required String recordingIdentity,
    required QuranDownloadAuthorization authorization,
  }) async {
    final lease = authorization.authorizeRecording(
      recordingIdentity: recordingIdentity,
      maximumRecordingBytes: maximumBytes,
    );
    uris.add(uri);
    activeDownloads++;
    if (activeDownloads > maximumConcurrent) {
      maximumConcurrent = activeDownloads;
    }
    try {
      await gate?.future;
      final global = int.parse(uri.pathSegments.last.split('.').first);
      await gates[global]?.future;
      if (errorsByGlobal[global] case final value?) throw value;
      if (error case final value?) throw value;
      lease.recordTransferred(2048);
      await destination.writeAsBytes([
        0x49,
        0x44,
        0x33,
        ...List<int>.filled(2045, 0),
      ]);
    } finally {
      lease.close();
      activeDownloads--;
    }
  }
}

final class _SizedSurahRepository implements QuranRepository {
  const _SizedSurahRepository(this.ayahCount);

  final int ayahCount;

  List<QuranAyah> get ayahs => [
    for (var number = 1; number <= ayahCount; number++)
      QuranAyah(
        key: AyahKey(1, number),
        globalIndex: number,
        textUthmani: 'fixture',
      ),
  ];

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async =>
      ayahs.where((ayah) => ayah.key == key).firstOrNull;
  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async =>
      ayahs
          .where(
            (ayah) =>
                ayah.key.compareTo(start) >= 0 && ayah.key.compareTo(end) <= 0,
          )
          .toList();
  @override
  Future<QuranSurah?> getSurah(int number) async => number == 1
      ? QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: ayahCount)
      : null;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      surahNumber == 1 ? ayahs : const [];
  @override
  Future<List<QuranSurah>> getSurahs() async => [
    QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: ayahCount),
  ];
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async =>
      (await getAyah(key))?.globalIndex;
  @override
  Future<bool> containsAyah(AyahKey key) async => await getAyah(key) != null;
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranJuz?> getJuz(int number) async => null;
  @override
  Future<List<QuranJuz>> getJuzs() async => const [];
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => const [];
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];
}

final class _FakeOwner extends ChangeNotifier
    implements ApplicationMediaController {
  _FakeOwner(this.id);
  final String id;
  bool active = true;
  final positionValue = ValueNotifier(Duration.zero);
  final stopStarted = Completer<void>();
  Completer<void>? stopGate;

  @override
  ApplicationMediaCapabilities get capabilities =>
      const ApplicationMediaCapabilities(canStop: true);
  @override
  bool get isActive => active;
  @override
  bool get isPlaying => false;
  @override
  ApplicationMediaMetadata? get metadata => active
      ? ApplicationMediaMetadata(
          id: id,
          title: id,
          album: id,
          duration: Duration.zero,
        )
      : null;
  @override
  Duration get position => Duration.zero;
  @override
  ValueListenable<Duration> get positionListenable => positionValue;
  @override
  List<ApplicationMediaMetadata> get queue => [?metadata];
  @override
  int? get queueIndex => active ? 0 : null;
  @override
  double get speed => 1;
  @override
  Future<void> pause() async {}
  @override
  Future<void> play() async {}
  @override
  Future<void> seek(Duration position) async {}
  @override
  Future<void> setSpeed(double speed) async {}
  @override
  Future<void> skipToNext() async {}
  @override
  Future<void> skipToPrevious() async {}
  @override
  Future<void> stop() async {
    if (!stopStarted.isCompleted) stopStarted.complete();
    await stopGate?.future;
    active = false;
    notifyListeners();
  }
}

final class _FakeSession implements AudioSessionGateway {
  final _interruptions = StreamController<AudioInterruptionEvent>.broadcast();
  final _noisy = StreamController<void>.broadcast();
  @override
  Stream<AudioInterruptionEvent> get interruptionEvents =>
      _interruptions.stream;
  @override
  Stream<void> get becomingNoisyEvents => _noisy.stream;
  @override
  Future<void> configureForLiveRadio() async {}

  Future<void> configureForSpokenAudio() async {}
  Future<void> dispose() async {
    await _interruptions.close();
    await _noisy.close();
  }
}

final class _CanonicalFixtureRepository implements QuranRepository {
  const _CanonicalFixtureRepository();
  static final mappings = <AyahKey, int>{
    const AyahKey(1, 1): 1,
    const AyahKey(2, 255): 262,
    const AyahKey(114, 6): 6236,
  };
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async => mappings[key];
  @override
  Future<QuranSurah?> getSurah(int number) async =>
      mappings.keys.any((key) => key.surahNumber == number)
      ? QuranSurah(number: number, nameArabic: 'سورة $number', ayahCount: 300)
      : null;
  @override
  Future<QuranAyah?> getAyah(AyahKey key) async {
    final global = mappings[key];
    return global == null
        ? null
        : QuranAyah(key: key, globalIndex: global, textUthmani: 'fixture');
  }

  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async {
    if (start != end) return [];
    final ayah = await getAyah(start);
    return ayah == null ? [] : [ayah];
  }

  @override
  Future<List<QuranSurah>> getSurahs() async => [];
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async => [];
  @override
  Future<bool> containsAyah(AyahKey key) async => mappings.containsKey(key);
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranJuz?> getJuz(int number) async => null;
  @override
  Future<List<QuranJuz>> getJuzs() async => [];
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => [];
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => [];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => [];
}

final class _ThreeAyahRepository implements QuranRepository {
  const _ThreeAyahRepository();

  static const surah = QuranSurah(
    number: 1,
    nameArabic: 'الفاتحة',
    ayahCount: 3,
  );
  static const ayahs = [
    QuranAyah(key: AyahKey(1, 1), globalIndex: 1, textUthmani: 'a'),
    QuranAyah(key: AyahKey(1, 2), globalIndex: 2, textUthmani: 'b'),
    QuranAyah(key: AyahKey(1, 3), globalIndex: 3, textUthmani: 'c'),
  ];

  @override
  Future<QuranAyah?> getAyah(AyahKey key) async =>
      ayahs.where((ayah) => ayah.key == key).firstOrNull;
  @override
  Future<List<QuranAyah>> getAyahRange(AyahKey start, AyahKey end) async =>
      ayahs
          .where(
            (ayah) =>
                ayah.key.compareTo(start) >= 0 && ayah.key.compareTo(end) <= 0,
          )
          .toList();
  @override
  Future<QuranSurah?> getSurah(int number) async => number == 1 ? surah : null;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      surahNumber == 1 ? ayahs : const [];
  @override
  Future<List<QuranSurah>> getSurahs() async => const [surah];
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async =>
      (await getAyah(key))?.globalIndex;
  @override
  Future<bool> containsAyah(AyahKey key) async => await getAyah(key) != null;
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranJuz?> getJuz(int number) async => null;
  @override
  Future<List<QuranJuz>> getJuzs() async => const [];
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => const [];
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];
}
