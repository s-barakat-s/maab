import 'dart:convert';

import 'package:tasbeh/features/radio/domain/radio_catalog.dart';
import 'package:tasbeh/features/radio/domain/radio_category.dart';
import 'package:tasbeh/features/radio/domain/radio_station.dart';

/// Thrown when a catalog payload fails structural validation.
class RadioCatalogParseException implements Exception {
  const RadioCatalogParseException(this.reason);

  final String reason;

  @override
  String toString() => 'RadioCatalogParseException: $reason';
}

/// Parses and validates MP3Quran V4 radios payloads
/// (`{ "data": [...], "meta": {...}, "links": {...} }`).
///
/// All provider records are preserved: no IDs are renumbered, no names are
/// edited, and no metadata is fabricated. Unknown provider category codes
/// resolve to [RadioCategory.unclassified] and such stations are never
/// eligible.
class RadioCatalogParser {
  const RadioCatalogParser();

  /// Provider stations excluded from the private QA catalog by explicit
  /// decision: 182 streams over plain HTTP and 184 is an external
  /// Radiojar-hosted broadcaster outside the approved host.
  static const Set<int> excludedProviderStationIds = {182, 184};

  /// The only stream host eligible stations may use.
  static const String approvedStreamHost = 'backup.qurango.net';

  static const String _radioPathPrefix = '/radio/';

  RadioCatalog parse(String source) {
    final Object? decoded;
    try {
      decoded = jsonDecode(source);
    } on Object {
      throw const RadioCatalogParseException(
        'Catalog response is not valid JSON.',
      );
    }
    if (decoded is! Map<String, dynamic>) {
      throw const RadioCatalogParseException(
        'Catalog response is not a JSON object.',
      );
    }

    final data = decoded['data'];
    if (data is! List || data.isEmpty) {
      throw const RadioCatalogParseException(
        'Catalog "data" must be a non-empty list.',
      );
    }

    final meta = decoded['meta'];
    if (meta is! Map<String, dynamic>) {
      throw const RadioCatalogParseException(
        'Catalog "meta" must be a JSON object.',
      );
    }
    final declaredCount = _requiredInt(meta['count'], 'meta.count');
    if (declaredCount != data.length) {
      throw RadioCatalogParseException(
        'meta.count ($declaredCount) does not match the data length '
        '(${data.length}).',
      );
    }
    final catalogueVersion = _requiredInt(
      meta['catalogue_version'],
      'meta.catalogue_version',
    );
    if (catalogueVersion <= 0) {
      throw const RadioCatalogParseException(
        'meta.catalogue_version must be a positive integer.',
      );
    }

    final stations = <RadioStation>[];
    final seenProviderIds = <int>{};
    for (final Object? entry in data) {
      if (entry is! Map<String, dynamic>) {
        throw const RadioCatalogParseException(
          'Every catalog station must be a JSON object.',
        );
      }
      final providerStationId = _requiredInt(entry['id'], 'station id');
      if (providerStationId <= 0) {
        throw RadioCatalogParseException(
          'Station id must be a positive integer, found $providerStationId.',
        );
      }
      if (!seenProviderIds.add(providerStationId)) {
        throw RadioCatalogParseException(
          'Duplicate station id $providerStationId.',
        );
      }
      stations.add(
        _parseStation(entry, providerStationId: providerStationId),
      );
    }
    return RadioCatalog(
      stations: stations,
      catalogueVersion: catalogueVersion,
    );
  }

  RadioStation _parseStation(
    Map<String, dynamic> json, {
    required int providerStationId,
  }) {
    final name = _requiredNonEmptyString(
      json['name'],
      'station $providerStationId name',
    );
    final rawStreamUrl = _requiredNonEmptyString(
      json['stream_url'],
      'station $providerStationId stream_url',
    );
    final streamUri = Uri.tryParse(rawStreamUrl);
    if (streamUri == null || !streamUri.isAbsolute) {
      throw RadioCatalogParseException(
        'Station $providerStationId has an invalid stream_url: '
        '$rawStreamUrl',
      );
    }
    final isPlaylist = json['is_playlist'];
    if (isPlaylist is! bool) {
      throw RadioCatalogParseException(
        'Station $providerStationId has an invalid is_playlist value.',
      );
    }
    final reciter = _optionalObject(
      json['reciter'],
      'station $providerStationId reciter',
    );
    final recitation = _optionalObject(
      json['recitation'],
      'station $providerStationId recitation',
    );
    final riwayah = _optionalObject(
      json['riwayah'],
      'station $providerStationId riwayah',
    );
    final category = RadioCategory.fromProviderCode(
      _providerCategoryCode(json['category']),
    );

    final reciterId = reciter == null
        ? null
        : _optionalPositiveInt(
            reciter['id'],
            'station $providerStationId reciter.id',
          );
    final recitationId = recitation == null
        ? null
        : _optionalPositiveInt(
            recitation['id'],
            'station $providerStationId recitation.id',
          );
    final recitationCode = recitation == null
        ? null
        : _optionalNonEmptyString(
            recitation['code'],
            'station $providerStationId recitation.code',
          );

    return RadioStation(
      stationId: RadioStation.stationIdFor(providerStationId),
      providerStationId: providerStationId,
      name: name,
      streamUri: streamUri,
      category: category,
      isPlaylist: isPlaylist,
      isEligible: isEligibleRecord(
        category: category,
        providerStationId: providerStationId,
        streamUri: streamUri,
      ),
      reciterId: reciterId,
      reciterCode: reciter == null
          ? null
          : _optionalNonEmptyString(
              reciter['code'],
              'station $providerStationId reciter.code',
            ),
      reciterName: reciter == null
          ? null
          : _optionalNonEmptyString(
              reciter['name'],
              'station $providerStationId reciter.name',
            ),
      recitationId: recitationId,
      recitationCode: recitationCode,
      riwayahCode: riwayah == null
          ? null
          : _optionalNonEmptyString(
              riwayah['code'],
              'station $providerStationId riwayah.code',
            ),
      riwayahName: riwayah == null
          ? null
          : _optionalNonEmptyString(
              riwayah['name'],
              'station $providerStationId riwayah.name',
            ),
      qiraah: riwayah == null
          ? null
          : _optionalNonEmptyString(
              riwayah['qiraah'],
              'station $providerStationId riwayah.qiraah',
            ),
    );
  }

  /// Evaluates the fixed private-QA eligibility rules against one station.
  static bool isRuleEligibleStation(RadioStation station) =>
      isEligibleRecord(
        category: station.category,
        providerStationId: station.providerStationId,
        streamUri: station.streamUri,
      );

  /// Eligibility rules for the initial private QA catalog:
  ///
  /// * the provider category code is recognized (not unclassified),
  /// * the provider ID is not explicitly excluded,
  /// * the stream URI uses HTTPS on exactly the approved host,
  /// * the URI carries no user information, fragment, or nonstandard port,
  /// * the path begins with `/radio/` and has a nonempty remainder.
  ///
  /// Eligibility never implies stream availability or production rights
  /// approval.
  static bool isEligibleRecord({
    required RadioCategory category,
    required int providerStationId,
    required Uri streamUri,
  }) {
    if (!category.isRecognized) return false;
    if (excludedProviderStationIds.contains(providerStationId)) return false;
    if (!streamUri.isScheme('https')) return false;
    if (category == RadioCategory.countryStations) {
      // Official country broadcasters stream from their own CDNs.
      return streamUri.host.isNotEmpty &&
          streamUri.userInfo.isEmpty &&
          !streamUri.hasFragment;
    }
    if (streamUri.host != approvedStreamHost) return false;
    if (streamUri.userInfo.isNotEmpty ||
        streamUri.authority.contains('@') ||
        streamUri.hasFragment) {
      return false;
    }
    if (streamUri.hasPort && streamUri.port != 443) return false;
    if (!streamUri.path.startsWith(_radioPathPrefix)) return false;
    return streamUri.path.length > _radioPathPrefix.length;
  }

  static String? _providerCategoryCode(Object? value) {
    if (value == null) return null;
    if (value is! Map<String, dynamic>) return null;
    return _optionalNonEmptyString(value['code'], 'category.code');
  }

  static int _requiredInt(Object? value, String field) {
    if (value is! int) {
      throw RadioCatalogParseException('$field must be an integer.');
    }
    return value;
  }

  static int? _optionalPositiveInt(Object? value, String field) {
    if (value == null) return null;
    if (value is! int || value <= 0) {
      throw RadioCatalogParseException(
        '$field must be a positive integer when present.',
      );
    }
    return value;
  }

  static String _requiredNonEmptyString(Object? value, String field) {
    if (value is! String || value.isEmpty) {
      throw RadioCatalogParseException('$field must be a non-empty string.');
    }
    return value;
  }

  static String? _optionalNonEmptyString(Object? value, String field) {
    if (value == null) return null;
    if (value is! String) {
      throw RadioCatalogParseException(
        '$field must be a string when present.',
      );
    }
    return value.isEmpty ? null : value;
  }

  static Map<String, dynamic>? _optionalObject(Object? value, String field) {
    if (value == null) return null;
    if (value is! Map<String, dynamic>) {
      throw RadioCatalogParseException(
        '$field must be a JSON object when present.',
      );
    }
    return value;
  }
}
