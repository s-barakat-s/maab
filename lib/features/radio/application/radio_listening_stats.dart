import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/radio/application/radio_media_controller.dart';
import 'package:tasbeh/features/radio/data/radio_listening_stats_store.dart';
import 'package:tasbeh/features/radio/data/radio_repository.dart';
import 'package:tasbeh/features/radio/domain/radio_playback_state.dart';

/// Local-only Radio listening-statistics measurement.
///
/// Counts time only while the shared controller reports confirmed
/// playing + ready: startup, reconnect, buffering, paused, stopped, and
/// failed time is never counted. Intervals are measured with a monotonic
/// stopwatch, deduplicated against repeated identical state events, split
/// across local calendar-day boundaries by the store, and flushed through
/// a serialized versioned record. No network access, no telemetry, no
/// analytics SDK; totals are playback-time estimates, not proof of
/// listening.
class RadioListeningStatsTracker extends ChangeNotifier {
  RadioListeningStatsTracker({
    required RadioMediaController controller,
    required RadioRepository repository,
    required RadioListeningStatsStore store,
    required bool Function() enabled,
  }) : _controller = controller,
       _repository = repository,
       _store = store,
       _enabled = enabled {
    controller.addListener(_onControllerChanged);
  }

  static const _checkpointInterval = Duration(seconds: 60);

  final RadioMediaController _controller;
  final RadioRepository _repository;
  final RadioListeningStatsStore _store;
  final bool Function() _enabled;

  String? _openStationId;
  Stopwatch? _openElapsed;
  DateTime? _openStartedAt;
  Timer? _checkpointTimer;

  /// Stored record snapshot for presentation.
  RadioListeningStatsRecord get record => _store.record;

  /// Resolves once the persisted record has been read.
  Future<void> get loaded => _store.loaded;

  void _onControllerChanged() {
    final state = _controller.playbackState;
    final stationId = state.status == RadioPlaybackStatus.playing
        ? _controller.selectedStation?.stationId
        : null;
    if (stationId == null) {
      _closeInterval();
      return;
    }
    if (_openStationId == stationId) return;
    // Station change closes the previous interval first.
    _closeInterval();
    _openInterval(stationId);
  }

  void _openInterval(String stationId) {
    _openStationId = stationId;
    _openStartedAt = DateTime.now();
    _openElapsed = Stopwatch()..start();
    _checkpointTimer ??= Timer.periodic(_checkpointInterval, (_) {
      // Bounded local checkpoint; never polls the network. Splitting the
      // open interval bounds loss to the checkpoint window.
      final current = _openStationId;
      if (current == null) return;
      _closeInterval();
      _openInterval(current);
    });
  }

  void _closeInterval() {
    final stationId = _openStationId;
    final stopwatch = _openElapsed;
    final startedAt = _openStartedAt;
    _openStationId = null;
    _openElapsed = null;
    _openStartedAt = null;
    _checkpointTimer?.cancel();
    _checkpointTimer = null;
    if (stationId == null || stopwatch == null || startedAt == null) return;
    if (!_enabled()) return;
    final durationMs = stopwatch.elapsed.inMilliseconds;
    if (durationMs <= 0) return;
    final station = _repository.stationById(stationId);
    final reciterCode = station?.reciterCode?.trim();
    // Persistence failures never affect playback.
    unawaited(
      _store
          .addInterval(
            stationId: stationId,
            reciterCode: (reciterCode == null || reciterCode.isEmpty)
                ? null
                : reciterCode,
            start: startedAt,
            end: startedAt.add(Duration(milliseconds: durationMs)),
          )
          .catchError((Object _) => false),
    );
    notifyListeners();
  }

  /// Clears stored totals with confirmation handled by the caller. The
  /// active measurement baseline resets so an interval opened before the
  /// clear never contributes stale time.
  Future<bool> clearStatistics() {
    _closeInterval();
    return _store.clear();
  }

  /// Standard ChangeNotifier disposal: closes the open interval (flushing
  /// its persisted totals), removes the controller listener, and releases
  /// the notifier. Safe for any production lifecycle owner.
  @override
  void dispose() {
    _closeInterval();
    _controller.removeListener(_onControllerChanged);
    super.dispose();
  }
}
