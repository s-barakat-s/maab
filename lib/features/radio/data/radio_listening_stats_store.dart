import 'dart:async';
import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Immutable local listening-statistics record.
///
/// Durations are confirmed-playback estimates in milliseconds, never proof
/// that the user was physically listening. Station keys are stable station
/// IDs, reciter keys are verified catalog reciter codes, and day keys are
/// local `yyyy-mm-dd` calendar dates.
class RadioListeningStatsRecord {
  const RadioListeningStatsRecord({
    this.totalMs = 0,
    this.stationMs = const {},
    this.reciterMs = const {},
    this.dayMs = const {},
  });

  static const RadioListeningStatsRecord empty = RadioListeningStatsRecord();

  final int totalMs;
  final Map<String, int> stationMs;
  final Map<String, int> reciterMs;
  final Map<String, int> dayMs;

  bool get isEmpty => totalMs <= 0;
}

/// Versioned local persistence for Radio listening statistics.
///
/// `radio.listening_stats.v1` only: clearing statistics never touches
/// favorites, presets, collections, or recent history. Every write is
/// serialized; persistence failures are surfaced to the caller as a
/// returned `false` and never crash playback. Malformed records load as
/// empty and are overwritten on the next successful write.
class RadioListeningStatsStore {
  RadioListeningStatsStore() {
    unawaited(_load());
  }

  static const String statsKey = 'radio.listening_stats.v1';

  /// Most recent 90 local calendar days retained in the day totals.
  static const int retainedDayCount = 90;

  RadioListeningStatsRecord _record = RadioListeningStatsRecord.empty;
  Future<void>? _loadFuture;
  bool _loaded = false;
  Future<void> _mutationQueue = Future<void>.value();

  RadioListeningStatsRecord get record => _record;

  /// Completes when the stored record has been read (or recovery finished).
  Future<void> get loaded => _loadFuture ?? Future<void>.value();

  Future<void> _load() {
    final pending = _loadFuture;
    if (pending != null) return pending;
    final operation = _loadRecord();
    _loadFuture = operation;
    return operation;
  }

  Future<void> _loadRecord() async {
    try {
      final storage = await SharedPreferences.getInstance();
      final raw = storage.getString(statsKey);
      if (raw == null) {
        _record = RadioListeningStatsRecord.empty;
        _loaded = true;
        return;
      }
      final Object? decoded;
      try {
        decoded = jsonDecode(raw);
      } on Object {
        _record = RadioListeningStatsRecord.empty;
        _loaded = true;
        return;
      }
      if (decoded is! Map<String, dynamic>) {
        _record = RadioListeningStatsRecord.empty;
        _loaded = true;
        return;
      }
      _record = RadioListeningStatsRecord(
        totalMs: _readMs(decoded['totalMs']),
        stationMs: _readMsMap(decoded['stations']),
        reciterMs: _readMsMap(decoded['reciters']),
        dayMs: _pruneDays(_readMsMap(decoded['days'])),
      );
    } on Object {
      // Malformed or unavailable storage: statistics start empty.
      _record = RadioListeningStatsRecord.empty;
    }
    _loaded = true;
  }

  /// Adds one confirmed-playback interval, splitting it across local
  /// calendar-day boundaries (local midnights, never assumed 24-hour
  /// days). Returns whether the write succeeded; failures never throw.
  Future<bool> addInterval({
    required String stationId,
    String? reciterCode,
    required DateTime start,
    required DateTime end,
  }) => _serialized(() async {
    if (!_loaded) await _load();
    final durationMs = end.difference(start).inMilliseconds;
    if (durationMs <= 0) return true;
    final stations = {..._record.stationMs};
    stations[stationId] = (stations[stationId] ?? 0) + durationMs;
    final reciters = {..._record.reciterMs};
    final code = reciterCode?.trim() ?? '';
    if (code.isNotEmpty) {
      reciters[code] = (reciters[code] ?? 0) + durationMs;
    }
    final days = {..._record.dayMs};
    var cursor = start;
    while (cursor.isBefore(end)) {
      // Local midnight step: DST-aware, never a fixed 24-hour assumption.
      final nextMidnight = DateTime(cursor.year, cursor.month, cursor.day + 1);
      final segmentEnd = nextMidnight.isBefore(end) ? nextMidnight : end;
      final key = _dayKey(cursor);
      days[key] = (days[key] ?? 0) + segmentEnd.difference(cursor).inMilliseconds;
      cursor = segmentEnd;
    }
    _record = RadioListeningStatsRecord(
      totalMs: _record.totalMs + durationMs,
      stationMs: stations,
      reciterMs: reciters,
      dayMs: _pruneDays(days),
    );
    return _persist();
  });

  /// Clears all stored totals. The active measurement baseline is reset
  /// separately by the tracker.
  Future<bool> clear() => _serialized(() async {
    if (!_loaded) await _load();
    _record = RadioListeningStatsRecord.empty;
    return _persist();
  });

  Future<bool> _persist() async {
    try {
      final storage = await SharedPreferences.getInstance();
      await storage.setString(statsKey, jsonEncode(<String, Object>{
        'version': 1,
        'totalMs': _record.totalMs,
        'stations': _record.stationMs,
        'reciters': _record.reciterMs,
        'days': _record.dayMs,
      }));
      return true;
    } on Object {
      return false;
    }
  }

  Future<T> _serialized<T>(Future<T> Function() action) {
    final operation = _mutationQueue.then((_) => action());
    _mutationQueue = operation.then<void>(
      (Object? _) {},
      onError: (Object _) {},
    );
    return operation;
  }

  static int _readMs(Object? value) =>
      value is int && value > 0 ? value : 0;

  static Map<String, int> _readMsMap(Object? value) {
    if (value is! Map<String, dynamic>) return const {};
    final result = <String, int>{};
    for (final entry in value.entries) {
      final ms = _readMs(entry.value);
      if (ms > 0 && entry.key.trim().isNotEmpty) result[entry.key] = ms;
    }
    return result;
  }

  static Map<String, int> _pruneDays(Map<String, int> days) {
    if (days.length <= retainedDayCount) return days;
    final keys = days.keys.toList(growable: false)..sort();
    final pruned = <String, int>{};
    for (final key in keys.skip(keys.length - retainedDayCount)) {
      pruned[key] = days[key]!;
    }
    return pruned;
  }

  static String _dayKey(DateTime local) =>
      '${local.year.toString().padLeft(4, '0')}-'
      '${local.month.toString().padLeft(2, '0')}-'
      '${local.day.toString().padLeft(2, '0')}';
}
