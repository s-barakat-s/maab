import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:tasbeh/features/radio/domain/radio_collection.dart';
import 'package:tasbeh/features/radio/domain/radio_settings.dart';

/// Local user preferences for the Radio feature.
///
/// All state lives under the versioned `radio.*.v1` keys; unrelated
/// preference keys are never touched. Every mutation is serialized so
/// concurrent calls cannot overwrite one another with stale state, and
/// every read recovers safely from malformed persisted data.
class RadioPreferencesStore {
  RadioPreferencesStore();

  static const String favoritesKey = 'radio.favorites.v1';
  static const String recentKey = 'radio.recent.v1';
  static const String lastStationKey = 'radio.last_station.v1';
  static const String collectionsKey = 'radio.collections.v1';
  static const String presetsKey = 'radio.presets.v1';
  static const String displayModesKey = 'radio.display_modes.v1';
  static const String settingsKey = 'radio.settings.v1';

  /// The vintage cabinet owns exactly five assignable preset slots.
  static const int presetSlotCount = 5;

  /// Maximum number of retained recently played stations.
  static const int maximumRecentStations = 20;

  Future<void> _mutationQueue = Future<void>.value();

  Future<T> _serialized<T>(Future<T> Function() action) {
    final operation = _mutationQueue.then((_) => action());
    _mutationQueue = operation.then<void>(
      (Object? _) {},
      onError: (Object _) {},
    );
    return operation;
  }

  // ----------------------------------------------------------------- reads

  /// Ordered unique favorite station IDs.
  Future<List<String>> favorites() async {
    final storage = await SharedPreferences.getInstance();
    return List.unmodifiable(
      _orderedUnique(storage.getStringList(favoritesKey)),
    );
  }

  /// Recently played station IDs, newest first, unique, capped at
  /// [maximumRecentStations] on write.
  Future<List<String>> recentStationIds() async {
    final storage = await SharedPreferences.getInstance();
    return List.unmodifiable(_orderedUnique(storage.getStringList(recentKey)));
  }

  Future<String?> lastStationId() async {
    final value = (await SharedPreferences.getInstance()).getString(
      lastStationKey,
    );
    return (value == null || value.isEmpty) ? null : value;
  }

  /// Personal collections with malformed entries skipped.
  Future<List<RadioCollection>> collections() async {
    final storage = await SharedPreferences.getInstance();
    return List.unmodifiable(await _storedCollections(storage));
  }

  /// Five ordered nullable favorite-station references.
  ///
  /// Malformed, duplicated, and no-longer-favorite references are reconciled
  /// to empty slots. Unavailable favorites remain intact because reconciliation
  /// intentionally uses saved favorite identity rather than catalog presence.
  Future<List<String?>> presets() => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final favorites = _orderedUnique(
      storage.getStringList(favoritesKey),
    ).toSet();
    final stored = _storedPresets(storage);
    final reconciled = _reconcilePresets(stored, favorites);
    if (!_sameNullableStrings(stored, reconciled)) {
      await _persistPresets(storage, reconciled);
    }
    return List<String?>.unmodifiable(reconciled);
  });

  Future<String?> displayMode(String scope) async {
    final storage = await SharedPreferences.getInstance();
    return _storedDisplayModes(storage)[scope];
  }

  // -------------------------------------------------------------- settings

  /// Reads the versioned Radio settings record.
  ///
  /// Malformed values fall back field-by-field to the approved defaults;
  /// favorites, history, presets, and collections are never touched.
  Future<RadioSettings> settings() async {
    final storage = await SharedPreferences.getInstance();
    final raw = storage.getString(settingsKey);
    if (raw == null) return RadioSettings.defaults;
    final Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on Object {
      return RadioSettings.defaults;
    }
    if (decoded is! Map<String, dynamic>) return RadioSettings.defaults;
    return RadioSettings(
      wifiOnlyPlayback: _readBool(decoded, 'wifiOnly'),
      hapticFeedback: _readBool(decoded, 'haptic', fallback: true),
      sleepFadeOutDefault: _readBool(decoded, 'sleepFadeOut'),
      volume: _readVolume(decoded['volume']),
      listeningStatsEnabled: _readBool(
        decoded,
        'listeningStats',
        fallback: true,
      ),
    );
  }

  /// Validates and persists [settings] under the serialized mutation
  /// strategy; the volume is clamped into the 0.0–1.0 Radio range.
  Future<void> updateSettings(RadioSettings settings) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    await storage.setString(settingsKey, jsonEncode(<String, Object>{
      'version': 1,
      'wifiOnly': settings.wifiOnlyPlayback,
      'haptic': settings.hapticFeedback,
      'sleepFadeOut': settings.sleepFadeOutDefault,
      'volume': settings.volume.clamp(0.0, 1.0),
      'listeningStats': settings.listeningStatsEnabled,
    }));
  });

  static bool _readBool(
    Map<String, dynamic> decoded,
    String key, {
    bool fallback = false,
  }) {
    final value = decoded[key];
    return value is bool ? value : fallback;
  }

  static double _readVolume(Object? value) {
    if (value is! num) return RadioSettings.defaults.volume;
    final volume = value.toDouble();
    if (!volume.isFinite) return RadioSettings.defaults.volume;
    return volume.clamp(0.0, 1.0);
  }

  // ------------------------------------------------------------- favorites

  /// Appends [stationId] to the favorites when it is not present.
  Future<List<String>> addFavorite(String stationId) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final current = _orderedUnique(storage.getStringList(favoritesKey));
    if (current.contains(stationId)) {
      return List.unmodifiable(current);
    }
    current.add(stationId);
    await storage.setStringList(favoritesKey, current);
    return List.unmodifiable(current);
  });

  Future<List<String>> removeFavorite(String stationId) =>
      _serialized(() async {
        final storage = await SharedPreferences.getInstance();
        final current = _orderedUnique(storage.getStringList(favoritesKey))
          ..removeWhere((id) => id == stationId);
        await storage.setStringList(favoritesKey, current);
        await _clearPresetReference(storage, stationId);
        return List.unmodifiable(current);
      });

  /// Toggles [stationId] and returns the resulting favorite IDs.
  Future<List<String>> toggleFavorite(String stationId) =>
      _serialized(() async {
        final storage = await SharedPreferences.getInstance();
        final current = _orderedUnique(storage.getStringList(favoritesKey));
        if (current.contains(stationId)) {
          current.removeWhere((id) => id == stationId);
          await _clearPresetReference(storage, stationId);
        } else {
          current.add(stationId);
        }
        await storage.setStringList(favoritesKey, current);
        return List.unmodifiable(current);
      });

  // --------------------------------------------------------------- presets

  Future<List<String?>> assignPreset({
    required int slotIndex,
    required String stationId,
  }) => _serialized(() async {
    _requirePresetIndex(slotIndex);
    final storage = await SharedPreferences.getInstance();
    final favorites = _orderedUnique(storage.getStringList(favoritesKey));
    if (!favorites.contains(stationId)) {
      throw ArgumentError('Radio presets may reference favorites only.');
    }
    final current = _reconcilePresets(
      _storedPresets(storage),
      favorites.toSet(),
    );
    for (var index = 0; index < current.length; index++) {
      if (current[index] == stationId) current[index] = null;
    }
    current[slotIndex] = stationId;
    await _persistPresets(storage, current);
    return List<String?>.unmodifiable(current);
  });

  Future<List<String?>> clearPreset(int slotIndex) => _serialized(() async {
    _requirePresetIndex(slotIndex);
    final storage = await SharedPreferences.getInstance();
    final current = _storedPresets(storage);
    current[slotIndex] = null;
    await _persistPresets(storage, current);
    return List<String?>.unmodifiable(current);
  });

  /// Moves an assigned preset from [oldIndex] to the reordered position
  /// described by [newIndex] (ReorderableListView convention). Unassigned
  /// slots move along like empty physical buttons.
  Future<List<String?>> reorderPresets(
    int oldIndex,
    int newIndex,
  ) => _serialized(() async {
    _requirePresetIndex(oldIndex);
    if (newIndex > oldIndex) newIndex--;
    if (newIndex < 0 || newIndex >= presetSlotCount) {
      throw RangeError.range(newIndex, 0, presetSlotCount - 1, 'newIndex');
    }
    if (newIndex == oldIndex) {
      final storage = await SharedPreferences.getInstance();
      return List<String?>.unmodifiable(_storedPresets(storage));
    }
    final storage = await SharedPreferences.getInstance();
    final current = List<String?>.of(_storedPresets(storage));
    final moved = current.removeAt(oldIndex);
    current.insert(newIndex, moved);
    await _persistPresets(storage, current);
    return List<String?>.unmodifiable(current);
  });

  Future<void> setDisplayMode({required String scope, required String mode}) =>
      _serialized(() async {
        if (scope.trim().isEmpty) {
          throw ArgumentError('Display scope is empty.');
        }
        if (mode != 'list' && mode != 'grid') {
          throw ArgumentError('Unsupported Radio display mode: $mode');
        }
        final storage = await SharedPreferences.getInstance();
        final modes = _storedDisplayModes(storage)..[scope] = mode;
        await storage.setString(displayModesKey, jsonEncode(modes));
      });

  /// Saves a new ordering for the existing favorites.
  ///
  /// [orderedIds] must be a pure reordering of the stored favorites.
  Future<List<String>> reorderFavorites(List<String> orderedIds) =>
      _serialized(() async {
        final storage = await SharedPreferences.getInstance();
        final current = _orderedUnique(storage.getStringList(favoritesKey));
        _requirePermutation(current, orderedIds, 'favorites');
        await storage.setStringList(favoritesKey, List.of(orderedIds));
        return List.unmodifiable(orderedIds);
      });

  // -------------------------------------------------- playback + history

  /// Records one successful playback: the station moves to the front of
  /// the recent history and becomes the last station.
  ///
  /// Only the future playback controller may call this; it is never used
  /// during catalog loading, search, or station selection.
  Future<List<String>> recordSuccessfulPlayback(String stationId) =>
      _serialized(() async {
        final storage = await SharedPreferences.getInstance();
        final recent = _orderedUnique(storage.getStringList(recentKey))
          ..removeWhere((id) => id == stationId);
        recent.insert(0, stationId);
        final trimmed = recent.take(maximumRecentStations).toList();
        await storage.setStringList(recentKey, trimmed);
        await storage.setString(lastStationKey, stationId);
        return List.unmodifiable(trimmed);
      });

  /// Clears the listening history and the last station together.
  /// Favorites and collections are untouched.
  Future<void> clearHistory() => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    await storage.remove(recentKey);
    await storage.remove(lastStationKey);
  });

  // ----------------------------------------------------------- collections

  Future<List<RadioCollection>> createCollection({required String name}) =>
      _serialized(() async {
        final trimmed = name.trim();
        if (trimmed.isEmpty) {
          throw ArgumentError('A collection name must not be empty.');
        }
        final storage = await SharedPreferences.getInstance();
        final current = await _storedCollections(storage);
        final created = RadioCollection(
          id: 'radio_collection_${DateTime.now().microsecondsSinceEpoch}',
          name: trimmed,
          stationIds: const [],
        );
        final updated = [...current, created];
        await _persistCollections(storage, updated);
        return List.unmodifiable(updated);
      });

  Future<List<RadioCollection>> renameCollection({
    required String collectionId,
    required String name,
  }) => _serialized(() async {
    final trimmed = name.trim();
    if (trimmed.isEmpty) {
      throw ArgumentError('A collection name must not be empty.');
    }
    final storage = await SharedPreferences.getInstance();
    final current = await _storedCollections(storage);
    final index = current.indexWhere((item) => item.id == collectionId);
    if (index < 0) {
      throw ArgumentError('Unknown radio collection: $collectionId');
    }
    final updated = [...current]
      ..[index] = current[index].copyWith(name: trimmed);
    await _persistCollections(storage, updated);
    return List.unmodifiable(updated);
  });

  Future<List<RadioCollection>> deleteCollection({
    required String collectionId,
  }) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final current = await _storedCollections(storage);
    current.removeWhere((item) => item.id == collectionId);
    await _persistCollections(storage, current);
    return List.unmodifiable(current);
  });

  Future<List<RadioCollection>> addStationToCollection({
    required String collectionId,
    required String stationId,
  }) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final current = await _storedCollections(storage);
    final index = current.indexWhere((item) => item.id == collectionId);
    if (index < 0) {
      throw ArgumentError('Unknown radio collection: $collectionId');
    }
    final stationIds = _orderedUnique(current[index].stationIds);
    if (!stationIds.contains(stationId)) {
      stationIds.add(stationId);
    }
    final updated = [...current]
      ..[index] = current[index].copyWith(stationIds: stationIds);
    await _persistCollections(storage, updated);
    return List.unmodifiable(updated);
  });

  Future<List<RadioCollection>> removeStationFromCollection({
    required String collectionId,
    required String stationId,
  }) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final current = await _storedCollections(storage);
    final index = current.indexWhere((item) => item.id == collectionId);
    if (index < 0) {
      throw ArgumentError('Unknown radio collection: $collectionId');
    }
    final stationIds = _orderedUnique(current[index].stationIds)
      ..removeWhere((id) => id == stationId);
    final updated = [...current]
      ..[index] = current[index].copyWith(stationIds: stationIds);
    await _persistCollections(storage, updated);
    return List.unmodifiable(updated);
  });

  Future<List<RadioCollection>> reorderCollectionStations({
    required String collectionId,
    required List<String> orderedStationIds,
  }) => _serialized(() async {
    final storage = await SharedPreferences.getInstance();
    final current = await _storedCollections(storage);
    final index = current.indexWhere((item) => item.id == collectionId);
    if (index < 0) {
      throw ArgumentError('Unknown radio collection: $collectionId');
    }
    _requirePermutation(
      _orderedUnique(current[index].stationIds),
      orderedStationIds,
      'collection stations',
    );
    final updated = [...current]
      ..[index] = current[index].copyWith(
        stationIds: List.of(orderedStationIds),
      );
    await _persistCollections(storage, updated);
    return List.unmodifiable(updated);
  });

  // --------------------------------------------------------------- helpers

  static List<String> _orderedUnique(List<String>? stored) {
    final result = <String>[];
    if (stored == null) return result;
    for (final id in stored) {
      if (id.isEmpty || result.contains(id)) continue;
      result.add(id);
    }
    return result;
  }

  static void _requirePresetIndex(int index) {
    if (index < 0 || index >= presetSlotCount) {
      throw RangeError.range(index, 0, presetSlotCount - 1, 'slotIndex');
    }
  }

  List<String?> _storedPresets(SharedPreferences storage) {
    final result = List<String?>.filled(presetSlotCount, null);
    try {
      final raw = storage.getString(presetsKey);
      if (raw == null) return result;
      final decoded = jsonDecode(raw);
      if (decoded is! List<dynamic>) return result;
      for (
        var index = 0;
        index < decoded.length && index < presetSlotCount;
        index++
      ) {
        final value = decoded[index];
        if (value is String && value.isNotEmpty) result[index] = value;
      }
    } on Object {
      // Invalid saved data recovers to empty slots.
    }
    return result;
  }

  static List<String?> _reconcilePresets(
    List<String?> stored,
    Set<String> favorites,
  ) {
    final result = List<String?>.filled(presetSlotCount, null);
    final seen = <String>{};
    for (var index = 0; index < presetSlotCount; index++) {
      final id = index < stored.length ? stored[index] : null;
      if (id == null || !favorites.contains(id) || !seen.add(id)) continue;
      result[index] = id;
    }
    return result;
  }

  static bool _sameNullableStrings(List<String?> a, List<String?> b) {
    if (a.length != b.length) return false;
    for (var index = 0; index < a.length; index++) {
      if (a[index] != b[index]) return false;
    }
    return true;
  }

  Future<void> _clearPresetReference(
    SharedPreferences storage,
    String stationId,
  ) async {
    final current = _storedPresets(storage);
    var changed = false;
    for (var index = 0; index < current.length; index++) {
      if (current[index] == stationId) {
        current[index] = null;
        changed = true;
      }
    }
    if (changed) await _persistPresets(storage, current);
  }

  Future<void> _persistPresets(
    SharedPreferences storage,
    List<String?> presets,
  ) async {
    await storage.setString(presetsKey, jsonEncode(presets));
  }

  Map<String, String> _storedDisplayModes(SharedPreferences storage) {
    try {
      final raw = storage.getString(displayModesKey);
      if (raw == null) return <String, String>{};
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return <String, String>{};
      return {
        for (final entry in decoded.entries)
          if (entry.value == 'list' || entry.value == 'grid')
            entry.key: entry.value as String,
      };
    } on Object {
      return <String, String>{};
    }
  }

  static void _requirePermutation(
    List<String> current,
    List<String> requested,
    String scope,
  ) {
    if (requested.length != current.length) {
      throw ArgumentError('Reordered $scope must keep the same station count.');
    }
    final remaining = current.toSet();
    for (final id in requested) {
      if (!remaining.remove(id)) {
        throw ArgumentError(
          'Reordered $scope contains an unknown or duplicated station: $id',
        );
      }
    }
  }

  Future<List<RadioCollection>> _storedCollections(
    SharedPreferences storage,
  ) async {
    final stored = storage.getStringList(collectionsKey) ?? const <String>[];
    final result = <RadioCollection>[];
    final seenCollectionIds = <String>{};
    for (final value in stored) {
      try {
        final decoded = jsonDecode(value);
        if (decoded is! Map<String, dynamic>) continue;
        final collection = RadioCollection.fromJson(decoded);
        if (collection.id.isEmpty || collection.name.isEmpty) continue;
        if (!seenCollectionIds.add(collection.id)) continue;
        result.add(
          collection.copyWith(
            stationIds: _orderedUnique(collection.stationIds),
          ),
        );
      } on Object {
        // Malformed entries are skipped; recovery never blocks reads.
      }
    }
    return result;
  }

  Future<void> _persistCollections(
    SharedPreferences storage,
    List<RadioCollection> collections,
  ) async {
    await storage.setStringList(
      collectionsKey,
      collections.map((item) => jsonEncode(item.toJson())).toList(),
    );
  }
}
