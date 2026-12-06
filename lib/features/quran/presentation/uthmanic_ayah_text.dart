import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/quran/application/quran_build_mode.dart';

/// The verified KFGQPC Uthmanic Script HAFS Regular v2.0 research asset.
abstract final class KfgqpcUthmanicHafsFont {
  static const family = 'MaabKfgqpcUthmanicHafs';
  static const assetPath =
      'quran_research/single_font_comparison/fonts/uthmanic_hafs_v20.ttf';
  static const byteLength = 795444;
  static const sha256Checksum =
      'd560bbbc7a90a4f4d416d206a5ac48bd8a1ad00273d64d232f16ca54941bd041';

  static Future<void>? _loadFuture;

  static Future<void> load() {
    if (kReleaseMode && !isPrivateQuranQaBuild) {
      throw StateError(
        'KFGQPC Uthmanic Hafs is not approved for Release asset staging.',
      );
    }
    return _loadFuture ??= _loadVerifiedAsset(rootBundle);
  }

  static Future<void> _loadVerifiedAsset(AssetBundle bundle) async {
    final data = await bundle.load(assetPath);
    final bytes = data.buffer.asUint8List(
      data.offsetInBytes,
      data.lengthInBytes,
    );
    if (bytes.length != byteLength ||
        sha256.convert(bytes).toString() != sha256Checksum) {
      throw const FormatException(
        'KFGQPC Uthmanic Hafs font identity mismatch.',
      );
    }
    final loader = FontLoader(family)
      ..addFont(Future.value(ByteData.sublistView(bytes)));
    await loader.load();
  }
}

/// Reusable naturally wrapping Quran typography for Tafsir and future artwork.
final class UthmanicAyahText extends StatelessWidget {
  const UthmanicAyahText({
    required this.text,
    required this.ayahNumber,
    this.style,
    this.textAlign = TextAlign.center,
    this.semanticLabel,
    super.key,
  });

  final String text;
  final int ayahNumber;
  final TextStyle? style;
  final TextAlign textAlign;
  final String? semanticLabel;

  // KFGQPC's required-ligature feature turns the digit run itself into the
  // numbered Ayah ornament. U+06DD would therefore draw a second ornament.
  String get displayText =>
      '$text\u00A0${ArabicNumerals.integer(ayahNumber, groupThousands: false)}';

  @override
  Widget build(BuildContext context) => Text(
    displayText,
    textAlign: textAlign,
    textDirection: TextDirection.rtl,
    softWrap: true,
    semanticsLabel: semanticLabel,
    style: const TextStyle(
      fontFamily: KfgqpcUthmanicHafsFont.family,
      fontSize: 30,
      height: 1.55,
    ).merge(style).copyWith(fontFamily: KfgqpcUthmanicHafsFont.family),
  );
}
