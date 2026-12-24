import 'package:flutter/foundation.dart';

enum QuranTafsirPackFormat { quranpediaJsonGzip, maabSqlite }

/// Downloadable tafsir metadata. Approval and hosting are independent.
@immutable
final class QuranTafsirPackSpec {
  const QuranTafsirPackSpec({
    required this.resourceId,
    required this.name,
    required this.author,
    required this.language,
    required this.source,
    required this.license,
    required this.version,
    required this.ayahCoverage,
    required this.updated,
    required this.approved,
    this.bookTitle,
    this.schemaVersion = 1,
    this.downloadUri,
    this.sizeBytes,
    this.sha256,
    this.expectedEntries,
    this.blockerReason,
    this.format = QuranTafsirPackFormat.quranpediaJsonGzip,
    this.sourceUri,
    this.sourceRevision,
    this.licenseUri,
    this.attribution,
    this.numberingSystem,
  });

  final String resourceId;
  final String name;
  final String? bookTitle;
  final int schemaVersion;
  final String author;
  final String language;
  final String source;
  final String license;
  final String version;

  /// Human-readable ayah coverage, e.g. passages covering all 6236 ayahs.
  final String ayahCoverage;
  final String updated;
  final bool approved;
  final Uri? downloadUri;
  final int? sizeBytes;
  final String? sha256;
  final int? expectedEntries;
  final String? blockerReason;
  final QuranTafsirPackFormat format;
  final String? sourceUri;
  final String? sourceRevision;
  final String? licenseUri;
  final String? attribution;
  final String? numberingSystem;

  bool get canOpenInstalled => approved && sizeBytes != null && sha256 != null;

  bool get downloadable => canOpenInstalled && downloadUri != null;

  /// Same pack identity at an older schema/size/hash, for opening an
  /// already-installed older pack file without forcing a re-download.
  QuranTafsirPackSpec withIdentity({
    required int schemaVersion,
    required int sizeBytes,
    required String sha256,
  }) => QuranTafsirPackSpec(
    resourceId: resourceId,
    name: name,
    bookTitle: bookTitle,
    schemaVersion: schemaVersion,
    author: author,
    language: language,
    source: source,
    license: license,
    version: version,
    ayahCoverage: ayahCoverage,
    updated: updated,
    approved: approved,
    downloadUri: downloadUri,
    sizeBytes: sizeBytes,
    sha256: sha256,
    expectedEntries: expectedEntries,
    blockerReason: blockerReason,
    format: format,
    sourceUri: sourceUri,
    sourceRevision: sourceRevision,
    licenseUri: licenseUri,
    attribution: attribution,
    numberingSystem: numberingSystem,
  );
}

/// Installed v1 pack identities (schema 1, editor footnotes inline).
/// v2 packs split footnotes into their own column; a v1 file already on
/// a user's device stays readable (read-time cleaning covers display),
/// and only a fresh download fetches v2.
const Map<String, ({int sizeBytes, String sha256})>
legacyTafsirPackV1Identities = {
  'tafsir.mukhtasar.ar': (
    sizeBytes: 2510848,
    sha256: '15720b650fc61615548a23ace0325620f2c0147d6031b2ccef4b50b82283f44a',
  ),
  'tafsir.saadi.ar': (
    sizeBytes: 14663680,
    sha256: '6d845715d4a11c25dca044ed802d4b67ee8c05af30cd0045351803298334c022',
  ),
  'tafsir.baghawi.ar': (
    sizeBytes: 23875584,
    sha256: '8b4dfe7cb34a9d65bd34b38888427a2db207e411e013fd8ea4258b48fcfeda42',
  ),
  'tafsir.ibn_kathir.ar': (
    sizeBytes: 33603584,
    sha256: 'b94d559168a29d2216b8aaca514b49057d112e76e1b75f3437c4233e24d25357',
  ),
};

const String muyassarTafsirId = 'muyassar';
const String saadiTafsirId = 'tafsir.saadi.ar';
const String ibnKathirTafsirId = 'tafsir.ibn_kathir.ar';
const String _r2 = 'https://pub-df0b4fb6aa354e23bd61003b73dbdf77.r2.dev';

/// Retains the original storage identity for opening existing installations.
const legacyIbnKathirPack = QuranTafsirPackSpec(
  resourceId: 'ibn-kathir-quranpedia-136',
  name: 'تفسير ابن كثير',
  author: 'أبو الفداء إسماعيل بن عمر بن كثير (ت ٧٧٤هـ)',
  language: 'ar',
  source:
      'الموسوعة القرآنية Quranpedia.net — تحقيق سامي سلامة، '
      'دار طيبة، الطبعة الثانية ١٤٢٠هـ',
  license:
      'رخصة بيانات الموسوعة القرآنية: استعمال مجاني داخل التطبيقات؛ '
      'التفاسير التراثية تراث مشترك',
  version: '2026-08-10',
  ayahCoverage: '٦٠٥٧ مقطعًا تغطي آيات المصحف كلها (٦٢٣٦ آية، ١١٤ سورة)',
  updated: '2026-08-10',
  approved: true,
  sizeBytes: 8335420,
  sha256: '26749df050617a92fb12e871395dcf1228a475e008d29035d71e61f75ed4f230',
  expectedEntries: 6057,
);

QuranTafsirPackSpec _tafsirCenterPack({
  required String id,
  required String name,
  required String title,
  required String author,
  required int size,
  required String sha,
  required String url,
}) {
  final uri = Uri.tryParse(url);
  return QuranTafsirPackSpec(
    resourceId: id,
    name: name,
    bookTitle: title,
    author: author,
    language: 'ar',
    source: 'مركز تفسير للدراسات القرآنية',
    sourceUri: 'https://huggingface.co/datasets/tafsircenter/tafsir-mcp-data',
    sourceRevision: 'dbbfa77518a724a10e72d8d7fd48d2d36a50fa9e',
    license: 'CC BY 4.0',
    licenseUri: 'https://creativecommons.org/licenses/by/4.0/',
    attribution: 'Tafsir Center for Quranic Studies (https://tafsir.net)',
    numberingSystem: 'kufi-6236',
    version: '2',
    schemaVersion: 2,
    ayahCoverage: 'المصحف كاملًا (٦٢٣٦ آية)',
    updated: '2026-12-20',
    approved: true,
    downloadUri: uri != null && uri.scheme == 'https' && uri.host.isNotEmpty
        ? uri
        : null,
    sizeBytes: size,
    sha256: sha,
    expectedEntries: 6236,
    format: QuranTafsirPackFormat.maabSqlite,
  );
}

final List<QuranTafsirPackSpec> quranTafsirPackCatalog = [
  _tafsirCenterPack(
    id: 'tafsir.mukhtasar.ar',
    name: 'المختصر في تفسير القرآن الكريم',
    title: 'المختصر في تفسير القرآن الكريم',
    author: 'مركز تفسير للدراسات القرآنية',
    size: 2211840,
    sha: '2e6aff29aa69fb01f6173d130693e7ad8ac2ec908da000e2b0cdfbfcef7348ec',
    url: const String.fromEnvironment(
      'MAAB_MUKHTASAR_PACK_URL',
      defaultValue: '$_r2/tafsir.mukhtasar.ar-v2.sqlite',
    ),
  ),
  _tafsirCenterPack(
    id: saadiTafsirId,
    name: 'تفسير السعدي',
    title: 'تيسير الكريم الرحمن في تفسير كلام المنان',
    author: 'عبد الرحمن بن ناصر السعدي (ت ١٣٧٦هـ)',
    size: 8843264,
    sha: '7f13f9abadf2deef94ee8cdebab1574ab4759383c589fa63e17ccd777bc191e1',
    url: const String.fromEnvironment(
      'MAAB_SAADI_PACK_URL',
      defaultValue: '$_r2/tafsir.saadi.ar-v2.sqlite',
    ),
  ),
  _tafsirCenterPack(
    id: 'tafsir.baghawi.ar',
    name: 'تفسير البغوي',
    title: 'معالم التنزيل',
    author: 'الحسين بن مسعود البغوي',
    size: 18092032,
    sha: '4073e65cc0bf9a8cde6786bfa92e3f6b526c7272bbcea24c8f5e7340b1054cf5',
    url: const String.fromEnvironment(
      'MAAB_BAGHAWI_PACK_URL',
      defaultValue: '$_r2/tafsir.baghawi.ar-v2.sqlite',
    ),
  ),
  _tafsirCenterPack(
    id: ibnKathirTafsirId,
    name: 'تفسير ابن كثير',
    title: 'تفسير القرآن العظيم',
    author: 'إسماعيل بن عمر بن كثير',
    size: 27557888,
    sha: 'cf6bd65a0340ac6456c1c1e27d4c2d3ac02ae0c74e13c5aa1a193f1c53b22611',
    url: const String.fromEnvironment(
      'MAAB_IBN_KATHIR_PACK_URL',
      defaultValue: '$_r2/tafsir.ibn_kathir.ar-v2.sqlite',
    ),
  ),
];
