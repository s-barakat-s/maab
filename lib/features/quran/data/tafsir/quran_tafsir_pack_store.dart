import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:sqflite/sqflite.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/content_packs/quran_content_pack_lifecycle.dart';
import 'package:tasbeh/features/quran/data/tafsir/maab_sqlite_tafsir_pack.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

typedef TafsirPackRootProvider = Future<Directory> Function();

/// Downloaded tafsir pack, parsed into passage entries keyed `surah:ayah`.
final class InstalledTafsirPack {
  const InstalledTafsirPack({required this.spec, required this.entries})
    : sqlite = null;
  const InstalledTafsirPack.sqlite({
    required this.spec,
    required MaabSqliteTafsirPack this.sqlite,
  }) : entries = const {};

  final QuranTafsirPackSpec spec;
  final MaabSqliteTafsirPack? sqlite;

  /// Passage start key -> plain text. Ayahs inside a grouped passage
  /// resolve to the latest passage start at or before them.
  final Map<String, String> entries;

  String? textFor(AyahKey key) {
    for (var ayah = key.ayahNumber; ayah >= 1; ayah--) {
      final text = entries['${key.surahNumber}:$ayah'];
      if (text != null) return text;
    }
    return null;
  }
}

final class QuranTafsirPackProvider implements QuranTafsirProvider {
  const QuranTafsirPackProvider(this.pack);

  final InstalledTafsirPack pack;

  @override
  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys) async {
    if (pack.sqlite case final sqlite?) return sqlite.getEntries(keys);
    final entries = <QuranTafsirEntry>[];
    for (final key in keys) {
      final text = pack.textFor(key);
      if (text == null || text.isEmpty) return null;
      entries.add(QuranTafsirEntry(key: key, translation: text));
    }
    return List.unmodifiable(entries);
  }

  @override
  Future<QuranTafsirSourceInfo> getSourceInfo() async => QuranTafsirSourceInfo(
    distributor: pack.spec.attribution ?? pack.spec.source,
    originalPublisher: pack.spec.author,
    translationKey: pack.spec.resourceId,
    sourceVersion: pack.spec.version,
    sourceVersionStatus: pack.spec.license,
    sourceLastModified: pack.spec.updated,
    browseUrl: pack.spec.sourceUri ?? 'https://quranpedia.net',
    sourceChecksum: pack.spec.sha256 ?? '',
  );
}

/// Pack storage reusing the translation download client and the same
/// staging/backup atomic-activation pattern as [QuranTranslationStore];
/// no parallel download system.
final class QuranTafsirPackStore {
  QuranTafsirPackStore({
    TafsirPackRootProvider? rootProvider,
    DatabaseFactory? databaseFactory,
  }) : _rootProvider = rootProvider ?? _defaultRoot,
       _databaseFactory = databaseFactory ?? databaseFactorySqflitePlugin;

  static const _metadataName = 'metadata.json';

  final TafsirPackRootProvider _rootProvider;
  final DatabaseFactory _databaseFactory;

  String _filename(QuranTafsirPackSpec spec) => switch (spec.format) {
    QuranTafsirPackFormat.quranpediaJsonGzip => 'pack.json.gz',
    QuranTafsirPackFormat.maabSqlite => 'pack.sqlite',
  };

  Future<InstalledTafsirPack> _readPack(
    File file,
    QuranTafsirPackSpec spec,
  ) async {
    if (spec.format == QuranTafsirPackFormat.maabSqlite) {
      final adapter = MaabSqliteTafsirPack(_databaseFactory, file);
      await validateContentPack(() => adapter.validate(spec));
      return InstalledTafsirPack.sqlite(spec: spec, sqlite: adapter);
    }
    final entries = await compute(_parsePackFile, file.path);
    await validateContentPack(() async => _verifyEntries(entries, spec));
    return InstalledTafsirPack(spec: spec, entries: entries);
  }

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'quran_tafsir_packs'),
  );

  Future<InstalledTafsirPack?> openInstalled(QuranTafsirPackSpec spec) async {
    final paths = await _paths(spec);
    await paths.recover();
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    if (!await paths.active.exists()) return null;
    try {
      final file = File(p.join(paths.active.path, _filename(spec)));
      if (!await file.exists()) {
        throw const FormatException('Installed tafsir pack identity mismatch');
      }
      final length = await file.length();
      final checksum = await _checksum(file);
      if (length == spec.sizeBytes && checksum == spec.sha256) {
        return await _readPack(file, spec);
      }
      // A v1 pack installed before the v2 catalog stays readable; only a
      // fresh download fetches v2. Read-time cleaning covers its display.
      final legacy = legacyTafsirPackV1Identities[spec.resourceId];
      if (legacy != null &&
          length == legacy.sizeBytes &&
          checksum == legacy.sha256) {
        return await _readPack(
          file,
          spec.withIdentity(
            schemaVersion: 1,
            sizeBytes: legacy.sizeBytes,
            sha256: legacy.sha256,
          ),
        );
      }
      throw const FormatException('Installed tafsir pack identity mismatch');
    } on Object catch (error) {
      throw QuranTranslationException(
        QuranTranslationFailureKind.integrity,
        'The installed tafsir pack failed verification.',
        error,
      );
    }
  }

  Future<InstalledTafsirPack> install(
    QuranTafsirPackSpec spec,
    QuranTranslationDownloadClient downloader, {
    required TranslationProgressCallback onProgress,
    void Function(QuranContentPackPhase)? onPhase,
  }) async {
    if (!spec.downloadable) {
      throw const QuranTranslationException(
        QuranTranslationFailureKind.unavailable,
        'This tafsir pack is not approved for download.',
      );
    }
    final paths = await _paths(spec);
    try {
      final filename = _filename(spec);
      final installed = await installQuranContentPack(
        paths: paths,
        filename: filename,
        spec: QuranContentPackSpec(
          resourceId: spec.resourceId,
          contentType: 'tafsir',
          languageCode: spec.language,
          title: spec.bookTitle ?? spec.name,
          sourceName: spec.source,
          sourceVersion: spec.sourceRevision ?? spec.version,
          sourceUri: spec.sourceUri == null ? null : Uri.parse(spec.sourceUri!),
          downloadUri: spec.downloadUri!,
          downloadSizeBytes: spec.sizeBytes!,
          sourceSha256: spec.sha256!,
          schemaVersion: spec.schemaVersion,
          license: spec.license,
          attribution: spec.attribution,
          numberingSystem: spec.numberingSystem,
        ),
        onPhase: onPhase,
        download: (file) => downloader.download(
          spec.downloadUri!,
          file,
          onProgress: onProgress,
        ),
        prepare: (file, staging) async {
          final pack = await _readPack(file, spec);
          await File(p.join(staging.path, _metadataName)).writeAsString(
            jsonEncode({
              'schema_version': spec.schemaVersion,
              'resource_id': spec.resourceId,
              'name': spec.name,
              'title': ?spec.bookTitle,
              'author': spec.author,
              'language': spec.language,
              'source': spec.source,
              'license': spec.license,
              'version': spec.version,
              'size_bytes': spec.sizeBytes,
              'sha256': spec.sha256,
              'ayah_coverage': spec.ayahCoverage,
              'updated': spec.updated,
              'installed_at_utc': DateTime.now().toUtc().toIso8601String(),
              if (spec.format == QuranTafsirPackFormat.maabSqlite) ...{
                'source_uri': spec.sourceUri,
                'source_revision': spec.sourceRevision,
                'license_uri': spec.licenseUri,
                'attribution': spec.attribution,
                'numbering_system': spec.numberingSystem,
                'installed_size_bytes': spec.sizeBytes,
              },
            }),
            flush: true,
          );
          return pack;
        },
      );
      if (spec.format == QuranTafsirPackFormat.maabSqlite) {
        return InstalledTafsirPack.sqlite(
          spec: spec,
          sqlite: MaabSqliteTafsirPack(
            _databaseFactory,
            File(p.join(paths.active.path, filename)),
          ),
        );
      }
      return installed;
    } on QuranContentPackException catch (error) {
      if (error.cause is QuranTranslationException) throw error.cause;
      throw QuranTranslationException(
        QuranTranslationFailureKind.integrity,
        'The tafsir pack could not be verified or activated.',
        error,
      );
    }
  }

  Future<void> remove(QuranTafsirPackSpec spec) async {
    final paths = await _paths(spec);
    await paths.remove();
  }

  void _verifyEntries(Map<String, String> entries, QuranTafsirPackSpec spec) {
    final surahs = entries.keys
        .map((key) => int.parse(key.split(':').first))
        .toSet();
    if (entries.length != spec.expectedEntries ||
        surahs.length != 114 ||
        entries.values.any((text) => text.trim().isEmpty)) {
      throw const FormatException('Tafsir pack coverage is incomplete');
    }
  }

  Future<QuranContentPackPaths> _paths(QuranTafsirPackSpec spec) async {
    final root = await _rootProvider();
    await root.create(recursive: true);
    return QuranContentPackPaths(root, spec.resourceId);
  }

  static Future<String> _checksum(File file) => file
      .openRead()
      .transform(sha256)
      .first
      .then((digest) => digest.toString());
}

/// Parses a Quranpedia tafsir-book dump (gzipped JSON) into plain-text
/// passage entries. Runs in an isolate via [compute].
Map<String, String> _parsePackFile(String path) {
  final bytes = File(path).readAsBytesSync();
  final decoded = jsonDecode(utf8.decode(gzip.decode(bytes)));
  if (decoded is! Map<String, dynamic>) {
    throw const FormatException('Tafsir pack root is invalid');
  }
  final license = decoded['license'];
  final book = decoded['book'];
  final ayahs = decoded['ayahs'];
  if (license is! Map<String, dynamic> ||
      book is! Map<String, dynamic> ||
      ayahs is! List<dynamic>) {
    throw const FormatException('Tafsir pack structure is invalid');
  }
  final entries = <String, String>{};
  for (final item in ayahs) {
    if (item is! Map<String, dynamic>) {
      throw const FormatException('Tafsir pack entry is invalid');
    }
    final surah = item['surah'];
    final ayah = item['ayah'];
    final content = item['content'];
    if (surah is! int || ayah is! int || content is! List<dynamic>) {
      throw const FormatException('Tafsir pack entry identity is invalid');
    }
    final texts = <String>[];
    for (final part in content) {
      if (part is Map<String, dynamic> && part['text'] is String) {
        final plain = _htmlToPlainText(part['text'] as String);
        if (plain.isNotEmpty) texts.add(plain);
      }
    }
    if (texts.isEmpty) {
      throw FormatException('Tafsir pack entry $surah:$ayah is empty');
    }
    entries['$surah:$ayah'] = texts.join('\n\n');
  }
  return entries;
}

String _htmlToPlainText(String html) {
  var text = html
      .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
      .replaceAll(
        RegExp(r'</(p|div|tr|table|hr)>', caseSensitive: false),
        '\n\n',
      )
      .replaceAll(RegExp(r'<[^>]+>'), '');
  text = text
      .replaceAll('&nbsp;', ' ')
      .replaceAll('&amp;', '&')
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&#39;', "'");
  text = text.replaceAll(RegExp(r'[ \t]+'), ' ');
  text = text.replaceAll(RegExp(r'\n{3,}'), '\n\n');
  return text.trim();
}
