import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

const _assetRoot = 'quran_research/qpc_v4_reflow';
const _manifestAsset = '$_assetRoot/manifest.json';
const _glyphArtifactAsset = '$_assetRoot/qpc_v4_reflow_glyphs.json';

String qpcV4PageFontFamily(int pageNumber) =>
    'MaabQpcV4TajweedPage${pageNumber}Reflow';

@immutable
final class QpcV4GlyphWord {
  const QpcV4GlyphWord({
    required this.key,
    required this.pageNumber,
    required this.codePoints,
    this.isAyahMarker = false,
  });

  final WordKey key;
  final int pageNumber;
  final List<int> codePoints;
  final bool isAyahMarker;

  String get glyphText => String.fromCharCodes(codePoints);
}

@immutable
final class QpcV4GlyphAyah {
  const QpcV4GlyphAyah({required this.key, required this.words});

  final AyahKey key;
  final List<QpcV4GlyphWord> words;
}

/// Research-only, lazy QPC V4 glyph source. The compact mapping is decoded
/// once; page fonts are registered only when an Ayah actually needs them.
final class QpcV4ReflowSource {
  QpcV4ReflowSource({AssetBundle? assetBundle})
    : _assetBundle = assetBundle ?? rootBundle;

  final AssetBundle _assetBundle;
  final Map<AyahKey, QpcV4GlyphAyah> _ayahCache = {};
  final Map<int, Future<void>> _fontLoads = {};
  Future<Map<String, Object?>>? _artifactFuture;

  Future<QpcV4GlyphAyah> loadAyah(AyahKey key) async {
    if (kReleaseMode) {
      throw StateError(
        'Research QPC V4 reflow assets are disabled in Release.',
      );
    }
    final cached = _ayahCache[key];
    if (cached != null) return cached;
    final artifact = await (_artifactFuture ??= _loadVerifiedArtifact());
    final rawAyahs = artifact['ayahs'];
    if (rawAyahs is! Map<String, Object?>) {
      throw const FormatException('QPC V4 reflow Ayah map is invalid');
    }
    final rawWords = rawAyahs[key.serialize()];
    if (rawWords is! List<Object?> || rawWords.length < 2) {
      throw StateError('QPC V4 glyph data is missing for $key');
    }
    final words = <QpcV4GlyphWord>[];
    for (var index = 0; index < rawWords.length; index++) {
      final rawWord = rawWords[index];
      if (rawWord is! List<Object?> || rawWord.length < 2) {
        throw FormatException(
          'QPC V4 glyph word is invalid at $key:${index + 1}',
        );
      }
      final page = rawWord.first;
      final codes = rawWord.skip(1).toList(growable: false);
      if (page is! int ||
          page < 1 ||
          page > 604 ||
          codes.any((value) => value is! int || value <= 0)) {
        throw FormatException(
          'QPC V4 glyph mapping is invalid at $key:${index + 1}',
        );
      }
      words.add(
        QpcV4GlyphWord(
          key: WordKey.fromAyah(key, index + 1),
          pageNumber: page,
          codePoints: codes.cast<int>(),
          isAyahMarker: index == rawWords.length - 1,
        ),
      );
    }
    final pages = words.map((word) => word.pageNumber).toSet();
    await Future.wait(pages.map(_loadPageFont));
    final ayah = QpcV4GlyphAyah(key: key, words: List.unmodifiable(words));
    _ayahCache[key] = ayah;
    return ayah;
  }

  Future<Map<String, Object?>> _loadVerifiedArtifact() async {
    final manifestValue = jsonDecode(
      await _assetBundle.loadString(_manifestAsset),
    );
    if (manifestValue is! Map<String, Object?> ||
        manifestValue['artifact_id'] !=
            'maab.qpc_v4_tajweed.reflow.research.v1' ||
        manifestValue['research_only'] != true ||
        manifestValue['production_approved'] != false ||
        manifestValue['schema_version'] != 1 ||
        manifestValue['ayah_count'] != 6236 ||
        manifestValue['page_font_count'] != 604) {
      throw const FormatException('QPC V4 reflow research identity mismatch');
    }
    final expectedChecksum = manifestValue['artifact_sha256'];
    if (expectedChecksum is! String ||
        !RegExp(r'^[a-f0-9]{64}$').hasMatch(expectedChecksum)) {
      throw const FormatException('QPC V4 reflow artifact checksum is invalid');
    }
    final data = await _assetBundle.load(_glyphArtifactAsset);
    final bytes = _bytes(data);
    if (sha256.convert(bytes).toString() != expectedChecksum) {
      throw const FormatException('QPC V4 reflow artifact checksum mismatch');
    }
    final value = jsonDecode(utf8.decode(bytes));
    if (value is! Map<String, Object?> ||
        value['schema_version'] != 1 ||
        value['edition'] != 'QPC V4 Tajweed' ||
        value['ayah_count'] != 6236) {
      throw const FormatException('QPC V4 reflow artifact contract mismatch');
    }
    return value;
  }

  Future<void> _loadPageFont(int pageNumber) =>
      _fontLoads[pageNumber] ??= _registerPageFont(pageNumber);

  Future<void> _registerPageFont(int pageNumber) async {
    final loader = FontLoader(qpcV4PageFontFamily(pageNumber));
    loader.addFont(_assetBundle.load('$_assetRoot/fonts/p$pageNumber.ttf'));
    await loader.load();
  }
}

Uint8List _bytes(ByteData data) =>
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
