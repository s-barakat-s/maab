import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/presentation/tafsir_reading_text.dart';

void main() {
  const ayah = 'ٱلۡحَمۡدُ لِلَّهِ رَبِّ ٱلۡعَٰلَمِينَ';
  const key = AyahKey(1, 2);
  TafsirReadingText parse(String text) =>
      TafsirReadingText(rawText: text, ayahText: ayah, key: key);

  test(
    'keeps source breaks in order and preserves punctuation and raw text',
    () {
      const raw = 'أول [حاشية]\r\nثان (قول)\n\nثالث.';
      final result = parse(raw);
      expect(result.lines, ['أول [حاشية]', 'ثان (قول)', '', 'ثالث.']);
      expect(result.rawText, raw);
      expect(parse('أول. وقال آخر. وروى الخبر.').lines, [
        'أول. وقال آخر. وروى الخبر.',
      ]);
    },
  );

  test('hides an exactly matching standalone header only from the display', () {
    const raw = '{الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ (٢)}.\n\nشرح الآية [١]';
    final result = parse(raw);
    expect(result.lines, ['شرح الآية [١]']);
    expect(result.rawText, raw);
  });

  test('keeps partial, ambiguous, incorrect and mixed headers', () {
    for (final raw in [
      '{الرَّحْمَنِ الرَّحِيمِ (2)}\nالشرح',
      '{الحمد لله (2)}\nالشرح',
      '{الحمد لله رب العالمين (3)}\nالشرح',
      '{الحمد لله رب العالمين (2)} ثم يبدأ الشرح\nالتتمة',
      '{الحمد لله رب العالمين (2؟)}\nالشرح',
      '{الحمد لله رب العالمين (2)}',
      'الشرح\n{الحمد لله رب العالمين (2)}',
    ]) {
      final result = parse(raw);
      expect(result.lines.join('\n'), raw);
      expect(result.rawText, raw);
    }
  });
}
