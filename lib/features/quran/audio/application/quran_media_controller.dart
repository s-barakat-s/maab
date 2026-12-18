import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_player.dart';
import 'package:tasbeh/features/quran/audio/application/maryam_alafasy.dart';
import 'package:tasbeh/features/quran/audio/application/quran_playback_request.dart';
import 'package:tasbeh/features/quran/audio/application/quran_repeat_state.dart';
import 'package:tasbeh/features/quran/audio/application/quran_response_delay.dart';
import 'package:tasbeh/features/quran/audio/domain/quran_audio_recording.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

typedef QuranAudioItemLoader =
    Future<CachedQuranAudioRecording> Function(int index);

final class QuranMediaController extends ChangeNotifier
    implements
        ApplicationMediaController,
        ApplicationMediaSupplementProvider,
        ApplicationMediaAudibilityProvider,
        QuranMemorizationControls {
  QuranMediaController({
    required ApplicationMediaPlayback playback,
    QuranResponseDelayFactory? responseDelayFactory,
  }) : _playback = playback,
       _responseDelayFactory =
           responseDelayFactory ?? TimerQuranResponseDelay.new {
    _positionSubscription = playback.positionStream.listen((value) {
      if (!_isActive) return;
      _position.value = value;
      if (_surahFileMode) _handleSurahFilePosition(value);
    });
    _durationSubscription = playback.durationStream.listen((value) {
      if (!_isActive || value == null || value <= Duration.zero) return;
      if (_duration != value) {
        _duration = value;
        if (_surahFileMode) _isLoading = false;
        notifyListeners();
      } else if (_surahFileMode && _isLoading) {
        _isLoading = false;
        notifyListeners();
      }
    });
    if (playback is ApplicationMediaSequencePlayback) {
      final sequencePlayback = playback as ApplicationMediaSequencePlayback;
      _sequenceIndexSubscription = sequencePlayback.currentSequenceIndexStream
          .listen(_handleNativeSequenceIndex);
    }
  }

  final ApplicationMediaPlayback _playback;
  final QuranResponseDelayFactory _responseDelayFactory;
  final ValueNotifier<Duration> _position = ValueNotifier(Duration.zero);
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;
  StreamSubscription<int?>? _sequenceIndexSubscription;
  QuranPlaybackSequence? _sequence;
  QuranAudioItemLoader? _loader;
  CachedQuranAudioRecording? _resource;
  List<CachedQuranAudioRecording> _preparedResources = const [];
  bool _usingNativeSequence = false;

  /// Logical item index for every native playlist position. Ayah and range
  /// repeats are expanded up front so the shared player transitions
  /// gaplessly between all scheduled plays instead of reloading each file.
  List<int> _nativePlaylist = const [];
  int _nativePosition = 0;
  int _nativePlaysPerCycle = 0;
  Duration _duration = Duration.zero;
  double _speed = 1.0;
  bool _isActive = false;
  bool _isPlaying = false;
  bool _isLoading = false;
  int _currentIndex = 0;
  int _generation = 0;
  Object? _playbackError;
  QuranRepeatState _repeatState = const QuranRepeatState();

  /// Task 14 prototype: one surah file (Maryam, Alafasy) whose ayah
  /// timings drive the current ayah instead of per-ayah files.
  bool _surahFileMode = false;
  Duration _surahScopeEnd = Duration.zero;
  AyahKey? _surahHighlightAyah;
  bool _surahEnding = false;
  QuranResponseDelay? _responseDelay;
  int _responseGeneration = 0;

  Object? get playbackError => _playbackError;
  bool get isLoading => _isLoading;
  AyahKey? get currentAyahKey => _currentItem?.ayahKey;
  bool get isSurahFileMode => _surahFileMode;

  /// Ayah to highlight in the mushaf. In surah-file mode this is null
  /// during the untimed introduction and the basmala (ayah 0 has no
  /// canonical AyahKey); otherwise it is the current ayah.
  AyahKey? get liveHighlightAyahKey =>
      _surahFileMode ? _surahHighlightAyah : currentAyahKey;

  @override
  Object get mediaSupplement => this;

  @override
  QuranRepeatState get repeatState => _repeatState;

  @override
  Future<void> configureRepeat(QuranRepeatMode mode, int totalPlayCount) async {
    if (totalPlayCount < 1 || totalPlayCount > 100) {
      throw ArgumentError.value(totalPlayCount, 'totalPlayCount');
    }
    // Repeat scheduling is not implemented for the surah-file prototype.
    if (_surahFileMode) return;
    switch (mode) {
      case QuranRepeatMode.none:
        await setAyahAdditionalRepeats(0);
        await setRangeAdditionalRepeats(0);
      case QuranRepeatMode.eachAyah:
        await setRangeAdditionalRepeats(0);
        await setAyahAdditionalRepeats(totalPlayCount - 1);
      case QuranRepeatMode.activeRange:
        await setAyahAdditionalRepeats(0);
        await setRangeAdditionalRepeats(totalPlayCount - 1);
    }
  }

  @override
  Future<void> setAyahAdditionalRepeats(int value) async {
    if (_surahFileMode) return;
    _validateAdditionalRepeats(value);
    if (!_isActive || value == _repeatState.ayahAdditionalRepeats) return;
    final wasResponding = _repeatState.isResponding;
    _cancelResponseDelay();
    _repeatState = _repeatState.copyWith(
      ayahAdditionalRepeats: value,
      customAyahAdditionalRepeats: value > 3 ? value : null,
      currentAyahIteration: 1,
      phase: QuranMemorizationPhase.listening,
      responseDuration: Duration.zero,
      remainingResponseTime: Duration.zero,
    );
    _position.value = Duration.zero;
    if (_usingNativeSequence) {
      await _rebuildNativeSequence(resetRangeCycle: false);
      return;
    }
    if (wasResponding) {
      await _playCurrent();
    } else {
      await _playback.seek(Duration.zero);
      notifyListeners();
    }
  }

  @override
  Future<void> setRangeAdditionalRepeats(int value) async {
    if (_surahFileMode) return;
    _validateAdditionalRepeats(value);
    if (!_isActive || value == _repeatState.rangeAdditionalRepeats) return;
    _repeatState = _repeatState.copyWith(
      rangeAdditionalRepeats: value,
      customRangeAdditionalRepeats: value > 3 ? value : null,
      currentRangeCycle: 1,
    );
    if (_usingNativeSequence) {
      await _rebuildNativeSequence(resetRangeCycle: true);
      return;
    }
    notifyListeners();
  }

  @override
  Future<void> setRepeatAfterMe(bool enabled) async {
    if (_surahFileMode) return;
    if (!_isActive || enabled == _repeatState.repeatAfterMe) return;
    final wasResponding = _repeatState.isResponding;
    _repeatState = _repeatState.copyWith(repeatAfterMe: enabled);
    if (enabled && _usingNativeSequence) {
      await _switchToSingleSourcePlayback();
      return;
    }
    if (!enabled && wasResponding) {
      final token = _generation;
      _cancelResponseDelay();
      _repeatState = _repeatState.copyWith(
        phase: QuranMemorizationPhase.listening,
        responseDuration: Duration.zero,
        remainingResponseTime: Duration.zero,
      );
      notifyListeners();
      await _advanceAfterCompletedRecording(token);
      return;
    }
    notifyListeners();
  }

  void _validateAdditionalRepeats(int value) {
    if (value < 0 || value > quranMaximumAdditionalRepeats) {
      throw ArgumentError.value(value, 'additionalRepeats');
    }
  }

  Future<void> start(
    QuranPlaybackSequence sequence,
    CachedQuranAudioRecording firstResource, {
    required QuranAudioItemLoader loader,
  }) async {
    final startGeneration = ++_generation;
    _cancelResponseDelay();
    await _playback.stop();
    if (startGeneration != _generation) return;
    _sequence = sequence;
    _loader = loader;
    _resource = firstResource;
    _preparedResources = const [];
    _usingNativeSequence = false;
    _nativePlaylist = const [];
    _nativePosition = 0;
    _nativePlaysPerCycle = 0;
    _duration = Duration.zero;
    _position.value = Duration.zero;
    _playbackError = null;
    _repeatState = const QuranRepeatState();
    _isActive = true;
    _isPlaying = false;
    _isLoading = false;
    _currentIndex = 0;
    _surahFileMode = false;
    _surahScopeEnd = Duration.zero;
    _surahHighlightAyah = null;
    _surahEnding = false;
    notifyListeners();
    if (_playback case final ApplicationMediaSequencePlayback sequencePlayback
        when sequence.items.length > 1) {
      try {
        final prepared = <CachedQuranAudioRecording>[firstResource];
        for (var index = 1; index < sequence.items.length; index++) {
          prepared.add(await loader(index));
          if (startGeneration != _generation) return;
        }
        if (startGeneration != _generation) return;
        _preparedResources = List.unmodifiable(prepared);
        await _playNativeSequence(sequencePlayback);
        return;
      } on Object catch (error) {
        _playbackError = error;
        _setStopped(clearError: false);
        return;
      }
    }
    if (startGeneration == _generation) await _playCurrent();
  }

  /// Starts the Maryam surah-file prototype: [source] is the single
  /// MP3Quran file (streamed or the verified download), playback begins
  /// at [startPosition] (the first ayah's timing, or zero for the whole
  /// surah including the basmala) and stops at [scopeEnd] (the last
  /// requested ayah's timing end). Ayah timings drive [currentAyahKey],
  /// the live highlight, skip next/previous and the media metadata, so
  /// the existing reader follow, bottom bar, full player and background
  /// notification work unchanged.
  Future<void> startSurahFile({
    required QuranPlaybackSequence sequence,
    required ApplicationMediaSource source,
    required Duration startPosition,
    required Duration scopeEnd,
  }) async {
    final startGeneration = ++_generation;
    _cancelResponseDelay();
    await _playback.stop();
    if (startGeneration != _generation) return;
    _sequence = sequence;
    _loader = null;
    _resource = null;
    _preparedResources = const [];
    _usingNativeSequence = false;
    _nativePlaylist = const [];
    _nativePosition = 0;
    _nativePlaysPerCycle = 0;
    _duration = MaryamAlafasyPrototype.fileDuration;
    _position.value = startPosition;
    _playbackError = null;
    _repeatState = const QuranRepeatState().copyWith(
      currentAyah: sequence.items.first.ayahKey,
      currentRangeIndex: 0,
    );
    _isActive = true;
    _isPlaying = true;
    _isLoading = true;
    _currentIndex = 0;
    _surahFileMode = true;
    _surahScopeEnd = scopeEnd;
    _surahEnding = false;
    _surahHighlightAyah = _highlightAyahAt(startPosition);
    notifyListeners();
    await _playback.setSpeed(_speed);
    if (startGeneration != _generation || !_isActive) return;
    notifyListeners();
    unawaited(
      _playback
          .play(source, initialPosition: startPosition)
          .then((playedDuration) {
            if (startGeneration != _generation || !_isActive) return;
            if (playedDuration != null && playedDuration > Duration.zero) {
              _duration = playedDuration;
            }
            _setStopped();
          })
          .catchError((Object error, StackTrace stackTrace) {
            if (startGeneration != _generation) return;
            _playbackError = error;
            _setStopped(clearError: false);
          }),
    );
  }

  AyahKey? _highlightAyahAt(Duration position) {
    final ayah = MaryamAlafasyPrototype.ayahAtPosition(position);
    if (ayah == null || ayah == 0) return null;
    return AyahKey(MaryamAlafasyPrototype.surahNumber, ayah);
  }

  void _handleSurahFilePosition(Duration value) {
    if (!_surahFileMode || !_isActive || _surahEnding) return;
    if (_surahScopeEnd > Duration.zero && value >= _surahScopeEnd) {
      _surahEnding = true;
      unawaited(stop());
      return;
    }
    final items = _sequence?.items;
    if (items == null || items.isEmpty) return;
    final ayah = MaryamAlafasyPrototype.ayahAtPosition(value);
    final firstAyah = items.first.ayahKey.ayahNumber;
    final index = ayah == null
        ? 0
        : (ayah - firstAyah).clamp(0, items.length - 1);
    final highlight = _highlightAyahAt(value);
    var changed = false;
    if (_isLoading) {
      _isLoading = false;
      changed = true;
    }
    if (index != _currentIndex) {
      _currentIndex = index;
      _repeatState = _repeatState.copyWith(
        currentAyah: items[index].ayahKey,
        currentRangeIndex: index,
      );
      changed = true;
    }
    if (highlight != _surahHighlightAyah) {
      _surahHighlightAyah = highlight;
      changed = true;
    }
    if (changed) notifyListeners();
  }

  Future<void> _playNativeSequence(
    ApplicationMediaSequencePlayback sequencePlayback, {
    int resumeCycle = 0,
  }) async {
    final token = ++_generation;
    _usingNativeSequence = true;
    _nativePlaylist = _buildNativePlaylist();
    _nativePlaysPerCycle =
        (_sequence?.items.length ?? 0) * _repeatState.ayahTotalPlays;
    _nativePosition = _nativePositionForCycle(_currentIndex, resumeCycle);
    _isLoading = false;
    _isPlaying = true;
    _repeatState = _repeatState.copyWith(
      currentAyah: currentAyahKey,
      currentRangeIndex: _currentIndex,
    );
    await _playback.setSpeed(_speed);
    if (token != _generation || !_isActive) return;
    notifyListeners();
    unawaited(
      sequencePlayback
          .playSequence([
            for (final logical in _nativePlaylist)
              ApplicationMediaSource.file(_preparedResources[logical].fileUri),
          ], initialIndex: _nativePosition)
          .then((completed) {
            if (completed && token == _generation && _isActive) _setStopped();
          })
          .catchError((Object error, StackTrace stackTrace) {
            if (token != _generation) return;
            _playbackError = error;
            _setStopped(clearError: false);
          }),
    );
  }

  /// First native playlist position of [logicalIndex] within [cycle].
  int _nativePositionForCycle(int logicalIndex, int cycle) {
    final itemCount = _sequence?.items.length ?? 0;
    final ayahPlays = _repeatState.ayahTotalPlays;
    if (itemCount == 0 || ayahPlays == 0) return 0;
    return cycle * itemCount * ayahPlays + logicalIndex * ayahPlays;
  }

  int get _currentNativeCycle =>
      _nativePlaysPerCycle > 0 ? _nativePosition ~/ _nativePlaysPerCycle : 0;

  /// Expands the logical sequence by the active Ayah and range repeat
  /// values: `[cycle][item][iteration]`.
  List<int> _buildNativePlaylist() {
    final itemCount = _sequence?.items.length ?? 0;
    if (itemCount == 0) return const [];
    final ayahPlays = _repeatState.ayahTotalPlays;
    final cycles = _repeatState.rangeTotalCycles;
    return [
      for (var cycle = 0; cycle < cycles; cycle++)
        for (var item = 0; item < itemCount; item++)
          for (var play = 0; play < ayahPlays; play++) item,
    ];
  }

  /// Re-schedules the native sequence after repeat values changed.
  ///
  /// The playlist is rebuilt with the new expansion and playback resumes at
  /// the current Ayah as iteration one — the same retarget semantics as the
  /// single-source path — so repeat listening keeps benefiting from gapless
  /// native transitions instead of falling back to per-file playback.
  Future<void> _rebuildNativeSequence({required bool resetRangeCycle}) async {
    if (!_usingNativeSequence || !_isActive) return;
    final sequencePlayback = _playback is ApplicationMediaSequencePlayback
        ? _playback as ApplicationMediaSequencePlayback
        : null;
    if (sequencePlayback == null) {
      await _switchToSingleSourcePlayback();
      return;
    }
    final resumeCycle = resetRangeCycle ? 0 : _currentNativeCycle;
    if (resetRangeCycle) {
      _repeatState = _repeatState.copyWith(currentRangeCycle: 1);
    }
    _repeatState = _repeatState.copyWith(
      currentAyah: currentAyahKey,
      currentRangeIndex: _currentIndex,
      phase: QuranMemorizationPhase.listening,
      responseDuration: Duration.zero,
      remainingResponseTime: Duration.zero,
    );
    _position.value = Duration.zero;
    _isPlaying = true;
    await _playNativeSequence(sequencePlayback, resumeCycle: resumeCycle);
  }

  void _handleNativeSequenceIndex(int? index) {
    if (!_usingNativeSequence || !_isActive || index == null) return;
    if (index < 0 || index >= _nativePlaylist.length) return;
    if (index == _nativePosition) return;
    _nativePosition = index;
    final logical = _nativePlaylist[index];
    final ayahPlays = _repeatState.ayahTotalPlays;
    final cycle = _nativePlaysPerCycle > 0 ? index ~/ _nativePlaysPerCycle : 0;
    final iteration = ayahPlays > 0 ? index % ayahPlays + 1 : 1;
    _currentIndex = logical;
    _resource = _preparedResources[logical];
    // The previous item's duration is retained as a provisional maximum
    // until the player reports the new item's duration, so the Full Player
    // progress bar keeps painting across the boundary instead of stalling
    // on a zero duration while audio keeps playing.
    _position.value = Duration.zero;
    _repeatState = _repeatState.copyWith(
      currentAyahIteration: iteration,
      currentAyah: _sequence!.items[logical].ayahKey,
      currentRangeIndex: logical,
      currentRangeCycle: cycle + 1,
      phase: QuranMemorizationPhase.listening,
    );
    notifyListeners();
  }

  Future<void> _switchToSingleSourcePlayback() async {
    if (!_usingNativeSequence || !_isActive) return;
    _generation++;
    _usingNativeSequence = false;
    await _playback.stop();
    if (!_isActive) return;
    _resource = _preparedResources[_currentIndex];
    _position.value = Duration.zero;
    await _playCurrent();
  }

  @override
  bool get isActive => _isActive;

  @override
  bool get isPlaying => _isPlaying;

  @override
  bool get isAudible => _isPlaying && !_repeatState.isResponding;

  @override
  Duration get position => _position.value;

  @override
  ValueListenable<Duration> get positionListenable => _position;

  @override
  double get speed => _speed;

  QuranPlaybackItem? get _currentItem {
    final items = _sequence?.items;
    if (items == null || _currentIndex < 0 || _currentIndex >= items.length) {
      return null;
    }
    return items[_currentIndex];
  }

  ApplicationMediaMetadata _metadataFor(QuranPlaybackItem item) {
    final isCurrent = identical(item, _currentItem);
    final reciter = _resource?.recording.reciter ?? QuranAudioReciter.alafasy;
    return ApplicationMediaMetadata(
      id: _surahFileMode
          ? 'mp3quran:${MaryamAlafasyPrototype.recitationCode}:'
                '${item.ayahKey.serialize()}'
          : '${QuranAudioRecording.providerId}:'
                '${reciter.editionId}:'
                '${QuranAudioRecording.bitrateKbps}:'
                '${item.ayahKey.serialize()}:${item.globalAyahNumber}',
      title: 'الآية ${item.ayahKey.ayahNumber}',
      album: item.surahName,
      artist: reciter.nameArabic,
      contextLabel: _scopeLabel,
      duration: isCurrent ? _duration : Duration.zero,
    );
  }

  String? get _scopeLabel => switch (_sequence?.request.type) {
    QuranPlaybackRequestType.singleAyah => 'الآية المحددة',
    QuranPlaybackRequestType.selectedRange => 'الآيات المحددة',
    QuranPlaybackRequestType.fullSurah => 'السورة كاملة',
    QuranPlaybackRequestType.currentPage => 'الصفحة الحالية',
    QuranPlaybackRequestType.currentJuz => 'الجزء الحالي',
    QuranPlaybackRequestType.currentRubElHizb => 'الربع الحالي',
    QuranPlaybackRequestType.quranFromHere => 'القرآن من هنا',
    QuranPlaybackRequestType.customRange => 'نطاق مخصص',
    QuranPlaybackRequestType.fromAyahToSurahEnd => 'من الآية إلى نهاية السورة',
    null => null,
  };

  @override
  ApplicationMediaMetadata? get metadata {
    if (!_isActive) return null;
    final item = _currentItem;
    return item == null ? null : _metadataFor(item);
  }

  @override
  List<ApplicationMediaMetadata> get queue {
    if (!_isActive) return const [];
    return List<ApplicationMediaMetadata>.unmodifiable(
      (_sequence?.items ?? const <QuranPlaybackItem>[]).map(_metadataFor),
    );
  }

  @override
  int? get queueIndex => _isActive ? _currentIndex : null;

  @override
  ApplicationMediaCapabilities get capabilities {
    final itemCount = _sequence?.items.length ?? 0;
    return ApplicationMediaCapabilities(
      canPlay: _isActive && !_isLoading && !_isPlaying,
      canPause: _isActive && !_isLoading && _isPlaying,
      canStop: _isActive,
      canSkipToPrevious:
          _isActive && !_isLoading && (_currentIndex > 0 || _surahFileMode),
      canSkipToNext: _isActive && !_isLoading && _currentIndex + 1 < itemCount,
      canSeek: _isActive && !_isLoading && _duration > Duration.zero,
      canSetSpeed: _isActive,
    );
  }

  @override
  Future<void> play() async {
    if (!capabilities.canPlay) return;
    if (_repeatState.isResponding) {
      _responseDelay?.resume();
    } else {
      await _playback.resume();
    }
    _isPlaying = true;
    notifyListeners();
  }

  @override
  Future<void> pause() async {
    if (!capabilities.canPause) return;
    if (_repeatState.isResponding) {
      _responseDelay?.pause();
    } else {
      await _playback.pause();
    }
    _isPlaying = false;
    notifyListeners();
  }

  @override
  Future<void> seek(Duration requested) async {
    if (!capabilities.canSeek) return;
    final bounded = requested < Duration.zero
        ? Duration.zero
        : (requested > _duration ? _duration : requested);
    await _playback.seek(bounded);
    _position.value = bounded;
    if (_surahFileMode) _handleSurahFilePosition(bounded);
  }

  @override
  Future<void> setSpeed(double value) async {
    if (!isSupportedApplicationPlaybackSpeed(value) || value == _speed) return;
    await _playback.setSpeed(value);
    _speed = value;
    notifyListeners();
  }

  @override
  Future<void> skipToPrevious() async {
    if (_surahFileMode) {
      if (!_isActive || _isLoading) return;
      final current = _currentItem;
      if (current == null) return;
      final currentStart = MaryamAlafasyPrototype.timingForAyah(
        current.ayahKey.ayahNumber,
      ).start;
      // Standard player behaviour: restart the ayah when well into it,
      // otherwise go to the previous ayah in scope.
      final target =
          _position.value > currentStart + const Duration(seconds: 3) ||
              _currentIndex == 0
          ? currentStart
          : MaryamAlafasyPrototype.timingForAyah(
              _sequence!.items[_currentIndex - 1].ayahKey.ayahNumber,
            ).start;
      await seek(target);
      return;
    }
    if (!capabilities.canSkipToPrevious) return;
    final playback = _playback;
    if (_usingNativeSequence && playback is ApplicationMediaSequencePlayback) {
      final sequencePlayback = playback as ApplicationMediaSequencePlayback;
      await sequencePlayback.seekToSequenceIndex(
        _nativePositionForCycle(_currentIndex - 1, _currentNativeCycle),
      );
      return;
    }
    await _moveTo(_currentIndex - 1);
  }

  @override
  Future<void> skipToNext() async {
    if (_surahFileMode) {
      if (!capabilities.canSkipToNext) return;
      final next = _sequence!.items[_currentIndex + 1];
      await seek(
        MaryamAlafasyPrototype.timingForAyah(next.ayahKey.ayahNumber).start,
      );
      return;
    }
    if (!capabilities.canSkipToNext) return;
    final playback = _playback;
    if (_usingNativeSequence && playback is ApplicationMediaSequencePlayback) {
      final sequencePlayback = playback as ApplicationMediaSequencePlayback;
      await sequencePlayback.seekToSequenceIndex(
        _nativePositionForCycle(_currentIndex + 1, _currentNativeCycle),
      );
      return;
    }
    await _moveTo(_currentIndex + 1);
  }

  Future<void> _moveTo(int index) async {
    _generation++;
    _cancelResponseDelay();
    await _playback.stop();
    if (!_isActive) return;
    _currentIndex = index;
    _repeatState = _repeatState.copyWith(
      currentAyahIteration: 1,
      currentAyah: _sequence!.items[index].ayahKey,
      currentRangeIndex: index,
      phase: QuranMemorizationPhase.listening,
      responseDuration: Duration.zero,
      remainingResponseTime: Duration.zero,
    );
    _resource = null;
    _preparedResources = const [];
    _usingNativeSequence = false;
    _duration = Duration.zero;
    _position.value = Duration.zero;
    _isPlaying = false;
    _isLoading = true;
    notifyListeners();
    final token = _generation;
    try {
      final resource = await _loader!(index);
      if (token != _generation || !_isActive) return;
      _resource = resource;
      _isLoading = false;
      await _playCurrent();
    } on Object catch (error) {
      if (token != _generation || !_isActive) return;
      _playbackError = error;
      _setStopped(clearError: false);
    }
  }

  Future<void> _playCurrent() async {
    final resource = _resource;
    if (!_isActive || resource == null) return;
    final token = ++_generation;
    _duration = Duration.zero;
    _position.value = Duration.zero;
    _isLoading = false;
    _isPlaying = true;
    _repeatState = _repeatState.copyWith(
      currentAyah: currentAyahKey,
      currentRangeIndex: _currentIndex,
      phase: QuranMemorizationPhase.listening,
      responseDuration: Duration.zero,
      remainingResponseTime: Duration.zero,
    );
    await _playback.setSpeed(_speed);
    if (token != _generation || !_isActive) return;
    notifyListeners();
    unawaited(
      _playback
          .play(ApplicationMediaSource.file(resource.fileUri))
          .then((playedDuration) async {
            if (token != _generation || playedDuration == null) return;
            if (playedDuration > Duration.zero) _duration = playedDuration;
            if (_repeatState.repeatAfterMe && playedDuration > Duration.zero) {
              final completed = await _runResponsePhase(
                token,
                _audibleDuration(playedDuration, _speed),
              );
              if (!completed || token != _generation) return;
            }
            await _advanceAfterCompletedRecording(token);
          })
          .catchError((Object error, StackTrace stackTrace) {
            if (token != _generation) return;
            _playbackError = error;
            _setStopped(clearError: false);
          }),
    );
  }

  Duration _audibleDuration(Duration sourceDuration, double speed) =>
      Duration(microseconds: (sourceDuration.inMicroseconds / speed).round());

  Future<bool> _runResponsePhase(int token, Duration duration) async {
    if (duration <= Duration.zero || token != _generation) return false;
    final responseToken = ++_responseGeneration;
    final delay = _responseDelayFactory();
    _responseDelay = delay;
    _position.value = Duration.zero;
    _repeatState = _repeatState.copyWith(
      phase: QuranMemorizationPhase.userResponse,
      responseDuration: duration,
      remainingResponseTime: duration,
    );
    notifyListeners();
    final completed = await delay.wait(
      duration,
      onRemaining: (remaining) {
        if (token != _generation || responseToken != _responseGeneration) {
          return;
        }
        _repeatState = _repeatState.copyWith(remainingResponseTime: remaining);
        notifyListeners();
      },
    );
    if (identical(_responseDelay, delay)) _responseDelay = null;
    if (!completed ||
        token != _generation ||
        responseToken != _responseGeneration) {
      return false;
    }
    _repeatState = _repeatState.copyWith(
      phase: QuranMemorizationPhase.listening,
      responseDuration: Duration.zero,
      remainingResponseTime: Duration.zero,
    );
    notifyListeners();
    return true;
  }

  Future<void> _advanceAfterCompletedRecording(int token) async {
    if (token != _generation || !_isActive) return;
    if (_repeatState.currentAyahIteration < _repeatState.ayahTotalPlays) {
      _repeatState = _repeatState.copyWith(
        currentAyahIteration: _repeatState.currentAyahIteration + 1,
      );
      notifyListeners();
      await _playCurrent();
      return;
    }
    final itemCount = _sequence?.items.length ?? 0;
    if (_currentIndex + 1 < itemCount) {
      await _moveTo(_currentIndex + 1);
      return;
    }
    if (_repeatState.currentRangeCycle < _repeatState.rangeTotalCycles) {
      _repeatState = _repeatState.copyWith(
        currentRangeCycle: _repeatState.currentRangeCycle + 1,
        currentAyahIteration: 1,
      );
      notifyListeners();
      await _moveTo(0);
      return;
    }
    _setStopped();
  }

  void _cancelResponseDelay() {
    _responseGeneration++;
    _responseDelay?.cancel();
    _responseDelay = null;
  }

  @override
  Future<void> stop() async {
    _generation++;
    _cancelResponseDelay();
    if (!_isActive && _sequence == null) return;
    await _playback.stop();
    _setStopped();
  }

  /// Clears stale Quran state without touching shared playback owned elsewhere.
  void abandonStaleSession() => _setStopped();

  void _setStopped({bool clearError = true}) {
    _generation++;
    _cancelResponseDelay();
    _isActive = false;
    _isPlaying = false;
    _isLoading = false;
    _sequence = null;
    _loader = null;
    _resource = null;
    _currentIndex = 0;
    _usingNativeSequence = false;
    _nativePlaylist = const [];
    _nativePosition = 0;
    _nativePlaysPerCycle = 0;
    _duration = Duration.zero;
    _position.value = Duration.zero;
    _repeatState = const QuranRepeatState();
    _surahFileMode = false;
    _surahScopeEnd = Duration.zero;
    _surahHighlightAyah = null;
    _surahEnding = false;
    if (clearError) _playbackError = null;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    _cancelResponseDelay();
    unawaited(_positionSubscription?.cancel());
    unawaited(_durationSubscription?.cancel());
    unawaited(_sequenceIndexSubscription?.cancel());
    _position.dispose();
    super.dispose();
  }
}
