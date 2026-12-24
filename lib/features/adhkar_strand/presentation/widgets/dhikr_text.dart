import 'dart:math' as math;

import 'package:flutter/widgets.dart';

import '../../../tasbeeh/presentation/widgets/tasbeeh_theme.dart';
import '../../data/mushaf_fonts.dart';
import '../../domain/mushaf_passage.dart';
import '../../domain/wird.dart';

/// The words of one dhikr, as large as they fit.
///
/// * Quran, printed font installed: the pages of the Madinah mushaf.
/// * Quran, without it: Uthmani text in the KFGQPC Hafs font.
/// * Everything else: the Hafs font, in evenly broken lines.
///
/// Very long texts scroll at the smallest size.
class DhikrText extends StatelessWidget {
  const DhikrText({super.key, required this.step, required this.theme});

  final WirdStep step;
  final TasbeehTheme theme;

  static const _sizes = [36.0, 33.0, 30.0, 27.5, 25.0, 23.0, 21.0, 19.5, 18.0];
  static final _cache = <String, ({double size, double width, bool scrolls})>{};

  bool get _printed =>
      step.passage != null && MushafFonts.has(step.passage!.font);

  /// Lines are already broken and must not wrap.
  bool get _fixedRows => _printed || (step.passage?.ayahPerLine ?? false);

  Color get _gold =>
      theme.dark ? const Color(0xFFD9B66B) : const Color(0xFF8F6A24);

  /// Uthman Taha's hand. Its comma and a few signs come from Amiri.
  TextStyle _hand(double size) => TextStyle(
    fontFamily: MushafFonts.hafs,
    fontFamilyFallback: const ['Amiri'],
    fontSize: size,
    height: 1.72,
    color: theme.text,
  );

  TextStyle _page(double size) => TextStyle(
    fontFamily: step.passage!.font,
    fontSize: size * 1.12,
    letterSpacing: size * .13, // one glyph is one word
    height: 1.75,
    color: theme.text,
  );

  InlineSpan _span(double size) {
    final passage = step.passage;
    if (passage == null) return _plain(step.text, size);
    return TextSpan(
      children: [
        if (step.lead != null)
          TextSpan(text: '${_signs(step.lead!)}\n', style: _hand(size * .82)),
        if (_printed) ..._rows(passage, size) else ..._ayat(passage, size),
      ],
    );
  }

  Iterable<InlineSpan> _rows(MushafPassage passage, double size) sync* {
    final style = _page(size);
    for (var i = 0; i < passage.rows.length; i++) {
      // Word glyphs have no direction of their own, so it is forced.
      final parts = passage.rows[i].split(MushafPassage.mark);
      yield TextSpan(text: '\u202E${parts.first}', style: style);
      for (final part in parts.skip(1)) {
        yield TextSpan(
          text: part.substring(0, 1),
          style: style.copyWith(color: _gold),
        );
        yield TextSpan(text: part.substring(1), style: style);
      }
      yield TextSpan(
        text: '\u202C${i < passage.rows.length - 1 ? '\n' : ''}',
        style: style,
      );
    }
  }

  Iterable<InlineSpan> _ayat(MushafPassage passage, double size) sync* {
    final style = _hand(size);
    for (var i = 0; i < passage.ayat.length; i++) {
      yield TextSpan(text: '${passage.ayat[i]}\u00A0', style: style);
      // The Hafs font draws Arabic digits as the ayah ornament.
      yield TextSpan(
        text: _digits(passage.firstAyah + i),
        style: style.copyWith(color: _gold),
      );
      if (i < passage.ayat.length - 1) {
        yield TextSpan(text: passage.ayahPerLine ? '\n' : ' ', style: style);
      }
    }
  }

  static final _marks = RegExp('[\u064B-\u0652\u0670]');

  InlineSpan _plain(String text, double size) {
    // Typed by the reader, without diacritics: the mushaf hand would drop the
    // dots of a final ي, so it is set in Amiri.
    if (!_marks.hasMatch(text)) {
      return TextSpan(
        text: text,
        style: _hand(
          size,
        ).copyWith(fontFamily: 'Amiri', fontFamilyFallback: const []),
      );
    }
    final parts = _signs(text.replaceAll('*', '')).split('،');
    return TextSpan(
      style: _hand(size),
      children: [
        for (var i = 0; i < parts.length; i++) ...[
          TextSpan(text: parts[i]),
          if (i < parts.length - 1)
            TextSpan(
              text: '،',
              style: TextStyle(fontFamily: 'Amiri', fontSize: size * .9),
            ),
        ],
      ],
    );
  }

  /// The mushaf writes a resting letter with an open head, not a circle.
  static String _signs(String s) => s.replaceAll('\u0652', '\u06E1');

  static String _digits(int n) => '$n'
      .split('')
      .map((d) => String.fromCharCode(0x660 + int.parse(d)))
      .join();

  ({double height, int rows}) _measure(double size, double width) {
    final p = TextPainter(
      text: _span(size),
      textDirection: TextDirection.rtl,
      textAlign: TextAlign.center,
    )..layout(maxWidth: width);
    final result = (height: p.height, rows: p.computeLineMetrics().length);
    p.dispose();
    return result;
  }

  ({double size, double width, bool scrolls}) _fit(
    double width,
    double height,
  ) {
    final p = step.passage;
    final fixed = !_fixedRows
        ? null
        : (_printed ? p!.rows.length : p!.ayat.length) +
              (step.lead == null ? 0 : 1);
    for (final size in _sizes) {
      final m = _measure(size, width);
      if (m.height > height || (fixed != null && m.rows > fixed)) continue;
      if (fixed != null) return (size: size, width: width, scrolls: false);
      // Narrow the block as long as it keeps the same number of rows.
      var low = width * .55, high = width;
      while (high - low > 4) {
        final mid = (low + high) / 2;
        _measure(size, mid).rows > m.rows ? low = mid : high = mid;
      }
      return (size: size, width: math.min(width, high + 2), scrolls: false);
    }
    return (size: _sizes.last, width: width, scrolls: true);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      final key =
          '${step.id}/$_printed/${box.maxWidth.round()}/${box.maxHeight.round()}';
      final fit = _cache[key] ??= _fit(box.maxWidth, box.maxHeight);
      final text = SizedBox(
        width: fit.width,
        child: Text.rich(
          _span(fit.size),
          textAlign: TextAlign.center,
          semanticsLabel: step.text.replaceAll('*', ''),
        ),
      );
      if (!fit.scrolls) return Center(child: text);
      return ShaderMask(
        blendMode: BlendMode.dstIn,
        shaderCallback: (r) => const LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Color(0x00000000),
            Color(0xFF000000),
            Color(0xFF000000),
            Color(0x00000000),
          ],
          stops: [0, .04, .9, 1],
        ).createShader(r),
        child: SingleChildScrollView(
          padding: const EdgeInsets.only(top: 12, bottom: 44),
          child: text,
        ),
      );
    },
  );
}
