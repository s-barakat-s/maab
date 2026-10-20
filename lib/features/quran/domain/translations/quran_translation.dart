import 'package:flutter/foundation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';

@immutable
final class QuranTranslationPackageSpec {
  const QuranTranslationPackageSpec({
    required this.key,
    required this.languageCode,
    required this.title,
    required this.publisher,
    required this.sourceName,
    required this.sourceVersion,
    required this.sourceLastUpdatedUtc,
    required this.downloadUri,
    required this.downloadSizeBytes,
    required this.sourceSha256,
    required this.expectedAyahCounts,
  });

  final String key;
  final String languageCode;
  final String title;
  final String publisher;
  final String sourceName;
  final String sourceVersion;
  final DateTime sourceLastUpdatedUtc;
  final Uri downloadUri;
  final int downloadSizeBytes;
  final String sourceSha256;
  final List<int> expectedAyahCounts;

  int get expectedSurahCount => expectedAyahCounts.length;
  int get expectedAyahCount => expectedAyahCounts.fold(0, (a, b) => a + b);
}

final QuranTranslationPackageSpec rowwadEnglishTranslation =
    QuranTranslationPackageSpec(
      key: 'english_rwwad',
      languageCode: 'en',
      title: 'English Translation - Rowwad Translation Center',
      publisher: 'Rowwad Translation Center',
      sourceName: 'QuranEnc',
      sourceVersion: '1.0.19',
      sourceLastUpdatedUtc: DateTime.utc(2026, 3, 12, 20, 45, 25),
      downloadUri: Uri.parse(
        'https://quranenc.com/downloads/sqlite/english_rwwad.sqlite',
      ),
      downloadSizeBytes: 1245184,
      sourceSha256:
          '77e2ede3d8e6d6b5c6e16ff78eda2d2b6cc0a6b7489c94a5dde4f7481f5fdee8',
      expectedAyahCounts: const [
        7,
        286,
        200,
        176,
        120,
        165,
        206,
        75,
        129,
        109,
        123,
        111,
        43,
        52,
        99,
        128,
        111,
        110,
        98,
        135,
        112,
        78,
        118,
        64,
        77,
        227,
        93,
        88,
        69,
        60,
        34,
        30,
        73,
        54,
        45,
        83,
        182,
        88,
        75,
        85,
        54,
        53,
        89,
        59,
        37,
        35,
        38,
        29,
        18,
        45,
        60,
        49,
        62,
        55,
        78,
        96,
        29,
        22,
        24,
        13,
        14,
        11,
        11,
        18,
        12,
        12,
        30,
        52,
        52,
        44,
        28,
        28,
        20,
        56,
        40,
        31,
        50,
        40,
        46,
        42,
        29,
        19,
        36,
        25,
        22,
        17,
        19,
        26,
        30,
        20,
        15,
        21,
        11,
        8,
        8,
        19,
        5,
        8,
        8,
        11,
        11,
        8,
        3,
        9,
        5,
        4,
        7,
        3,
        6,
        3,
        5,
        4,
        5,
        6,
      ],
    );

@immutable
final class QuranTranslationEntry {
  const QuranTranslationEntry({
    required this.key,
    required this.translation,
    this.footnotes,
  });

  final AyahKey key;
  final String translation;
  final String? footnotes;
}

abstract interface class QuranTranslationRepository {
  Future<QuranTranslationEntry?> getEntry(AyahKey key);

  Future<void> close();
}

enum QuranTranslationFailureKind {
  network,
  insufficientStorage,
  integrity,
  unavailable,
}

final class QuranTranslationException implements Exception {
  const QuranTranslationException(this.kind, this.message, [this.cause]);

  final QuranTranslationFailureKind kind;
  final String message;
  final Object? cause;

  @override
  String toString() => 'QuranTranslationException($kind): $message';
}
