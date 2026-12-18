import 'dart:convert';
import 'dart:io';

import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/radio/data/radio_catalog_parser.dart';

typedef RadioCatalogRootProvider = Future<Directory> Function();

/// Thrown when a cache envelope cannot be persisted as validated.
class RadioCatalogStoreException implements Exception {
  const RadioCatalogStoreException(this.reason);

  final String reason;

  @override
  String toString() => 'RadioCatalogStoreException: $reason';
}

/// One versioned local cache envelope: the validated provider response,
/// its ETag, and the last successful refresh timestamp.
class RadioCatalogCacheEnvelope {
  const RadioCatalogCacheEnvelope({
    required this.catalogueVersion,
    required this.lastRefreshedAtUtc,
    required this.rawResponse,
    this.etag,
  });

  /// Provider `meta.catalogue_version` of the cached response.
  final int catalogueVersion;

  /// When the cached response was last successfully refreshed.
  final DateTime lastRefreshedAtUtc;

  /// The complete provider response, stored exactly as received.
  final String rawResponse;

  /// The provider ETag for the cached response, when one was reported.
  final String? etag;

  Map<String, dynamic> toJson() => {
        'kind': RadioCatalogStore.cacheKind,
        'version': RadioCatalogStore.cacheVersion,
        'catalogueVersion': catalogueVersion,
        'etag': etag,
        'lastRefreshedAtUtc': lastRefreshedAtUtc.toUtc().toIso8601String(),
        'response': rawResponse,
      };
}

/// Local file cache for the radio catalog under the application support
/// directory: `radio/catalog_cache_v1.json`.
///
/// Updates are written to a temporary file in the same directory and only
/// replace the existing cache after re-validation. The previous valid
/// cache is preserved when any step fails. A missing or corrupt cache
/// never blocks local initialization; callers fall back to the bundled
/// seed.
class RadioCatalogStore {
  RadioCatalogStore({
    RadioCatalogRootProvider? rootProvider,
    RadioCatalogParser? parser,
  }) : _rootProvider = rootProvider ?? _defaultRoot,
       _parser = parser ?? const RadioCatalogParser();

  static const int cacheVersion = 1;
  static const String cacheKind = 'radio.catalog.cache';
  static const String _cacheFileName = 'catalog_cache_v1.json';
  static const String _tempSuffix = '.tmp';

  final RadioCatalogRootProvider _rootProvider;
  final RadioCatalogParser _parser;

  static Future<Directory> _defaultRoot() async => Directory(
        '${(await getApplicationSupportDirectory()).path}/radio',
      );

  Future<File> _cacheFile() async =>
      File('${(await _rootProvider()).path}/$_cacheFileName');

  /// Reads the persisted envelope.
  ///
  /// Returns null when the cache is missing, unreadable, corrupt, shaped
  /// for another cache version, or holds a response that no longer
  /// validates.
  Future<RadioCatalogCacheEnvelope?> readEnvelope() async {
    try {
      final file = await _cacheFile();
      if (!await file.exists()) return null;
      return _decodeEnvelope(await file.readAsString());
    } on Object {
      // Corrupt or unreadable caches never block local initialization.
      return null;
    }
  }

  /// Validates [envelope], writes it to a temporary file in the cache
  /// directory, re-validates the persisted bytes, and only then replaces
  /// the existing cache. The previous valid cache is preserved when any
  /// step fails.
  Future<void> writeEnvelope(RadioCatalogCacheEnvelope envelope) async {
    // Validate the response before touching the cache.
    final catalog = _parser.parse(envelope.rawResponse);
    if (catalog.catalogueVersion != envelope.catalogueVersion) {
      throw const RadioCatalogStoreException(
        'Envelope catalogue version does not match its response.',
      );
    }
    final root = await _rootProvider();
    if (!await root.exists()) {
      await root.create(recursive: true);
    }
    final temp = File('${root.path}/$_cacheFileName$_tempSuffix');
    try {
      await temp.writeAsString(jsonEncode(envelope.toJson()), flush: true);
      final persisted = _decodeEnvelope(await temp.readAsString());
      if (persisted == null) {
        throw const RadioCatalogStoreException(
          'Persisted cache envelope is invalid.',
        );
      }
      await temp.rename('${root.path}/$_cacheFileName');
    } on Object {
      if (await temp.exists()) {
        try {
          await temp.delete();
        } on Object {
          // Best-effort cleanup; the cache file itself was never touched.
        }
      }
      rethrow;
    }
  }

  RadioCatalogCacheEnvelope? _decodeEnvelope(String source) {
    try {
      final decoded = jsonDecode(source);
      if (decoded is! Map<String, dynamic>) return null;
      if (decoded['kind'] != cacheKind) return null;
      if (decoded['version'] != cacheVersion) return null;
      final catalogueVersion = decoded['catalogueVersion'];
      if (catalogueVersion is! int || catalogueVersion <= 0) return null;
      final rawResponse = decoded['response'];
      if (rawResponse is! String || rawResponse.isEmpty) return null;
      final refreshedAtText = decoded['lastRefreshedAtUtc'];
      if (refreshedAtText is! String) return null;
      final refreshedAt = DateTime.tryParse(refreshedAtText)?.toUtc();
      if (refreshedAt == null) return null;
      final etag = decoded['etag'];
      if (etag != null && etag is! String) return null;
      // Full structural validation of the cached response.
      _parser.parse(rawResponse);
      return RadioCatalogCacheEnvelope(
        catalogueVersion: catalogueVersion,
        lastRefreshedAtUtc: refreshedAt,
        rawResponse: rawResponse,
        etag: etag as String?,
      );
    } on Object {
      return null;
    }
  }
}
