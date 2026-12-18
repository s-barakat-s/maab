import 'dart:async';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/radio/application/radio_audio_runtime.dart';
import 'package:tasbeh/features/radio/application/radio_listening_stats.dart';
import 'package:tasbeh/features/radio/application/radio_network_policy.dart';
import 'package:tasbeh/features/radio/application/radio_sleep_timer.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';
import 'package:tasbeh/features/radio/domain/radio_settings.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Application-lived presentation coordinator shared by every Radio route.
///
/// It owns selection and the ordered tuning scope only. Catalog persistence,
/// eligibility, playback ownership, retry, and history remain in R2–R4.
final class RadioFeatureScope extends ChangeNotifier {
  RadioFeatureScope._({required this.runtime, required this.repository}) {
    runtime.addListener(_relay);
    repository.addListener(_relay);
  }

  static final RadioFeatureScope instance = RadioFeatureScope._(
    runtime: RadioAudioRuntime.instance,
    repository: RadioAudioRuntime.instance.repository,
  );

  @visibleForTesting
  factory RadioFeatureScope.test({
    required RadioAudioRuntime runtime,
    required RadioRepository repository,
  }) => RadioFeatureScope._(runtime: runtime, repository: repository);

  final RadioAudioRuntime runtime;
  final RadioRepository repository;

  Future<void>? _initialization;
  List<String> _tuningStationIds = const [];
  String? _previewStationId;
  String? _committedStationId;
  String? _lastRuntimeStationId;
  String _tuningLabel = 'كل الإذاعات';
  bool _hasExplicitTuningScope = false;
  int _tuningCommitGeneration = 0;
  DateTime? _lastSelectionHapticAt;

  List<String> get tuningStationIds => List.unmodifiable(_tuningStationIds);
  String get tuningLabel => _tuningLabel;
  RadioPlaybackState get playbackState => runtime.playbackState;

  /// The application-lifetime Radio sleep timer (never route-owned).
  RadioSleepTimer get sleepTimer => runtime.sleepTimer;

  /// Local-only confirmed-playback statistics measurement.
  RadioListeningStatsTracker get listeningStats => runtime.listeningStats;

  /// Typed default-network policy source for the Wi-Fi-only setting.
  RadioNetworkPolicy get networkPolicy => runtime.networkPolicy;

  /// Current versioned Radio feature settings.
  RadioSettings get settings => repository.settings;

  /// Applies an updated settings record through the repository and, when
  /// Radio owns an active session, applies the volume change live.
  Future<void> updateSettings(RadioSettings value) async {
    await repository.updateSettings(value);
    await runtime.applyVolumeNow();
  }

  RadioStation? get selectedStation {
    final preview = _previewStationId;
    if (preview != null) {
      final resolved = repository.stationById(preview);
      if (resolved != null) return resolved;
    }
    final committed = _committedStationId;
    if (committed != null) {
      final resolved = repository.stationById(committed);
      if (resolved != null) return resolved;
    }
    return runtime.selectedStation ?? repository.lastStation;
  }

  RadioStation? get committedStation {
    final id = _committedStationId ?? runtime.selectedStation?.stationId;
    return id == null ? repository.lastStation : repository.stationById(id);
  }

  bool get isTuningPreview {
    final preview = _previewStationId;
    return preview != null && preview != committedStation?.stationId;
  }

  bool get isSelectionPending {
    if (!playbackState.hasActivePlaybackIntent) return false;
    final committedId = committedStation?.stationId;
    final runtimeId = runtime.selectedStation?.stationId;
    return committedId != null && committedId != runtimeId;
  }

  List<RadioStation> get tuningStations {
    final resolved = <RadioStation>[];
    for (final id in _effectiveTuningIds) {
      final station = repository.stationById(id);
      if (station != null) resolved.add(station);
    }
    return List.unmodifiable(resolved);
  }

  List<String> get _effectiveTuningIds => _hasExplicitTuningScope
      ? _tuningStationIds
      : repository.eligibleStations
            .map((station) => station.stationId)
            .toList(growable: false);

  int get selectedTuningIndex {
    final id = selectedStation?.stationId;
    if (id == null) return -1;
    return _effectiveTuningIds.indexOf(id);
  }

  Future<void> initialize() {
    final pending = _initialization;
    if (pending != null) return pending;
    final operation = _initialize();
    _initialization = operation;
    return operation;
  }

  Future<void> _initialize() async {
    try {
      await repository.initialize();
      _lastRuntimeStationId = runtime.selectedStation?.stationId;
      _committedStationId ??= _lastRuntimeStationId ?? repository.lastStationId;
      if (!_hasExplicitTuningScope) {
        _tuningStationIds = repository.eligibleStations
            .map((station) => station.stationId)
            .toList(growable: false);
        _hasExplicitTuningScope = true;
      }
      notifyListeners();
      // An explicit first Radio entry may refresh stale catalog data, but the
      // bundled catalog is already usable and rendering never awaits network.
      unawaited(repository.refreshIfStale());
    } on Object {
      _initialization = null;
      rethrow;
    }
  }

  void setTuningScope(
    Iterable<RadioStation> stations, {
    required String label,
    String? preferredStationId,
  }) {
    final ids = <String>[];
    for (final station in stations) {
      if (!ids.contains(station.stationId)) ids.add(station.stationId);
    }
    _tuningStationIds = List.unmodifiable(ids);
    _hasExplicitTuningScope = true;
    _tuningLabel = label;
    final preferred = preferredStationId ?? selectedStation?.stationId;
    if (preferred != null && ids.contains(preferred)) {
      _committedStationId = preferred;
      _previewStationId = null;
    } else if (ids.isNotEmpty && runtime.selectedStation == null) {
      _committedStationId = ids.first;
      _previewStationId = null;
    }
    notifyListeners();
  }

  void previewStation(RadioStation station) {
    if (!_effectiveTuningIds.contains(station.stationId)) return;
    _previewStationId = station.stationId;
    notifyListeners();
  }

  void cancelTuningPreview() {
    if (_previewStationId == null) return;
    _previewStationId = null;
    notifyListeners();
  }

  Future<void> commitTuningPreview() async {
    final id = _previewStationId;
    if (id == null) return;
    final station = repository.stationById(id);
    if (station == null) {
      cancelTuningPreview();
      return;
    }
    await commitTuningStation(station, haptic: false);
  }

  Future<void> commitTuningStation(
    RadioStation station, {
    bool haptic = true,
  }) async {
    if (!_effectiveTuningIds.contains(station.stationId)) return;
    if (haptic) _notifyHaptic(HapticFeedback.selectionClick);
    final generation = ++_tuningCommitGeneration;
    final unchanged = committedStation?.stationId == station.stationId;
    _committedStationId = station.stationId;
    _previewStationId = null;
    notifyListeners();
    if (!unchanged && playbackState.hasActivePlaybackIntent) {
      await playStation(
        station,
        scope: tuningStations,
        scopeLabel: tuningLabel,
        haptic: false,
      );
    }
    if (generation != _tuningCommitGeneration) return;
  }

  Future<bool> playStation(
    RadioStation station, {
    required Iterable<RadioStation> scope,
    required String scopeLabel,
    bool haptic = true,
  }) async {
    if (haptic) _notifyHaptic(HapticFeedback.selectionClick);
    setTuningScope(
      scope,
      label: scopeLabel,
      preferredStationId: station.stationId,
    );
    _committedStationId = station.stationId;
    _previewStationId = null;
    if (runtime.selectedStation?.stationId == station.stationId &&
        playbackState.hasActivePlaybackIntent) {
      return true;
    }
    return runtime.playStation(station.stationId);
  }

  Future<void> togglePrimary() async {
    final station = selectedStation;
    if (station == null) return;
    _notifyHaptic(HapticFeedback.mediumImpact);
    switch (playbackState.status) {
      case RadioPlaybackStatus.connecting:
      case RadioPlaybackStatus.buffering:
      case RadioPlaybackStatus.playing:
      case RadioPlaybackStatus.reconnecting:
        await runtime.pausePlayback();
      case RadioPlaybackStatus.paused:
      case RadioPlaybackStatus.error:
        if (runtime.selectedStation?.stationId != station.stationId) {
          await playStation(
            station,
            scope: tuningStations,
            scopeLabel: tuningLabel,
            haptic: false,
          );
        } else {
          await runtime.resumePlayback();
        }
      case RadioPlaybackStatus.idle:
      case RadioPlaybackStatus.stopped:
        await playStation(
          station,
          scope: tuningStations,
          scopeLabel: tuningLabel,
          haptic: false,
        );
    }
  }

  Future<void> selectPrevious() => _selectAdjacent(-1);
  Future<void> selectNext() => _selectAdjacent(1);

  Future<void> _selectAdjacent(int delta) async {
    final stations = tuningStations;
    if (stations.length < 2) return;
    final currentId = selectedStation?.stationId;
    var index = stations.indexWhere((item) => item.stationId == currentId);
    if (index < 0) index = 0;
    final target = index + delta;
    if (target < 0 || target >= stations.length) return;
    await commitTuningStation(stations[target]);
  }

  bool get canSelectPrevious => selectedTuningIndex > 0;
  bool get canSelectNext {
    final index = selectedTuningIndex;
    return index >= 0 && index < tuningStations.length - 1;
  }

  /// Explicit random-station discovery: `اكتشف إذاعة`.
  ///
  /// Selects uniformly from the current real eligible tuning scope,
  /// excluding the selected station when alternatives exist, and resolves
  /// the station again through the runtime's normal playback activation,
  /// which enforces eligibility, Wi-Fi-only policy, and ownership rules.
  /// One-shot only: no continuous shuffle, background switching, or
  /// advertised shuffle capability.
  Future<bool> discoverRandomStation() async {
    var candidates = tuningStations;
    if (candidates.isEmpty) return false;
    final currentId = selectedStation?.stationId;
    if (candidates.length > 1 && currentId != null) {
      candidates = candidates
          .where((station) => station.stationId != currentId)
          .toList(growable: false);
    }
    if (candidates.isEmpty) return false;
    final station = candidates[Random().nextInt(candidates.length)];
    _notifyHaptic(HapticFeedback.lightImpact);
    return playStation(
      station,
      scope: candidates,
      scopeLabel: 'اكتشاف عشوائي',
      haptic: false,
    );
  }

  /// Restrained haptic feedback for tactile controls, honoring the Radio
  /// haptic setting. Never fires during tuner dragging.
  void _notifyHaptic<T>(Future<T?> Function() feedback) {
    if (!repository.settings.hapticFeedback) return;
    unawaited(feedback());
  }

  /// A bounded rotary-detent tick. Programmatic synchronization never calls
  /// this method, and fast pointer streams cannot queue stale vibrations.
  void requestSelectionHaptic() {
    if (!repository.settings.hapticFeedback) return;
    final now = DateTime.now();
    final previous = _lastSelectionHapticAt;
    if (previous != null && now.difference(previous).inMilliseconds < 72) {
      return;
    }
    _lastSelectionHapticAt = now;
    unawaited(HapticFeedback.selectionClick());
  }

  Future<void> previewVolume(double value) =>
      runtime.applyPreviewVolume(value.clamp(0.0, 1.0).toDouble());

  void _relay() {
    final runtimeId = runtime.selectedStation?.stationId;
    if (runtimeId != null && runtimeId != _lastRuntimeStationId) {
      _lastRuntimeStationId = runtimeId;
      _committedStationId = runtimeId;
      _previewStationId = null;
    }
    notifyListeners();
  }
}
