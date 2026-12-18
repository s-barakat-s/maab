import 'package:flutter/foundation.dart';

/// TASK 15 — extra tafsir resource packs.
///
/// Packs are downloaded on demand and never bundled in the base APK.
/// Rights were checked before cataloguing:
/// - Ibn Kathir (classical, d. 774 AH): Quranpedia official dump, data
///   license permits free use inside apps; classical tafsirs are stated
///   shared heritage. Attribution shown in-app anyway.
/// - Al-Sa'di: Quranpedia dump exists, but its license keeps contemporary
///   works as their authors'/publishers' property and the edition rights
///   are unconfirmed, so it stays BLOCKED here until written confirmation
///   (Tafsir Center CC BY 4.0 corpus is the fallback source).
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
    this.downloadUri,
    this.sizeBytes,
    this.sha256,
    this.expectedEntries,
    this.blockerReason,
  });

  final String resourceId;
  final String name;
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

  bool get downloadable =>
      approved && downloadUri != null && sizeBytes != null && sha256 != null;
}

const String muyassarTafsirId = 'muyassar';

final List<QuranTafsirPackSpec> quranTafsirPackCatalog = [
  QuranTafsirPackSpec(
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
    downloadUri: Uri.parse(
      'https://api.quranpedia.net/dumps/tafsir-book-136.json.gz',
    ),
    sizeBytes: 8335420,
    sha256: '26749df050617a92fb12e871395dcf1228a475e008d29035d71e61f75ed4f230',
    expectedEntries: 6057,
  ),
  const QuranTafsirPackSpec(
    resourceId: 'saadi-quranpedia-3',
    name: 'تفسير السعدي',
    author: 'عبد الرحمن بن ناصر السعدي (ت ١٣٧٦هـ)',
    language: 'ar',
    source: 'الموسوعة القرآنية Quranpedia.net',
    license: 'غير مؤكدة لطبعة الكتاب',
    version: '2026-12-12',
    ayahCoverage: 'المصحف كاملًا',
    updated: '2026-12-12',
    approved: false,
    blockerReason:
        'حقوق طبعة تفسير السعدي غير مؤكدة بعد؛ لن يُتاح للتنزيل '
        'قبل تأكيد كتابي من صاحب الحق أو اعتماد مصدر مرخص.',
  ),
];
