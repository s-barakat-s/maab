import '../domain/adhkar_page_data.dart';

/// EXAMPLES for trying the pages. The wording and the sources must be checked
/// by someone qualified before anything here is published.
abstract final class ExampleData {
  static const sections = [
    DuaSection('البيت', 'prayer'),
    DuaSection('الطهارة', 'travel'),
    DuaSection('الطعام', 'morning'),
    DuaSection('السفر', 'travel'),
    DuaSection('الهمّ والمرض', 'relief'),
  ];

  static const suggestions = [
    DhikrChoice(
      id: 'quick-radeet',
      label: 'رضيت بالله ربًّا',
      text:
          'رَضِيتُ بِاللَّهِ رَبًّا، وَبِالْإِسْلَامِ دِينًا، وَبِمُحَمَّدٍ ﷺ نَبِيًّا',
      count: 3,
    ),
    DhikrChoice(
      id: 'quick-istighfar',
      label: 'الاستغفار',
      text: 'أَسْتَغْفِرُ اللَّهَ وَأَتُوبُ إِلَيْهِ',
      count: 100,
    ),
    DhikrChoice(
      id: 'quick-tasbeeh',
      label: 'سبحان الله وبحمده',
      text: 'سُبْحَانَ اللَّهِ وَبِحَمْدِهِ',
      count: 100,
    ),
    DhikrChoice(
      id: 'quick-salah',
      label: 'الصلاة على النبي',
      text: 'اللَّهُمَّ صَلِّ وَسَلِّمْ عَلَى نَبِيِّنَا مُحَمَّدٍ',
      count: 10,
    ),
    DhikrChoice(
      id: 'quick-hawqala',
      label: 'لا حول ولا قوة إلا بالله',
      text: 'لَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
    ),
  ];

  static const duas = [
    Dua(
      id: 'ex-wake',
      section: 'البيت',
      planet: 'wake',
      title: 'الاستيقاظ من النوم',
      text:
          'الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا، وَإِلَيْهِ النُّشُورُ',
      source: 'رواه البخاري',
    ),
    Dua(
      id: 'ex-leave-home',
      section: 'البيت',
      title: 'الخروج من المنزل',
      text:
          'بِسْمِ اللَّهِ، تَوَكَّلْتُ عَلَى اللَّهِ، وَلَا حَوْلَ وَلَا قُوَّةَ إِلَّا بِاللَّهِ',
      source: 'رواه أبو داود والترمذي',
    ),
    Dua(
      id: 'ex-after-food',
      section: 'الطعام',
      title: 'بعد الطعام',
      text:
          'الْحَمْدُ لِلَّهِ الَّذِي أَطْعَمَنِي هَذَا، وَرَزَقَنِيهِ مِنْ غَيْرِ حَوْلٍ مِنِّي وَلَا قُوَّةٍ',
      source: 'رواه أبو داود والترمذي',
    ),
    Dua(
      id: 'ex-after-wudu',
      section: 'الطهارة',
      title: 'بعد الوضوء',
      text:
          'أَشْهَدُ أَنْ لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، وَأَشْهَدُ أَنَّ مُحَمَّدًا عَبْدُهُ وَرَسُولُهُ',
      source: 'رواه مسلم',
    ),
    Dua(
      id: 'ex-enter-wc',
      section: 'الطهارة',
      title: 'دخول الخلاء',
      text: 'اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْخُبُثِ وَالْخَبَائِثِ',
      source: 'رواه البخاري ومسلم',
    ),
    Dua(
      id: 'ex-travel',
      section: 'السفر',
      title: 'دعاء السفر',
      text:
          'سُبْحَانَ الَّذِي سَخَّرَ لَنَا هَذَا وَمَا كُنَّا لَهُ مُقْرِنِينَ، وَإِنَّا إِلَى رَبِّنَا لَمُنْقَلِبُونَ',
      source: 'رواه مسلم',
    ),
    Dua(
      id: 'ex-to-traveller',
      section: 'السفر',
      title: 'دعاء المقيم للمسافر',
      text: 'أَسْتَوْدِعُ اللَّهَ دِينَكَ وَأَمَانَتَكَ وَخَوَاتِيمَ عَمَلِكَ',
      source: 'رواه أحمد والترمذي',
    ),
    Dua(
      id: 'ex-from-traveller',
      section: 'السفر',
      title: 'دعاء المسافر للمقيم',
      text: 'أَسْتَوْدِعُكُمُ اللَّهَ الَّذِي لَا تَضِيعُ وَدَائِعُهُ',
      source: 'رواه أحمد وابن ماجه',
    ),
    Dua(
      id: 'ex-halt',
      section: 'السفر',
      title: 'إذا نزل منزلًا في السفر',
      text: 'أَعُوذُ بِكَلِمَاتِ اللَّهِ التَّامَّاتِ مِنْ شَرِّ مَا خَلَقَ',
      source: 'رواه مسلم',
    ),
    Dua(
      id: 'ex-return',
      section: 'السفر',
      title: 'الرجوع من السفر',
      text: 'آيِبُونَ، تَائِبُونَ، عَابِدُونَ، لِرَبِّنَا حَامِدُونَ',
      source: 'رواه مسلم',
    ),
    Dua(
      id: 'ex-distress',
      section: 'الهمّ والمرض',
      title: 'دعاء الكرب',
      text:
          'لَا إِلَهَ إِلَّا اللَّهُ الْعَظِيمُ الْحَلِيمُ، لَا إِلَهَ إِلَّا اللَّهُ رَبُّ الْعَرْشِ الْعَظِيمِ',
      source: 'رواه البخاري ومسلم',
    ),
    Dua(
      id: 'ex-pain',
      section: 'الهمّ والمرض',
      title: 'إذا أحسّ بألم في جسده',
      note: 'ضع يدك على موضع الألم، وقل: بسم الله، ثلاث مرات، ثم قل:',
      text: 'أَعُوذُ بِاللَّهِ وَقُدْرَتِهِ مِنْ شَرِّ مَا أَجِدُ وَأُحَاذِرُ',
      count: 7,
      source: 'رواه مسلم',
    ),
    Dua(
      id: 'ex-rain',
      section: 'الهمّ والمرض',
      planet: 'rain',
      title: 'عند نزول المطر',
      text: 'اللَّهُمَّ صَيِّبًا نَافِعًا',
      source: 'رواه البخاري',
    ),
  ];
}
