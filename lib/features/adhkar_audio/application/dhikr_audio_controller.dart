import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/app/audio/application_media_controller.dart';
import 'package:tasbeh/app/audio/application_media_runtime.dart';
import 'package:tasbeh/features/adhkar/domain/entities/adhkar.dart';
import 'package:tasbeh/features/adhkar_audio/application/audio_playback_adapter.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_manifest_repository.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_preferences_repository.dart';
import 'package:tasbeh/features/adhkar_audio/data/dhikr_audio_repository.dart';
import 'package:tasbeh/features/adhkar_audio/domain/dhikr_audio.dart';

class DhikrAudioController extends ChangeNotifier {
  DhikrAudioController({
    required this.repository,
    required this.manifests,
    required this.player,
    this.preferences = const DhikrAudioPreferencesRepository(),
    this.reserveMediaActivation,
    this.activateMedia,
  });

  final DhikrAudioRepository repository;
  final DhikrAudioManifestRepository manifests;
  final AudioPlaybackAdapter player;
  final DhikrAudioPreferencesRepository preferences;
  final ApplicationMediaActivationRequest Function()? reserveMediaActivation;
  final Future<bool> Function(ApplicationMediaActivationRequest request)?
  activateMedia;

  String? selectedReciterId;
  String? selectedCollectionId;
  String? currentDhikrId;
  int currentRepeatNumber = 0;
  int totalRepeatCount = 0;
  DhikrPlaybackMode mode = DhikrPlaybackMode.listen;
  DhikrPlaybackStatus status = DhikrPlaybackStatus.stopped;
  DhikrPlaybackPhase phase = DhikrPlaybackPhase.listening;
  Duration position = Duration.zero;
  Duration duration = Duration.zero;
  double speed = 1.0;
  final ValueNotifier<Duration> _mediaPositionListenable = ValueNotifier(
    Duration.zero,
  );
  int _generation = 0;
  int _currentIndex = -1;
  List<_QueuedAudio> _queue = const [];
  List<DhikrAudioSegment> _continuousSegments = const [];
  Map<String, DhikrItem> _continuousItemsById = const {};
  bool _isContinuousPlayback = false;
  _PausableDelay? _silence;
  StreamSubscription<Duration>? _positionSubscription;
  StreamSubscription<Duration?>? _durationSubscription;

  Future<void> initialize() async {
    selectedReciterId =
        await preferences.selectedReciterId() ??
        manifests.reciters.firstOrNull?.id;
    mode = await preferences.playbackMode();
    _positionSubscription ??= player.positionStream.listen((value) {
      position = value;
      if (_isContinuousPlayback) _updateActiveSegment(value);
      _mediaPositionListenable.value = mediaPosition;
    });
    _durationSubscription ??= player.durationStream.listen((value) {
      if (_isContinuousPlayback || value == null || value <= Duration.zero) {
        return;
      }
      if (duration != value) {
        duration = value;
        notifyListeners();
      }
    });
    notifyListeners();
  }

  bool get isActive => status != DhikrPlaybackStatus.stopped;
  bool isCurrent(String dhikrId) => isActive && currentDhikrId == dhikrId;

  String? get selectedReciterName => selectedReciterId == null
      ? null
      : manifests.manifestFor(selectedReciterId!)?.reciter.nameAr;

  DhikrItem? get currentItem {
    if (!isActive) return null;
    if (_isContinuousPlayback) return _continuousItemsById[currentDhikrId];
    if (_currentIndex < 0 || _currentIndex >= _queue.length) return null;
    return _queue[_currentIndex].item;
  }

  Duration get mediaPosition {
    if (!_isContinuousPlayback ||
        _currentIndex < 0 ||
        _currentIndex >= _continuousSegments.length) {
      return position;
    }
    final source = _continuousSegments[_currentIndex].source;
    return source is DhikrAudioClip ? position - source.start : position;
  }

  ValueListenable<Duration> get mediaPositionListenable =>
      _mediaPositionListenable;

  Duration get mediaDuration {
    if (!_isContinuousPlayback ||
        _currentIndex < 0 ||
        _currentIndex >= _continuousSegments.length) {
      return duration;
    }
    final source = _continuousSegments[_currentIndex].source;
    return source is DhikrAudioClip ? source.end - source.start : duration;
  }

  List<DhikrPlaybackQueueItem> get mediaQueue {
    if (!isActive) return const [];
    if (_isContinuousPlayback) {
      return [
        for (final segment in _continuousSegments)
          if (segment.source case final DhikrAudioClip source)
            DhikrPlaybackQueueItem(
              id: source.dhikrId ?? 'segment-${segment.step}',
              title: _continuousItemsById[source.dhikrId]?.text ?? 'مقطع صوتي',
              duration: source.end - source.start,
            ),
      ];
    }
    return [
      for (var index = 0; index < _queue.length; index++)
        DhikrPlaybackQueueItem(
          id:
              _queue[index].item?.id ??
              'segment-${_queue[index].sequenceIndex}',
          title: _queue[index].item?.text ?? 'مقطع صوتي',
          duration:
              _queue[index].resolved?.clipDuration ??
              (index == _currentIndex ? duration : Duration.zero),
        ),
    ];
  }

  DhikrPlaybackQueueItem? get currentMediaQueueItem {
    if (!isActive || _currentIndex < 0) return null;
    if (_isContinuousPlayback) {
      if (_currentIndex >= _continuousSegments.length) return null;
      final segment = _continuousSegments[_currentIndex];
      final source = segment.source;
      if (source is! DhikrAudioClip) return null;
      return DhikrPlaybackQueueItem(
        id: source.dhikrId ?? 'segment-${segment.step}',
        title: _continuousItemsById[source.dhikrId]?.text ?? 'مقطع صوتي',
        duration: source.end - source.start,
      );
    }
    if (_currentIndex >= _queue.length) return null;
    final entry = _queue[_currentIndex];
    return DhikrPlaybackQueueItem(
      id: entry.item?.id ?? 'segment-${entry.sequenceIndex}',
      title: entry.item?.text ?? 'مقطع صوتي',
      duration: entry.resolved?.clipDuration ?? duration,
    );
  }

  int? get mediaQueueIndex {
    if (!isActive || _currentIndex < 0) return null;
    if (_isContinuousPlayback) {
      if (_currentIndex >= _continuousSegments.length ||
          _continuousSegments[_currentIndex].source is! DhikrAudioClip) {
        return null;
      }
      return _continuousSegments
          .take(_currentIndex)
          .where((segment) => segment.source is DhikrAudioClip)
          .length;
    }
    return _currentIndex;
  }

  bool get canSkipToPrevious =>
      isActive &&
      (_isContinuousPlayback
          ? _previousContinuousSegmentIndex(_currentIndex) != null
          : _currentIndex > 0);

  bool get canSkipToNext =>
      isActive &&
      (_isContinuousPlayback
          ? _nextContinuousSegmentIndex(_currentIndex) != null
          : _currentIndex + 1 < _queue.length);

  bool get canSeekCurrent =>
      isActive &&
      phase == DhikrPlaybackPhase.listening &&
      mediaDuration > Duration.zero;

  List<String> get sessionCardOrder {
    if (!isActive ||
        selectedCollectionId == null ||
        selectedReciterId == null) {
      return const [];
    }
    return manifests
            .collectionFor(selectedReciterId!, selectedCollectionId!)
            ?.logicalCardOrder ??
        const [];
  }

  Future<void> selectReciter(String reciterId) async {
    if (selectedReciterId == reciterId) return;
    await stop();
    selectedReciterId = reciterId;
    await preferences.setSelectedReciterId(reciterId);
    notifyListeners();
  }

  Future<void> selectMode(DhikrPlaybackMode value) async {
    mode = value;
    await preferences.setPlaybackMode(value);
    notifyListeners();
  }

  Future<bool> playOne({
    required String collectionId,
    required DhikrItem item,
    DhikrPlaybackMode? playbackMode,
  }) => _start(
    collectionId: collectionId,
    items: [item],
    playbackMode: playbackMode,
    request: _PlaybackRequest.single,
  );

  Future<bool> playAll({
    required String collectionId,
    required List<DhikrItem> items,
    DhikrPlaybackMode? playbackMode,
  }) => _start(
    collectionId: collectionId,
    items: items.where((item) => !item.isPrelude).toList(growable: false),
    playbackMode: playbackMode,
    request: _PlaybackRequest.all,
  );

  Future<bool> _start({
    required String collectionId,
    required List<DhikrItem> items,
    DhikrPlaybackMode? playbackMode,
    required _PlaybackRequest request,
  }) async {
    final activationRequest = reserveMediaActivation?.call();
    final reciterId = selectedReciterId;
    if (reciterId == null || items.isEmpty) return false;
    final collection = manifests.collectionFor(reciterId, collectionId);
    if (collection == null) return false;
    final itemsById = {for (final item in items) item.id: item};
    final requestedMode = playbackMode ?? mode;
    if (request == _PlaybackRequest.all &&
        requestedMode == DhikrPlaybackMode.listen &&
        collection.playAllStrategy ==
            DhikrPlayAllStrategy.continuousRecording) {
      final source = collection.continuousSource;
      if (source == null || collection.playbackSequence.isEmpty) return false;
      final resolved = await repository.resolveSource(
        reciterId: reciterId,
        collectionId: collectionId,
        source: source,
      );
      if (resolved == null) return false;
      if (!await _activateMediaIfCurrent(activationRequest)) return false;
      await stop();
      if (playbackMode != null) await selectMode(playbackMode);
      selectedCollectionId = collectionId;
      _continuousSegments = collection.playbackSequence;
      _continuousItemsById = itemsById;
      _isContinuousPlayback = true;
      _currentIndex = -1;
      currentDhikrId = null;
      currentRepeatNumber = 0;
      totalRepeatCount = 0;
      _setPosition(Duration.zero);
      duration = _continuousSegments
          .map((segment) => segment.source)
          .whereType<DhikrAudioClip>()
          .fold(
            Duration.zero,
            (latest, source) => source.end > latest ? source.end : latest,
          );
      status = DhikrPlaybackStatus.playing;
      phase = DhikrPlaybackPhase.listening;
      await player.setSpeed(speed);
      final token = ++_generation;
      notifyListeners();
      unawaited(_runContinuous(token, resolved));
      return true;
    }
    final unresolvedQueue = _buildQueue(
      collection: collection,
      items: items,
      itemsById: itemsById,
      request: request,
      playbackMode: requestedMode,
    );
    if (!unresolvedQueue.any((entry) => entry.item != null)) return false;
    final queue = <_QueuedAudio>[];
    for (var index = 0; index < unresolvedQueue.length; index++) {
      final entry = unresolvedQueue[index];
      final item = entry.item;
      final resolved = entry.source == null
          ? await repository.resolve(
              reciterId: reciterId,
              collectionId: collectionId,
              dhikrId: item!.id,
            )
          : await repository.resolveSource(
              reciterId: reciterId,
              collectionId: collectionId,
              source: entry.source!,
            );
      if (resolved != null) {
        queue.add(entry.withResolved(resolved, sequenceIndex: index));
      }
    }
    if (!queue.any((entry) => entry.item != null)) return false;
    if (!await _activateMediaIfCurrent(activationRequest)) return false;
    await stop();
    if (playbackMode != null) await selectMode(playbackMode);
    _queue = queue;
    selectedCollectionId = collectionId;
    _currentIndex = 0;
    await player.setSpeed(speed);
    final token = ++_generation;
    unawaited(_runQueue(token));
    return true;
  }

  Future<bool> _activateMediaIfCurrent(
    ApplicationMediaActivationRequest? request,
  ) async {
    final activate = activateMedia;
    if (request == null || activate == null) return true;
    return activate(request);
  }

  List<_QueuedAudio> _buildQueue({
    required ReciterCollectionAudio collection,
    required List<DhikrItem> items,
    required Map<String, DhikrItem> itemsById,
    required _PlaybackRequest request,
    required DhikrPlaybackMode playbackMode,
  }) {
    if (collection.playbackSequence.isEmpty) {
      return [
        for (final item in items)
          _QueuedAudio(
            item: item,
            repeatCount: request == _PlaybackRequest.single
                ? 1
                : item.repeatCount,
          ),
      ];
    }
    if (request == _PlaybackRequest.single) {
      return [
        for (final item in items)
          if (collection.playbackSequence
                  .where(
                    (segment) =>
                        segment.source.dhikrId == item.id &&
                        segment.sourceRepetition == 1,
                  )
                  .firstOrNull
              case final segment?)
            _QueuedAudio(
              item: item,
              source: segment.source,
              repeatCount: 1,
              sourceRepetition: 1,
            ),
      ];
    }
    return [
      for (final segment in collection.playbackSequence)
        if (segment.source.dhikrId == null ||
            itemsById.containsKey(segment.source.dhikrId))
          _QueuedAudio(
            item: itemsById[segment.source.dhikrId],
            source: segment.source,
            repeatCount:
                playbackMode == DhikrPlaybackMode.repeatAfterMe &&
                    segment.repeatPolicy ==
                        DhikrSegmentRepeatPolicy.reuseForCanonicalCount
                ? _safeRepeatCount(
                    itemsById[segment.source.dhikrId]?.repeatCount ?? 1,
                  )
                : 1,
            sourceRepetition: segment.sourceRepetition,
          ),
    ];
  }

  int _safeRepeatCount(int value) => value < 1 ? 1 : value;

  Future<void> _runContinuous(int token, ResolvedDhikrAudio source) async {
    final playedDuration = await player.play(source);
    if (token != _generation || playedDuration == null) return;
    await stop();
  }

  void _updateActiveSegment(Duration currentPosition) {
    final nextIndex = _segmentIndexAt(currentPosition);
    final activeSegment = nextIndex < 0 ? null : _continuousSegments[nextIndex];
    final nextDhikrId = activeSegment?.source.dhikrId;
    final changedItem =
        nextIndex != _currentIndex || nextDhikrId != currentDhikrId;
    _currentIndex = nextIndex;
    currentDhikrId = nextDhikrId;
    currentRepeatNumber = activeSegment?.sourceRepetition ?? 0;
    totalRepeatCount = nextDhikrId == null
        ? 0
        : (_continuousItemsById[nextDhikrId]?.repeatCount ?? 1);
    if (changedItem) notifyListeners();
  }

  int _segmentIndexAt(Duration currentPosition) {
    if (_currentIndex >= 0 && _currentIndex < _continuousSegments.length) {
      final current = _continuousSegments[_currentIndex].source;
      if (current is DhikrAudioClip) {
        if (currentPosition >= current.start && currentPosition < current.end) {
          return _currentIndex;
        }
        if (currentPosition >= current.end) {
          for (
            var index = _currentIndex + 1;
            index < _continuousSegments.length;
            index++
          ) {
            final source = _continuousSegments[index].source;
            if (source is! DhikrAudioClip) continue;
            if (currentPosition >= source.start &&
                currentPosition < source.end) {
              return index;
            }
            if (currentPosition < source.start) break;
          }
        }
      }
    }
    for (var index = 0; index < _continuousSegments.length; index++) {
      final source = _continuousSegments[index].source;
      if (source is DhikrAudioClip &&
          currentPosition >= source.start &&
          currentPosition < source.end) {
        return index;
      }
    }
    return -1;
  }

  Future<void> _runQueue(int token) async {
    while (token == _generation && _currentIndex < _queue.length) {
      final queued = _queue[_currentIndex];
      final item = queued.item;
      final resolved = queued.resolved!;
      if (token != _generation) return;
      currentDhikrId = item?.id;
      totalRepeatCount = item == null
          ? 1
          : (item.repeatCount < 1 ? 1 : item.repeatCount);
      status = DhikrPlaybackStatus.playing;
      duration = resolved.clipDuration ?? Duration.zero;
      notifyListeners();
      for (var repeat = 1; repeat <= queued.repeatCount; repeat++) {
        if (token != _generation) return;
        currentRepeatNumber = queued.sourceRepetition ?? repeat;
        phase = DhikrPlaybackPhase.listening;
        _setPosition(Duration.zero);
        notifyListeners();
        final spokenDuration = await player.play(resolved);
        if (token != _generation || spokenDuration == null) return;
        duration = resolved.clipDuration ?? spokenDuration;
        if (mode == DhikrPlaybackMode.repeatAfterMe) {
          phase = DhikrPlaybackPhase.repeatSilence;
          _setPosition(Duration.zero);
          notifyListeners();
          final delay = _PausableDelay(duration, speed: speed);
          _silence = delay;
          final completed = await delay.future;
          if (!completed || token != _generation) return;
          _silence = null;
        }
      }
      _currentIndex++;
    }
    if (token == _generation) await stop();
  }

  Future<void> pause() async {
    if (status != DhikrPlaybackStatus.playing) return;
    if (phase == DhikrPlaybackPhase.repeatSilence) {
      _silence?.pause();
    } else {
      await player.pause();
    }
    status = DhikrPlaybackStatus.paused;
    notifyListeners();
  }

  Future<void> resume() async {
    if (status != DhikrPlaybackStatus.paused) return;
    if (phase == DhikrPlaybackPhase.repeatSilence) {
      _silence?.resume();
    } else {
      await player.resume();
    }
    status = DhikrPlaybackStatus.playing;
    notifyListeners();
  }

  Future<void> skip() async {
    if (!isActive) return;
    if (_isContinuousPlayback) {
      final nextIndex = _nextContinuousSegmentIndex(_currentIndex);
      if (nextIndex != null) {
        final source = _continuousSegments[nextIndex].source as DhikrAudioClip;
        await player.seek(source.start);
        _setPosition(source.start);
        _updateActiveSegment(source.start);
        _mediaPositionListenable.value = mediaPosition;
        return;
      }
      await stop();
      return;
    }
    await _jumpToQueueIndex(_currentIndex + 1, stopAtBoundary: true);
  }

  Future<void> skipToPrevious() async {
    if (!isActive || _currentIndex <= 0) return;
    if (_isContinuousPlayback) {
      final previousIndex = _previousContinuousSegmentIndex(_currentIndex);
      if (previousIndex == null) return;
      final source =
          _continuousSegments[previousIndex].source as DhikrAudioClip;
      await player.seek(source.start);
      _setPosition(source.start);
      _updateActiveSegment(source.start);
      _mediaPositionListenable.value = mediaPosition;
      return;
    }
    await _jumpToQueueIndex(_currentIndex - 1, stopAtBoundary: false);
  }

  int? _nextContinuousSegmentIndex(int fromIndex) {
    for (
      var index = fromIndex + 1;
      index < _continuousSegments.length;
      index++
    ) {
      if (_continuousSegments[index].source is DhikrAudioClip) return index;
    }
    return null;
  }

  int? _previousContinuousSegmentIndex(int fromIndex) {
    for (var index = fromIndex - 1; index >= 0; index--) {
      if (_continuousSegments[index].source is DhikrAudioClip) return index;
    }
    return null;
  }

  Future<void> _jumpToQueueIndex(
    int nextIndex, {
    required bool stopAtBoundary,
  }) async {
    _generation++;
    _silence?.cancel();
    _silence = null;
    await player.stop();
    if (nextIndex >= _queue.length) {
      if (stopAtBoundary) _setStopped();
      return;
    }
    if (nextIndex < 0) return;
    _currentIndex = nextIndex;
    final token = ++_generation;
    unawaited(_runQueue(token));
  }

  Future<void> seekCurrent(Duration requestedPosition) async {
    if (!canSeekCurrent) return;
    final bounded = requestedPosition < Duration.zero
        ? Duration.zero
        : (requestedPosition > mediaDuration
              ? mediaDuration
              : requestedPosition);
    if (_isContinuousPlayback) {
      final source = _continuousSegments[_currentIndex].source;
      if (source is! DhikrAudioClip) return;
      final relative = bounded == mediaDuration && bounded > Duration.zero
          ? bounded - const Duration(microseconds: 1)
          : bounded;
      final absolute = source.start + relative;
      await player.seek(absolute);
      _setPosition(absolute);
    } else {
      await player.seek(bounded);
      _setPosition(bounded);
    }
    notifyListeners();
  }

  Future<void> setSpeed(double value) async {
    if (!isSupportedApplicationPlaybackSpeed(value) || value == speed) return;
    await player.setSpeed(value);
    speed = value;
    _silence?.setSpeed(value);
    notifyListeners();
  }

  Future<void> stop() async {
    _generation++;
    _silence?.cancel();
    _silence = null;
    await player.stop();
    _setStopped();
  }

  void _setStopped() {
    _isContinuousPlayback = false;
    _continuousSegments = const [];
    _continuousItemsById = const {};
    _queue = const [];
    _currentIndex = -1;
    status = DhikrPlaybackStatus.stopped;
    phase = DhikrPlaybackPhase.listening;
    currentDhikrId = null;
    currentRepeatNumber = 0;
    totalRepeatCount = 0;
    _setPosition(Duration.zero);
    duration = Duration.zero;
    notifyListeners();
  }

  @override
  void dispose() {
    _generation++;
    _silence?.cancel();
    _positionSubscription?.cancel();
    _durationSubscription?.cancel();
    _mediaPositionListenable.dispose();
    unawaited(player.dispose());
    super.dispose();
  }

  void _setPosition(Duration value) {
    position = value;
    _mediaPositionListenable.value = mediaPosition;
  }
}

enum _PlaybackRequest { single, all }

class DhikrPlaybackQueueItem {
  const DhikrPlaybackQueueItem({
    required this.id,
    required this.title,
    required this.duration,
  });

  final String id;
  final String title;
  final Duration duration;
}

class _QueuedAudio {
  const _QueuedAudio({
    required this.item,
    required this.repeatCount,
    this.source,
    this.sourceRepetition,
    this.resolved,
    this.sequenceIndex = -1,
  });

  final DhikrItem? item;
  final DhikrAudioSource? source;
  final int repeatCount;
  final int? sourceRepetition;
  final ResolvedDhikrAudio? resolved;
  final int sequenceIndex;

  _QueuedAudio withResolved(
    ResolvedDhikrAudio value, {
    required int sequenceIndex,
  }) => _QueuedAudio(
    item: item,
    repeatCount: repeatCount,
    source: source,
    sourceRepetition: sourceRepetition,
    resolved: value,
    sequenceIndex: sequenceIndex,
  );
}

class _PausableDelay {
  _PausableDelay(this._remainingMedia, {required double speed})
    : _speed = speed {
    _start();
  }

  Duration _remainingMedia;
  double _speed;
  final Completer<bool> _completer = Completer<bool>();
  Timer? _timer;
  Stopwatch? _stopwatch;
  bool _isPaused = false;

  Future<bool> get future => _completer.future;

  void _start() {
    if (_remainingMedia <= Duration.zero) {
      if (!_completer.isCompleted) _completer.complete(true);
      return;
    }
    _stopwatch = Stopwatch()..start();
    final wallTime = Duration(
      microseconds: (_remainingMedia.inMicroseconds / _speed).round(),
    );
    _timer = Timer(wallTime, () {
      if (!_completer.isCompleted) _completer.complete(true);
    });
  }

  void _consumeElapsed() {
    _stopwatch?.stop();
    final elapsedMediaMicros =
        ((_stopwatch?.elapsed.inMicroseconds ?? 0) * _speed).round();
    _remainingMedia -= Duration(microseconds: elapsedMediaMicros);
    if (_remainingMedia < Duration.zero) _remainingMedia = Duration.zero;
  }

  void pause() {
    if (_timer == null || _completer.isCompleted) return;
    _timer!.cancel();
    _timer = null;
    _consumeElapsed();
    _isPaused = true;
  }

  void resume() {
    if (_timer != null || _completer.isCompleted) return;
    _isPaused = false;
    _start();
  }

  void setSpeed(double value) {
    if (value == _speed || _completer.isCompleted) return;
    final wasRunning = _timer != null;
    if (wasRunning) {
      _timer!.cancel();
      _timer = null;
      _consumeElapsed();
    }
    _speed = value;
    if (wasRunning && !_isPaused) _start();
  }

  void cancel() {
    _timer?.cancel();
    _timer = null;
    if (!_completer.isCompleted) _completer.complete(false);
  }
}
