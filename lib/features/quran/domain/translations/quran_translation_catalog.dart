// Verified against QuranEnc's official list and raw SQLite downloads.
import 'quran_translation.dart';

final additionalQuranTranslations =
    List<QuranTranslationPackageSpec>.unmodifiable([
      QuranTranslationPackageSpec(
        key: "french_rashid",
        languageCode: "fr",
        languageName: "الفرنسية",
        title: "French Translation - Rachid Maach",
        publisher: "Rachid Maach",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.3",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1782043143000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/french_rashid.sqlite",
        ),
        downloadSizeBytes: 1376256,
        sourceSha256:
            "1c8d1f66f3ab8d708ba84db79b8c069dede23a3e40fff253d3ca14deafba87bf",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "german_rwwad",
        languageCode: "de",
        languageName: "الألمانية",
        title: "German Translation - Rowwad Translation Center",
        publisher: "Rowwad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.16",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1793539555000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/german_rwwad.sqlite",
        ),
        downloadSizeBytes: 1179648,
        sourceSha256:
            "0fb573cc43409a7fd5aa7dcefddee2da48fffb31f8900caabb4b96628613a1b0",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "spanish_garcia",
        languageCode: "es",
        languageName: "الإسبانية",
        title: "Spanish Translation - Isa Garcia",
        publisher: "Isa Garcia",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.2",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1772054067000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/spanish_garcia.sqlite",
        ),
        downloadSizeBytes: 1310720,
        sourceSha256:
            "63fb0541378f48feb7e9bde6216c85f36a50bda73d0082d21a18a3289bc1aa10",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "portuguese_nasr",
        languageCode: "pt",
        languageName: "البرتغالية",
        title: "Portuguese Translation - Helmi Nasr",
        publisher: "Helmi Nasr",
        sourceName: 'QuranEnc',
        sourceVersion: "1.4.1",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1771850195000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/portuguese_nasr.sqlite",
        ),
        downloadSizeBytes: 1310720,
        sourceSha256:
            "90cc75b18c3c30f4900ea2f03777d7f82f909fc6f01bc02ba64e922017a20057",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "turkish_rwwad",
        languageCode: "tr",
        languageName: "التركية",
        title: "Turkish Translation - Rowwad Translation Center",
        publisher: "Rowwad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.4",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1759071052000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/turkish_rwwad.sqlite",
        ),
        downloadSizeBytes: 1048576,
        sourceSha256:
            "577ab9743a9cfae3235bc2393ed85cf3133c39c29bb32d16c7dc733a4d68d89e",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "urdu_junagarhi",
        languageCode: "ur",
        languageName: "الأردية",
        title: "Urdu Translation - Muhammad Junagarhi",
        publisher: "Muhammad Junagarhi",
        sourceName: 'QuranEnc',
        sourceVersion: "1.1.3",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1755085049000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/urdu_junagarhi.sqlite",
        ),
        downloadSizeBytes: 6160384,
        sourceSha256:
            "20ccc96bd25e481ca248e8a02d354a316bda2b6fc325fd2aeb5cdd26f7fb11bb",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: true,
      ),
      QuranTranslationPackageSpec(
        key: "persian_ih",
        languageCode: "fa",
        languageName: "الفارسية",
        title: "Persian Translation - Rowwad Translation Center",
        publisher: "Rowwad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "1.1.3",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1771883634000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/persian_ih.sqlite",
        ),
        downloadSizeBytes: 1769472,
        sourceSha256:
            "937cc090d78fd93be80802d2ac7bfe91a6dc179996635eea2e6c6fd0227da365",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: true,
      ),
      QuranTranslationPackageSpec(
        key: "indonesian_affairs",
        languageCode: "id",
        languageName: "الإندونيسية",
        title: "Indonesian Translation - Ministry of Religious Affairs",
        publisher: "Ministry of Religious Affairs",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.1",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1750665512000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/indonesian_affairs.sqlite",
        ),
        downloadSizeBytes: 1409024,
        sourceSha256:
            "948f7c94943c55e3924b6a28178111a7eee9baabefb0e97a3a65534be8125103",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "bengali_rwwad",
        languageCode: "bn",
        languageName: "البنغالية",
        title: "Bengali Translation - Rowwad Translation Center",
        publisher: "Rowwad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "1.1.4",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1795425265000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/bengali_rwwad.sqlite",
        ),
        downloadSizeBytes: 3014656,
        sourceSha256:
            "a350a5528c7d4d6b83d7df25d7ba171ccb2b5e0a06566dc25f6e9921e387daf1",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "hindi_omari",
        languageCode: "hi",
        languageName: "الهندية",
        title: "Hindi Translation - Azizul Haq Al-Omari",
        publisher: "Azizul Haq Al-Omari",
        sourceName: 'QuranEnc',
        sourceVersion: "1.1.5",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1754421301000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/hindi_omari.sqlite",
        ),
        downloadSizeBytes: 3407872,
        sourceSha256:
            "9f5208ae22da5b6af4a9be95438cf5f35e0e195a91f217aa26b336f58efed31b",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "chinese_suliman",
        languageCode: "zh",
        languageName: "الصينية",
        title: "Chinese Translation - Muhammad Suleiman",
        publisher: "Muhammad Suleiman",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.8",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1760014298000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/chinese_suliman.sqlite",
        ),
        downloadSizeBytes: 917504,
        sourceSha256:
            "4f1b544720dde2babb845e1278b56678d2768ad830d9da491e328cb58c825fd7",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "swahili_rwwad",
        languageCode: "sw",
        languageName: "السواحيلية",
        title: "Swahili Translation - Rowad Translation Center",
        publisher: "Rowad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "1.0.6",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1796824477000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/swahili_rwwad.sqlite",
        ),
        downloadSizeBytes: 983040,
        sourceSha256:
            "75dc880193f847278e53dc436dee5802c475a0997078f1501db57ad51bb4be00",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
      QuranTranslationPackageSpec(
        key: "dutch_center",
        languageCode: "nl",
        languageName: "الهولندية",
        title: "Dutch Translation - Rowwad Translation Center",
        publisher: "Rowwad Translation Center",
        sourceName: 'QuranEnc',
        sourceVersion: "2.0.10",
        sourceLastUpdatedUtc: DateTime.fromMillisecondsSinceEpoch(
          1763559803000,
          isUtc: true,
        ),
        downloadUri: Uri.parse(
          "https://quranenc.com/downloads/sqlite/dutch_center.sqlite",
        ),
        downloadSizeBytes: 1212416,
        sourceSha256:
            "d0df7d315be4cb8285d8510cf73e5890450d2f892421bc491265d5dda815a0d7",
        expectedAyahCounts: rowwadEnglishTranslation.expectedAyahCounts,
        isRtl: false,
      ),
    ]);
