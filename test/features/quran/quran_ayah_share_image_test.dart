import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/domain/models/ayah_key.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation_catalog.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_image.dart';
import 'package:tasbeh/features/quran/presentation/quran_ayah_share_sheet.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

const _surahs = {
  93: QuranSurah(number: 93, nameArabic: 'الضحى', ayahCount: 11),
};
const _verses = [
  QuranAyah(key: AyahKey(93, 1), globalIndex: 6077, textUthmani: 'وَٱلضُّحَىٰ'),
  QuranAyah(
    key: AyahKey(93, 2),
    globalIndex: 6078,
    textUthmani: 'وَٱلَّيۡلِ إِذَا سَجَىٰ',
  ),
];

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final colors = AppTheme.light().extension<AppColors>()!;
  final range = QuranAyahShareSelection(_verses, _surahs);
  final english = QuranAyahShareTranslation(rowwadEnglishDownloadTranslation, [
    'By the morning brightness',
    'and the night when it grows still',
  ]);
  final urdu = QuranAyahShareTranslation(
    additionalQuranTranslations.singleWhere(
      (spec) => spec.key == 'urdu_junagarhi',
    ),
    ['قسم ہے چاشت کے وقت کی', 'اور رات کی جب وہ چھا جائے'],
  );

  test('a missing font can be retried after assets become available', () async {
    const fontAsset = 'assets/fonts/QpcSurahName/surah-name-v4.ttf';
    final font = await rootBundle.load(fontAsset);
    final header = await rootBundle.load(quranShareSurahHeaderAsset);
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    var fontRequests = 0;
    messenger.setMockMessageHandler('flutter/assets', (message) async {
      final key = utf8.decode(
        message!.buffer.asUint8List(
          message.offsetInBytes,
          message.lengthInBytes,
        ),
      );
      if (key == fontAsset) {
        fontRequests++;
        return fontRequests == 1 ? null : font;
      }
      return key == quranShareSurahHeaderAsset ? header : null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    await expectLater(
      renderQuranAyahShareImage(selection: range, colors: colors),
      throwsA(isA<FlutterError>()),
    );
    expect(
      await renderQuranAyahShareImage(selection: range, colors: colors),
      isNotNull,
    );
    expect(fontRequests, 2);
  });

  test(
    'single and consecutive ranges keep source objects, text and accurate references',
    () {
      final single = QuranAyahShareSelection([_verses.first], _surahs);
      expect(single.reference, 'سورة الضحى · ١');
      expect(single.ayahs.single, same(_verses.first));
      expect(range.reference, 'سورة الضحى · ١–٢');
      expect(range.ayahs.map((ayah) => ayah.textUthmani), [
        'وَٱلضُّحَىٰ',
        'وَٱلَّيۡلِ إِذَا سَجَىٰ',
      ]);
    },
  );

  test(
    'bundles the supplied header and centers the selected surah name in its panel',
    () async {
      // Use the production entry point to load the font, as the real sheet does.
      expect(
        await renderQuranAyahShareImage(
          selection: range,
          colors: colors,
          showBrand: false,
        ),
        isNotNull,
      );
      final asset = await rootBundle.load(quranShareSurahHeaderAsset);
      expect(asset.lengthInBytes, greaterThan(0));
      final layout = layoutQuranAyahShareImage(
        selection: range,
        colors: colors,
        showBrand: false,
      )!;
      addTearDown(layout.dispose);
      final (:title, :bounds, :ayahCount, :surahOrder) = layout.headers.single;
      expect(title.text!.toPlainText(), 'سورة الضحى');
      expect(
        title.text!.toPlainText(includeSemanticsLabels: false),
        '\ue000\u200f\u00a0${String.fromCharCode(0xe000 + 93)}',
      );
      expect(title.text!.style!.fontFamily, quranShareSurahNameFont);
      expect(title.computeLineMetrics(), hasLength(1));
      expect(title.textDirection, TextDirection.rtl);
      expect(title.width, lessThanOrEqualTo(bounds.width * .4));
      expect(title.height, lessThan(bounds.height));
      expect(bounds.width / bounds.height, closeTo(2107 / 352, .001));
      expect(ayahCount.text!.toPlainText(), 'آياتها\n١١');
      expect(surahOrder.text!.toPlainText(), 'ترتيبها\n٩٣');
      expect(layout.blocks, hasLength(1));
      expect(layout.blocks.first.$2, greaterThan(bounds.bottom));
    },
  );

  test(
    'production renderer loads distinct calligraphic glyphs instead of missing-character boxes',
    () async {
      expect(
        await renderQuranAyahShareImage(selection: range, colors: colors),
        isNotNull,
      );
      final fatiha = await _rasterizeSurahGlyph('\ue001');
      final duha = await _rasterizeSurahGlyph('\ue05d');
      final missing = await _rasterizeSurahGlyph('\uffff');
      expect(fatiha, isNot(orderedEquals(missing)));
      expect(duha, isNot(orderedEquals(missing)));
      expect(fatiha, isNot(orderedEquals(duha)));
      expect(fatiha.any((byte) => byte != 0), isTrue);
    },
  );

  test(
    'exports a compact 1080px PNG and preserves source text for both directions',
    () async {
      final single = QuranAyahShareSelection([_verses.first], _surahs);
      final png = (await renderQuranAyahShareImage(
        selection: single,
        colors: colors,
      ))!;
      final header = ByteData.sublistView(png);
      expect(header.getUint32(16), 1080);
      expect(header.getUint32(20), inInclusiveRange(750, 1349));
      expect(english.direction, TextDirection.ltr);
      expect(urdu.direction, TextDirection.rtl);
      for (final translation in [english, urdu]) {
        final before = [...translation.verses];
        expect(
          await renderQuranAyahShareImage(
            selection: range,
            colors: colors,
            translation: translation,
          ),
          isNotNull,
        );
        expect(translation.verses, before);
      }
      expect(range.ayahs, _verses);
    },
  );

  test(
    'adapts height with readable tiers and only allocates enabled sections',
    () {
      QuranAyahShareSelection selection(int lines) => QuranAyahShareSelection([
        QuranAyah(
          key: _verses.first.key,
          globalIndex: _verses.first.globalIndex,
          textUthmani: List.filled(lines, _verses.first.textUthmani).join('\n'),
        ),
      ], _surahs);

      var previousHeight = 0.0;
      for (final (lines, fontSize) in [(1, 42.0), (5, 32.0), (7, 24.0)]) {
        final ayahs = selection(lines);
        final layout = layoutQuranAyahShareImage(
          selection: ayahs,
          colors: colors,
          showBrand: false,
        )!;
        addTearDown(layout.dispose);
        expect(layout.blocks, hasLength(1));
        final quran = layout.blocks.first.$1;
        expect(
          quran.text!.toPlainText(),
          UthmanicAyahText(
            text: ayahs.ayahs.single.textUthmani,
            ayahNumber: ayahs.ayahs.single.key.ayahNumber,
          ).displayText,
        );
        expect(quran.text!.style!.fontSize, fontSize);
        expect(quran.textDirection, TextDirection.rtl);
        expect(quran.width / 432, inInclusiveRange(.82, .88));
        expect(layout.height, greaterThan(previousHeight));
        for (final (painter, offset) in layout.blocks) {
          expect(
            layout.top + offset + painter.height,
            lessThanOrEqualTo(layout.height - 32),
          );
        }
        previousHeight = layout.height;
      }

      final single = selection(7);
      final bare = layoutQuranAyahShareImage(
        selection: single,
        colors: colors,
        showBrand: false,
      )!;
      addTearDown(bare.dispose);
      final branded = layoutQuranAyahShareImage(
        selection: single,
        colors: colors,
      )!;
      addTearDown(branded.dispose);
      expect(branded.height, greaterThan(bare.height));
      expect(branded.blocks, hasLength(bare.blocks.length + 1));
      expect(
        branded.blocks.last.$2,
        greaterThan(bare.blocks.last.$2 + bare.blocks.last.$1.height + 20),
      );
      expect(bare.top, 32);
      for (final choice in [english, urdu]) {
        final translation = QuranAyahShareTranslation(choice.spec, [
          choice.verses.first,
        ]);
        final layout = layoutQuranAyahShareImage(
          selection: single,
          colors: colors,
          translation: translation,
        )!;
        addTearDown(layout.dispose);
        final (quran, quranY) = layout.blocks[0];
        final (translated, translatedY) = layout.blocks[1];
        expect(translatedY, greaterThan(quranY + quran.height));
        expect(translated.text!.toPlainText(), choice.verses.first);
        expect(translated.textDirection, choice.direction);
        expect(
          translated.text!.style!.fontSize! / quran.text!.style!.fontSize!,
          closeTo(.52, .001),
        );
        expect(layout.blocks.last.$1.text!.toPlainText(), 'مَآب');
        expect(layout.height, greaterThan(branded.height));
        expect(layout.top, 32);
      }
    },
  );

  test(
    'one RTL paragraph reuses reader markers in source order without editing ayahs',
    () {
      final before = range.ayahs.map((ayah) => ayah.textUthmani).toList();
      final layout = layoutQuranAyahShareImage(
        selection: range,
        colors: colors,
        showBrand: false,
      )!;
      addTearDown(layout.dispose);
      expect(layout.blocks, hasLength(1));
      final paragraph = layout.blocks.first.$1;
      expect(
        paragraph.text!.toPlainText(),
        '${_verses[0].textUthmani}\u00a0١ ${_verses[1].textUthmani}\u00a0٢',
      );
      expect(paragraph.textDirection, TextDirection.rtl);
      expect(range.ayahs.map((ayah) => ayah.textUthmani), before);

      // Short verses can occupy the same rendered line.
      final short = layoutQuranAyahShareImage(
        selection: QuranAyahShareSelection([
          const QuranAyah(
            key: AyahKey(93, 1),
            globalIndex: 6077,
            textUthmani: 'وَ',
          ),
          const QuranAyah(
            key: AyahKey(93, 2),
            globalIndex: 6078,
            textUthmani: 'وَ',
          ),
        ], _surahs),
        colors: colors,
        showBrand: false,
      )!;
      addTearDown(short.dispose);
      expect(short.blocks.first.$1.computeLineMetrics(), hasLength(1));
    },
  );

  test(
    'portrait adapts for longer readings and rejects text above the readable cap',
    () async {
      // Account for the test engine's font fallback when choosing the range.
      final linePainter = TextPainter(
        text: TextSpan(
          text: _verses.first.textUthmani,
          style: const TextStyle(
            fontFamily: KfgqpcUthmanicHafsFont.family,
            fontSize: 24,
            height: 1.52,
          ),
        ),
        textDirection: TextDirection.rtl,
      )..layout(maxWidth: 372);
      final count = (450 / linePainter.height).ceil();
      linePainter.dispose();
      final longer = QuranAyahShareSelection([
        QuranAyah(
          key: _verses.first.key,
          globalIndex: _verses.first.globalIndex,
          textUthmani: List.filled(count, _verses.first.textUthmani).join('\n'),
        ),
      ], _surahs);
      final expanded = (await renderQuranAyahShareImage(
        selection: longer,
        colors: colors,
      ))!;
      expect(
        ByteData.sublistView(expanded).getUint32(20),
        inInclusiveRange(1351, 2025),
      );
      final tooLong = QuranAyahShareSelection([
        QuranAyah(
          key: _verses.first.key,
          globalIndex: 1,
          textUthmani: List.filled(100, _verses.last.textUthmani).join('\n'),
        ),
      ], _surahs);
      expect(
        await renderQuranAyahShareImage(selection: tooLong, colors: colors),
        isNull,
      );
    },
  );

  testWidgets(
    'preview switches translation and branding and shares the rendered PNG',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(400, 900));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final requests = <MethodCall>[];
      const channel = MethodChannel('maab/share');
      final messenger =
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
      messenger.setMockMethodCallHandler(channel, (call) async {
        requests.add(call);
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.light(),
          home: Scaffold(
            body: QuranAyahShareSheet(
              selection: range,
              loadTranslations: () async => [english, urdu],
            ),
          ),
        ),
      );
      await _ready(tester);
      await tester.runAsync(
        () => precacheImage(
          tester.widget<Image>(find.byType(Image)).image,
          tester.element(find.byType(Image)),
        ),
      );
      await tester.pump();
      expect(tester.getSize(find.byType(Image)).width, 380);
      final initialBytes =
          (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes;
      final initialHeight = ByteData.sublistView(initialBytes).getUint32(20);
      expect(
        tester.getSize(find.byType(Image)).height,
        closeTo(380 * initialHeight / 1080, .01),
      );
      await tester.tap(find.text('إظهار الترجمة'));
      await _ready(tester);
      expect(
        tester
            .widget<DropdownButton<QuranAyahShareTranslation>>(
              find.byType(DropdownButton<QuranAyahShareTranslation>),
            )
            .value,
        same(english),
      );
      await tester.tap(find.byType(DropdownButton<QuranAyahShareTranslation>));
      await tester.pumpAndSettle();
      await tester.tap(find.text(urdu.spec.displayLabel).last);
      await _ready(tester);
      final before =
          (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes;
      await tester.tap(find.text('إظهار اسم مآب'));
      await _ready(tester);
      final after =
          (tester.widget<Image>(find.byType(Image)).image as MemoryImage).bytes;
      expect(after, isNot(equals(before)));
      await tester.tap(find.text('مشاركة الصورة'));
      await tester.pump();
      expect(requests.single.method, 'shareAyahImage');
      expect(requests.single.arguments['png'], orderedEquals(after));
    },
  );

  testWidgets('an empty installed library still permits a Quran-only image', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: QuranAyahShareSheet(
            selection: range,
            loadTranslations: () async => [],
          ),
        ),
      ),
    );
    await _ready(tester);
    expect(find.text('إظهار الترجمة'), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNotNull,
    );
  });

  testWidgets('oversized content shows the readable-limit message', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.light(),
        home: Scaffold(
          body: QuranAyahShareSheet(
            selection: QuranAyahShareSelection([
              QuranAyah(
                key: _verses.first.key,
                globalIndex: 6077,
                textUthmani: List.filled(
                  100,
                  _verses.first.textUthmani,
                ).join('\n'),
              ),
            ], _surahs),
            loadTranslations: () async =>
                fail('Oversized selection needs no translation lookup'),
          ),
        ),
      ),
    );
    for (var attempt = 0; attempt < 20; attempt++) {
      await tester.pump(const Duration(milliseconds: 30));
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 25)),
      );
      if (find
          .text('حدد عددًا أقل من الآيات لإنشاء صورة واضحة.')
          .evaluate()
          .isNotEmpty) {
        break;
      }
    }
    expect(
      find.text('حدد عددًا أقل من الآيات لإنشاء صورة واضحة.'),
      findsOneWidget,
    );
    expect(find.byType(Image), findsNothing);
    expect(
      tester.widget<FilledButton>(find.byType(FilledButton)).onPressed,
      isNull,
    );
  });
}

Future<Uint8List> _rasterizeSurahGlyph(String glyph) async {
  final painter = TextPainter(
    text: TextSpan(
      text: glyph,
      style: const TextStyle(
        fontFamily: quranShareSurahNameFont,
        fontSize: 48,
        color: Colors.black,
      ),
    ),
    textDirection: TextDirection.rtl,
  )..layout(maxWidth: 256);
  final recorder = ui.PictureRecorder();
  painter.paint(Canvas(recorder), Offset.zero);
  final picture = recorder.endRecording();
  painter.dispose();
  try {
    final image = await picture.toImage(256, 128);
    try {
      final data = (await image.toByteData(
        format: ui.ImageByteFormat.rawRgba,
      ))!;
      return data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
    } finally {
      image.dispose();
    }
  } finally {
    picture.dispose();
  }
}

Future<void> _ready(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    final share = find.byType(FilledButton);
    if (share.evaluate().isNotEmpty &&
        tester.widget<FilledButton>(share).onPressed != null) {
      return;
    }
  }
  fail('Share preview did not finish rendering');
}
