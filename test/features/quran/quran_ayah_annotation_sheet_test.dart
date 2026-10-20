import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/domain/annotations/quran_annotation.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_annotation_sheet.dart';

void main() {
  testWidgets('sheet is RTL, restores note, and warns before discarding', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showQuranAyahAnnotationSheet(
                context,
                ayahs: const [_ayah],
                surahNames: const {1: 'الفاتحة'},
                initialColor: QuranHighlightColorId.green,
                initialNote: 'ملاحظة محفوظة',
              ),
              child: const Text('فتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.text('ملاحظة وتمييز'), findsOneWidget);
    expect(find.text('بدون تمييز'), findsOneWidget);
    expect(find.text('أصفر هادئ'), findsOneWidget);
    final field = tester.widget<TextFormField>(
      find.byKey(const ValueKey('ayah-note-field')),
    );
    expect(field.controller!.text, 'ملاحظة محفوظة');
    expect(
      tester
          .widget<ChoiceChip>(
            find.descendant(
              of: find.byKey(const ValueKey('annotation-color-green')),
              matching: find.byType(ChoiceChip),
            ),
          )
          .selected,
      isTrue,
    );
    expect(
      tester.widget<EditableText>(find.byType(EditableText)).textDirection,
      TextDirection.rtl,
    );

    await tester.enterText(
      find.byKey(const ValueKey('ayah-note-field')),
      'تغيير غير محفوظ',
    );
    await tester.tap(find.byTooltip('إغلاق'));
    await tester.pumpAndSettle();
    expect(find.text('تجاهل التغييرات؟'), findsOneWidget);
    expect(find.text('متابعة التحرير'), findsOneWidget);
  });

  testWidgets('multi-Ayah selection keeps notes tied to one Ayah', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Builder(
          builder: (context) => Scaffold(
            body: FilledButton(
              onPressed: () => showQuranAyahAnnotationSheet(
                context,
                ayahs: const [
                  _ayah,
                  QuranAyah(
                    key: AyahKey(1, 6),
                    globalIndex: 6,
                    textUthmani: 'اهْدِنَا الصِّرَاطَ الْمُسْتَقِيمَ',
                  ),
                ],
                surahNames: const {1: 'الفاتحة'},
              ),
              child: const Text('فتح'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('فتح'));
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('ayah-note-field')), findsNothing);
    expect(find.textContaining('حدّد آية واحدة'), findsOneWidget);
  });

  testWidgets('highlight choices stay balanced without narrow-screen overflow', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(320, 700));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    await _pumpOpenSheet(tester);

    final choices = [
      find.byKey(const ValueKey('annotation-color-none')),
      find.byKey(const ValueKey('annotation-color-yellow')),
      find.byKey(const ValueKey('annotation-color-green')),
      find.byKey(const ValueKey('annotation-color-blue')),
      find.byKey(const ValueKey('annotation-color-pink')),
    ];
    final rects = [for (final choice in choices) tester.getRect(choice)];
    for (final rect in rects) {
      expect(rect.width, closeTo(rects.first.width, .01));
      expect(rect.left, greaterThanOrEqualTo(0));
      expect(rect.right, lessThanOrEqualTo(320));
    }
    expect(rects.last.center.dx, closeTo(160, 1));
    expect(tester.takeException(), isNull);
  });

  testWidgets('keyboard inset keeps note and Save reachable through scrolling', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 640));
    addTearDown(() {
      tester.view.resetViewInsets();
      tester.binding.setSurfaceSize(null);
    });
    await _pumpOpenSheet(tester, initialNote: 'ملاحظة محفوظة');

    final noteField = find.byKey(const ValueKey('ayah-note-field'));
    await tester.ensureVisible(noteField);
    await tester.tap(noteField);
    await tester.enterText(noteField, 'ملاحظة محفوظة ومعدلة');
    tester.view.viewInsets = FakeViewPadding(
      bottom: 280 * tester.view.devicePixelRatio,
    );
    await tester.pumpAndSettle();
    final save = find.byKey(const ValueKey('save-ayah-annotation'));
    final scrollController = tester
        .widget<SingleChildScrollView>(
          find.byKey(const ValueKey('ayah-annotation-scroll')),
        )
        .controller!;
    expect(scrollController.position.maxScrollExtent, greaterThan(0));
    scrollController.jumpTo(scrollController.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(
      scrollController.position.pixels,
      closeTo(scrollController.position.maxScrollExtent, .01),
    );

    expect(save, findsOneWidget);
    expect(tester.getRect(save).bottom, lessThanOrEqualTo(360));
    expect(
      tester.widget<TextFormField>(noteField).controller!.text,
      'ملاحظة محفوظة ومعدلة',
    );
    expect(tester.takeException(), isNull);

    tester.view.viewInsets = FakeViewPadding.zero;
    await tester.pumpAndSettle();
    expect(
      tester.widget<TextFormField>(noteField).controller!.text,
      'ملاحظة محفوظة ومعدلة',
    );
  });
}

Future<void> _pumpOpenSheet(
  WidgetTester tester, {
  String? initialNote,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.light(),
      home: Builder(
        builder: (context) => Scaffold(
          body: FilledButton(
            onPressed: () => showQuranAyahAnnotationSheet(
              context,
              ayahs: const [_ayah],
              surahNames: const {1: 'الفاتحة'},
              initialNote: initialNote,
            ),
            child: const Text('فتح'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('فتح'));
  await tester.pumpAndSettle();
}

const _ayah = QuranAyah(
  key: AyahKey(1, 5),
  globalIndex: 5,
  textUthmani: 'إِيَّاكَ نَعْبُدُ وَإِيَّاكَ نَسْتَعِينُ',
);
