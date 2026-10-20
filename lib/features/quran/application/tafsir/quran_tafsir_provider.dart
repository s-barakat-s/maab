import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

abstract interface class QuranTafsirProvider {
  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys);

  Future<QuranTafsirSourceInfo> getSourceInfo();
}

@immutable
final class QuranTafsirEntry {
  const QuranTafsirEntry({
    required this.key,
    required this.translation,
    this.footnotes,
  });

  final AyahKey key;
  final String translation;
  final String? footnotes;
}

@immutable
final class QuranTafsirSourceInfo {
  const QuranTafsirSourceInfo({
    required this.distributor,
    required this.originalPublisher,
    required this.translationKey,
    required this.sourceVersion,
    required this.sourceVersionStatus,
    required this.sourceLastModified,
    required this.browseUrl,
    required this.sourceChecksum,
  });

  final String distributor;
  final String originalPublisher;
  final String translationKey;
  final String sourceVersion;
  final String sourceVersionStatus;
  final String sourceLastModified;
  final String browseUrl;
  final String sourceChecksum;
}

final class QuranEncMuyassarTafsirProvider implements QuranTafsirProvider {
  QuranEncMuyassarTafsirProvider({AssetBundle? assetBundle})
    : _bundle = assetBundle ?? rootBundle;

  static const _assetRoot = 'quran_research/quranenc_arabic_moyassar';
  static const _artifactAsset =
      '$_assetRoot/quranenc_arabic_moyassar_tafsir.json';
  static const _manifestAsset =
      '$_assetRoot/quranenc_arabic_moyassar_manifest.json';
  static const _expectedAyahCount = 6236;

  final AssetBundle _bundle;
  Future<_TafsirBundle>? _loading;

  @override
  Future<List<QuranTafsirEntry>?> getEntries(List<AyahKey> keys) async {
    final bundle = await (_loading ??= _load());
    final entries = <QuranTafsirEntry>[];
    for (final key in keys) {
      final value = bundle.ayahs[key.toString()];
      if (value == null) return null;
      entries.add(
        QuranTafsirEntry(
          key: key,
          translation: value.translation,
          footnotes: value.footnotes,
        ),
      );
    }
    return List.unmodifiable(entries);
  }

  @override
  Future<QuranTafsirSourceInfo> getSourceInfo() async =>
      (await (_loading ??= _load())).sourceInfo;

  Future<_TafsirBundle> _load() async {
    final manifestValue = jsonDecode(await _bundle.loadString(_manifestAsset));
    if (manifestValue is! Map<String, dynamic>) {
      throw const FormatException('Tafsir manifest is invalid');
    }
    final expectedArtifactChecksum = _string(manifestValue, 'artifact_sha256');
    final artifactData = await _bundle.load(_artifactAsset);
    final artifactBytes = artifactData.buffer.asUint8List(
      artifactData.offsetInBytes,
      artifactData.lengthInBytes,
    );
    if (sha256.convert(artifactBytes).toString() != expectedArtifactChecksum) {
      throw const FormatException('Tafsir artifact checksum mismatch');
    }
    final artifactValue = jsonDecode(
      utf8.decode(artifactBytes, allowMalformed: false),
    );
    if (artifactValue is! Map<String, dynamic>) {
      throw const FormatException('Tafsir artifact is invalid');
    }
    final metadata = artifactValue['_meta'];
    final ayahValues = artifactValue['ayahs'];
    if (metadata is! Map<String, dynamic> ||
        ayahValues is! Map<String, dynamic> ||
        ayahValues.length != _expectedAyahCount) {
      throw const FormatException('Tafsir content is incomplete');
    }
    final sourceChecksum = _string(manifestValue, 'source_sha256');
    if (_string(metadata, 'source_sha256') != sourceChecksum ||
        metadata['surah_count'] != 114 ||
        metadata['ayah_count'] != _expectedAyahCount ||
        metadata['research_only'] != true) {
      throw const FormatException('Tafsir source identity mismatch');
    }
    final ayahs = <String, _TafsirValue>{};
    for (final entry in ayahValues.entries) {
      if (!RegExp(r'^\d{1,3}:\d{1,3}$').hasMatch(entry.key) ||
          entry.value is! Map<String, dynamic>) {
        throw const FormatException('Tafsir Ayah entry is invalid');
      }
      final value = entry.value! as Map<String, dynamic>;
      final translation = value['translation'];
      final footnotes = value['footnotes'];
      if (translation is! String ||
          translation.isEmpty ||
          (footnotes != null && footnotes is! String)) {
        throw const FormatException('Tafsir Ayah content is invalid');
      }
      ayahs[entry.key] = _TafsirValue(
        translation: translation,
        footnotes: footnotes as String?,
      );
    }
    return _TafsirBundle(
      ayahs: Map.unmodifiable(ayahs),
      sourceInfo: QuranTafsirSourceInfo(
        distributor: _string(manifestValue, 'distributor'),
        originalPublisher: _string(manifestValue, 'original_publisher'),
        translationKey: _string(manifestValue, 'translation_key'),
        sourceVersion: _string(manifestValue, 'source_version'),
        sourceVersionStatus: _string(manifestValue, 'source_version_status'),
        sourceLastModified: _string(manifestValue, 'source_last_modified'),
        browseUrl: _string(manifestValue, 'browse_url'),
        sourceChecksum: sourceChecksum,
      ),
    );
  }
}

String _string(Map<String, dynamic> values, String key) {
  final value = values[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Tafsir field $key is invalid');
  }
  return value;
}

final class _TafsirValue {
  const _TafsirValue({required this.translation, required this.footnotes});

  final String translation;
  final String? footnotes;
}

final class _TafsirBundle {
  const _TafsirBundle({required this.ayahs, required this.sourceInfo});

  final Map<String, _TafsirValue> ayahs;
  final QuranTafsirSourceInfo sourceInfo;
}
