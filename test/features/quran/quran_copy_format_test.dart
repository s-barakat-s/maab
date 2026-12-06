import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/presentation/qpc_v4_tajweed_reader.dart';

void main() {
  const surahs = {
    1: QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7),
    2: QuranSurah(number: 2, nameArabic: 'البقرة', ayahCount: 286),
  };

  test('copies exact canonical single-Ayah text and reference', () {
    final result = formatQuranAyahsForCopy(
      const [QuranAyah(key: AyahKey(1, 1), globalIndex: 1, textUthmani: 'canonical')],
      const ['بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ'],
      surahs,
    );
    expect(result, contains('بِسْمِ اللَّهِ الرَّحْمَنِ الرَّحِيمِ'));
    expect(result, contains('[سورة الفاتحة: ١]'));
  });

  test('multi-Ayah copy preserves order and inclusive reference', () {
    final result = formatQuranAyahsForCopy(
      const [
        QuranAyah(key: AyahKey(1, 1), globalIndex: 1, textUthmani: 'a'),
        QuranAyah(key: AyahKey(1, 2), globalIndex: 2, textUthmani: 'b'),
      ],
      const ['الأول', 'الثاني'],
      surahs,
    );
    expect(result.indexOf('الأول'), lessThan(result.indexOf('الثاني')));
    expect(result, contains('[سورة الفاتحة: ١ إلى ٢]'));
  });

  test('cross-Surah copy labels each Surah independently', () {
    final result = formatQuranAyahsForCopy(
      const [
        QuranAyah(key: AyahKey(1, 7), globalIndex: 7, textUthmani: 'a'),
        QuranAyah(key: AyahKey(2, 1), globalIndex: 8, textUthmani: 'b'),
      ],
      const ['آخر الفاتحة', 'أول البقرة'],
      surahs,
    );
    expect(result, contains('[سورة الفاتحة: ٧]'));
    expect(result, contains('[سورة البقرة: ١]'));
  });
}
