/// Radio station categories.
///
/// Each internal category maps from exactly one MP3Quran V4 provider
/// `category.code`. Unknown or missing provider codes resolve to
/// [RadioCategory.unclassified]; unclassified stations are never eligible
/// for public discovery.
enum RadioCategory {
  reciters('reciters', 'القراء'),
  quranTranslations('translations', 'ترجمة معاني القرآن الكريم'),
  qiraat('ten_qiraahs', 'القراءات العشر'),
  featuredRecitations('featured_recitations', 'تلاوات متميزة'),
  tafsirQuranSciences('tafsir', 'التفسير وعلوم القرآن'),
  seerahStories('seerah', 'السيرة والقصص'),
  sunnahHadith('sunnah', 'السنة النبوية'),
  duaAdhkar('duas_and_adhkar', 'الأدعية والأذكار'),
  seasonal('seasons_of_goodness', 'مواسم الخير'),
  ruqyah('ruqyah', 'الرقية الشرعية'),
  fatwas('fatwas', 'الفتاوى'),
  officialBroadcasters('saudi_quran_radio', 'إذاعة القرآن الكريم - السعودية'),
  countryStations('country_stations', 'إذاعات الدول'),
  unclassified('', 'غير مصنف');

  const RadioCategory(this.providerCode, this.arabicLabel);

  /// The MP3Quran V4 `category.code` this value maps from.
  ///
  /// Empty for [unclassified], which has no provider code.
  final String providerCode;

  /// Arabic display label. R2 has no separate localization system, so the
  /// label is carried on the enum itself and the displayed text is never
  /// derived from it by mutation.
  final String arabicLabel;

  /// Whether this category came from a recognized provider code.
  bool get isRecognized => this != RadioCategory.unclassified;

  /// Resolves a provider category code to the internal category.
  ///
  /// Unknown, empty, or missing codes map to [RadioCategory.unclassified].
  static RadioCategory fromProviderCode(String? code) {
    final normalized = code?.trim() ?? '';
    if (normalized.isEmpty) return RadioCategory.unclassified;
    return _byProviderCode[normalized] ?? RadioCategory.unclassified;
  }

  static final Map<String, RadioCategory> _byProviderCode = {
    for (final category in RadioCategory.values)
      if (category.providerCode.isNotEmpty) category.providerCode: category,
  };
}
