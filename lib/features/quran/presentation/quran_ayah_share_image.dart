import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:tasbeh/core/formatting/arabic_numerals.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';
import 'package:tasbeh/features/quran/domain/models/quran_core_models.dart';
import 'package:tasbeh/features/quran/domain/translations/quran_translation.dart';
import 'package:tasbeh/features/quran/presentation/uthmanic_ayah_text.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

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
const _minHeight = 576.0;
const _maxHeight = 900.0;
const _scale = 2.5;
const quranShareSideInset = 34.0;
const _topInset = 52.0;

/// Air between the last words and the horizon.
const _skyInset = 46.0;
const quranShareSurahNameFont = 'MaabQpcSurahName';
const _surahNameFontAsset = 'assets/fonts/QpcSurahName/surah-name-v4.ttf';
Future<void>? _surahNameFontLoad;

/// The calligraphic surah names; asked for again if a first try failed.
Future<void> loadQuranShareFonts() async {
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

/// The light a picture is made in.
@immutable
final class QuranShareLook {
  const QuranShareLook({required this.tone, required this.dark});

  final HorizonTone tone;
  final bool dark;

  HorizonPalette get palette =>
      dark ? HorizonPalette.night : HorizonPalette.pearl;

  /// The ayah and everything else written over the sky.
  Color get ink => tone.onSky(palette);

  @override
  bool operator ==(Object other) =>
      other is QuranShareLook && other.tone == tone && other.dark == dark;

  @override
  int get hashCode => Object.hash(tone, dark);
}

/// The words of a picture, measured and in their places.
final class QuranAyahShareLayout {
  QuranAyahShareLayout._({
    required this.height,
    required this.horizon,
    required this.quran,
    required this.blocks,
  });

  final double height;

  /// Top of the line between the sky and the ground.
  final double horizon;

  final TextPainter quran;

  /// Every text with its top edge, the ayahs first.
  final List<(TextPainter, double)> blocks;

  Size get size => Size(_width, height);

  void dispose() {
    for (final (painter, _) in blocks) {
      painter.dispose();
    }
  }
}

/// Selects the largest readable tier that fits, measuring the actual text.
QuranAyahShareLayout? layoutQuranAyahShareImage({
  required QuranAyahShareSelection selection,
  required QuranShareLook look,
  QuranAyahShareTranslation? translation,
  bool showBrand = true,
}) {
  const textWidth = _width - 2 * quranShareSideInset;
  final palette = look.palette;
  for (final (size, maxQuranLines) in [(42.0, 3), (32.0, 6), (24.0, null)]) {
    final sky = <(TextPainter, double)>[];
    final ground = <(TextPainter, double)>[];
    var height = 0.0;
    TextPainter add(
      List<(TextPainter, double)> to,
      String text, {
      required TextStyle style,
      TextDirection direction = TextDirection.rtl,
      double gap = 0,
      String? spoken,
    }) {
      final painter = TextPainter(
        text: TextSpan(text: text, semanticsLabel: spoken, style: style),
        textDirection: direction,
        textAlign: TextAlign.center,
      )..layout(minWidth: textWidth, maxWidth: textWidth);
      to.add((painter, height + gap));
      height += gap + painter.height;
      return painter;
    }

    final single = selection.ayahs.length == 1;
    final quran = add(
      sky,
      single
          // Alone it needs no marker: its number stands under the surah.
          ? selection.ayahs.single.textUthmani
          : selection.ayahs
                .map(
                  (ayah) => UthmanicAyahText(
                    text: ayah.textUthmani,
                    ayahNumber: ayah.key.ayahNumber,
                  ).displayText,
                )
                .join(' '),
      style: TextStyle(
        fontFamily: KfgqpcUthmanicHafsFont.family,
        fontSize: size,
        height: maxQuranLines == null ? 1.52 : 1.62,
        color: look.ink,
      ),
    );
    var fits =
        maxQuranLines == null ||
        quran.computeLineMetrics().length <= maxQuranLines;
    if (fits && translation != null) {
      for (final (index, text) in translation.verses.indexed) {
        add(
          sky,
          text,
          direction: translation.direction,
          gap: index == 0 ? 22 : 8,
          style: TextStyle(
            fontSize: size * .5,
            height: 1.5,
            color: look.ink.withValues(alpha: .92),
          ),
        );
        if (height > _maxHeight) break;
      }
      add(
        sky,
        '${translation.spec.publisher} · ${translation.spec.sourceName}',
        direction: translation.direction,
        gap: 10,
        style: TextStyle(
          fontSize: 9.5,
          height: 1.4,
          color: look.ink.withValues(alpha: .74),
        ),
      );
    }
    final words = height;

    height = 0;
    final surahs = selection.ayahs.map((ayah) => ayah.key.surahNumber).toSet();
    add(
      ground,
      // The names are drawn glyphs without a direction of their own; the RTL
      // marks keep the first surah on the right.
      surahs
          .map((n) => '\u200f${String.fromCharCode(0xe000 + n)}\u200f')
          .join(' '),
      spoken: surahs
          .map((n) => 'سورة ${selection.surahs[n]!.nameArabic}')
          .join('، '),
      style: TextStyle(
        fontFamily: quranShareSurahNameFont,
        fontSize: 40,
        height: 1.15,
        wordSpacing: 22,
        color: palette.text,
      ),
    );
    if (single) {
      add(
        ground,
        'الآية ${ArabicNumerals.integer(selection.ayahs.single.key.ayahNumber, groupThousands: false)}',
        gap: 4,
        style: palette.sans(13.5, color: palette.soft),
      );
    }
    if (showBrand) {
      add(
        ground,
        'مآب',
        gap: 14,
        style: palette.sans(12.5, color: palette.faint),
      );
    }
    final foot = height;

    const line = 36.0, end = 26.0;
    final needed = _topInset + words + _skyInset + line + foot + end;
    if (!fits || needed > _maxHeight) {
      for (final (painter, _) in [...sky, ...ground]) {
        painter.dispose();
      }
      continue;
    }
    final total = needed < _minHeight ? _minHeight : needed;
    final horizon = total - end - foot - line;
    final top = _topInset + (horizon - _skyInset - _topInset - words) / 2;
    return QuranAyahShareLayout._(
      height: total,
      horizon: horizon,
      quran: quran,
      blocks: [
        for (final (painter, y) in sky) (painter, top + y),
        for (final (painter, y) in ground) (painter, horizon + line + y),
      ],
    );
  }
  return null;
}

/// The light behind the words, with the top of its line at [horizon].
void paintQuranShareSky(
  Canvas canvas,
  Size size,
  double horizon,
  QuranShareLook look, {
  required double pixels,
  ui.FragmentShader? shader,
}) => paintHorizonSky(
  canvas,
  size,
  tone: look.tone,
  apex: horizon,
  dark: look.dark,
  radius: 480,
  pixels: pixels,
  shader: shader,
);

/// The whole picture; the page shows it with the very same strokes that are
/// sent.
void paintQuranAyahShareImage(
  Canvas canvas,
  QuranAyahShareLayout layout,
  QuranShareLook look, {
  double pixels = _scale,
  ui.FragmentShader? shader,
}) {
  paintQuranShareSky(
    canvas,
    layout.size,
    layout.horizon,
    look,
    pixels: pixels,
    shader: shader,
  );
  for (final (painter, top) in layout.blocks) {
    painter.paint(canvas, Offset(quranShareSideInset, top));
  }
}

Future<Uint8List?> renderQuranAyahShareImage({
  required QuranAyahShareSelection selection,
  required QuranShareLook look,
  QuranAyahShareTranslation? translation,
  bool showBrand = true,
}) async {
  await loadQuranShareFonts();
  if (look.dark) await HorizonShader.load();
  final layout = layoutQuranAyahShareImage(
    selection: selection,
    look: look,
    translation: translation,
    showBrand: showBrand,
  );
  if (layout == null) return null;
  final shader = look.dark ? HorizonShader.create() : null;
  try {
    final recorder = ui.PictureRecorder();
    paintQuranAyahShareImage(
      Canvas(recorder)..scale(_scale),
      layout,
      look,
      shader: shader,
    );
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(
        (_width * _scale).round(),
        (layout.height * _scale).floor(),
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
    shader?.dispose();
    layout.dispose();
  }
}
