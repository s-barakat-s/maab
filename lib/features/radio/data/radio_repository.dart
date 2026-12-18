import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/radio/data/country_stations.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_api.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_parser.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_store.dart';
import 'package:tasbeh/features/radio/data/radio_preferences_store.dart';
import 'package:tasbeh/features/radio/domain/radio_catalog.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_collection.dart';
import 'package:tasbeh/features/radio/domain/radio_settings.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

enum RadioInitializationState { notStarted, inProgress, complete, failed }

enum RadioCatalogRefreshState { idle, refreshing }

/// One recorded catalog refresh failure.
class RadioRefreshFailure {
  const RadioRefreshFailure({required this.message, required this.at});

  final String message;
  final DateTime at;
}

/// Local-first Radio data repository.
///
/// Owns the bundled validated seed, the local cache envelope, user
/// preferences, and the bounded catalog refresh policy. Construction and
/// [initialize] never touch the network; the repository is not initialized
/// from application bootstrap in R2.
class RadioRepository extends ChangeNotifier {
  RadioRepository({
    RadioCatalogApi? catalogApi,
    RadioCatalogStore? catalogStore,
    RadioPreferencesStore? preferencesStore,
    RadioCatalogParser? catalogParser,
    AssetBundle? assetBundle,
    this.refreshInterval = const Duration(hours: 24),
  }) : _catalogApi = catalogApi ?? const RadioCatalogApi(),
       _catalogStore = catalogStore ?? RadioCatalogStore(),
       _preferences = preferencesStore ?? RadioPreferencesStore(),
       _parser = catalogParser ?? const RadioCatalogParser(),
       _bundle = assetBundle;

  /// Bundled validated MP3Quran V4 catalog seed.
  static const String seedAssetPath = 'assets/data/radio/catalog_v1.json';

  final RadioCatalogApi _catalogApi;
  final RadioCatalogStore _catalogStore;
  final RadioPreferencesStore _preferences;
  final RadioCatalogParser _parser;
  final AssetBundle? _bundle;

  /// Elapsed time after which a normal refresh is permitted.
  final Duration refreshInterval;

  RadioInitializationState _initializationState =
      RadioInitializationState.notStarted;
  String? _initializationFailure;
  Future<void>? _initialization;

  RadioCatalogRefreshState _refreshState = RadioCatalogRefreshState.idle;
  RadioRefreshFailure? _refreshFailure;
  Future<void>? _refreshInFlight;

  RadioCatalog? _seedCatalog;
  String _seedRawJson = '';
  Map<int, _SeedApproval> _seedApprovals = const {};

  RadioCatalog? _activeCatalog;
  String? _activeRawJson;
  String? _activeEtag;
  DateTime? _lastSuccessfulRefreshAt;
  int _eligibleCount = 0;
  int _excludedCount = 0;
  int _pendingCount = 0;

  List<String> _favoriteStationIds = const [];
  List<String?> _presetStationIds = List<String?>.filled(
    RadioPreferencesStore.presetSlotCount,
    null,
    growable: false,
  );
  List<String> _recentStationIds = const [];
  String? _lastStationId;
  List<RadioCollection> _collections = const [];

  // ------------------------------------------------------------------ views

  RadioInitializationState get initializationState => _initializationState;

  /// Diagnostic message when [initializationState] is failed.
  String? get initializationFailure => _initializationFailure;

  RadioCatalogRefreshState get refreshState => _refreshState;

  RadioRefreshFailure? get refreshFailure => _refreshFailure;

  DateTime? get lastSuccessfulRefreshAt => _lastSuccessfulRefreshAt;

  /// Catalogue version of the active catalog; 0 before initialization.
  int get catalogueVersion => _activeCatalog?.catalogueVersion ?? 0;

  /// Number of records in the bundled seed approval set.
  int get seedStationCount => _seedCatalog?.stationCount ?? 0;

  /// Diagnostics for future tooling: admitted station count.
  int get eligibleStationCount => _eligibleCount;

  /// Diagnostics for future tooling: records failing the fixed rules.
  int get excludedStationCount => _excludedCount;

  /// Diagnostics for future tooling: records awaiting seed approval.
  int get pendingStationCount => _pendingCount;

  /// Stations admitted to discovery, in deterministic catalog order.
  List<RadioStation> get eligibleStations =>
      _activeCatalog?.eligibleStations ?? const <RadioStation>[];

  /// Eligible station counts per internal category.
  Map<RadioCategory, int> get categoryCounts =>
      _activeCatalog?.eligibleCategoryCounts ?? const <RadioCategory, int>{};

  /// Playback-facing lookup by stable station identity.
  ///
  /// Ineligible and unavailable records are never returned; their saved
  /// user references remain intact in the preference views.
  RadioStation? stationById(String stationId) {
    final station = _activeCatalog?.stationById(stationId);
    if (station == null || !station.isEligible) return null;
    return station;
  }

  /// Playback-facing lookup by the provider's numeric station ID.
  RadioStation? stationByProviderId(int providerStationId) {
    final station = _activeCatalog?.stationByProviderId(providerStationId);
    if (station == null || !station.isEligible) return null;
    return station;
  }

  /// Eligible stations grouped under their real, nonempty provider
  /// reciter code.
  ///
  /// Stations sharing a display name are never merged and no placeholder
  /// reciter identifiers are created; group order follows catalog order.
  Map<String, List<RadioStation>> get stationsByReciterCode {
    final groups = <String, List<RadioStation>>{};
    for (final station in eligibleStations) {
      final reciterCode = station.reciterCode;
      if (reciterCode == null || reciterCode.isEmpty) continue;
      groups.putIfAbsent(reciterCode, () => <RadioStation>[]).add(station);
    }
    final frozen = <String, List<RadioStation>>{
      for (final entry in groups.entries)
        entry.key: List.unmodifiable(entry.value),
    };
    return Map.unmodifiable(frozen);
  }

  /// Saved favorite station IDs, including references to stations that are
  /// currently unavailable.
  List<String> get favoriteStationIds => List.unmodifiable(_favoriteStationIds);

  /// Favorites resolved to currently eligible stations, in saved order.
  List<RadioStation> get favoriteStations =>
      _resolveStations(_favoriteStationIds);

  /// Five ordered nullable favorite references used by the physical preset
  /// bank. References may temporarily resolve to no eligible station.
  List<String?> get presetStationIds => List.unmodifiable(_presetStationIds);

  /// Saved recently played station IDs, newest first.
  List<String> get recentStationIds => List.unmodifiable(_recentStationIds);

  /// Recent stations resolved to currently eligible ones, newest first.
  List<RadioStation> get recentStations => _resolveStations(_recentStationIds);

  String? get lastStationId => _lastStationId;

  RadioStation? get lastStation =>
      _lastStationId == null ? null : stationById(_lastStationId!);

  List<RadioCollection> get collections => List.unmodifiable(_collections);

  /// Versioned Radio feature settings; defaults until initialization
  /// completes.
  RadioSettings get settings => _settings;
  RadioSettings _settings = RadioSettings.defaults;

  /// Validates and persists updated feature settings. Persistence failures
  /// never affect playback; the in-memory value updates first so policy
  /// checks see the user's intent immediately.
  Future<void> updateSettings(RadioSettings value) async {
    _settings = value;
    notifyListeners();
    try {
      await _preferences.updateSettings(value);
    } on Object {
      // Pure unit environments may lack a preferences binding; the
      // in-memory setting stays authoritative for this session.
    }
  }

  // --------------------------------------------------------- initialization

  /// Local-only initialization.
  ///
  /// Repeated calls share one operation; on failure the cached operation
  /// is cleared so a later call can retry. No network access happens
  /// here.
  Future<void> initialize() {
    final pending = _initialization;
    if (pending != null) return pending;
    final operation = _initialize();
    _initialization = operation;
    return operation;
  }

  Future<void> _initialize() async {
    _initializationState = RadioInitializationState.inProgress;
    _initializationFailure = null;
    notifyListeners();
    try {
      // 1. Load and validate the bundled seed.
      final bundle = _bundle ?? rootBundle;
      _seedRawJson = await bundle.loadString(seedAssetPath);
      final seedCatalog = _parser.parse(_seedRawJson);
      _seedCatalog = seedCatalog;
      _seedApprovals = {
        for (final station in seedCatalog.stations)
          station.providerStationId: _SeedApproval(
            streamUri: station.streamUri,
            reciterId: station.reciterId,
            recitationId: station.recitationId,
          ),
      };

      // 2. Load and validate the local cache when compatible; the seed is
      //    the fallback for missing, corrupt, or rolled-back caches.
      var activeCatalog = seedCatalog;
      var activeRawJson = _seedRawJson;
      String? activeEtag;
      DateTime? refreshedAt;
      final envelope = await _catalogStore.readEnvelope();
      if (envelope != null &&
          envelope.catalogueVersion >= seedCatalog.catalogueVersion) {
        try {
          activeCatalog = _parser.parse(envelope.rawResponse);
          activeRawJson = envelope.rawResponse;
          activeEtag = envelope.etag;
          refreshedAt = envelope.lastRefreshedAtUtc;
        } on Object {
          // Corrupt cache content: fall back to the bundled seed.
        }
      }

      // 3. Load local user preferences.
      _favoriteStationIds = await _preferences.favorites();
      _presetStationIds = await _preferences.presets();
      _recentStationIds = await _preferences.recentStationIds();
      _lastStationId = await _preferences.lastStationId();
      _collections = await _preferences.collections();
      _settings = await _preferences.settings();

      _adoptCatalog(
        activeCatalog,
        activeRawJson: activeRawJson,
        activeEtag: activeEtag,
        refreshedAt: refreshedAt,
      );
      _initializationState = RadioInitializationState.complete;
      notifyListeners();
    } on Object catch (error) {
      _initializationState = RadioInitializationState.failed;
      _initializationFailure = 'Radio catalog initialization failed: $error';
      _initialization = null;
      notifyListeners();
      rethrow;
    }
  }

  // ---------------------------------------------------------------- refresh

  /// Refreshes the catalog when the last successful refresh is older than
  /// [refreshInterval]. A never-refreshed catalog counts as stale.
  Future<void> refreshIfStale() => refresh(force: false);

  /// Refreshes the catalog from the approved endpoint.
  ///
  /// [force] bypasses the staleness window. Concurrent calls share one
  /// in-flight operation, and no refresh is performed during local
  /// initialization. Failures are recorded in [refreshFailure] and never
  /// disturb the active catalog.
  Future<void> refresh({bool force = false}) async {
    await initialize();
    if (!force && !_isStale()) return;
    final inFlight = _refreshInFlight;
    if (inFlight != null) return inFlight;
    final operation = _performRefresh();
    _refreshInFlight = operation;
    return operation.whenComplete(() {
      if (identical(_refreshInFlight, operation)) {
        _refreshInFlight = null;
      }
    });
  }

  bool _isStale() {
    final last = _lastSuccessfulRefreshAt;
    if (last == null) return true;
    return DateTime.now().toUtc().difference(last) >= refreshInterval;
  }

  Future<void> _performRefresh() async {
    _refreshState = RadioCatalogRefreshState.refreshing;
    _refreshFailure = null;
    notifyListeners();
    try {
      final activeCatalog = _activeCatalog;
      final activeRawJson = _activeRawJson;
      if (activeCatalog == null || activeRawJson == null) {
        throw StateError('The radio catalog was never initialized.');
      }
      final response = await _catalogApi.fetch(ifNoneMatch: _activeEtag);
      final refreshedAt = DateTime.now().toUtc();
      if (response.isNotModified) {
        // Retain the current data; record a successful refresh.
        await _catalogStore.writeEnvelope(
          RadioCatalogCacheEnvelope(
            catalogueVersion: activeCatalog.catalogueVersion,
            lastRefreshedAtUtc: refreshedAt,
            rawResponse: activeRawJson,
            etag: response.etag ?? _activeEtag,
          ),
        );
        _lastSuccessfulRefreshAt = refreshedAt;
      } else {
        final body = response.body;
        if (body == null || body.isEmpty) {
          throw const RadioCatalogApiException(
            'Catalog refresh returned an empty body.',
          );
        }
        final newCatalog = _parser.parse(body);
        if (newCatalog.catalogueVersion < activeCatalog.catalogueVersion) {
          throw StateError(
            'Rejected catalog version rollback: '
            '${newCatalog.catalogueVersion} < '
            '${activeCatalog.catalogueVersion}.',
          );
        }
        // Persist before adopting so a cache write failure preserves the
        // last valid active catalog.
        await _catalogStore.writeEnvelope(
          RadioCatalogCacheEnvelope(
            catalogueVersion: newCatalog.catalogueVersion,
            lastRefreshedAtUtc: refreshedAt,
            rawResponse: body,
            etag: response.etag,
          ),
        );
        _adoptCatalog(
          newCatalog,
          activeRawJson: body,
          activeEtag: response.etag,
          refreshedAt: refreshedAt,
        );
      }
      _refreshState = RadioCatalogRefreshState.idle;
      notifyListeners();
    } on Object catch (error) {
      // Any failure preserves the last valid active catalog.
      _refreshFailure = RadioRefreshFailure(
        message: '$error',
        at: DateTime.now().toUtc(),
      );
      _refreshState = RadioCatalogRefreshState.idle;
      notifyListeners();
    }
  }

  /// Adopts [catalog] as the active catalog, applying the seed-based
  /// admission policy and recomputing the diagnostic counts.
  ///
  /// Existing seed station IDs with an unchanged stream URL and compatible
  /// reciter/recitation identity may receive updated display metadata;
  /// changed URLs or identity associations and newly introduced IDs stay
  /// pending and are excluded from eligible discovery. Stations absent
  /// from [catalog] become unavailable; their saved user references are
  /// preserved in the preference views.
  void _adoptCatalog(
    RadioCatalog catalog, {
    required String activeRawJson,
    String? activeEtag,
    DateTime? refreshedAt,
  }) {
    final approvals = _seedApprovals;
    final stations = <RadioStation>[];
    var eligible = 0;
    var excluded = 0;
    var pending = 0;
    for (final station in catalog.stations) {
      final ruleEligible = RadioCatalogParser.isRuleEligibleStation(station);
      final approval = approvals[station.providerStationId];
      final approved =
          approval != null &&
          approval.streamUri == station.streamUri &&
          approval.reciterId == station.reciterId &&
          approval.recitationId == station.recitationId;
      final isEligible = ruleEligible && approved;
      if (isEligible) {
        eligible++;
      } else if (!ruleEligible) {
        excluded++;
      } else {
        pending++;
      }
      stations.add(
        station.isEligible == isEligible
            ? station
            : station.withEligibility(isEligible),
      );
    }
    stations.addAll(countryStations);
    eligible += countryStations.length;
    _activeCatalog = RadioCatalog(
      stations: stations,
      catalogueVersion: catalog.catalogueVersion,
    );
    _activeRawJson = activeRawJson;
    _activeEtag = activeEtag;
    _lastSuccessfulRefreshAt = refreshedAt;
    _eligibleCount = eligible;
    _excludedCount = excluded;
    _pendingCount = pending;
  }

  // ------------------------------------------------------------- favorites

  Future<void> addFavorite(String stationId) async {
    _favoriteStationIds = await _preferences.addFavorite(stationId);
    notifyListeners();
  }

  Future<void> removeFavorite(String stationId) async {
    _favoriteStationIds = await _preferences.removeFavorite(stationId);
    _presetStationIds = await _preferences.presets();
    notifyListeners();
  }

  Future<void> toggleFavorite(String stationId) async {
    _favoriteStationIds = await _preferences.toggleFavorite(stationId);
    _presetStationIds = await _preferences.presets();
    notifyListeners();
  }

  /// Saves a new ordering for the existing favorites. [orderedIds] must be
  /// a pure reordering of the current favorites.
  Future<void> reorderFavorites(List<String> orderedIds) async {
    _favoriteStationIds = await _preferences.reorderFavorites(orderedIds);
    notifyListeners();
  }

  Future<void> assignPreset({
    required int slotIndex,
    required String stationId,
  }) async {
    if (!_favoriteStationIds.contains(stationId)) {
      throw ArgumentError('Radio presets may reference favorites only.');
    }
    _presetStationIds = await _preferences.assignPreset(
      slotIndex: slotIndex,
      stationId: stationId,
    );
    notifyListeners();
  }

  Future<void> clearPreset(int slotIndex) async {
    _presetStationIds = await _preferences.clearPreset(slotIndex);
    notifyListeners();
  }

  /// Moves an assigned preset between physical slots; the sixth heart
  /// button is permanent and never part of the reorderable slots.
  Future<void> reorderPresets({required int oldIndex, required int newIndex}) async {
    _presetStationIds = await _preferences.reorderPresets(oldIndex, newIndex);
    notifyListeners();
  }

  Future<String?> displayMode(String scope) => _preferences.displayMode(scope);

  Future<void> setDisplayMode({required String scope, required String mode}) =>
      _preferences.setDisplayMode(scope: scope, mode: mode);

  // ---------------------------------------------------- playback + history

  /// Records one successful playback of [stationId].
  ///
  /// Only the future playback controller may call this; history is never
  /// recorded during catalog loading, search, or station selection.
  Future<void> recordSuccessfulPlayback(String stationId) async {
    _recentStationIds = await _preferences.recordSuccessfulPlayback(stationId);
    _lastStationId = stationId;
    notifyListeners();
  }

  /// Clears the listening history and the last station together.
  Future<void> clearHistory() async {
    await _preferences.clearHistory();
    _recentStationIds = const [];
    _lastStationId = null;
    notifyListeners();
  }

  // ----------------------------------------------------------- collections

  Future<void> createCollection({required String name}) async {
    _collections = await _preferences.createCollection(name: name);
    notifyListeners();
  }

  Future<void> renameCollection({
    required String collectionId,
    required String name,
  }) async {
    _collections = await _preferences.renameCollection(
      collectionId: collectionId,
      name: name,
    );
    notifyListeners();
  }

  Future<void> deleteCollection({required String collectionId}) async {
    _collections = await _preferences.deleteCollection(
      collectionId: collectionId,
    );
    notifyListeners();
  }

  Future<void> addStationToCollection({
    required String collectionId,
    required String stationId,
  }) async {
    _collections = await _preferences.addStationToCollection(
      collectionId: collectionId,
      stationId: stationId,
    );
    notifyListeners();
  }

  Future<void> removeStationFromCollection({
    required String collectionId,
    required String stationId,
  }) async {
    _collections = await _preferences.removeStationFromCollection(
      collectionId: collectionId,
      stationId: stationId,
    );
    notifyListeners();
  }

  Future<void> reorderCollectionStations({
    required String collectionId,
    required List<String> orderedStationIds,
  }) async {
    _collections = await _preferences.reorderCollectionStations(
      collectionId: collectionId,
      orderedStationIds: orderedStationIds,
    );
    notifyListeners();
  }

  List<RadioStation> _resolveStations(List<String> stationIds) =>
      List.unmodifiable(stationIds.map(stationById).whereType<RadioStation>());
}

/// Seed approval reference for one provider station ID: the approved
/// stream URL and reciter/recitation identity. Remote data never replaces
/// this set.
class _SeedApproval {
  const _SeedApproval({
    required this.streamUri,
    this.reciterId,
    this.recitationId,
  });

  final Uri streamUri;
  final int? reciterId;
  final int? recitationId;
}
