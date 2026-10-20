import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

void main() {
  testWidgets('preserves Quran text and appends one attached Ayah ornament', (
    tester,
  ) async {
    const sourceText = 'إِيَّاكَ نَعۡبُدُ وَإِيَّاكَ نَسۡتَعِينُ';

    await tester.pumpWidget(
      const MaterialApp(
        home: UthmanicAyahText(text: sourceText, ayahNumber: 5),
      ),
    );

    final rendered = tester.widget<Text>(find.byType(Text));
    expect(rendered.data, '$sourceText\u00A0٥');
    expect(rendered.data, isNot(contains('\u06DD')));
    expect(rendered.data, isNot(contains('\n')));
    expect(rendered.textDirection, TextDirection.rtl);
    expect(rendered.softWrap, isTrue);
    expect(rendered.maxLines, isNull);
    expect(rendered.style?.fontFamily, KfgqpcUthmanicHafsFont.family);
  });

  for (final (ayahNumber, arabicIndicNumber) in <(int, String)>[
    (5, '٥'),
    (25, '٢٥'),
    (255, '٢٥٥'),
  ]) {
    testWidgets(
      'uses one KFGQPC numbered ornament ligature for Ayah $ayahNumber',
      (tester) async {
        const sourceText = 'نَصٌّ قُرۡءَانِيٌّ';

        await tester.pumpWidget(
          MaterialApp(
            home: UthmanicAyahText(
              text: sourceText,
              ayahNumber: ayahNumber,
            ),
          ),
        );

        final rendered = tester.widget<Text>(find.byType(Text));
        expect(rendered.data, '$sourceText\u00A0$arabicIndicNumber');
        expect(rendered.data, isNot(contains('\u06DD')));
        expect(rendered.data, endsWith('\u00A0$arabicIndicNumber'));
      },
    );
  }

  testWidgets('does not allow a caller style to substitute the Quran font', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: UthmanicAyahText(
          text: 'ٱللَّهُ',
          ayahNumber: 1,
          style: TextStyle(fontFamily: 'Amiri', color: Colors.green),
        ),
      ),
    );

    final rendered = tester.widget<Text>(find.byType(Text));
    expect(rendered.style?.fontFamily, KfgqpcUthmanicHafsFont.family);
    expect(rendered.style?.color, Colors.green);
  });
}
