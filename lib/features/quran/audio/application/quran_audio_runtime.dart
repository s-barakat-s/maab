import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/quran/audio/application/maryam_alafasy.dart';
import 'package:tasbeh/features/quran/audio/application/quran_audio_preflight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_live_highlight.dart';
import 'package:tasbeh/features/quran/audio/application/quran_media_controller.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/data/quran_audio_repository.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_download_authorization.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';

abstract interface class QuranAyahAudioAction implements Listenable {
  AyahKey? get loadingAyah;
  AyahKey? get errorAyah;
  String? get errorMessage;
  int get preparationTotalCount;
  int get preparationReadyCount;
  int get preparationReceivedBytes;
  void cancelDownload();

  Future<bool> playAyah(QuranRepository repository, AyahKey ayahKey);
  Future<bool> playRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  );
  Future<QuranAudioPreflight> prepareRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  );
  Future<bool> playPrepared(
    QuranAudioPreflight preflight, {
    QuranDownloadAuthorization? authorization,
  });
}

final class QuranAudioRuntime extends ChangeNotifier
    implements QuranAyahAudioAction, QuranLiveHighlightSource {
  static const _exactMetadataProbeLimit = 12;
  static const _metadataProbeConcurrency = 3;
  static const _representativeMetadataProbeCount = 3;
  static const _reciterPreferenceKey = 'quran.audio.reciter.v1';

  QuranAudioRuntime._({
    required QuranAudioRepository recordings,
    required ApplicationMediaRuntime mediaRuntime,
    QuranMediaController? controller,
    QuranPlaybackRequestResolver resolver =
        const QuranPlaybackRequestResolver(),
    MaryamAlafasyStore? maryamStore,
  }) : _recordings = recordings,
       maryamStore = maryamStore ?? MaryamAlafasyStore(),
       _mediaRuntime = mediaRuntime,
       _resolver = resolver,
       controller =
           controller ?? QuranMediaController(playback: mediaRuntime.playback) {
    this.controller.addListener(_relayControllerState);
  }

  static final instance = QuranAudioRuntime._(
    recordings: QuranAudioRepository(),
    mediaRuntime: ApplicationMediaRuntime.instance,
  );

  @visibleForTesting
  factory QuranAudioRuntime.test({
    required QuranAudioRepository recordings,
    required ApplicationMediaRuntime mediaRuntime,
    QuranMediaController? controller,
    QuranPlaybackRequestResolver resolver =
        const QuranPlaybackRequestResolver(),
  }) => QuranAudioRuntime._(
    recordings: recordings,
    mediaRuntime: mediaRuntime,
    controller: controller,
    resolver: resolver,
  );

  final QuranAudioRepository _recordings;
  final ApplicationMediaRuntime _mediaRuntime;
  final QuranPlaybackRequestResolver _resolver;
  final QuranMediaController controller;

  /// Task 14 prototype download store (Maryam, Alafasy, MP3Quran file).
  final MaryamAlafasyStore maryamStore;
  final ValueNotifier<QuranLiveHighlight?> _liveHighlight = ValueNotifier(null);
  int _generation = 0;
  int _preflightSerial = 0;
  AyahKey? _requestedAyah;
  AyahKey? _lastCurrentAyah;
  QuranPlaybackSequence? _activeSequence;
  QuranDownloadAuthorization? _authorization;
  int _preparationTotalCount = 0;
  int _preparationReadyCount = 0;
  int _preparationReceivedBytes = 0;
  int _offlineDownloadGeneration = 0;
  QuranDownloadAuthorization? _offlineAuthorization;
  int _offlineDownloadTotalCount = 0;
  int _offlineDownloadReadyCount = 0;
  int _offlineDownloadReceivedBytes = 0;
  String? _offlineDownloadError;
  QuranAudioReciter _selectedReciter = QuranAudioReciter.alafasy;
  bool _reciterPreferenceLoaded = false;

  QuranAudioReciter get selectedReciter => _selectedReciter;
  List<QuranAudioReciter> get availableReciters => QuranAudioReciter.available;
  ApplicationMediaController get sharedMediaController =>
      _mediaRuntime.controller;
  bool get ownsSharedMediaSession =>
      _mediaRuntime.isActiveController(controller);
  bool get hasActiveSharedMediaSession =>
      ownsSharedMediaSession && controller.isActive;

  Future<void> stopPlayback() async {
    _generation++;
    _authorization?.cancel();
    _authorization = null;
    _activeSequence = null;
    _preparationTotalCount = 0;
    _preparationReadyCount = 0;
    _preparationReceivedBytes = 0;
    loadingAyah = null;
    errorAyah = null;
    errorMessage = null;
    if (ownsSharedMediaSession) {
      await controller.stop();
    } else {
      controller.abandonStaleSession();
    }
    _liveHighlight.value = null;
    notifyListeners();
  }

  Future<void> selectReciter(QuranAudioReciter reciter) async {
    if (_selectedReciter.editionId == reciter.editionId) return;
    await stopPlayback();
    _selectedReciter = reciter;
    _reciterPreferenceLoaded = true;
    final preferences = await SharedPreferences.getInstance();
    await preferences.setString(_reciterPreferenceKey, reciter.editionId);
    notifyListeners();
  }

  Future<void> ensureReciterPreferenceLoaded() => _loadReciterPreference();

  /// Whether [request] is served by the Maryam surah-file prototype
  /// (Alafasy selected and the whole range inside Surah Maryam).
  bool isMaryamPrototypeRequest(QuranPlaybackRequest request) =>
      MaryamAlafasyPrototype.supportsReciter(_selectedReciter) &&
      MaryamAlafasyPrototype.supportsRequest(request);

  /// Plays the Maryam prototype: the verified downloaded file when
  /// present (fully offline), otherwise the MP3Quran file streamed.
  /// Download/stream consent is collected by the listening UI before
  /// calling this; programmatic callers get the same behaviour.
  Future<bool> playMaryamPrototype(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    await _loadReciterPreference();
    if (!isMaryamPrototypeRequest(request)) return false;
    final token = ++_generation;
    final activation = _mediaRuntime.reserveActivation();
    _authorization?.cancel();
    _authorization = null;
    errorAyah = null;
    errorMessage = null;
    try {
      final sequence = await _resolver.resolve(repository, request);
      if (sequence.items.any(
        (item) =>
            item.ayahKey.surahNumber != MaryamAlafasyPrototype.surahNumber,
      )) {
        return false;
      }
      _requestedAyah = sequence.items.first.ayahKey;
      _lastCurrentAyah = _requestedAyah;
      loadingAyah = _requestedAyah;
      notifyListeners();
      final localUri = await maryamStore.verifiedLocalFileUri();
      if (token != _generation) return false;
      final activated = await _mediaRuntime.activateIfCurrent(
        controller,
        activation,
      );
      if (!activated || token != _generation) {
        if (token == _generation) {
          loadingAyah = null;
          notifyListeners();
        }
        return false;
      }
      _activeSequence = sequence;
      final firstAyah = sequence.items.first.ayahKey.ayahNumber;
      final lastAyah = sequence.items.last.ayahKey.ayahNumber;
      await controller.startSurahFile(
        sequence: sequence,
        source: localUri != null
            ? ApplicationMediaSource.file(localUri)
            : ApplicationMediaSource.uri(MaryamAlafasyPrototype.fileUri),
        startPosition: request.type == QuranPlaybackRequestType.fullSurah
            ? Duration.zero
            : MaryamAlafasyPrototype.timingForAyah(firstAyah).start,
        scopeEnd: MaryamAlafasyPrototype.timingForAyah(lastAyah).end,
      );
      if (token != _generation) return false;
      notifyListeners();
      return true;
    } on Object {
      if (token != _generation) return false;
      loadingAyah = null;
      errorAyah = request.start;
      errorMessage = 'تعذر تشغيل تلاوة سورة مريم. حاول مرة أخرى.';
      notifyListeners();
      return false;
    }
  }

  /// Deletes the Maryam prototype download, stopping its playback first.
  Future<void> deleteMaryamDownload() async {
    if (controller.isSurahFileMode && controller.isActive) {
      await stopPlayback();
    }
    await maryamStore.delete();
    notifyListeners();
  }

  Future<void> _loadReciterPreference() async {
    if (_reciterPreferenceLoaded) return;
    try {
      final preferences = await SharedPreferences.getInstance();
      _selectedReciter = QuranAudioReciter.fromEditionId(
        preferences.getString(_reciterPreferenceKey),
      );
    } on Object {
      // Pure unit tests and background isolates may not have a platform
      // preferences binding. The verified default remains deterministic.
      _selectedReciter = QuranAudioReciter.alafasy;
    }
    _reciterPreferenceLoaded = true;
  }

  @override
  ValueListenable<QuranLiveHighlight?> get liveHighlightListenable =>
      _liveHighlight;

  QuranDownloadAuthorizationSnapshot? get authorizationSnapshot =>
      _authorization?.snapshot;

  @override
  AyahKey? loadingAyah;

  @override
  AyahKey? errorAyah;

  @override
  String? errorMessage;

  @override
  int get preparationTotalCount => _preparationTotalCount;

  @override
  int get preparationReadyCount => _preparationReadyCount;

  @override
  int get preparationReceivedBytes => _preparationReceivedBytes;

  int get offlineDownloadTotalCount => _offlineDownloadTotalCount;
  int get offlineDownloadReadyCount => _offlineDownloadReadyCount;
  int get offlineDownloadReceivedBytes => _offlineDownloadReceivedBytes;
  bool get isOfflineDownloadActive => _offlineAuthorization != null;
  String? get offlineDownloadError => _offlineDownloadError;

  Future<List<CachedQuranAudioRecording>> listVerifiedCached() =>
      _recordings.listVerifiedCached(reciter: _selectedReciter);

  Set<AyahKey> get protectedCacheAyahs => {
    if (controller.isActive)
      for (final item in _activeSequence?.items ?? const <QuranPlaybackItem>[])
        item.ayahKey,
  };

  Future<void> removeSurahCache(int surahNumber) =>
      _recordings.removeSurahCache(
        surahNumber,
        protectedAyahs: protectedCacheAyahs,
        reciter: _selectedReciter,
      );

  Future<void> clearOfflineCache() => _recordings.clearCache(
    protectedAyahs: protectedCacheAyahs,
    reciter: _selectedReciter,
  );

  void cancelOfflineDownload() {
    _offlineDownloadGeneration++;
    _offlineAuthorization?.cancel();
    _offlineAuthorization = null;
    _offlineDownloadError = null;
    notifyListeners();
  }

  Future<bool> downloadPreparedForOffline(
    QuranAudioPreflight preflight, {
    required QuranDownloadAuthorization authorization,
  }) async {
    if (_offlineAuthorization != null) return false;
    final generation = ++_offlineDownloadGeneration;
    _offlineAuthorization = authorization;
    _offlineDownloadTotalCount = preflight.ayahCount;
    _offlineDownloadReadyCount = preflight.cachedCount;
    _offlineDownloadReceivedBytes = 0;
    _offlineDownloadError = null;
    notifyListeners();
    final ready = Map<int, CachedQuranAudioRecording>.of(
      preflight.cachedRecordings,
    );
    final missing = <int>[
      for (var index = 0; index < preflight.ayahCount; index++)
        if (!ready.containsKey(index)) index,
    ];
    var cursor = 0;
    Future<void> worker() async {
      while (true) {
        if (generation != _offlineDownloadGeneration ||
            authorization.snapshot.cancelled) {
          throw const QuranDownloadAuthorizationException.cancelled();
        }
        if (cursor >= missing.length) return;
        final index = missing[cursor++];
        ready[index] = await _recordings.resolve(
          preflight.recordingAt(index),
          authorization: authorization,
        );
        _offlineDownloadReadyCount = ready.length;
        _offlineDownloadReceivedBytes = authorization.snapshot.transferredBytes;
        notifyListeners();
      }
    }

    try {
      await Future.wait([
        for (
          var workerIndex = 0;
          workerIndex < 3 && workerIndex < missing.length;
          workerIndex++
        )
          worker(),
      ]);
      for (var index = 0; index < preflight.ayahCount; index++) {
        if (await _recordings.openCached(preflight.recordingAt(index)) ==
            null) {
          throw StateError('Offline Quran audio verification failed');
        }
      }
      return true;
    } on Object catch (error) {
      if (generation == _offlineDownloadGeneration &&
          error is! QuranDownloadAuthorizationException) {
        _offlineDownloadError = error is QuranAudioException
            ? error.userMessage
            : 'تعذر إكمال تنزيل التلاوة. أعد المحاولة.';
      }
      return false;
    } finally {
      if (generation == _offlineDownloadGeneration) {
        _offlineAuthorization = null;
        notifyListeners();
      }
    }
  }

  @override
  void cancelDownload() {
    _generation++;
    _authorization?.cancel();
    _activeSequence = null;
    _preparationTotalCount = 0;
    _preparationReadyCount = 0;
    _preparationReceivedBytes = 0;
    loadingAyah = null;
    errorAyah = null;
    errorMessage = null;
    notifyListeners();
  }

  @override
  Future<bool> playAyah(QuranRepository repository, AyahKey ayahKey) =>
      playRequest(repository, QuranPlaybackRequest.singleAyah(ayahKey));

  @override
  Future<bool> playRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    await _loadReciterPreference();
    if (isMaryamPrototypeRequest(request)) {
      return playMaryamPrototype(repository, request);
    }
    final preflight = await prepareRequest(repository, request);
    if (!preflight.isFullyCached) {
      errorAyah = request.start;
      errorMessage = 'يلزم تأكيد تنزيل التلاوة قبل بدء الاستماع.';
      notifyListeners();
      return false;
    }
    return playPrepared(preflight);
  }

  @override
  Future<QuranAudioPreflight> prepareRequest(
    QuranRepository repository,
    QuranPlaybackRequest request,
  ) async {
    await _loadReciterPreference();
    final sequence = await _resolver.resolve(repository, request);
    return _inspectSequence(sequence);
  }

  Future<QuranAudioPreflight> _inspectSequence(
    QuranPlaybackSequence sequence,
  ) async {
    final requestId = 'quran-${++_preflightSerial}';
    final cached = <int, CachedQuranAudioRecording>{};
    final missing = <QuranAudioRecording>[];
    for (var index = 0; index < sequence.items.length; index++) {
      final item = sequence.items[index];
      final recording = QuranAudioRecording(
        ayahKey: item.ayahKey,
        globalAyahNumber: item.globalAyahNumber,
        reciter: _selectedReciter,
      );
      final local = await _recordings.openCached(recording);
      if (local == null) {
        missing.add(recording);
      } else {
        cached[index] = local;
      }
    }
    final probed = missing.length <= _exactMetadataProbeLimit
        ? missing
        : _representativeRecordings(missing);
    _debugMetadataPreflight({
      'event': 'quran_audio_metadata_preflight_start',
      'request_id': requestId,
      'missing_ayahs': missing.length,
      'head_attempts': probed.length,
    });
    final sizes = <String, int>{};
    for (
      var offset = 0;
      offset < probed.length;
      offset += _metadataProbeConcurrency
    ) {
      final candidateEnd = offset + _metadataProbeConcurrency;
      final end = candidateEnd < probed.length ? candidateEnd : probed.length;
      await Future.wait([
        for (final recording in probed.sublist(offset, end))
          _recordings.probeSize(recording, diagnosticRequestId: requestId).then(
            (bytes) {
              if (bytes != null && bytes > 0) sizes[recording.identity] = bytes;
            },
          ),
      ]);
    }
    final preflight = QuranAudioPreflight(
      requestId: requestId,
      sequence: sequence,
      cachedRecordings: cached,
      knownMissingBytes: sizes,
      reciter: _selectedReciter,
    );
    _debugMetadataPreflight({
      'event': 'quran_audio_metadata_preflight_result',
      'request_id': requestId,
      'missing_ayahs': missing.length,
      'head_attempts': probed.length,
      'sized_recordings': sizes.length,
      if (preflight.hasExactMissingSize)
        'exact_missing_bytes': preflight.knownNewDownloadBytes,
      'size_state': preflight.isFullyCached
          ? 'fully_cached'
          : preflight.hasExactMissingSize
          ? 'exact'
          : 'unknown',
    });
    return preflight;
  }

  void _debugMetadataPreflight(Map<String, Object?> fields) {
    if (kDebugMode) debugPrint(jsonEncode(fields));
  }

  List<QuranAudioRecording> _representativeRecordings(
    List<QuranAudioRecording> recordings,
  ) {
    if (recordings.length <= _representativeMetadataProbeCount) {
      return recordings;
    }
    return [
      recordings.first,
      recordings[recordings.length ~/ 2],
      recordings.last,
    ];
  }

  @override
  Future<bool> playPrepared(
    QuranAudioPreflight preflight, {
    QuranDownloadAuthorization? authorization,
  }) async {
    if (!preflight.isFullyCached) {
      final snapshot = authorization?.snapshot;
      if (snapshot == null ||
          snapshot.cancelled ||
          snapshot.requestId != preflight.requestId ||
          snapshot.start != preflight.sequence.items.first.ayahKey ||
          snapshot.end != preflight.sequence.items.last.ayahKey) {
        errorAyah = preflight.sequence.items.first.ayahKey;
        errorMessage = 'يلزم تأكيد تنزيل هذا النطاق قبل بدء الاستماع.';
        notifyListeners();
        return false;
      }
    }
    final token = ++_generation;
    final snapshot = authorization?.snapshot;
    _debugPlayback(
      preflight,
      'prepared',
      fields: {
        'authorization': snapshot == null ? 'cache_only' : 'approved',
        if (snapshot != null) 'range_start': snapshot.start.serialize(),
        if (snapshot != null) 'range_end': snapshot.end.serialize(),
      },
    );
    // Establish ownership ordering now, without interrupting current playback.
    // A newer Adhkar request can still supersede this preparation operation.
    final activation = _mediaRuntime.reserveActivation();
    _authorization?.cancel();
    _authorization = authorization;
    _requestedAyah = preflight.sequence.items.first.ayahKey;
    _lastCurrentAyah = _requestedAyah;
    loadingAyah = _requestedAyah;
    _preparationTotalCount = preflight.ayahCount;
    _preparationReadyCount = preflight.cachedCount;
    _preparationReceivedBytes = 0;
    errorAyah = null;
    errorMessage = null;
    notifyListeners();
    try {
      final sequence = preflight.sequence;
      final ready = Map<int, CachedQuranAudioRecording>.of(
        preflight.cachedRecordings,
      );
      await _downloadMissingRange(preflight, ready, token);
      if (token != _generation) return false;
      final verified = await _verifyCompleteRange(preflight, token);
      if (verified.length != sequence.items.length) {
        throw StateError('Quran audio range is not completely prepared');
      }
      _debugPlayback(
        preflight,
        'range_ready',
        fields: {
          'recordings': verified.length,
          'received_bytes': _preparationReceivedBytes,
        },
      );
      if (token != _generation) return false;
      final activated = await _mediaRuntime.activateIfCurrent(
        controller,
        activation,
      );
      if (!activated || token != _generation) {
        _debugPlayback(preflight, 'activation_rejected');
        if (token == _generation) {
          _authorization?.cancel();
          loadingAyah = null;
          notifyListeners();
        }
        return false;
      }
      _activeSequence = sequence;
      final first = verified[0]!;
      await controller.start(
        sequence,
        first,
        loader: (index) async {
          final local = verified[index];
          if (local == null) {
            throw StateError('Prepared Quran recording is unavailable');
          }
          return local;
        },
      );
      _debugPlayback(preflight, 'controller_started');
      if (token != _generation) return false;
      loadingAyah = null;
      notifyListeners();
      return true;
    } on Object catch (error, stackTrace) {
      if (token != _generation) return false;
      _authorization?.cancel();
      loadingAyah = null;
      errorAyah = preflight.sequence.items.first.ayahKey;
      errorMessage = switch (error) {
        QuranAudioException() => error.userMessage,
        QuranDownloadAuthorizationException() => error.userMessage,
        _ => 'تعذر تشغيل تلاوة هذه الآية. حاول مرة أخرى.',
      };
      notifyListeners();
      _debugPlayback(
        preflight,
        'failed',
        fields: {'category': error.runtimeType.toString()},
        stackTrace: stackTrace,
      );
      return false;
    }
  }

  Future<void> _downloadMissingRange(
    QuranAudioPreflight preflight,
    Map<int, CachedQuranAudioRecording> ready,
    int token,
  ) async {
    final missing = <int>[
      for (var index = 0; index < preflight.ayahCount; index++)
        if (!ready.containsKey(index)) index,
    ];
    if (missing.isEmpty) return;
    final authorization = _authorization;
    if (authorization == null) {
      throw const QuranDownloadAuthorizationException.cancelled();
    }
    var cursor = 0;
    Future<void> worker() async {
      while (true) {
        if (token != _generation || authorization.snapshot.cancelled) {
          throw const QuranDownloadAuthorizationException.cancelled();
        }
        if (cursor >= missing.length) return;
        final index = missing[cursor++];
        final recording = preflight.recordingAt(index);
        final cached = await _recordings.resolve(
          recording,
          authorization: authorization,
        );
        if (token != _generation) {
          throw const QuranDownloadAuthorizationException.cancelled();
        }
        ready[index] = cached;
        _preparationReadyCount = ready.length;
        _preparationReceivedBytes = authorization.snapshot.transferredBytes;
        notifyListeners();
      }
    }

    await Future.wait([
      for (
        var workerIndex = 0;
        workerIndex < 3 && workerIndex < missing.length;
        workerIndex++
      )
        worker(),
    ]);
  }

  Future<Map<int, CachedQuranAudioRecording>> _verifyCompleteRange(
    QuranAudioPreflight preflight,
    int token,
  ) async {
    final verified = <int, CachedQuranAudioRecording>{};
    var cursor = 0;
    Future<void> worker() async {
      while (true) {
        if (token != _generation) {
          throw const QuranDownloadAuthorizationException.cancelled();
        }
        if (cursor >= preflight.ayahCount) return;
        final index = cursor++;
        final cached = await _recordings.openCached(
          preflight.recordingAt(index),
        );
        if (cached == null) {
          throw StateError('Quran audio readiness verification failed');
        }
        verified[index] = cached;
      }
    }

    await Future.wait([
      for (
        var workerIndex = 0;
        workerIndex < 3 && workerIndex < preflight.ayahCount;
        workerIndex++
      )
        worker(),
    ]);
    return verified;
  }

  void _debugPlayback(
    QuranAudioPreflight preflight,
    String stage, {
    Map<String, Object?> fields = const {},
    StackTrace? stackTrace,
  }) {
    if (!kDebugMode) return;
    debugPrint(
      jsonEncode({
        'event': 'quran_audio_playback',
        'request_id': preflight.requestId,
        'ayah': preflight.sequence.items.first.ayahKey.serialize(),
        'stage': stage,
        ...fields,
      }),
    );
    if (stackTrace != null) debugPrintStack(stackTrace: stackTrace);
  }

  void _relayControllerState() {
    final current = controller.currentAyahKey;
    if (current != null) {
      _lastCurrentAyah = current;
      loadingAyah = controller.isLoading ? current : null;
    }
    final error = controller.playbackError;
    if (error != null) {
      loadingAyah = null;
      errorAyah ??= _lastCurrentAyah ?? _requestedAyah;
      errorMessage = switch (error) {
        QuranAudioException() => error.userMessage,
        QuranDownloadAuthorizationException() => error.userMessage,
        _ => 'تعذر تشغيل ملف التلاوة المحلي. حاول مرة أخرى.',
      };
    }
    if (!controller.isActive && _activeSequence != null) {
      _authorization?.cancel();
      _activeSequence = null;
    }
    _liveHighlight.value = _highlightFromController();
    notifyListeners();
  }

  QuranLiveHighlight? _highlightFromController() {
    final ayah = controller.liveHighlightAyahKey;
    if (!controller.isActive || ayah == null) return null;
    return QuranLiveHighlight(
      ayahKey: ayah,
      memorizationPhase: controller.repeatState.phase,
      paused: !controller.isPlaying,
    );
  }

  @visibleForTesting
  Future<void> disposeForTesting() async {
    _generation++;
    _authorization?.cancel();
    controller.removeListener(_relayControllerState);
    await controller.stop();
    controller.dispose();
    _liveHighlight.dispose();
    super.dispose();
  }
}
