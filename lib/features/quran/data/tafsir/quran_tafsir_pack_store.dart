import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:tasbeh/features/quran/application/tafsir/quran_tafsir_provider.dart';
import 'package:tasbeh/features/quran/data/translations/quran_translation_store.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/tafsir/quran_tafsir_pack.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';

typedef TafsirPackRootProvider = Future<Directory> Function();

/// Downloaded tafsir pack, parsed into passage entries keyed `surah:ayah`.
final class InstalledTafsirPack {
  const InstalledTafsirPack({required this.spec, required this.entries});

  final QuranTafsirPackSpec spec;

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
    distributor: pack.spec.source,
    originalPublisher: pack.spec.author,
    translationKey: pack.spec.resourceId,
    sourceVersion: pack.spec.version,
    sourceVersionStatus: pack.spec.license,
    sourceLastModified: pack.spec.updated,
    browseUrl: 'https://quranpedia.net',
    sourceChecksum: pack.spec.sha256 ?? '',
  );
}

/// Pack storage reusing the translation download client and the same
/// staging/backup atomic-activation pattern as [QuranTranslationStore];
/// no parallel download system.
final class QuranTafsirPackStore {
  QuranTafsirPackStore({TafsirPackRootProvider? rootProvider})
    : _rootProvider = rootProvider ?? _defaultRoot;

  static const _packName = 'pack.json.gz';
  static const _metadataName = 'metadata.json';

  final TafsirPackRootProvider _rootProvider;

  static Future<Directory> _defaultRoot() async => Directory(
    p.join((await getApplicationSupportDirectory()).path, 'quran_tafsir_packs'),
  );

  Future<InstalledTafsirPack?> openInstalled(QuranTafsirPackSpec spec) async {
    final paths = await _paths(spec);
    await _recover(paths);
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    if (!await paths.active.exists()) return null;
    try {
      final file = File(p.join(paths.active.path, _packName));
      if (!await file.exists() ||
          await file.length() != spec.sizeBytes ||
          await _checksum(file) != spec.sha256) {
        throw const FormatException('Installed tafsir pack identity mismatch');
      }
      final entries = await compute(_parsePackFile, file.path);
      _verifyEntries(entries, spec);
      return InstalledTafsirPack(spec: spec, entries: entries);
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
  }) async {
    if (!spec.downloadable) {
      throw const QuranTranslationException(
        QuranTranslationFailureKind.unavailable,
        'This tafsir pack is not approved for download.',
      );
    }
    final paths = await _paths(spec);
    await _recover(paths);
    if (await paths.staging.exists()) {
      await paths.staging.delete(recursive: true);
    }
    await paths.staging.create(recursive: true);
    try {
      final file = File(p.join(paths.staging.path, _packName));
      await downloader.download(
        spec.downloadUri!,
        file,
        onProgress: onProgress,
      );
      if (await file.length() != spec.sizeBytes ||
          await _checksum(file) != spec.sha256) {
        throw const QuranTranslationException(
          QuranTranslationFailureKind.integrity,
          'Downloaded tafsir pack identity mismatch.',
        );
      }
      final entries = await compute(_parsePackFile, file.path);
      _verifyEntries(entries, spec);
      await File(p.join(paths.staging.path, _metadataName)).writeAsString(
        jsonEncode({
          'schema_version': 1,
          'resource_id': spec.resourceId,
          'name': spec.name,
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
        }),
        flush: true,
      );
      await _activate(paths);
      return InstalledTafsirPack(spec: spec, entries: entries);
    } on QuranTranslationException {
      rethrow;
    } on Object catch (error) {
      throw QuranTranslationException(
        QuranTranslationFailureKind.integrity,
        'The tafsir pack could not be verified or activated.',
        error,
      );
    } finally {
      if (await paths.staging.exists()) {
        await paths.staging.delete(recursive: true);
      }
      await _recover(paths);
    }
  }

  Future<void> remove(QuranTafsirPackSpec spec) async {
    final paths = await _paths(spec);
    for (final directory in [paths.staging, paths.backup, paths.active]) {
      if (await directory.exists()) await directory.delete(recursive: true);
    }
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

  Future<_PackPaths> _paths(QuranTafsirPackSpec spec) async {
    final root = await _rootProvider();
    await root.create(recursive: true);
    final safeId = spec.resourceId.replaceAll(RegExp('[^a-zA-Z0-9_-]'), '_');
    return _PackPaths(
      active: Directory(p.join(root.path, safeId)),
      staging: Directory(p.join(root.path, '.$safeId.staging')),
      backup: Directory(p.join(root.path, '.$safeId.backup')),
    );
  }

  Future<void> _recover(_PackPaths paths) async {
    if (!await paths.active.exists() && await paths.backup.exists()) {
      await paths.backup.rename(paths.active.path);
    } else if (await paths.active.exists() && await paths.backup.exists()) {
      await paths.backup.delete(recursive: true);
    }
  }

  Future<void> _activate(_PackPaths paths) async {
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

  static Future<String> _checksum(File file) => file
      .openRead()
      .transform(sha256)
      .first
      .then((digest) => digest.toString());
}

final class _PackPaths {
  const _PackPaths({
    required this.active,
    required this.staging,
    required this.backup,
  });

  final Directory active;
  final Directory staging;
  final Directory backup;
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
