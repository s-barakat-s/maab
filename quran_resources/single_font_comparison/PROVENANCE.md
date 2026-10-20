# Research-only Quran font comparison assets

These files support `tool/quran/quran_font_comparison_main.dart` only. They are
not registered as production Flutter assets.

## Amiri Quran

- File: `fonts/AmiriQuran.ttf`
- Upstream: <https://github.com/aliftype/amiri/blob/main/fonts/AmiriQuran.ttf>
- Downloaded from the upstream repository's raw file.
- Size: 167,976 bytes (164.04 KiB)
- Embedded family: Amiri Quran
- Embedded version: 1.003
- SHA-256: `8fa95faaf7bd18b71789f6f57312003e30c5029218a035e5baf613a0222ab82d`
- License: SIL Open Font License 1.1; the upstream license is preserved as
  `source/Amiri-OFL-1.1.txt`.
- Selected-text coverage: the font cmap covers every code point used by 1:7
  and 2:255 except U+065E ARABIC FATHA WITH TWO DOTS. Flutter may therefore use
  fallback rendering for that mark.

## KFGQPC Uthmanic Hafs

- File: `fonts/uthmanic_hafs_v20.ttf`
- Official release page: <https://qurancomplex.gov.sa/en/techquran/dev/>
- Official archive URL:
  <https://download.qurancomplex.gov.sa/resources_dev/UthmanicHafs_v2-0.zip>
- The official download host was unreachable during this task. The identically
  named archive was retrieved from a mirror and accepted only after both hashes
  exactly matched the checksums published by the King Fahd Glorious Quran
  Printing Complex.
- Archive size: 10,729,285 bytes (10.23 MiB)
- Official archive MD5: `CF6841AEA5B1D1FD70D032B43FF08278` (matched)
- Official archive SHA-1: `36EA5AB0D7EA1702F17FF43F9B50924CCCD77EBF`
  (matched)
- Font size: 795,444 bytes (776.80 KiB)
- Embedded family: `kfgqpc_hafs_uthmanic _script`
- Embedded version: 2.0
- SHA-256: `d560bbbc7a90a4f4d416d206a5ac48bd8a1ad00273d64d232f16ca54941bd041`
- License: the embedded EULA permits use, copying, and distribution free of
  cost subject to its stated conditions; it prohibits sale, modification,
  alteration, reverse engineering, decompilation, and disassembly.
- Selected-text coverage: the cmap covers every code point used by 1:7 and
  2:255, including the appended U+06DD Ayah ornament and Arabic-Indic digits.

## UthmanicHafs13 identity check

The release readme identifies the package as data Version 2.0, Update 13.0.
The package contains one font, `uthmanic_hafs_v20.ttf`, whose embedded version
is 2.0. Therefore `UthmanicHafs13` is a release/update label for this same
KFGQPC candidate, not a distinct font. The comparison page deliberately shows
an explanatory placeholder instead of loading a duplicate under a second name.

## Size accounting

- Fonts loaded by the comparison: 963,420 bytes (940.84 KiB) total.
- Complete research-only directory, including the verified source archive and
  license/readme files: 11,699,396 bytes (11.16 MiB).
- Network downloads performed: approximately 10.40 MiB, below the 25 MB limit.
