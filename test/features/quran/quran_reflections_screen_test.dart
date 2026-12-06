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
      filterQuranReflections([
        note,
        highlight,
        both,
      ], QuranReflectionFilter.notes),
      [note, both],
    );
    expect(
      filterQuranReflections([
        note,
        highlight,
        both,
      ], QuranReflectionFilter.highlights),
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
    expect(tester.widget<Text>(noteText).textDirection, TextDirection.rtl);
    expect(find.byKey(const ValueKey('reflection-color-1:5')), findsOneWidget);
    await tester.tap(find.byKey(const ValueKey('reflection-1:5')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(result, '1:5');
  });

  testWidgets(
    'notesOnly lists highlight-only reflections alongside text notes',
    (tester) async {
      final highlightOnly = QuranReflectionEntry(
        annotation: _annotation(
          const AyahKey(1, 5),
          color: QuranHighlightColorId.green,
        ),
        surahName: 'الفاتحة',
        ayahText: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
      );
      final withNote = QuranReflectionEntry(
        annotation: _annotation(const AyahKey(1, 6), note: 'تأمل'),
        surahName: 'الفاتحة',
        ayahText: 'اهْدِنَا الصِّرَاطَ الْمُسْتَقِيمَ',
      );

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: QuranReflectionsScreen(
            repository: _FakeRepository(),
            store: QuranAnnotationStore(),
            notesOnly: true,
            entryLoader: () async => [highlightOnly, withNote],
          ),
        ),
      );
      await _pumpUntilFound(tester, find.byKey(const ValueKey('reflection-1:5')));

      // Both kinds are listed in notesOnly mode, reusing the same tile.
      expect(find.byKey(const ValueKey('reflection-1:5')), findsOneWidget);
      expect(find.byKey(const ValueKey('reflection-1:6')), findsOneWidget);
      // The highlight-only entry shows its colour chip and keeps the same
      // management actions as text notes.
      expect(
        find.byKey(const ValueKey('reflection-color-1:5')),
        findsOneWidget,
      );
      expect(find.byTooltip('إدارة الملاحظة'), findsNWidgets(2));
      expect(find.text('تأمل'), findsOneWidget);
      expect(find.text('لا توجد ملاحظات محفوظة بعد.'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'persisted note edits and deletes reload without setState errors',
    (tester) async {
      final store = QuranAnnotationStore();
      final annotation = _annotation(const AyahKey(1, 5), note: 'قبل التعديل');
      QuranAnnotation? persisted = annotation;
      var loads = 0;
      Future<List<QuranReflectionEntry>> loadEntries() async {
        loads += 1;
        if (loads >= 3) return const [];
        final note = loads == 1 ? 'قبل التعديل' : 'بعد التعديل';
        return [
          QuranReflectionEntry(
            annotation: annotation.copyWith(comment: note),
            surahName: 'الفاتحة',
            ayahText: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
          ),
        ];
      }

      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: QuranReflectionsScreen(
            repository: _FakeRepository(),
            store: store,
            notesOnly: true,
            entryLoader: loadEntries,
            annotationUpserter: (annotation) async {
              persisted = annotation;
            },
            annotationDeleter: (id) async {
              expect(id, annotation.id);
              persisted = null;
            },
          ),
        ),
      );
      await _pumpUntilFound(tester, find.text('قبل التعديل'));

      await tester.tap(find.byTooltip('إدارة الملاحظة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('تعديل'));
      await tester.pumpAndSettle();
      final field = find.byType(TextFormField);
      await tester.enterText(field, 'بعد التعديل');
      await tester.tap(find.widgetWithText(FilledButton, 'حفظ'));
      for (var attempt = 0; attempt < 40; attempt++) {
        await tester.pump(const Duration(milliseconds: 50));
        if (find.byType(AlertDialog).evaluate().isEmpty) break;
      }
      await _pumpUntilFound(tester, find.text('بعد التعديل'));
      expect(persisted?.comment, 'بعد التعديل');
      expect(tester.takeException(), isNull);

      await tester.tap(find.byTooltip('إدارة الملاحظة'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('حذف'));
      await _pumpUntilFound(tester, find.text('لا توجد ملاحظات محفوظة بعد.'));
      expect(persisted, isNull);
      expect(tester.takeException(), isNull);
    },
  );
}

Future<void> _pumpUntilFound(WidgetTester tester, Finder finder) async {
  for (var attempt = 0; attempt < 40 && finder.evaluate().isEmpty; attempt++) {
    await tester.pump(const Duration(milliseconds: 50));
  }
  expect(finder, findsOneWidget);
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
