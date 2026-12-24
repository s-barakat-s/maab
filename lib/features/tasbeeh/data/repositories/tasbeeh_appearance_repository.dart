import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

enum TasbeehBeadStyle {
  emerald('زمرد'),
  amber('كهرمان'),
  agate('عقيق'),
  lapis('لازورد'),
  pearl('لؤلؤ'),
  onyx('أونكس');

  const TasbeehBeadStyle(this.label);
  final String label;
}

/// Presentation preferences only: never writes counters, activity or Wird data.
class TasbeehAppearanceRepository extends ChangeNotifier {
  TasbeehAppearanceRepository();
  static final instance = TasbeehAppearanceRepository();
  static const storageKey = 'tasbeeh.appearance.v1';

  TasbeehBeadStyle style = TasbeehBeadStyle.emerald;
  int beadCount = 33;
  Map<String, int> _goals = {};
  Future<void>? _initialization;
  bool _loaded = false;
  Future<void>? _writes;

  int? goalFor(String phraseId) => _goals[phraseId];

  Future<void> initialize() =>
      _loaded ? SynchronousFuture<void>(null) : _initialization ??= _load();

  Future<void> reload() => _load();

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.reload();
    final encoded = prefs.getString(storageKey);
    if (encoded != null) {
      try {
        final json = jsonDecode(encoded) as Map<String, dynamic>;
        style = TasbeehBeadStyle.values.firstWhere(
          (value) => value.name == json['style'],
          orElse: () => TasbeehBeadStyle.emerald,
        );
        beadCount = [33, 99, 100].contains(json['beadCount'])
            ? json['beadCount'] as int
            : 33;
        final goals = json['goals'];
        if (goals is Map) {
          _goals = {
            for (final entry in goals.entries)
              if (entry.value is int && (entry.value as int) > 0)
                entry.key.toString(): entry.value as int,
          };
        }
      } on Object {
        // Invalid visual preferences never prevent access to existing progress.
      }
    }
    _loaded = true;
    notifyListeners();
  }

  Future<void> setAppearance(TasbeehBeadStyle nextStyle, int count) async {
    if (!_loaded) await initialize();
    if (![33, 99, 100].contains(count)) throw ArgumentError.value(count);
    style = nextStyle;
    beadCount = count;
    await _save();
  }

  Future<void> setGoal(String phraseId, int? goal) async {
    if (!_loaded) await initialize();
    if (goal != null && goal <= 0) throw ArgumentError.value(goal);
    _goals = {..._goals};
    if (goal == null) {
      _goals.remove(phraseId);
    } else {
      _goals[phraseId] = goal;
    }
    await _save();
  }

  Future<void> _save() {
    final encoded = jsonEncode({
      'style': style.name,
      'beadCount': beadCount,
      'goals': _goals,
    });
    notifyListeners();
    final pending = _writes;
    final operation = pending == null
        ? _persist(encoded)
        : pending.then(
            (_) => _persist(encoded),
            onError: (Object _, StackTrace _) => _persist(encoded),
          );
    late final Future<void> write;
    write = operation.then<void>(
      (_) {
        if (identical(_writes, write)) _writes = null;
      },
      onError: (Object error, StackTrace trace) {
        if (identical(_writes, write)) _writes = null;
        Error.throwWithStackTrace(error, trace);
      },
    );
    _writes = write;
    return write;
  }

  Future<void> _persist(String encoded) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(storageKey, encoded);
  }
}
