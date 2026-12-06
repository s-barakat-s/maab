import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:sqflite_common/utils/utils.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

typedef TranslationRootProvider = Future<Directory> Function();

abstract interface class QuranTranslationDownloadClient {
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  });
}

typedef TranslationProgressCallback = void Function(double? value);

final class HttpQuranTranslationDownloadClient
    implements QuranTranslationDownloadClient {
  const HttpQuranTranslationDownloadClient();

  @override
  Future<void> download(
    Uri uri,
    File destination, {
    required TranslationProgressCallback onProgress,
  }) async {
    final client = HttpClient()..autoUncompress = false;
    IOSink? sink;
    try {
      await destination.parent.create(recursive: true);
      final request = await client.getUrl(uri);
      request.headers.set(HttpHeaders.acceptHeader, 'application/octet-stream');
      final response = await request.close();
      if (response.statusCode != HttpStatus.ok) {
        await response.drain<void>();
        if (response.statusCode == HttpStatus.notFound ||
            response.statusCode == HttpStatus.gone) {
          throw QuranTranslationException(
            QuranTranslationFailureKind.unavailable,
            'The configured translation version is unavailable.',
          );
        }
        throw HttpException(
          'QuranEnc returned HTTP ${response.statusCode}',
          uri: uri,
        );
      }
      final expectedLength = response.contentLength;
      var received = 0;
      sink = destination.openWrite(mode: FileMode.writeOnly);
      await for (final chunk in response) {
        sink.add(chunk);
        received += chunk.length;
        onProgress(
          expectedLength > 0 ? (received / expectedLength).clamp(0, 1) : null,
        );
      }
      await sink.flush();
      await sink.close();
      sink = null;
      onProgress(1);
    } on Object catch (error) {
      await sink?.close();
      if (await destination.exists()) await destination.delete();
      if (_isNoSpace(error)) {
        throw QuranTranslationException(
          QuranTranslationFailureKind.insufficientStorage,
          'Insufficient persistent storage for the translation package.',
          error,
        );
      }
      if (error is QuranTranslationException) rethrow;
      throw QuranTranslationException(
        QuranTranslationFailureKind.network,
        'Unable to download the translation package.',
        error,
      );
    } finally {
      client.close(force: true);
    }
  }
}

final class InstalledQuranTranslation {
  const InstalledQuranTranslation({
    required this.metadata,
    required this.repository,
  });

  final QuranTranslationInstallMetadata metadata;
  final QuranTranslationRepository repository;
}

final class QuranTranslationInstallMetadata {
  const QuranTranslationInstallMetadata({
    required this.key,
    required this.languageCode,
    required this.title,
    required this.publisher,
    required this.sourceName,
    required this.downloadUri,
    required this.sourceVersion,
    required this.sourceLastUpdatedUtc,
    required this.sourceSha256,
    required this.sourceSizeBytes,
    required this.installedSha256,
    required this.installedSizeBytes,
    required this.installedAtUtc,
  });

  final String key;
  final String languageCode;
  final String title;
  final String publisher;
  final String sourceName;
  final Uri downloadUri;
  final String sourceVersion;
  final DateTime sourceLastUpdatedUtc;
  final String sourceSha256;
  final int sourceSizeBytes;
  final String installedSha256;
  final int installedSizeBytes;
  final DateTime installedAtUtc;

  Map<String, Object> toJson() => {
    'schema_version': 1,
    'translation_key': key,
    'language_code': languageCode,
    'title': title,
    'publisher': publisher,
    'source_name': sourceName,
    'download_uri': downloadUri.toString(),
    'source_version': sourceVersion,
    'source_last_updated_utc': sourceLastUpdatedUtc.toIso8601String(),
    'source_sha256': sourceSha256,
    'source_size_bytes': sourceSizeBytes,
    'installed_sha256': installedSha256,
    'installed_size_bytes': installedSizeBytes,
    'installed_at_utc': installedAtUtc.toIso8601String(),
  };

  factory QuranTranslationInstallMetadata.fromJson(Map<String, dynamic> json) {
    if (json['schema_version'] != 1) {
      throw const FormatException('Unsupported translation metadata schema');
    }
    return QuranTranslationInstallMetadata(
      key: _requiredString(json, 'translation_key'),
      languageCode: _requiredString(json, 'language_code'),
      title: _requiredString(json, 'title'),
      publisher: _requiredString(json, 'publisher'),
      sourceName: _requiredString(json, 'source_name'),
      downloadUri: Uri.parse(_requiredString(json, 'download_uri')),
      sourceVersion: _requiredString(json, 'source_version'),
      sourceLastUpdatedUtc: DateTime.parse(
        _requiredString(json, 'source_last_updated_utc'),
      ).toUtc(),
      sourceSha256: _requiredString(json, 'source_sha256'),
      sourceSizeBytes: _requiredInt(json, 'source_size_bytes'),
      installedSha256: _requiredString(json, 'installed_sha256'),
      installedSizeBytes: _requiredInt(json, 'installed_size_bytes'),
      installedAtUtc: DateTime.parse(
        _requiredString(json, 'installed_at_utc'),
      ).toUtc(),
    );
  }
}

final class QuranTranslationStore {
  QuranTranslationStore({
    TranslationRootProvider? rootProvider,
    DatabaseFactory? databaseFactory,
  }) : _rootProvider = rootProvider ?? _defaultRoot,
       _databaseFactory = databaseFactory ?? databaseFactorySqflitePlugin;

  static const _databaseName = 'translation.sqlite';
  static const _metadataName = 'metadata.json';
  static const _lookupIndex = 'translations_sura_aya_uq';

  final TranslationRootProvider _rootProvider;
  final DatabaseFactory _databaseFactory;

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'quran_translations'),
  );

  Future<InstalledQuranTranslation?> openInstalled(
    QuranTranslationPackageSpec spec,
  ) async {
    final paths = await _paths(spec);
    await _recover(paths);
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    if (!await paths.active.exists()) return null;
    try {
      final metadata = await _readMetadata(paths.active);
      _verifyMetadataIdentity(metadata, spec);
      final databaseFile = File(p.join(paths.active.path, _databaseName));
      if (!await databaseFile.exists() ||
          await databaseFile.length() != metadata.installedSizeBytes ||
          await _checksum(databaseFile) != metadata.installedSha256) {
        throw const FormatException(
          'Installed translation file identity mismatch',
        );
      }
      final database = await _databaseFactory.openDatabase(
        databaseFile.path,
        options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
      );
      try {
        await _verifyDatabase(database, spec, requireLookupIndex: true);
      } catch (_) {
        await database.close();
        rethrow;
      }
      return InstalledQuranTranslation(
        metadata: metadata,
        repository: _SqfliteQuranTranslationRepository(database),
      );
    } on QuranTranslationException {
      rethrow;
    } on Object catch (error) {
      throw QuranTranslationException(
        QuranTranslationFailureKind.integrity,
        'The installed translation database failed verification.',
        error,
      );
    }
  }

  Future<QuranTranslationInstallMetadata> install(
    QuranTranslationPackageSpec spec,
    QuranTranslationDownloadClient downloader, {
    required TranslationProgressCallback onProgress,
  }) async {
    final paths = await _paths(spec);
    await _recover(paths);
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    await paths.staging.create(recursive: true);
    final databaseFile = File(p.join(paths.staging.path, _databaseName));
    Database? database;
    try {
      await downloader.download(
        spec.downloadUri,
        databaseFile,
        onProgress: onProgress,
      );
      if (await databaseFile.length() != spec.downloadSizeBytes ||
          await _checksum(databaseFile) != spec.sourceSha256) {
        throw const QuranTranslationException(
          QuranTranslationFailureKind.integrity,
          'Downloaded QuranEnc file identity mismatch.',
        );
      }
      database = await _databaseFactory.openDatabase(
        databaseFile.path,
        options: OpenDatabaseOptions(readOnly: false, singleInstance: false),
      );
      await database.rawQuery('PRAGMA journal_mode = DELETE');
      await _verifyDatabase(database, spec, requireLookupIndex: false);
      await database.execute(
        'CREATE UNIQUE INDEX IF NOT EXISTS $_lookupIndex '
        'ON translations(sura, aya)',
      );
      await _verifyDatabase(database, spec, requireLookupIndex: true);
      await database.close();
      database = null;

      final installedSize = await databaseFile.length();
      final installedChecksum = await _checksum(databaseFile);
      final metadata = QuranTranslationInstallMetadata(
        key: spec.key,
        languageCode: spec.languageCode,
        title: spec.title,
        publisher: spec.publisher,
        sourceName: spec.sourceName,
        downloadUri: spec.downloadUri,
        sourceVersion: spec.sourceVersion,
        sourceLastUpdatedUtc: spec.sourceLastUpdatedUtc,
        sourceSha256: spec.sourceSha256,
        sourceSizeBytes: spec.downloadSizeBytes,
        installedSha256: installedChecksum,
        installedSizeBytes: installedSize,
        installedAtUtc: DateTime.now().toUtc(),
      );
      await File(
        p.join(paths.staging.path, _metadataName),
      ).writeAsString(jsonEncode(metadata.toJson()), flush: true);
      await _activate(paths);
      return metadata;
    } on QuranTranslationException {
      rethrow;
    } on Object catch (error) {
      if (_isNoSpace(error)) {
        throw QuranTranslationException(
          QuranTranslationFailureKind.insufficientStorage,
          'Insufficient persistent storage for the translation package.',
          error,
        );
      }
      throw QuranTranslationException(
        QuranTranslationFailureKind.integrity,
        'The translation package could not be verified or activated.',
        error,
      );
    } finally {
      await database?.close();
      if (await paths.staging.exists()) {
        await paths.staging.delete(recursive: true);
      }
      await _recover(paths);
    }
  }

  Future<void> remove(QuranTranslationPackageSpec spec) async {
    final paths = await _paths(spec);
    for (final directory in [paths.staging, paths.backup, paths.active]) {
      if (await directory.exists()) await directory.delete(recursive: true);
    }
  }

  Future<_TranslationPaths> _paths(QuranTranslationPackageSpec spec) async {
    final root = await _rootProvider();
    await root.create(recursive: true);
    final safeKey = spec.key.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_');
    return _TranslationPaths(
      active: Directory(p.join(root.path, safeKey)),
      staging: Directory(p.join(root.path, '.$safeKey.staging')),
      backup: Directory(p.join(root.path, '.$safeKey.backup')),
    );
  }

  Future<void> _recover(_TranslationPaths paths) async {
    if (!await paths.active.exists() && await paths.backup.exists()) {
      await paths.backup.rename(paths.active.path);
    } else if (await paths.active.exists() && await paths.backup.exists()) {
      await paths.backup.delete(recursive: true);
    }
  }

  Future<void> _activate(_TranslationPaths paths) async {
    if (await paths.backup.exists()) {
      await paths.backup.delete(recursive: true);
    }
    if (await paths.active.exists()) {
      await paths.active.rename(paths.backup.path);
    }
    try {
      await paths.staging.rename(paths.active.path);
    } catch (_) {
      if (!await paths.active.exists() && await paths.backup.exists()) {
        await paths.backup.rename(paths.active.path);
      }
      rethrow;
    }
    if (await paths.backup.exists()) {
      await paths.backup.delete(recursive: true);
    }
  }

  Future<QuranTranslationInstallMetadata> _readMetadata(
    Directory directory,
  ) async {
    final file = File(p.join(directory.path, _metadataName));
    final decoded = jsonDecode(await file.readAsString());
    if (decoded is! Map<String, dynamic>) {
      throw const FormatException('Translation metadata must be an object');
    }
    return QuranTranslationInstallMetadata.fromJson(decoded);
  }

  void _verifyMetadataIdentity(
    QuranTranslationInstallMetadata metadata,
    QuranTranslationPackageSpec spec,
  ) {
    if (metadata.key != spec.key ||
        metadata.languageCode != spec.languageCode ||
        metadata.title != spec.title ||
        metadata.publisher != spec.publisher ||
        metadata.sourceName != spec.sourceName ||
        metadata.downloadUri != spec.downloadUri ||
        metadata.sourceVersion != spec.sourceVersion ||
        metadata.sourceLastUpdatedUtc != spec.sourceLastUpdatedUtc ||
        metadata.sourceSha256 != spec.sourceSha256 ||
        metadata.sourceSizeBytes != spec.downloadSizeBytes) {
      throw const FormatException('Translation metadata identity mismatch');
    }
  }

  Future<void> _verifyDatabase(
    Database database,
    QuranTranslationPackageSpec spec, {
    required bool requireLookupIndex,
  }) async {
    final integrity = await database.rawQuery('PRAGMA integrity_check');
    if (integrity.length != 1 || integrity.single.values.single != 'ok') {
      throw const FormatException('Translation SQLite integrity check failed');
    }
    final tables = await database.rawQuery(
      "SELECT sql FROM sqlite_master WHERE type = 'table' "
      "AND name = 'translations'",
    );
    if (tables.length != 1) {
      throw const FormatException('Translation table is missing');
    }
    final columns = await database.rawQuery('PRAGMA table_info(translations)');
    final names = columns.map((row) => row['name']).toList(growable: false);
    if (names.length != 5 ||
        names[0] != 'id' ||
        names[1] != 'sura' ||
        names[2] != 'aya' ||
        names[3] != 'translation' ||
        names[4] != 'footnotes') {
      throw const FormatException('Unexpected translation table schema');
    }
    final total = firstIntValue(
      await database.rawQuery('SELECT COUNT(*) FROM translations'),
    );
    final duplicates = firstIntValue(
      await database.rawQuery(
        'SELECT COUNT(*) FROM ('
        'SELECT sura, aya FROM translations '
        'GROUP BY sura, aya HAVING COUNT(*) != 1)',
      ),
    );
    final invalidText = firstIntValue(
      await database.rawQuery(
        'SELECT COUNT(*) FROM translations WHERE '
        'sura IS NULL OR aya IS NULL OR translation IS NULL '
        "OR translation = ''",
      ),
    );
    if (total != spec.expectedAyahCount ||
        duplicates != 0 ||
        invalidText != 0) {
      throw const FormatException('Translation rows are incomplete');
    }
    final surahs = await database.rawQuery(
      'SELECT sura, COUNT(*) AS ayah_count, MIN(aya) AS first_aya, '
      'MAX(aya) AS last_aya, COUNT(DISTINCT aya) AS distinct_ayahs '
      'FROM translations GROUP BY sura ORDER BY sura',
    );
    if (surahs.length != spec.expectedSurahCount) {
      throw const FormatException('Translation Surah coverage is incomplete');
    }
    for (var index = 0; index < surahs.length; index++) {
      final row = surahs[index];
      final expectedSurah = index + 1;
      final expectedAyahs = spec.expectedAyahCounts[index];
      if (row['sura'] != expectedSurah ||
          row['ayah_count'] != expectedAyahs ||
          row['distinct_ayahs'] != expectedAyahs ||
          row['first_aya'] != 1 ||
          row['last_aya'] != expectedAyahs) {
        throw FormatException(
          'Translation coverage mismatch for Surah $expectedSurah',
        );
      }
    }
    if (requireLookupIndex) {
      final indexes = await database.rawQuery(
        'PRAGMA index_list(translations)',
      );
      final hasUniqueLookup = indexes.any(
        (row) => row['name'] == _lookupIndex && row['unique'] == 1,
      );
      if (!hasUniqueLookup) {
        throw const FormatException('Translation lookup index is missing');
      }
    }
  }

  static Future<String> _checksum(File file) => file
      .openRead()
      .transform(sha256)
      .first
      .then((digest) => digest.toString());
}

final class _SqfliteQuranTranslationRepository
    implements QuranTranslationRepository {
  const _SqfliteQuranTranslationRepository(this._database);

  final Database _database;

  @override
  Future<QuranTranslationEntry?> getEntry(AyahKey key) async {
    final rows = await _database.query(
      'translations',
      columns: const ['sura', 'aya', 'translation', 'footnotes'],
      where: 'sura = ? AND aya = ?',
      whereArgs: [key.surahNumber, key.ayahNumber],
      limit: 1,
    );
    if (rows.isEmpty) return null;
    final row = rows.single;
    final translation = row['translation'];
    final footnotes = row['footnotes'];
    if (translation is! String ||
        translation.isEmpty ||
        (footnotes != null && footnotes is! String)) {
      throw const FormatException('Invalid installed translation row');
    }
    return QuranTranslationEntry(
      key: key,
      translation: translation,
      footnotes: footnotes as String?,
    );
  }

  @override
  Future<void> close() => _database.close();
}

final class _TranslationPaths {
  const _TranslationPaths({
    required this.active,
    required this.staging,
    required this.backup,
  });

  final Directory active;
  final Directory staging;
  final Directory backup;
}

String _requiredString(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Missing translation metadata field $key');
  }
  return value;
}

int _requiredInt(Map<String, dynamic> json, String key) {
  final value = json[key];
  if (value is! int || value < 0) {
    throw FormatException('Invalid translation metadata field $key');
  }
  return value;
}

bool _isNoSpace(Object error) {
  final code = error is FileSystemException ? error.osError?.errorCode : null;
  final message = error.toString().toLowerCase();
  return code == 28 ||
      message.contains('no space left') ||
      message.contains('disk full') ||
      message.contains('database or disk is full') ||
      message.contains('sqlite_full');
}
