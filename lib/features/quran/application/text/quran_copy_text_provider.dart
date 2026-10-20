import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

abstract interface class QuranCopyTextProvider {
  Future<List<String>?> getAyahTexts(List<AyahKey> keys);

  Future<QuranCopyTextSourceInfo> getSourceInfo();
}

@immutable
final class QuranCopyTextSourceInfo {
  const QuranCopyTextSourceInfo({
    required this.provider,
    required this.variant,
    required this.version,
    required this.officialSourceUrl,
    required this.downloadUrl,
    required this.licenseUrl,
    required this.sourceChecksum,
    required this.downloadOptions,
    required this.copyrightNotice,
  });

  final String provider;
  final String variant;
  final String version;
  final String officialSourceUrl;
  final String downloadUrl;
  final String licenseUrl;
  final String sourceChecksum;
  final Map<String, Object?> downloadOptions;
  final String copyrightNotice;
}

final class TanzilSimpleCopyTextProvider implements QuranCopyTextProvider {
  TanzilSimpleCopyTextProvider({AssetBundle? assetBundle})
    : _bundle = assetBundle ?? rootBundle;

  static const _assetRoot = 'quran_research/tanzil_simple_1_1_copy';
  static const _artifactAsset = '$_assetRoot/tanzil_simple_1_1_copy_text.json';
  static const _manifestAsset =
      '$_assetRoot/tanzil_simple_1_1_copy_text_manifest.json';
  static const _expectedAyahCount = 6236;

  final AssetBundle _bundle;
  Future<_CopyTextBundle>? _loading;

  @override
  Future<List<String>?> getAyahTexts(List<AyahKey> keys) async {
    final bundle = await (_loading ??= _load());
    final values = <String>[];
    for (final key in keys) {
      final value = bundle.ayahs[key.toString()];
      if (value == null) return null;
      values.add(value);
    }
    return List.unmodifiable(values);
  }

  @override
  Future<QuranCopyTextSourceInfo> getSourceInfo() async =>
      (await (_loading ??= _load())).sourceInfo;

  Future<_CopyTextBundle> _load() async {
    final manifestValue = jsonDecode(await _bundle.loadString(_manifestAsset));
    if (manifestValue is! Map<String, dynamic>) {
      throw const FormatException('Tanzil copy-text manifest is invalid');
    }
    final expectedArtifactChecksum = _string(manifestValue, 'artifact_sha256');
    final artifactData = await _bundle.load(_artifactAsset);
    final artifactBytes = artifactData.buffer.asUint8List(
      artifactData.offsetInBytes,
      artifactData.lengthInBytes,
    );
    if (sha256.convert(artifactBytes).toString() != expectedArtifactChecksum) {
      throw const FormatException('Tanzil copy-text checksum mismatch');
    }
    final artifactValue = jsonDecode(
      utf8.decode(artifactBytes, allowMalformed: false),
    );
    if (artifactValue is! Map<String, dynamic>) {
      throw const FormatException('Tanzil copy-text artifact is invalid');
    }
    final metadata = artifactValue['_meta'];
    final ayahValues = artifactValue['ayahs'];
    if (metadata is! Map<String, dynamic> ||
        ayahValues is! Map<String, dynamic> ||
        ayahValues.length != _expectedAyahCount) {
      throw const FormatException('Tanzil copy-text content is incomplete');
    }
    final sourceChecksum = _string(manifestValue, 'source_sha256');
    if (_string(metadata, 'source_sha256') != sourceChecksum ||
        metadata['ayah_count'] != _expectedAyahCount) {
      throw const FormatException('Tanzil copy-text identity mismatch');
    }
    final ayahs = <String, String>{};
    for (final entry in ayahValues.entries) {
      if (!RegExp(r'^\d{1,3}:\d{1,3}$').hasMatch(entry.key) ||
          entry.value is! String ||
          (entry.value! as String).isEmpty) {
        throw const FormatException('Tanzil copy-text Ayah is invalid');
      }
      ayahs[entry.key] = entry.value! as String;
    }
    final optionValues = manifestValue['download_options'];
    if (optionValues is! Map<String, dynamic>) {
      throw const FormatException('Tanzil download options are invalid');
    }
    return _CopyTextBundle(
      ayahs: Map.unmodifiable(ayahs),
      sourceInfo: QuranCopyTextSourceInfo(
        provider: _string(manifestValue, 'provider'),
        variant: _string(manifestValue, 'variant'),
        version: _string(manifestValue, 'version'),
        officialSourceUrl: _string(manifestValue, 'official_source_url'),
        downloadUrl: _string(manifestValue, 'download_url'),
        licenseUrl: _string(manifestValue, 'license_url'),
        sourceChecksum: sourceChecksum,
        downloadOptions: Map.unmodifiable(optionValues),
        copyrightNotice: _string(manifestValue, 'copyright_notice'),
      ),
    );
  }
}

String _string(Map<String, dynamic> values, String key) {
  final value = values[key];
  if (value is! String || value.isEmpty) {
    throw FormatException('Tanzil copy-text field $key is invalid');
  }
  return value;
}

final class _CopyTextBundle {
  const _CopyTextBundle({required this.ayahs, required this.sourceInfo});

  final Map<String, String> ayahs;
  final QuranCopyTextSourceInfo sourceInfo;
}
