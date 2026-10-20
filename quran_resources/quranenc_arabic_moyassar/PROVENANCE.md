# QuranEnc Arabic Tafsir Al-Muyassar — V1 research asset

This directory contains the MAAB V1 offline Tafsir Al-Muyassar research
artifact. QuranEnc.com is the distributor. QuranEnc attributes the Arabic
Tafsir Al-Muyassar to King Fahd Glorious Quran Printing Complex, Madinah.

This snapshot is not claimed to be byte-identical to the unavailable King
Fahd Complex `hafs_tafseerMouaser_v3.zip` archive.

## Source identity

- Translation key: `arabic_moyassar`
- Listing: https://quranenc.com/ar/browse/arabic_moyassar/
- API documentation: https://quranenc.com/ar/home/api/
- Download: https://quranenc.com/downloads/sqlite/arabic_moyassar.sqlite
- Download `Last-Modified`: `2025-03-25T14:27:05Z`
- Source SHA-256: `eb384e586487b089b826375d3f705d07e775e0019325da405e0337a9f6b3da04`
- Acquired: `2026-10-16`

QuranEnc's official Surah API accepted `arabic_moyassar` and returned all
seven Ayahs for Surah 1. On the acquisition date, however, the documented
Arabic translations-list endpoint returned an empty list, and the unfiltered
list omitted all Arabic datasets. QuranEnc therefore did not publish a
semantic version for this key through that API. The artifact records the
official download's Last-Modified timestamp as an unversioned source snapshot;
it does not invent a semantic version.

## Preserved source files

Files under `source/` are preserved responses or downloads and must not be
edited:

- `arabic_moyassar.sqlite`: original QuranEnc SQLite download.
- `translations_list_ar.json`: exact filtered-list response.
- `translations_list_all.json`: exact unfiltered-list response.
- `sura_001_api_response.json`: exact successful Surah API test response.
- `download_headers.txt`: response headers for the original SQLite download.

## Distribution conditions

QuranEnc's API page permits downloading and republishing its translation
content subject to preserving the content, identifying the publisher and
QuranEnc.com, stating the version, retaining version information, reporting
corrections to QuranEnc, following newer source releases, and avoiding
unsuitable advertising alongside Quran translations.

Because the list API did not expose a semantic version for this Arabic
dataset, any production publication should confirm the current version and
attribution requirements with QuranEnc before release. This asset remains
restricted to the existing Debug/Profile research pipeline.
