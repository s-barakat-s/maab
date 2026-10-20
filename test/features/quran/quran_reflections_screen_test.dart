import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/data/annotations/quran_annotation_store.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/repositories/quran_repository.dart';
import 'package:tasbeh/features/quran/presentation/quran_reflections_screen.dart';

void main() {
  test('filters notes and highlights independently', () {
    final note = QuranReflectionEntry(
      annotation: _annotation(const AyahKey(1, 5), note: 'note'),
      surahName: 'الفاتحة',
      ayahText: 'text',
    );
    final highlight = QuranReflectionEntry(
      annotation: _annotation(
        const AyahKey(2, 255),
        color: QuranHighlightColorId.blue,
      ),
      surahName: 'البقرة',
      ayahText: 'text',
    );
    final both = QuranReflectionEntry(
      annotation: _annotation(
        const AyahKey(114, 6),
        color: QuranHighlightColorId.pink,
        note: 'both',
      ),
      surahName: 'الناس',
      ayahText: 'text',
    );

    expect(
      filterQuranReflections(
        [note, highlight, both],
        QuranReflectionFilter.notes,
      ),
      [note, both],
    );
    expect(
      filterQuranReflections(
        [note, highlight, both],
        QuranReflectionFilter.highlights,
      ),
      [highlight, both],
    );
  });

  testWidgets('tapping a reflection returns its canonical Ayah key', (
    tester,
  ) async {
    final store = QuranAnnotationStore();
    final entry = QuranReflectionEntry(
      annotation: _annotation(
        const AyahKey(1, 5),
        color: QuranHighlightColorId.green,
        note: 'تأمل',
      ),
      surahName: 'الفاتحة',
      ayahText: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
    );
    String result = 'none';

    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: Column(
              children: [
                FilledButton(
                  onPressed: () async {
                    final key = await Navigator.of(context).push<AyahKey>(
                      MaterialPageRoute(
                        builder: (_) => QuranReflectionsScreen(
                          repository: _FakeRepository(),
                          store: store,
                          entryLoader: () async => [entry],
                        ),
                      ),
                    );
                    result = key?.serialize() ?? 'none';
                  },
                  child: const Text('فتح'),
                ),
                Text(result),
              ],
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    final ayahText = find.text('إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ');
    final noteText = find.text('تأمل');
    expect(
      tester.getRect(noteText).top,
      greaterThan(tester.getRect(ayahText).bottom),
    );
    expect(
      tester.widget<Text>(noteText).textDirection,
      TextDirection.rtl,
    );
    expect(
      find.byKey(const ValueKey('reflection-color-1:5')),
      findsOneWidget,
    );
    await tester.tap(find.byKey(const ValueKey('reflection-1:5')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(result, '1:5');
  });
}

final class _FakeRepository extends Fake implements QuranRepository {
  @override
  Future<QuranAyah?> getAyah(AyahKey key) async => QuranAyah(
    key: key,
    globalIndex: 5,
    textUthmani: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
  );

  @override
  Future<QuranSurah?> getSurah(int surahNumber) async =>
      const QuranSurah(number: 1, nameArabic: 'الفاتحة', ayahCount: 7);
}

QuranAnnotation _annotation(
  AyahKey key, {
  QuranHighlightColorId? color,
  String? note,
}) => QuranAnnotation(
  id: 'ayah-${key.serialize()}',
  editionId: qpcV4ResearchAnnotationEditionId,
  granularity: QuranAnnotationGranularity.ayah,
  startIdentity: key.serialize(),
  endIdentity: key.serialize(),
  colorId: color,
  comment: note,
  createdAt: DateTime.utc(2026),
  lastModifiedAt: DateTime.utc(2026),
);
