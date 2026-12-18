import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/features/quran/audio/application/quran_media_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

void main() {
  group('QuranPlaybackRequestResolver', () {
    const resolver = QuranPlaybackRequestResolver();
    const repository = _SequenceRepository();

    Future<List<AyahKey>> keys(QuranPlaybackRequest request) async =>
        (await resolver.resolve(
          repository,
          request,
        )).items.map((item) => item.ayahKey).toList();

    test('resolves a single Ayah', () async {
      expect(
        await keys(const QuranPlaybackRequest.singleAyah(AyahKey(1, 2))),
        const [AyahKey(1, 2)],
      );
    });

    test('normalizes and resolves an inclusive selected range', () async {
      expect(
        await keys(
          const QuranPlaybackRequest.selectedRange(
            AyahKey(2, 2),
            AyahKey(1, 2),
          ),
        ),
        const [AyahKey(1, 2), AyahKey(1, 3), AyahKey(2, 1), AyahKey(2, 2)],
      );
    });

    test('resolves a full Surah from its canonical repository rows', () async {
      expect(
        await keys(const QuranPlaybackRequest.fullSurah(AyahKey(2, 2))),
        const [AyahKey(2, 1), AyahKey(2, 2), AyahKey(2, 3)],
      );
    });

    test('resolves exactly the captured current-page Ayahs', () async {
      expect(
        await keys(
          QuranPlaybackRequest.currentPage(
            pageNumber: 2,
            ayahs: const [AyahKey(2, 1), AyahKey(1, 3), AyahKey(2, 1)],
          ),
        ),
        const [AyahKey(1, 3), AyahKey(2, 1)],
      );
    });

    test('rejects a captured page with a canonical gap', () async {
      expect(
        () => keys(
          QuranPlaybackRequest.currentPage(
            pageNumber: 1,
            ayahs: const [AyahKey(1, 1), AyahKey(1, 3)],
          ),
        ),
        throwsStateError,
      );
    });

    test(
      'uses repository Juz boundaries and excludes the next Juz start',
      () async {
        expect(
          await keys(const QuranPlaybackRequest.currentJuz(AyahKey(1, 3))),
          const [AyahKey(1, 1), AyahKey(1, 2), AyahKey(1, 3), AyahKey(2, 1)],
        );
        expect(
          await keys(const QuranPlaybackRequest.currentJuz(AyahKey(2, 2))),
          const [AyahKey(2, 2), AyahKey(2, 3)],
        );
      },
    );

    test('resolves from the selected Ayah through Surah end only', () async {
      expect(
        await keys(
          const QuranPlaybackRequest.fromAyahToSurahEnd(AyahKey(1, 2)),
        ),
        const [AyahKey(1, 2), AyahKey(1, 3)],
      );
    });

    test('uses authoritative Rub al-Hizb boundaries', () async {
      expect(
        await keys(const QuranPlaybackRequest.currentRubElHizb(AyahKey(1, 3))),
        const [AyahKey(1, 2), AyahKey(1, 3), AyahKey(2, 1)],
      );
    });

    test('resolves a validated custom cross-Surah range', () async {
      expect(
        await keys(
          const QuranPlaybackRequest.customRange(AyahKey(1, 3), AyahKey(2, 2)),
        ),
        const [AyahKey(1, 3), AyahKey(2, 1), AyahKey(2, 2)],
      );
      expect(
        () => keys(
          const QuranPlaybackRequest.customRange(AyahKey(2, 2), AyahKey(1, 3)),
        ),
        throwsStateError,
      );
    });

    test(
      'Quran From Here terminates at the canonical 114:6 boundary',
      () async {
        const endRepository = _QuranEndRepository();
        final resolved = await resolver.resolve(
          endRepository,
          const QuranPlaybackRequest.quranFromHere(AyahKey(114, 4)),
        );
        expect(resolved.items.map((item) => item.ayahKey), const [
          AyahKey(114, 4),
          AyahKey(114, 5),
          AyahKey(114, 6),
        ]);
      },
    );

    test('resolves a five-Ayah cross-Surah range exactly once', () async {
      final resolved = await resolver.resolve(
        repository,
        const QuranPlaybackRequest.selectedRange(AyahKey(1, 2), AyahKey(2, 3)),
      );
      expect(resolved.items, hasLength(5));
      expect(resolved.items.map((item) => item.ayahKey).toSet(), hasLength(5));
    });

    test('resolves all seven canonical Al-Fatihah Ayahs', () async {
      const canonical = _CanonicalSizedRepository();
      final resolved = await resolver.resolve(
        canonical,
        const QuranPlaybackRequest.fullSurah(AyahKey(1, 4)),
      );
      expect(resolved.items, hasLength(7));
      expect(resolved.items.first.ayahKey, const AyahKey(1, 1));
      expect(resolved.items.last.ayahKey, const AyahKey(1, 7));
    });

    test('resolves Al-Baqarah 2:5 through canonical Ayah 286', () async {
      const canonical = _CanonicalSizedRepository();
      final resolved = await resolver.resolve(
        canonical,
        const QuranPlaybackRequest.fromAyahToSurahEnd(AyahKey(2, 5)),
      );
      expect(resolved.items, hasLength(282));
      expect(resolved.items.first.ayahKey, const AyahKey(2, 5));
      expect(resolved.items.last.ayahKey, const AyahKey(2, 286));
    });
  });

  group('QuranMediaController sequence state', () {
    late _SequencePlayer player;
    late QuranMediaController controller;
    late QuranPlaybackSequence sequence;
    late List<CachedQuranAudioRecording> cached;
    late List<_FakeResponseDelay> responseDelays;

    setUp(() {
      player = _SequencePlayer();
      responseDelays = [];
      controller = QuranMediaController(
        playback: player,
        responseDelayFactory: () {
          final delay = _FakeResponseDelay();
          responseDelays.add(delay);
          return delay;
        },
      );
      sequence = _sequence(const [
        QuranPlaybackItem(
          ayahKey: AyahKey(1, 1),
          globalAyahNumber: 1,
          surahName: 'الفاتحة',
        ),
        QuranPlaybackItem(
          ayahKey: AyahKey(1, 2),
          globalAyahNumber: 2,
          surahName: 'الفاتحة',
        ),
        QuranPlaybackItem(
          ayahKey: AyahKey(1, 3),
          globalAyahNumber: 3,
          surahName: 'الفاتحة',
        ),
      ]);
      cached = sequence.items.map(_cached).toList();
    });

    tearDown(() async {
      controller.dispose();
      await player.dispose();
    });

    Future<void> start({QuranAudioItemLoader? loader}) => controller.start(
      sequence,
      cached.first,
      loader: loader ?? (index) async => cached[index],
    );

    test('publishes the complete queue and exact current metadata', () async {
      await start();
      expect(controller.queue, hasLength(3));
      expect(controller.queueIndex, 0);
      expect(controller.metadata?.title, 'الآية 1');
      expect(controller.metadata?.album, 'الفاتحة');
      expect(controller.metadata?.artist, 'مشاري راشد العفاسي');
      expect(controller.metadata?.contextLabel, 'الآية المحددة');
      expect(controller.capabilities.canSkipToPrevious, isFalse);
      expect(controller.capabilities.canSkipToNext, isTrue);
    });

    test('natural completion advances exactly one Ayah', () async {
      await start();
      player.completeCurrent(const Duration(seconds: 2));
      await _flush();
      expect(controller.queueIndex, 1);
      expect(controller.metadata?.title, 'الآية 2');
      expect(player.playCalls, 2);
    });

    test('previous and next respect sequence boundaries', () async {
      await start();
      await controller.skipToPrevious();
      expect(controller.queueIndex, 0);
      await controller.skipToNext();
      expect(controller.queueIndex, 1);
      await controller.skipToPrevious();
      expect(controller.queueIndex, 0);
    });

    test('stop during an awaited transition cannot restart playback', () async {
      final gate = Completer<CachedQuranAudioRecording>();
      await start(
        loader: (index) =>
            index == 1 ? gate.future : Future.value(cached[index]),
      );
      final moving = controller.skipToNext();
      await _flush();
      expect(controller.isLoading, isTrue);
      await controller.stop();
      gate.complete(cached[1]);
      await moving;
      await _flush();
      expect(controller.isActive, isFalse);
      expect(player.playCalls, 1);
    });

    test('a failed next item stops instead of skipping it', () async {
      await start(
        loader: (index) => index == 1
            ? Future.error(StateError('unavailable'))
            : Future.value(cached[index]),
      );
      player.completeCurrent(const Duration(seconds: 2));
      await _flush();
      expect(controller.isActive, isFalse);
      expect(controller.playbackError, isA<StateError>());
      expect(player.playCalls, 1);
    });

    test('speed persists across Ayah transitions', () async {
      await start();
      await controller.setSpeed(1.5);
      player.completeCurrent(const Duration(seconds: 2));
      await _flush();
      expect(controller.speed, 1.5);
      expect(player.speedCalls.last, 1.5);
    });

    test('pause and resume retain the current queue item', () async {
      await start();
      await controller.pause();
      expect(controller.isPlaying, isFalse);
      expect(controller.queueIndex, 0);
      await controller.play();
      expect(controller.isPlaying, isTrue);
      expect(controller.queueIndex, 0);
      expect(player.pauseCalls, 1);
      expect(player.resumeCalls, 1);
    });

    test('a new request invalidates completion from the old request', () async {
      await start();
      final oldCompletion = player.currentCompletion;
      final replacement = _sequence(const [
        QuranPlaybackItem(
          ayahKey: AyahKey(2, 1),
          globalAyahNumber: 4,
          surahName: 'البقرة',
        ),
      ]);
      final replacementCached = _cached(replacement.items.single);
      await controller.start(
        replacement,
        replacementCached,
        loader: (_) async => replacementCached,
      );
      await _flush();
      expect(oldCompletion.isCompleted, isTrue);
      expect(controller.currentAyahKey, const AyahKey(2, 1));
      expect(controller.queue, hasLength(1));
    });

    for (final count in quranRepeatCounts) {
      test(
        'each Ayah mode applies count $count to the first transition',
        () async {
          await start();
          await controller.configureRepeat(QuranRepeatMode.eachAyah, count);
          for (var iteration = 0; iteration < count; iteration++) {
            player.completeCurrent(const Duration(seconds: 2));
            await _flush();
          }

          expect(
            player.sources
                .take(count)
                .map((source) => source.fileUri?.pathSegments.last),
            everyElement('1.mp3'),
          );
          expect(controller.queueIndex, 1);
          expect(player.playCalls, count + 1);
          expect(
            controller.repeatState.mode,
            count == 1 ? QuranRepeatMode.none : QuranRepeatMode.eachAyah,
          );
          expect(controller.repeatState.currentIteration, 1);
          expect(controller.repeatState.currentAyah, const AyahKey(1, 2));
        },
      );
    }

    test('each Ayah mode produces A,A,A,B,B,B,C,C,C', () async {
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
      for (var play = 0; play < 9; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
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
    });

    test('single-Ayah each mode repeats exactly three times', () async {
      sequence = _sequence([sequence.items.first]);
      cached = sequence.items.map(_cached).toList();
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
      for (var play = 0; play < 3; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(player.playCalls, 3);
    });

    test('cross-Surah each mode preserves order and endpoints', () async {
      sequence = _sequence(const [
        QuranPlaybackItem(
          ayahKey: AyahKey(1, 3),
          globalAyahNumber: 3,
          surahName: 'الفاتحة',
        ),
        QuranPlaybackItem(
          ayahKey: AyahKey(2, 1),
          globalAyahNumber: 4,
          surahName: 'البقرة',
        ),
      ]);
      cached = sequence.items.map(_cached).toList();
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
      for (var play = 0; play < 6; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        ['3.mp3', '3.mp3', '3.mp3', '4.mp3', '4.mp3', '4.mp3'],
      );
    });

    test('repeating the final Ayah stops after the exact count', () async {
      await start();
      await controller.skipToNext();
      await controller.skipToNext();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
      for (var iteration = 0; iteration < 3; iteration++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(
        player.sources
            .skip(2)
            .map((source) => source.fileUri?.pathSegments.last),
        ['3.mp3', '3.mp3', '3.mp3'],
      );
    });

    test('three-Ayah range repeats three complete ordered cycles', () async {
      await start();
      await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
      for (var play = 0; play < 9; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        [
          '1.mp3',
          '2.mp3',
          '3.mp3',
          '1.mp3',
          '2.mp3',
          '3.mp3',
          '1.mp3',
          '2.mp3',
          '3.mp3',
        ],
      );
    });

    test('single-Ayah active range repeats without double counting', () async {
      sequence = _sequence([sequence.items.first]);
      cached = sequence.items.map(_cached).toList();
      await start();
      await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
      for (var play = 0; play < 3; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(player.playCalls, 3);
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        everyElement('1.mp3'),
      );
    });

    test('seven-Ayah Fatihah repeats exact inclusive endpoints', () async {
      sequence = _sequence([
        for (var ayah = 1; ayah <= 7; ayah++)
          QuranPlaybackItem(
            ayahKey: AyahKey(1, ayah),
            globalAyahNumber: ayah,
            surahName: 'الفاتحة',
          ),
      ]);
      cached = sequence.items.map(_cached).toList();
      await start();
      await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
      for (var play = 0; play < 21; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(player.sources, hasLength(21));
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        [
          ...List.generate(7, (index) => '${index + 1}.mp3'),
          ...List.generate(7, (index) => '${index + 1}.mp3'),
          ...List.generate(7, (index) => '${index + 1}.mp3'),
        ],
      );
    });

    test('cross-Surah range repeats without omissions or duplicates', () async {
      sequence = _sequence(const [
        QuranPlaybackItem(
          ayahKey: AyahKey(1, 3),
          globalAyahNumber: 3,
          surahName: 'الفاتحة',
        ),
        QuranPlaybackItem(
          ayahKey: AyahKey(2, 1),
          globalAyahNumber: 4,
          surahName: 'البقرة',
        ),
        QuranPlaybackItem(
          ayahKey: AyahKey(2, 2),
          globalAyahNumber: 5,
          surahName: 'البقرة',
        ),
      ]);
      cached = sequence.items.map(_cached).toList();
      await start();
      await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
      for (var play = 0; play < 9; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        [
          '3.mp3',
          '4.mp3',
          '5.mp3',
          '3.mp3',
          '4.mp3',
          '5.mp3',
          '3.mp3',
          '4.mp3',
          '5.mp3',
        ],
      );
    });

    test('duplicate completion attempts advance only once', () async {
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
      final completion = player.currentCompletion;
      player.completeCurrent(const Duration(seconds: 2));
      if (!completion.isCompleted) {
        completion.complete(const Duration(seconds: 2));
      }
      await _flush();
      expect(controller.repeatState.currentIteration, 2);
      expect(player.playCalls, 2);
    });

    test(
      'manual next retains each-Ayah repetition and resets iteration',
      () async {
        await start();
        await controller.configureRepeat(QuranRepeatMode.eachAyah, 10);
        await controller.skipToNext();
        expect(controller.currentAyahKey, const AyahKey(1, 2));
        expect(controller.repeatState.mode, QuranRepeatMode.eachAyah);
        expect(controller.repeatState.currentIteration, 1);
        expect(controller.repeatState.currentAyah, const AyahKey(1, 2));
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
        expect(controller.currentAyahKey, const AyahKey(1, 2));
        expect(controller.repeatState.currentIteration, 2);
      },
    );

    test(
      'manual previous retains range and each-Ayah configurations',
      () async {
        await start();
        await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
        await controller.skipToPrevious();
        expect(controller.queueIndex, 0);
        expect(controller.repeatState.mode, QuranRepeatMode.activeRange);
        expect(controller.repeatState.currentIteration, 1);

        await controller.configureRepeat(QuranRepeatMode.eachAyah, 5);
        await controller.skipToNext();
        await controller.skipToPrevious();
        expect(controller.repeatState.mode, QuranRepeatMode.eachAyah);
        expect(controller.repeatState.currentIteration, 1);
        expect(controller.repeatState.currentAyah, const AyahKey(1, 1));
      },
    );

    test('pause resume seek and speed preserve repeat iteration', () async {
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 5);
      player.emitDuration(const Duration(seconds: 2));
      await _flush();
      await controller.pause();
      await controller.seek(const Duration(seconds: 1));
      await controller.setSpeed(1.5);
      await controller.play();
      expect(controller.repeatState.currentIteration, 1);
      expect(controller.repeatState.totalPlayCount, 5);
      expect(controller.speed, 1.5);
      expect(player.seekCalls, [Duration.zero, const Duration(seconds: 1)]);
    });

    test(
      'enabling or changing repeat restarts at zero and preserves intent',
      () async {
        await start();
        player.emitPosition(const Duration(seconds: 1));
        await _flush();
        await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
        expect(controller.position, Duration.zero);
        expect(controller.isPlaying, isTrue);
        expect(player.seekCalls.last, Duration.zero);

        await controller.pause();
        await controller.configureRepeat(QuranRepeatMode.activeRange, 5);
        expect(controller.position, Duration.zero);
        expect(controller.isPlaying, isFalse);
        expect(controller.repeatState.currentIteration, 1);
        expect(player.seekCalls.last, Duration.zero);
      },
    );

    test(
      'disable and mode changes apply at the next completion boundary',
      () async {
        await start();
        await controller.configureRepeat(QuranRepeatMode.eachAyah, 5);
        await controller.configureRepeat(QuranRepeatMode.activeRange, 3);
        expect(controller.repeatState.mode, QuranRepeatMode.activeRange);
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
        expect(controller.queueIndex, 1);
        await controller.configureRepeat(QuranRepeatMode.none, 1);
        expect(controller.repeatState.mode, QuranRepeatMode.none);
      },
    );

    test(
      'stop and a new request clear repeat state and stale completion',
      () async {
        await start();
        await controller.configureRepeat(QuranRepeatMode.activeRange, 10);
        final stale = player.currentCompletion;
        await controller.stop();
        expect(controller.repeatState.mode, QuranRepeatMode.none);
        expect(stale.isCompleted, isTrue);

        await start();
        expect(controller.repeatState.mode, QuranRepeatMode.none);
        expect(player.playCalls, 2);
      },
    );

    test(
      'changing count retargets current playback as iteration one',
      () async {
        await start();
        await controller.configureRepeat(QuranRepeatMode.eachAyah, 3);
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
        expect(controller.repeatState.currentIteration, 2);
        await controller.configureRepeat(QuranRepeatMode.eachAyah, 5);
        expect(controller.repeatState.currentIteration, 1);
        expect(controller.repeatState.totalPlayCount, 5);
        expect(controller.repeatState.currentAyah, const AyahKey(1, 1));
      },
    );
    test('each Ayah count one is normal sequential playback', () async {
      await start();
      await controller.configureRepeat(QuranRepeatMode.eachAyah, 1);
      for (var play = 0; play < 3; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
        ['1.mp3', '2.mp3', '3.mp3'],
      );
    });

    test('independent repeats combine within every range cycle', () async {
      await start();
      await controller.setAyahAdditionalRepeats(2);
      await controller.setRangeAdditionalRepeats(1);
      for (var play = 0; play < 18; play++) {
        player.completeCurrent(const Duration(seconds: 2));
        await _flush();
      }
      expect(controller.isActive, isFalse);
      expect(
        player.sources.map((source) => source.fileUri?.pathSegments.last),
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
    });

    for (final speed in [0.75, 1.0, 1.5, 2.0]) {
      test('response duration matches audible duration at ${speed}x', () async {
        await start();
        await controller.setSpeed(speed);
        await controller.setRepeatAfterMe(true);
        player.completeCurrent(const Duration(seconds: 12));
        await _flush();
        expect(
          controller.repeatState.phase,
          QuranMemorizationPhase.userResponse,
        );
        expect(
          controller.repeatState.responseDuration.inMilliseconds,
          (12000 / speed).round(),
        );
        expect(
          responseDelays.single.duration,
          controller.repeatState.responseDuration,
        );
      });
    }

    test(
      'response phase completes before repeated playback advances',
      () async {
        await start();
        await controller.setAyahAdditionalRepeats(1);
        await controller.setRepeatAfterMe(true);
        player.completeCurrent(const Duration(seconds: 8));
        await _flush();
        expect(player.playCalls, 1);
        expect(controller.repeatState.isResponding, isTrue);
        expect(controller.isPlaying, isTrue);
        expect(controller.isAudible, isFalse);
        responseDelays.single.complete();
        await _flush();
        expect(player.playCalls, 2);
        expect(controller.repeatState.currentAyahIteration, 2);
      },
    );

    test('pause resume and stop control the response delay', () async {
      await start();
      await controller.setRepeatAfterMe(true);
      player.completeCurrent(const Duration(seconds: 5));
      await _flush();
      final delay = responseDelays.single;
      await controller.pause();
      expect(delay.pauseCalls, 1);
      expect(controller.isPlaying, isFalse);
      await controller.play();
      expect(delay.resumeCalls, 1);
      await controller.stop();
      expect(delay.cancelled, isTrue);
      delay.complete();
      await _flush();
      expect(controller.isActive, isFalse);
    });

    test(
      'disabling response phase advances once without stale callbacks',
      () async {
        await start();
        await controller.setRepeatAfterMe(true);
        player.completeCurrent(const Duration(seconds: 5));
        await _flush();
        final delay = responseDelays.single;
        await controller.setRepeatAfterMe(false);
        await _flush();
        expect(delay.cancelled, isTrue);
        expect(controller.queueIndex, 1);
        expect(player.playCalls, 2);
        delay.complete();
        await _flush();
        expect(player.playCalls, 2);
      },
    );

    test('next and previous cancel silence and retain repeat values', () async {
      await start();
      await controller.setAyahAdditionalRepeats(1);
      await controller.setRangeAdditionalRepeats(2);
      await controller.setRepeatAfterMe(true);
      player.completeCurrent(const Duration(seconds: 4));
      await _flush();
      final firstDelay = responseDelays.single;
      await controller.skipToNext();
      expect(firstDelay.cancelled, isTrue);
      expect(controller.queueIndex, 1);
      expect(controller.repeatState.ayahAdditionalRepeats, 1);
      expect(controller.repeatState.rangeAdditionalRepeats, 2);
      expect(controller.repeatState.currentAyahIteration, 1);
      player.completeCurrent(const Duration(seconds: 4));
      await _flush();
      final secondDelay = responseDelays.last;
      await controller.skipToPrevious();
      expect(secondDelay.cancelled, isTrue);
      expect(controller.queueIndex, 0);
      expect(controller.repeatState.currentAyahIteration, 1);
    });

    test('new request cancels old silence and resets memorization', () async {
      await start();
      await controller.setAyahAdditionalRepeats(3);
      await controller.setRangeAdditionalRepeats(4);
      await controller.setRepeatAfterMe(true);
      player.completeCurrent(const Duration(seconds: 4));
      await _flush();
      final staleDelay = responseDelays.single;
      await start();
      expect(staleDelay.cancelled, isTrue);
      expect(controller.repeatState.ayahAdditionalRepeats, 0);
      expect(controller.repeatState.rangeAdditionalRepeats, 0);
      expect(controller.repeatState.repeatAfterMe, isFalse);
      staleDelay.complete();
      await _flush();
      expect(controller.queueIndex, 0);
    });

    test('range changes preserve audio and reset cycle schedule', () async {
      await start();
      await controller.setAyahAdditionalRepeats(2);
      final seeksBefore = player.seekCalls.length;
      await controller.setRangeAdditionalRepeats(7);
      expect(player.seekCalls, hasLength(seeksBefore));
      expect(controller.repeatState.ayahAdditionalRepeats, 2);
      expect(controller.repeatState.rangeAdditionalRepeats, 7);
      expect(controller.repeatState.currentRangeCycle, 1);
      await controller.setAyahAdditionalRepeats(0);
      expect(controller.repeatState.ayahAdditionalRepeats, 0);
      expect(controller.repeatState.rangeAdditionalRepeats, 7);
    });
  });
}

Future<void> _flush() async {
  await Future<void>.delayed(Duration.zero);
  await Future<void>.delayed(Duration.zero);
}

QuranPlaybackSequence _sequence(List<QuranPlaybackItem> items) =>
    QuranPlaybackSequence(
      request: QuranPlaybackRequest.singleAyah(items.first.ayahKey),
      items: items,
    );

CachedQuranAudioRecording _cached(QuranPlaybackItem item) =>
    CachedQuranAudioRecording(
      recording: QuranAudioRecording(
        ayahKey: item.ayahKey,
        globalAyahNumber: item.globalAyahNumber,
      ),
      fileUri: Uri.file('${item.globalAyahNumber}.mp3'),
      sha256: 'a' * 64,
      sizeBytes: 2048,
    );

final class _SequencePlayer implements ApplicationMediaPlayer {
  final _positions = StreamController<Duration>.broadcast(sync: true);
  final _durations = StreamController<Duration?>.broadcast(sync: true);
  final List<double> speedCalls = [];
  final List<Completer<Duration?>> completions = [];
  final List<ApplicationMediaSource> sources = [];
  final List<Duration> seekCalls = [];
  int playCalls = 0;
  int pauseCalls = 0;
  int resumeCalls = 0;

  Completer<Duration?> get currentCompletion => completions.last;

  void completeCurrent(Duration duration) {
    if (!currentCompletion.isCompleted) currentCompletion.complete(duration);
  }

  void emitDuration(Duration duration) => _durations.add(duration);
  void emitPosition(Duration position) => _positions.add(position);

  @override
  Stream<Duration?> get durationStream => _durations.stream;
  @override
  Stream<Duration> get positionStream => _positions.stream;
  @override
  Future<Duration?> play(ApplicationMediaSource source, {Duration initialPosition = Duration.zero}) {
    playCalls++;
    sources.add(source);
    final completion = Completer<Duration?>();
    completions.add(completion);
    return completion.future;
  }

  @override
  Future<void> pause() async => pauseCalls++;
  @override
  Future<void> resume() async => resumeCalls++;
  @override
  Future<void> seek(Duration position) async => seekCalls.add(position);
  @override
  Future<void> setSpeed(double speed) async => speedCalls.add(speed);
  @override
  Future<void> stop() async {
    if (completions.isNotEmpty && !currentCompletion.isCompleted) {
      currentCompletion.complete(null);
    }
  }

  @override
  Future<void> dispose() async {
    await stop();
    await _positions.close();
    await _durations.close();
  }
}

final class _FakeResponseDelay implements QuranResponseDelay {
  final Completer<bool> _completion = Completer<bool>();
  Duration? duration;
  void Function(Duration remaining)? onRemaining;
  int pauseCalls = 0;
  int resumeCalls = 0;
  bool cancelled = false;

  @override
  Future<bool> wait(
    Duration duration, {
    required void Function(Duration remaining) onRemaining,
  }) {
    this.duration = duration;
    this.onRemaining = onRemaining;
    onRemaining(duration);
    return _completion.future;
  }

  void complete() {
    if (_completion.isCompleted) return;
    onRemaining?.call(Duration.zero);
    _completion.complete(true);
  }

  @override
  void pause() => pauseCalls++;

  @override
  void resume() => resumeCalls++;

  @override
  void cancel() {
    cancelled = true;
    if (!_completion.isCompleted) _completion.complete(false);
  }
}

final class _SequenceRepository implements QuranRepository {
  const _SequenceRepository();

  static const surahs = [
    QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 3),
    QuranSurah(number: 2, nameArabic: 'البقرة', ayahCount: 3),
  ];
  static const ayahs = [
    QuranAyah(key: AyahKey(1, 1), globalIndex: 1, textUthmani: 'a'),
    QuranAyah(key: AyahKey(1, 2), globalIndex: 2, textUthmani: 'b'),
    QuranAyah(key: AyahKey(1, 3), globalIndex: 3, textUthmani: 'c'),
    QuranAyah(key: AyahKey(2, 1), globalIndex: 4, textUthmani: 'd'),
    QuranAyah(key: AyahKey(2, 2), globalIndex: 5, textUthmani: 'e'),
    QuranAyah(key: AyahKey(2, 3), globalIndex: 6, textUthmani: 'f'),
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
  Future<QuranSurah?> getSurah(int number) async =>
      surahs.where((surah) => surah.number == number).firstOrNull;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      ayahs.where((ayah) => ayah.key.surahNumber == surahNumber).toList();
  @override
  Future<List<QuranSurah>> getSurahs() async => surahs;
  @override
  Future<List<QuranJuz>> getJuzs() async => const [
    QuranJuz(1, AyahKey(1, 1)),
    QuranJuz(2, AyahKey(2, 2)),
  ];
  @override
  Future<int?> resolveGlobalAyahIndex(AyahKey key) async =>
      (await getAyah(key))?.globalIndex;
  @override
  Future<bool> containsAyah(AyahKey key) async => await getAyah(key) != null;
  @override
  Future<QuranJuz?> getJuz(int number) async =>
      (await getJuzs()).where((juz) => juz.number == number).firstOrNull;
  @override
  Future<QuranCoreMetadata> getMetadata() => throw UnimplementedError();
  @override
  Future<QuranHizb?> getHizb(int number) async => null;
  @override
  Future<List<QuranHizb>> getHizbs() async => const [];
  @override
  Future<QuranRubElHizb?> getRubElHizb(int number) async => null;
  @override
  Future<List<QuranRubElHizb>> getRubElHizbs() async => const [
    QuranRubElHizb(1, AyahKey(1, 1)),
    QuranRubElHizb(2, AyahKey(1, 2)),
    QuranRubElHizb(3, AyahKey(2, 2)),
  ];
  @override
  Future<List<QuranSajdah>> getSajdahMarkers() async => const [];
}

final class _QuranEndRepository implements QuranRepository {
  const _QuranEndRepository();

  static const surah = QuranSurah(
    number: 114,
    nameArabic: 'الناس',
    ayahCount: 6,
  );
  static const ayahs = [
    QuranAyah(key: AyahKey(114, 4), globalIndex: 6234, textUthmani: 'a'),
    QuranAyah(key: AyahKey(114, 5), globalIndex: 6235, textUthmani: 'b'),
    QuranAyah(key: AyahKey(114, 6), globalIndex: 6236, textUthmani: 'c'),
  ];

  @override
  Future<QuranSurah?> getSurah(int number) async =>
      number == 114 ? surah : null;
  @override
  Future<List<QuranSurah>> getSurahs() async => const [surah];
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
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async => ayahs;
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

final class _CanonicalSizedRepository implements QuranRepository {
  const _CanonicalSizedRepository();

  static const surahs = [
    QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7),
    QuranSurah(number: 2, nameArabic: 'البقرة', ayahCount: 286),
  ];

  List<QuranAyah> get ayahs {
    var global = 0;
    return [
      for (final surah in surahs)
        for (var ayah = 1; ayah <= surah.ayahCount; ayah++)
          QuranAyah(
            key: AyahKey(surah.number, ayah),
            globalIndex: ++global,
            textUthmani: 'fixture',
          ),
    ];
  }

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
  Future<QuranSurah?> getSurah(int number) async =>
      surahs.where((surah) => surah.number == number).firstOrNull;
  @override
  Future<List<QuranAyah>> getSurahAyahs(int surahNumber) async =>
      ayahs.where((ayah) => ayah.key.surahNumber == surahNumber).toList();
  @override
  Future<List<QuranSurah>> getSurahs() async => surahs;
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
