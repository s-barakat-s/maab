import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/core/theme/app_theme.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';

final class QuranAyahShareSelection {
  QuranAyahShareSelection(List<QuranAyah> ayahs, Map<int, QuranSurah> surahs)
    : ayahs = List.unmodifiable(ayahs),
      surahs = Map.unmodifiable(surahs),
      reference = _reference(ayahs, surahs);

  final List<QuranAyah> ayahs;
  final Map<int, QuranSurah> surahs;
  final String reference;

  static String _reference(List<QuranAyah> ayahs, Map<int, QuranSurah> surahs) {
    final labels = <String>[];
    var start = 0;
    while (start < ayahs.length) {
      final first = ayahs[start].key;
      var end = start + 1;
      while (end < ayahs.length &&
          ayahs[end].key.surahNumber == first.surahNumber) {
        end++;
      }
      final last = ayahs[end - 1].key;
      String number(int value) =>
          ArabicNumerals.integer(value, groupThousands: false);
      final label = first == last
          ? number(first.ayahNumber)
          : '${number(first.ayahNumber)}–${number(last.ayahNumber)}';
      labels.add('سورة ${surahs[first.surahNumber]!.nameArabic} · $label');
      start = end;
    }
    return labels.join('\n');
  }
}

final class QuranAyahShareTranslation {
  QuranAyahShareTranslation(this.spec, List<String> verses)
    : verses = List.unmodifiable(verses);

  final QuranTranslationPackageSpec spec;
  final List<String> verses;
  TextDirection get direction =>
      spec.isRtl ? TextDirection.rtl : TextDirection.ltr;
}

const _width = 432.0;
const _minHeight = 300.0;
const _maxHeight = 810.0;
const _scale = 2.5;
const _sideInset = 30.0;
const _verticalInset = 32.0;
const quranShareSurahHeaderAsset = 'assets/image/quran/surah_header.png';
const quranShareSurahNameFont = 'MaabQpcSurahName';
const _surahNameFontAsset = 'assets/fonts/QpcSurahName/surah-name-v4.ttf';
// The supplied frame's opaque artwork, excluding its transparent margins.
const _headerSource = Rect.fromLTRB(29, 200, 2136, 552);
Future<ui.Image>? _headerImage;
Future<void>? _surahNameFontLoad;

Future<void> _loadSurahNameFont() async {
  final pending = _surahNameFontLoad ??= (FontLoader(
    quranShareSurahNameFont,
  )..addFont(rootBundle.load(_surahNameFontAsset))).load();
  try {
    await pending;
  } catch (_) {
    if (identical(_surahNameFontLoad, pending)) {
      _surahNameFontLoad = null;
    }
    rethrow;
  }
}

Future<ui.Image> _loadHeaderImage() => _headerImage ??= () async {
  final data = await rootBundle.load(quranShareSurahHeaderAsset);
  final codec = await ui.instantiateImageCodec(
    data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
  );
  try {
    return (await codec.getNextFrame()).image;
  } finally {
    codec.dispose();
  }
}();

typedef QuranShareHeaderLayout = ({
  Rect bounds,
  TextPainter title,
  TextPainter ayahCount,
  TextPainter surahOrder,
});

final class QuranAyahShareLayout {
  QuranAyahShareLayout._(this.height, this.top, this.blocks, this.headers);

  final double height;
  final double top;
  final List<(TextPainter, double)> blocks;
  final List<QuranShareHeaderLayout> headers;

  void dispose() {
    for (final header in headers) {
      header.title.dispose();
      header.ayahCount.dispose();
      header.surahOrder.dispose();
    }
    for (final (painter, _) in blocks) {
      painter.dispose();
    }
  }
}

/// Selects the largest readable tier that fits, measuring the actual text.
QuranAyahShareLayout? layoutQuranAyahShareImage({
  required QuranAyahShareSelection selection,
  required AppColors colors,
  QuranAyahShareTranslation? translation,
  bool showBrand = true,
}) {
  for (final (size, maxQuranLines) in [(42.0, 3), (32.0, 6), (24.0, null)]) {
    final blocks = <(TextPainter, double)>[];
    final headers = <QuranShareHeaderLayout>[];
    var height = 0.0;
    const headerWidth = _width - 2 * _sideInset;
    final headerHeight =
        headerWidth * _headerSource.height / _headerSource.width;
    TextPainter medallion(String label, int value) => TextPainter(
      text: TextSpan(
        text: '$label\n${ArabicNumerals.integer(value, groupThousands: false)}',
        style: TextStyle(
          fontFamily: AppFonts.secondary,
          fontWeight: FontWeight.w700,
          fontSize: headerHeight * .20,
          height: 1,
          color: const Color(0xFF26372F),
        ),
      ),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout();
    for (final number
        in selection.ayahs.map((ayah) => ayah.key.surahNumber).toSet()) {
      final surah = selection.surahs[number]!;
      final title = TextPainter(
        text: TextSpan(
          // Match the Mushaf builder's QPC glyph mapping. The RTL mark keeps
          // the prefix on the right of the independently authored name glyph.
          text: '\ue000\u200f\u00a0${String.fromCharCode(0xe000 + number)}',
          semanticsLabel: 'سورة ${surah.nameArabic}',
          style: TextStyle(
            fontFamily: quranShareSurahNameFont,
            fontSize: headerHeight * .57,
            height: 1,
            color: Color(0xFF244B3F),
          ),
        ),
        textDirection: TextDirection.rtl,
        textAlign: TextAlign.center,
      )..layout(minWidth: headerWidth * .4, maxWidth: headerWidth * .4);
      headers.add((
        title: title,
        bounds: Rect.fromLTWH(_sideInset, height, headerWidth, headerHeight),
        ayahCount: medallion('آياتها', surah.ayahCount),
        surahOrder: medallion('ترتيبها', surah.number),
      ));
      height += headerHeight + 12;
    }
    TextPainter add(
      String text, {
      required TextDirection direction,
      required TextStyle style,
      double gap = 0,
    }) {
      const textWidth = _width - 2 * _sideInset;
      final painter = TextPainter(
        text: TextSpan(text: text, style: style),
        textDirection: direction,
        textAlign: TextAlign.center,
      )..layout(minWidth: textWidth, maxWidth: textWidth);
      blocks.add((painter, height + gap));
      height += gap + painter.height;
      return painter;
    }

    final cap = _maxHeight - 2 * _verticalInset;
    final quran = add(
      selection.ayahs
          .map(
            (ayah) => UthmanicAyahText(
              text: ayah.textUthmani,
              ayahNumber: ayah.key.ayahNumber,
            ).displayText,
          )
          .join(' '),
      direction: TextDirection.rtl,
      gap: 24,
      style: TextStyle(
        fontFamily: KfgqpcUthmanicHafsFont.family,
        fontSize: size,
        height: 1.52,
        color: colors.textPrimary,
      ),
    );
    var fits =
        height <= cap &&
        (maxQuranLines == null ||
            quran.computeLineMetrics().length <= maxQuranLines);
    if (fits && translation != null) {
      for (final (index, text) in translation.verses.indexed) {
        add(
          text,
          direction: translation.direction,
          gap: index == 0 ? 24 : 8,
          style: TextStyle(
            fontSize: size * .52,
            height: 1.5,
            color: colors.textPrimary,
          ),
        );
        if (height > cap) {
          fits = false;
          break;
        }
      }
      if (fits) {
        add(
          '${translation.spec.publisher} · ${translation.spec.sourceName}',
          direction: translation.direction,
          gap: 10,
          style: TextStyle(
            fontSize: 9,
            height: 1.4,
            color: colors.textSecondary,
          ),
        );
      }
    }
    if (fits && showBrand) {
      add(
        'مَآب',
        direction: TextDirection.rtl,
        gap: 28,
        style: TextStyle(
          fontFamily: AppFonts.primary,
          fontSize: 10.5,
          height: 1.4,
          color: colors.textSecondary,
        ),
      );
    }
    if (fits && height <= cap) {
      final canvasHeight = math.max(_minHeight, height + 2 * _verticalInset);
      return QuranAyahShareLayout._(
        canvasHeight,
        (canvasHeight - height) / 2,
        blocks,
        headers,
      );
    }
    for (final (painter, _) in blocks) {
      painter.dispose();
    }
    for (final header in headers) {
      header.title.dispose();
      header.ayahCount.dispose();
      header.surahOrder.dispose();
    }
  }
  return null;
}

Future<Uint8List?> renderQuranAyahShareImage({
  required QuranAyahShareSelection selection,
  required AppColors colors,
  QuranAyahShareTranslation? translation,
  bool showBrand = true,
}) async {
  await _loadSurahNameFont();
  final layout = layoutQuranAyahShareImage(
    selection: selection,
    colors: colors,
    translation: translation,
    showBrand: showBrand,
  );
  if (layout == null) return null;
  try {
    final headerImage = await _loadHeaderImage();
    final pixelHeight = (layout.height * _scale).ceil();
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(_scale);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, _width, pixelHeight / _scale),
      Paint()..color = AppPalette.rafiqiLightBackground,
    );
    for (final (:title, :bounds, :ayahCount, :surahOrder) in layout.headers) {
      final rect = bounds.shift(Offset(0, layout.top));
      canvas.drawImageRect(
        headerImage,
        _headerSource,
        rect,
        Paint()..filterQuality = FilterQuality.high,
      );
      // Centers of the cream medallions in the existing header artwork.
      for (final (painter, centerX) in [
        (ayahCount, .194),
        (title, .5),
        (surahOrder, .805),
      ]) {
        painter.paint(
          canvas,
          Offset(
            rect.left + rect.width * centerX - painter.width / 2,
            rect.center.dy - painter.height / 2,
          ),
        );
      }
    }
    for (final (painter, offset) in layout.blocks) {
      painter.paint(canvas, Offset(_sideInset, layout.top + offset));
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        (_width * _scale).round(),
        pixelHeight,
      );
      try {
        final png = await image.toByteData(format: ui.ImageByteFormat.png);
        if (png == null) throw StateError('Unable to encode Quran image');
        return png.buffer.asUint8List(png.offsetInBytes, png.lengthInBytes);
      } finally {
        image.dispose();
      }
    } finally {
      picture.dispose();
    }
  } finally {
    layout.dispose();
  }
}
