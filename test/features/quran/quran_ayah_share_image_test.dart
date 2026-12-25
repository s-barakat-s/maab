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
import 'package:tasbeh/shared/horizon/horizon_page.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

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
  const look = QuranShareLook(tone: HorizonTone.emerald, dark: false);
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
      return null;
    });
    addTearDown(() => messenger.setMockMessageHandler('flutter/assets', null));
    await expectLater(
      renderQuranAyahShareImage(selection: range, look: look),
      throwsA(isA<FlutterError>()),
    );
    expect(
      await renderQuranAyahShareImage(selection: range, look: look),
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

  test('the surah stands under the horizon in its calligraphic name', () async {
    await loadQuranShareFonts();
    final layout = layoutQuranAyahShareImage(
      selection: range,
      look: look,
      showBrand: false,
    )!;
    addTearDown(layout.dispose);
    expect(layout.blocks, hasLength(2));
    final (quran, quranTop) = layout.blocks.first;
    final (name, nameTop) = layout.blocks.last;
    expect(quran, same(layout.quran));
    expect(quranTop + quran.height, lessThan(layout.horizon));
    expect(nameTop, greaterThan(layout.horizon));
    expect(name.text!.toPlainText(), 'سورة الضحى');
    expect(
      name.text!.toPlainText(includeSemanticsLabels: false),
      '\u200f${String.fromCharCode(0xe000 + 93)}\u200f',
    );
    expect(name.text!.style!.fontFamily, quranShareSurahNameFont);
    expect(name.computeLineMetrics(), hasLength(1));
  });

  test('a single ayah carries its number under the surah', () {
    final layout = layoutQuranAyahShareImage(
      selection: QuranAyahShareSelection([_verses.last], _surahs),
      look: look,
    )!;
    addTearDown(layout.dispose);
    expect(layout.quran.text!.toPlainText(), _verses.last.textUthmani);
    expect(
      layout.blocks.map((block) => block.$1.text!.toPlainText()),
      containsAllInOrder(['سورة الضحى', 'الآية ٢', 'مآب']),
    );
  });

  test('every light is a different picture, by day and by night', () async {
    final pictures = <String>{};
    for (final dark in [false, true]) {
      for (final tone in HorizonTone.values) {
        final png = await renderQuranAyahShareImage(
          selection: range,
          look: QuranShareLook(tone: tone, dark: dark),
        );
        pictures.add(base64Encode(png!));
      }
    }
    expect(pictures, hasLength(8));
  });

  test(
    'production renderer loads distinct calligraphic glyphs instead of missing-character boxes',
    () async {
      expect(
        await renderQuranAyahShareImage(selection: range, look: look),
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
        look: look,
      ))!;
      final header = ByteData.sublistView(png);
      expect(header.getUint32(16), 1080);
      expect(header.getUint32(20), 1440);
      expect(english.direction, TextDirection.ltr);
      expect(urdu.direction, TextDirection.rtl);
      for (final translation in [english, urdu]) {
        final before = [...translation.verses];
        expect(
          await renderQuranAyahShareImage(
            selection: range,
            look: look,
            translation: translation,
          ),
          isNotNull,
        );
        expect(translation.verses, before);
      }
      expect(range.ayahs, _verses);
    },
  );

  test('adapts the size of the text and only draws what is asked for', () {
    QuranAyahShareSelection selection(int lines) => QuranAyahShareSelection([
      QuranAyah(
        key: _verses.first.key,
        globalIndex: _verses.first.globalIndex,
        textUthmani: List.filled(lines, _verses.first.textUthmani).join('\n'),
      ),
    ], _surahs);

    for (final (lines, fontSize) in [(1, 42.0), (5, 32.0), (7, 24.0)]) {
      final layout = layoutQuranAyahShareImage(
        selection: selection(lines),
        look: look,
        showBrand: false,
      )!;
      addTearDown(layout.dispose);
      expect(layout.quran.text!.style!.fontSize, fontSize);
      expect(layout.quran.textDirection, TextDirection.rtl);
      expect(layout.quran.width / 432, inInclusiveRange(.82, .88));
      final (last, top) = layout.blocks.last;
      expect(top + last.height, lessThanOrEqualTo(layout.height - 20));
    }

    final bare = layoutQuranAyahShareImage(
      selection: selection(1),
      look: look,
      showBrand: false,
    )!;
    addTearDown(bare.dispose);
    final branded = layoutQuranAyahShareImage(
      selection: selection(1),
      look: look,
    )!;
    addTearDown(branded.dispose);
    expect(branded.blocks, hasLength(bare.blocks.length + 1));
    expect(branded.blocks.last.$1.text!.toPlainText(), 'مآب');
    for (final choice in [english, urdu]) {
      final layout = layoutQuranAyahShareImage(
        selection: selection(1),
        look: look,
        translation: QuranAyahShareTranslation(choice.spec, [
          choice.verses.first,
        ]),
      )!;
      addTearDown(layout.dispose);
      final (quran, quranTop) = layout.blocks[0];
      final (translated, translatedTop) = layout.blocks[1];
      final (credit, creditTop) = layout.blocks[2];
      expect(translatedTop, greaterThan(quranTop + quran.height));
      expect(translated.text!.toPlainText(), choice.verses.first);
      expect(translated.textDirection, choice.direction);
      expect(credit.text!.toPlainText(), contains(choice.spec.publisher));
      expect(creditTop + credit.height, lessThan(layout.horizon));
    }
  });

  test(
    'one RTL paragraph reuses reader markers in source order without editing ayahs',
    () {
      final before = range.ayahs.map((ayah) => ayah.textUthmani).toList();
      final layout = layoutQuranAyahShareImage(
        selection: range,
        look: look,
        showBrand: false,
      )!;
      addTearDown(layout.dispose);
      final paragraph = layout.quran;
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
        look: look,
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
      )..layout(maxWidth: 364);
      final count = (500 / linePainter.height).ceil();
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
        look: look,
      ))!;
      expect(
        ByteData.sublistView(expanded).getUint32(20),
        inInclusiveRange(1441, 2250),
      );
      final tooLong = QuranAyahShareSelection([
        QuranAyah(
          key: _verses.first.key,
          globalIndex: 1,
          textUthmani: List.filled(100, _verses.last.textUthmani).join('\n'),
        ),
      ], _surahs);
      expect(
        await renderQuranAyahShareImage(selection: tooLong, look: look),
        isNull,
      );
    },
  );

  Future<void> open(
    WidgetTester tester, {
    QuranAyahShareSelection? selection,
    Future<List<QuranAyahShareTranslation>> Function()? translations,
    Size size = const Size(400, 900),
    double text = 1,
    bool dark = false,
  }) async {
    tester.view
      ..physicalSize = size
      ..devicePixelRatio = 1;
    tester.platformDispatcher.textScaleFactorTestValue = text;
    addTearDown(tester.view.reset);
    addTearDown(tester.platformDispatcher.clearAllTestValues);
    await tester.pumpWidget(
      MaterialApp(
        theme: dark ? AppTheme.dark() : AppTheme.light(),
        home: Scaffold(
          body: QuranAyahShareSheet(
            selection: selection ?? range,
            loadTranslations: translations ?? () async => [english, urdu],
          ),
        ),
      ),
    );
    await _rest(tester);
  }

  HorizonButton button(WidgetTester tester) =>
      tester.widget<HorizonButton>(find.byType(HorizonButton));
  Finder preview() => find.bySemanticsLabel(RegExp('^معاينة صورة الآيات'));

  testWidgets('what is chosen on the page is what gets shared', (tester) async {
    final requests = <MethodCall>[];
    const channel = MethodChannel('maab/share');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async {
      requests.add(call);
      return null;
    });
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
    await open(tester);
    expect(preview(), findsOneWidget);
    Future<void> press(Finder finder) async {
      await tester.ensureVisible(finder);
      await _rest(tester);
      await tester.tap(finder);
      await _rest(tester);
    }

    await press(find.bySemanticsLabel('الليل'));
    await press(find.text('إظهار الترجمة'));
    await press(find.text(urdu.spec.displayLabel));
    await press(find.text('إظهار اسم مآب'));
    await press(find.text('مشاركة'));

    final expected = await tester.runAsync(
      () => renderQuranAyahShareImage(
        selection: range,
        look: const QuranShareLook(tone: HorizonTone.night, dark: false),
        translation: urdu,
        showBrand: false,
      ),
    );
    expect(requests.single.method, 'shareAyahImage');
    expect(requests.single.arguments['png'], orderedEquals(expected!));
    expect(button(tester).onTap, isNotNull);
  });

  testWidgets('quick changes end on the last one', (tester) async {
    for (final dark in [false, true]) {
      await open(tester, dark: dark);
      for (final light in ['الشروق', 'الغروب', 'الليل', 'أخضر', 'الليل']) {
        await tester.tap(find.bySemanticsLabel(light));
        await tester.pump(const Duration(milliseconds: 70));
      }
      await tester.tap(find.text('إظهار الترجمة'));
      await tester.pump(const Duration(milliseconds: 90));
      await tester.tap(find.text('إظهار اسم مآب'));
      await _rest(tester);
      await _rest(tester);
      expect(tester.takeException(), isNull);
      expect(tester.hasRunningAnimations, isFalse);
      // Leaving in the middle of a change lets go of everything too.
      await tester.tap(find.bySemanticsLabel('الشروق'));
      await tester.pump(const Duration(milliseconds: 100));
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    }
  });

  testWidgets('an empty installed library still permits a Quran-only image', (
    tester,
  ) async {
    await open(tester, translations: () async => []);
    expect(find.text('إظهار الترجمة'), findsNothing);
    expect(preview(), findsOneWidget);
    expect(button(tester).onTap, isNotNull);
  });

  testWidgets('oversized content shows the readable-limit message', (
    tester,
  ) async {
    await open(
      tester,
      selection: QuranAyahShareSelection([
        QuranAyah(
          key: _verses.first.key,
          globalIndex: 6077,
          textUthmani: List.filled(100, _verses.first.textUthmani).join('\n'),
        ),
      ], _surahs),
      translations: () async =>
          fail('Oversized selection needs no translation lookup'),
    );
    expect(
      find.text('حدد عددًا أقل من الآيات لإنشاء صورة واضحة.'),
      findsOneWidget,
    );
    expect(preview(), findsNothing);
    expect(button(tester).onTap, isNull);
  });

  for (final dark in [false, true]) {
    for (final (size, text) in const [
      (Size(320, 568), 1.0),
      (Size(360, 640), 1.6),
      (Size(390, 844), 2.0),
      (Size(820, 1180), 1.0),
      (Size(844, 390), 1.0),
    ]) {
      testWidgets(
        'fits ${size.width.toInt()}x${size.height.toInt()} text $text '
        '${dark ? 'dark' : 'light'}',
        (tester) async {
          await open(tester, size: size, text: text, dark: dark);
          await tester.ensureVisible(find.text('إظهار الترجمة'));
          await tester.tap(find.text('إظهار الترجمة'));
          await _rest(tester);
          await tester.ensureVisible(find.text('مشاركة'));
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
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

/// Lets fonts and pictures, which are real work, finish between the frames.
Future<void> _rest(WidgetTester tester) async {
  for (var i = 0; i < 20; i++) {
    await tester.pump(const Duration(milliseconds: 30));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 15)),
    );
  }
}
