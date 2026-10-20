import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

const _distributor = 'QuranEnc.com';
const _originalPublisher = 'King Fahd Glorious Quran Printing Complex, Madinah';
const _translationKey = 'arabic_moyassar';
const _sourceSnapshot = '2025-03-25T14:27:05Z';
const _sourceVersion = 'unversioned-snapshot-2025-03-25';
const _browseUrl = 'https://quranenc.com/ar/browse/arabic_moyassar/';
const _apiDocsUrl = 'https://quranenc.com/ar/home/api/';
const _downloadUrl =
    'https://quranenc.com/downloads/sqlite/arabic_moyassar.sqlite';
const _listUrl =
    'https://quranenc.com/api/v1/translations/list?localization=ar';
const _filteredListUrl =
    'https://quranenc.com/api/v1/translations/list/ar/?localization=ar';
const _expectedSurahCount = 114;
const _expectedAyahCount = 6236;

Future<void> main(List<String> arguments) async {
  final command = arguments.isEmpty ? null : arguments.first;
  final options = _options(arguments.skip(1));
  if (command != 'build' && command != 'verify') _usage();
  final source = File(_requiredOption(options, 'source')).absolute;
  final listAll = File(_requiredOption(options, 'list-all')).absolute;
  final listArabic = File(_requiredOption(options, 'list-ar')).absolute;
  final core = File(_requiredOption(options, 'core')).absolute;
  final artifact = File(_requiredOption(options, 'artifact')).absolute;
  final manifest = File(_requiredOption(options, 'manifest')).absolute;
  if (command == 'build') {
    await _build(
      source: source,
      listAll: listAll,
      listArabic: listArabic,
      core: core,
      artifact: artifact,
      manifest: manifest,
    );
  } else {
    await _verify(
      source: source,
      listAll: listAll,
      listArabic: listArabic,
      core: core,
      artifact: artifact,
      manifest: manifest,
    );
  }
}

Future<void> _build({
  required File source,
  required File listAll,
  required File listArabic,
  required File core,
  required File artifact,
  required File manifest,
}) async {
  final parsed = await _parseAndValidate(
    source: source,
    listAll: listAll,
    listArabic: listArabic,
    core: core,
  );
  final sourceChecksum = await _checksum(source);
  final listAllChecksum = await _checksum(listAll);
  final listArabicChecksum = await _checksum(listArabic);
  final metadata = _metadata(
    sourceChecksum: sourceChecksum,
    listAllChecksum: listAllChecksum,
    listArabicChecksum: listArabicChecksum,
    listMetadataStatus: parsed.listMetadataStatus,
  );
  await _writeAtomically(
    artifact,
    '${jsonEncode(<String, Object>{'_meta': metadata, 'ayahs': parsed.ayahs})}\n',
  );
  final artifactChecksum = await _checksum(artifact);
  await _writeAtomically(
    manifest,
    '${const JsonEncoder.withIndent('  ').convert(<String, Object>{'artifact': artifact.uri.pathSegments.last, 'artifact_sha256': artifactChecksum, 'source_file': source.uri.pathSegments.last, 'list_all_file': listAll.uri.pathSegments.last, 'list_ar_file': listArabic.uri.pathSegments.last, ...metadata})}\n',
  );
  await _verify(
    source: source,
    listAll: listAll,
    listArabic: listArabic,
    core: core,
    artifact: artifact,
    manifest: manifest,
  );
}

Future<void> _verify({
  required File source,
  required File listAll,
  required File listArabic,
  required File core,
  required File artifact,
  required File manifest,
}) async {
  final parsed = await _parseAndValidate(
    source: source,
    listAll: listAll,
    listArabic: listArabic,
    core: core,
  );
  final sourceChecksum = await _checksum(source);
  final listAllChecksum = await _checksum(listAll);
  final listArabicChecksum = await _checksum(listArabic);
  final artifactChecksum = await _checksum(artifact);
  final expectedMetadata = _metadata(
    sourceChecksum: sourceChecksum,
    listAllChecksum: listAllChecksum,
    listArabicChecksum: listArabicChecksum,
    listMetadataStatus: parsed.listMetadataStatus,
  );
  final manifestValue = jsonDecode(await manifest.readAsString());
  if (manifestValue is! Map<String, dynamic>) {
    throw const FormatException('Tafsir manifest must be an object');
  }
  for (final entry in expectedMetadata.entries) {
    _expect(
      jsonEncode(manifestValue[entry.key]) == jsonEncode(entry.value),
      'Manifest metadata differs at ${entry.key}',
    );
  }
  _expect(
    manifestValue['artifact_sha256'] == artifactChecksum,
    'Tafsir artifact checksum mismatch',
  );

  final artifactValue = jsonDecode(await artifact.readAsString());
  if (artifactValue is! Map<String, dynamic>) {
    throw const FormatException('Tafsir artifact must be an object');
  }
  final metadata = artifactValue['_meta'];
  final ayahValues = artifactValue['ayahs'];
  _expect(
    metadata is Map<String, dynamic> &&
        jsonEncode(metadata) == jsonEncode(expectedMetadata),
    'Tafsir artifact metadata mismatch',
  );
  if (ayahValues is! Map<String, dynamic>) {
    throw const FormatException('Tafsir Ayah map is invalid');
  }
  _expect(
    ayahValues.length == _expectedAyahCount,
    'Tafsir artifact must contain exactly 6236 Ayahs',
  );
  for (final entry in parsed.ayahs.entries) {
    _expect(
      jsonEncode(ayahValues[entry.key]) == jsonEncode(entry.value),
      'Tafsir content differs from source at ${entry.key}',
    );
  }
  stdout.writeln(
    'QuranEnc Al-Muyassar verified: '
    '$_expectedSurahCount Surahs, $_expectedAyahCount Ayahs',
  );
  stdout.writeln('Source SHA-256: $sourceChecksum');
  stdout.writeln('Artifact SHA-256: $artifactChecksum');
  stdout.writeln('Version status: ${parsed.listMetadataStatus}');
}

Future<_ParsedTafsir> _parseAndValidate({
  required File source,
  required File listAll,
  required File listArabic,
  required File core,
}) async {
  for (final file in [source, listAll, listArabic, core]) {
    _expect(await file.exists(), 'Required source is missing: ${file.path}');
  }
  final listAllValue = jsonDecode(await listAll.readAsString());
  final listArabicValue = jsonDecode(await listArabic.readAsString());
  final allTranslations = _translationList(listAllValue, 'unfiltered');
  final arabicTranslations = _translationList(listArabicValue, 'Arabic');
  final listed = [...allTranslations, ...arabicTranslations]
      .where(
        (value) =>
            value is Map<String, dynamic> && value['key'] == _translationKey,
      )
      .cast<Map<String, dynamic>>()
      .toList(growable: false);
  final listMetadataStatus = listed.isEmpty
      ? 'QuranEnc translations-list API omitted Arabic datasets on '
            '2026-10-16; no semantic version was published for '
            '$_translationKey.'
      : 'QuranEnc translations-list version: ${listed.single['version']}';

  sqfliteFfiInit();
  final sourceDatabase = await databaseFactoryFfi.openDatabase(
    source.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  final coreDatabase = await databaseFactoryFfi.openDatabase(
    core.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final coreRows = await coreDatabase.query(
      'surahs',
      columns: ['number', 'ayah_count'],
      orderBy: 'number ASC',
    );
    _expect(
      coreRows.length == _expectedSurahCount,
      'Core must have 114 Surahs',
    );
    final coreCounts = <int, int>{
      for (final row in coreRows)
        row['number']! as int: row['ayah_count']! as int,
    };
    final rows = await sourceDatabase.query(
      'translations',
      columns: ['sura', 'aya', 'translation', 'footnotes'],
      orderBy: 'sura ASC, aya ASC',
    );
    _expect(rows.length == _expectedAyahCount, 'Expected exactly 6236 rows');
    final ayahs = <String, Object?>{};
    final counts = <int, int>{};
    for (final row in rows) {
      final surah = row['sura'];
      final ayah = row['aya'];
      final translation = row['translation'];
      final footnotes = row['footnotes'];
      _expect(surah is int && surah >= 1 && surah <= 114, 'Invalid Surah');
      _expect(ayah is int && ayah >= 1, 'Invalid Ayah');
      _expect(
        translation is String && translation.isNotEmpty,
        'Empty tafsir at $surah:$ayah',
      );
      _expect(
        footnotes == null || footnotes is String,
        'Invalid footnotes at $surah:$ayah',
      );
      final surahNumber = surah as int;
      final ayahNumber = ayah as int;
      final expectedAyah = (counts[surahNumber] ?? 0) + 1;
      _expect(
        ayahNumber == expectedAyah,
        'Reordered or missing Ayah at $surahNumber:$ayahNumber',
      );
      counts[surahNumber] = expectedAyah;
      final key = '$surahNumber:$ayahNumber';
      _expect(!ayahs.containsKey(key), 'Duplicate Ayah identity $key');
      ayahs[key] = <String, Object?>{
        'translation': translation,
        'footnotes': footnotes,
      };
    }
    _expect(counts.length == _expectedSurahCount, 'Expected 114 Surahs');
    for (var surah = 1; surah <= _expectedSurahCount; surah++) {
      _expect(
        counts[surah] == coreCounts[surah],
        'Surah $surah count differs from Quran Core',
      );
    }
    return _ParsedTafsir(
      ayahs: Map.unmodifiable(ayahs),
      listMetadataStatus: listMetadataStatus,
    );
  } finally {
    await sourceDatabase.close();
    await coreDatabase.close();
  }
}

List<dynamic> _translationList(Object? value, String label) {
  if (value is! Map<String, dynamic> || value['translations'] is! List) {
    throw FormatException('QuranEnc $label translations list is invalid');
  }
  return value['translations']! as List<dynamic>;
}

Map<String, Object> _metadata({
  required String sourceChecksum,
  required String listAllChecksum,
  required String listArabicChecksum,
  required String listMetadataStatus,
}) => <String, Object>{
  'distributor': _distributor,
  'original_publisher': _originalPublisher,
  'translation_key': _translationKey,
  'source_version': _sourceVersion,
  'source_version_status': listMetadataStatus,
  'source_last_modified': _sourceSnapshot,
  'browse_url': _browseUrl,
  'api_docs_url': _apiDocsUrl,
  'download_url': _downloadUrl,
  'translations_list_url': _listUrl,
  'translations_list_ar_url': _filteredListUrl,
  'source_sha256': sourceChecksum,
  'translations_list_sha256': listAllChecksum,
  'translations_list_ar_sha256': listArabicChecksum,
  'surah_count': _expectedSurahCount,
  'ayah_count': _expectedAyahCount,
  'distribution_terms_url': _apiDocsUrl,
  'research_only': true,
};

Future<String> _checksum(File file) =>
    file.openRead().transform(sha256).first.then((digest) => digest.toString());

Future<void> _writeAtomically(File target, String contents) async {
  await target.parent.create(recursive: true);
  final staging = File('${target.path}.staging');
  if (await staging.exists()) await staging.delete();
  await staging.writeAsString(contents, encoding: utf8, flush: true);
  if (await target.exists()) await target.delete();
  await staging.rename(target.path);
}

Map<String, String> _options(Iterable<String> arguments) {
  final values = <String, String>{};
  final items = arguments.toList(growable: false);
  for (var index = 0; index < items.length; index += 2) {
    if (index + 1 >= items.length || !items[index].startsWith('--')) _usage();
    values[items[index].substring(2)] = items[index + 1];
  }
  return values;
}

String _requiredOption(Map<String, String> options, String name) {
  final value = options[name];
  if (value == null || value.isEmpty) _usage();
  return value;
}

Never _usage() {
  stderr.writeln(
    'Usage: dart run tool/quran/quranenc/build_quranenc_muyassar.dart '
    '<build|verify> --source <sqlite> --list-all <json> --list-ar <json> '
    '--core <db> --artifact <json> --manifest <json>',
  );
  exitCode = 64;
  throw const FormatException('Invalid QuranEnc tafsir command');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

final class _ParsedTafsir {
  const _ParsedTafsir({required this.ayahs, required this.listMetadataStatus});

  final Map<String, Object?> ayahs;
  final String listMetadataStatus;
}
