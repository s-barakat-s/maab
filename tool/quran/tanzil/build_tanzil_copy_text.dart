import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:xml/xml.dart';

const _provider = 'Tanzil Project';
const _variant = 'Simple';
const _version = '1.1';
const _officialSourceUrl = 'https://tanzil.net/pub/download/index.php';
const _downloadUrl =
    'https://tanzil.net/pub/download/index.php?'
    'quranType=simple&outType=xml&marks=true&tatweel=true&agree=true';
const _licenseUrl = 'https://tanzil.net/docs/Text_License';
const _expectedSurahCount = 114;
const _expectedAyahCount = 6236;
const _downloadOptions = <String, Object>{
  'quran_text_type': 'Simple',
  'file_format': 'XML',
  'pause_marks': true,
  'sajdah_signs': false,
  'rub_el_hizb_signs': false,
  'tatweel_below_superscript_alefs': true,
  'sequential_tanweens': false,
};

Future<void> main(List<String> arguments) async {
  final command = arguments.isEmpty ? null : arguments.first;
  final options = _options(arguments.skip(1));
  if (command != 'build' && command != 'verify') {
    _usage();
  }
  final source = File(_requiredOption(options, 'source')).absolute;
  final core = File(_requiredOption(options, 'core')).absolute;
  final artifact = File(_requiredOption(options, 'artifact')).absolute;
  final manifest = File(_requiredOption(options, 'manifest')).absolute;
  if (command == 'build') {
    await _build(
      source: source,
      core: core,
      artifact: artifact,
      manifest: manifest,
    );
  } else {
    await _verify(
      source: source,
      core: core,
      artifact: artifact,
      manifest: manifest,
    );
  }
}

Future<void> _build({
  required File source,
  required File core,
  required File artifact,
  required File manifest,
}) async {
  final parsed = await _parseAndValidateSource(source, core);
  final sourceChecksum = await _checksum(source);
  final artifactData = <String, Object>{
    '_meta': _metadata(
      sourceChecksum: sourceChecksum,
      copyrightNotice: parsed.copyrightNotice,
    ),
    'ayahs': parsed.ayahs,
  };
  await _writeAtomically(artifact, '${jsonEncode(artifactData)}\n');
  final artifactChecksum = await _checksum(artifact);
  final manifestData = <String, Object>{
    'artifact': artifact.uri.pathSegments.last,
    'artifact_sha256': artifactChecksum,
    'source_file': source.uri.pathSegments.last,
    'source_sha256': sourceChecksum,
    ..._metadata(
      sourceChecksum: sourceChecksum,
      copyrightNotice: parsed.copyrightNotice,
    ),
  };
  await _writeAtomically(
    manifest,
    '${const JsonEncoder.withIndent('  ').convert(manifestData)}\n',
  );
  await _verify(
    source: source,
    core: core,
    artifact: artifact,
    manifest: manifest,
  );
}

Future<void> _verify({
  required File source,
  required File core,
  required File artifact,
  required File manifest,
}) async {
  final parsed = await _parseAndValidateSource(source, core);
  final manifestValue = jsonDecode(await manifest.readAsString());
  if (manifestValue is! Map<String, dynamic>) {
    throw const FormatException('Copy-text manifest must be an object');
  }
  final sourceChecksum = await _checksum(source);
  final artifactChecksum = await _checksum(artifact);
  _expect(manifestValue['provider'] == _provider, 'Unexpected provider');
  _expect(manifestValue['variant'] == _variant, 'Unexpected variant');
  _expect(manifestValue['version'] == _version, 'Unexpected version');
  _expect(
    manifestValue['official_source_url'] == _officialSourceUrl,
    'Unexpected source URL',
  );
  _expect(
    manifestValue['download_url'] == _downloadUrl,
    'Unexpected download URL',
  );
  _expect(
    manifestValue['license_url'] == _licenseUrl,
    'Unexpected license URL',
  );
  _expect(
    manifestValue['source_sha256'] == sourceChecksum,
    'Downloaded XML checksum mismatch',
  );
  _expect(
    manifestValue['artifact_sha256'] == artifactChecksum,
    'Copy-text artifact checksum mismatch',
  );
  _expect(
    manifestValue['copyright_notice'] == parsed.copyrightNotice,
    'Copyright notice mismatch',
  );
  _expect(
    _jsonEquals(manifestValue['download_options'], _downloadOptions),
    'Download options mismatch',
  );

  final artifactValue = jsonDecode(await artifact.readAsString());
  if (artifactValue is! Map<String, dynamic>) {
    throw const FormatException('Copy-text artifact must be an object');
  }
  final metadata = artifactValue['_meta'];
  final ayahValues = artifactValue['ayahs'];
  if (metadata is! Map<String, dynamic> ||
      ayahValues is! Map<String, dynamic>) {
    throw const FormatException('Copy-text artifact structure is invalid');
  }
  _expect(
    metadata['source_sha256'] == sourceChecksum &&
        metadata['copyright_notice'] == parsed.copyrightNotice &&
        metadata['ayah_count'] == _expectedAyahCount,
    'Copy-text artifact metadata mismatch',
  );
  _expect(
    ayahValues.length == _expectedAyahCount,
    'Copy-text artifact must contain exactly 6236 Ayahs',
  );
  for (final entry in parsed.ayahs.entries) {
    _expect(
      ayahValues[entry.key] == entry.value,
      'Copy-text value differs from XML at ${entry.key}',
    );
  }
  stdout.writeln(
    'Tanzil Simple 1.1 copy text verified: '
    '$_expectedSurahCount Surahs, $_expectedAyahCount Ayahs',
  );
  stdout.writeln('Source SHA-256: $sourceChecksum');
  stdout.writeln('Artifact SHA-256: $artifactChecksum');
}

Future<_ParsedTanzil> _parseAndValidateSource(File source, File core) async {
  if (!await source.exists()) {
    throw StateError('Downloaded Tanzil XML is missing');
  }
  if (!await core.exists()) {
    throw StateError('Quran Core database is missing');
  }
  final sourceText = utf8.decode(
    await source.readAsBytes(),
    allowMalformed: false,
  );
  final document = XmlDocument.parse(sourceText);
  final notice = document.descendants
      .whereType<XmlComment>()
      .map((comment) => comment.value)
      .firstWhere(
        (value) => value.contains('Tanzil Quran Text (Simple, Version 1.1)'),
        orElse: () => throw StateError('Tanzil copyright notice is missing'),
      );
  final surahs = document.findAllElements('sura').toList(growable: false);
  _expect(surahs.length == _expectedSurahCount, 'Expected 114 Surahs');
  final coreCounts = await _coreSurahCounts(core);
  final ayahs = <String, String>{};
  for (var surahOffset = 0; surahOffset < surahs.length; surahOffset++) {
    final surah = surahs[surahOffset];
    final surahNumber = _positiveIndex(surah, 'index');
    _expect(
      surahNumber == surahOffset + 1,
      'Surah identities are not contiguous',
    );
    final expectedAyahs = coreCounts[surahNumber];
    _expect(
      expectedAyahs != null,
      'Surah $surahNumber is absent from Quran Core',
    );
    final sourceAyahs = surah.findElements('aya').toList(growable: false);
    _expect(
      sourceAyahs.length == expectedAyahs,
      'Surah $surahNumber count differs from Quran Core',
    );
    for (var ayahOffset = 0; ayahOffset < sourceAyahs.length; ayahOffset++) {
      final ayah = sourceAyahs[ayahOffset];
      final ayahNumber = _positiveIndex(ayah, 'index');
      _expect(
        ayahNumber == ayahOffset + 1,
        'Ayah identities are not contiguous',
      );
      final textAttribute = ayah.getAttributeNode('text');
      _expect(
        textAttribute != null,
        'Ayah $surahNumber:$ayahNumber has no text',
      );
      final text = textAttribute!.value;
      _expect(text.isNotEmpty, 'Ayah $surahNumber:$ayahNumber has empty text');
      final key = '$surahNumber:$ayahNumber';
      _expect(!ayahs.containsKey(key), 'Duplicate Ayah identity $key');
      ayahs[key] = text;
    }
  }
  _expect(ayahs.length == _expectedAyahCount, 'Expected exactly 6236 Ayahs');
  return _ParsedTanzil(ayahs: ayahs, copyrightNotice: notice);
}

Future<Map<int, int>> _coreSurahCounts(File core) async {
  sqfliteFfiInit();
  final database = await databaseFactoryFfi.openDatabase(
    core.path,
    options: OpenDatabaseOptions(readOnly: true, singleInstance: false),
  );
  try {
    final rows = await database.query(
      'surahs',
      columns: ['number', 'ayah_count'],
      orderBy: 'number ASC',
    );
    _expect(
      rows.length == _expectedSurahCount,
      'Quran Core must contain 114 Surahs',
    );
    return <int, int>{
      for (final row in rows) row['number']! as int: row['ayah_count']! as int,
    };
  } finally {
    await database.close();
  }
}

Map<String, Object> _metadata({
  required String sourceChecksum,
  required String copyrightNotice,
}) => <String, Object>{
  'provider': _provider,
  'variant': _variant,
  'version': _version,
  'official_source_url': _officialSourceUrl,
  'download_url': _downloadUrl,
  'download_options': _downloadOptions,
  'license_url': _licenseUrl,
  'source_sha256': sourceChecksum,
  'surah_count': _expectedSurahCount,
  'ayah_count': _expectedAyahCount,
  'copyright_notice': copyrightNotice,
};

int _positiveIndex(XmlElement element, String name) {
  final value = int.tryParse(element.getAttribute(name) ?? '');
  if (value == null || value < 1) {
    throw FormatException('Invalid $name on ${element.name.local}');
  }
  return value;
}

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
    'Usage: dart run tool/quran/tanzil/build_tanzil_copy_text.dart '
    '<build|verify> --source <xml> --core <db> '
    '--artifact <json> --manifest <json>',
  );
  exitCode = 64;
  throw const FormatException('Invalid Tanzil copy-text command');
}

void _expect(bool condition, String message) {
  if (!condition) throw StateError(message);
}

bool _jsonEquals(Object? left, Object? right) =>
    jsonEncode(left) == jsonEncode(right);

final class _ParsedTanzil {
  const _ParsedTanzil({required this.ayahs, required this.copyrightNotice});

  final Map<String, String> ayahs;
  final String copyrightNotice;
}
