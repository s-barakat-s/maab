import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/quran/application/mushaf/qpc_v4_reflow_source.dart';

@immutable
final class QpcV4ReflowStyle {
  const QpcV4ReflowStyle({
    this.fontSize = 36,
    this.wordGap = 6,
    this.lineGap = 4,
    this.fallbackColor = const Color(0xFF212121),
  });

  final double fontSize;
  final double wordGap;
  final double lineGap;
  final Color fallbackColor;
}

final class QpcV4ReflowLayout {
  QpcV4ReflowLayout._({required this.size, required List<_PlacedWord> words})
    : _words = words;

  factory QpcV4ReflowLayout.calculate({
    required QpcV4GlyphAyah ayah,
    required double width,
    QpcV4ReflowStyle style = const QpcV4ReflowStyle(),
  }) {
    if (!width.isFinite || width <= 0) {
      throw ArgumentError.value(width, 'width', 'Must be finite and positive.');
    }
    final measured = ayah.words
        .map((word) => _measure(word, style))
        .toList(growable: false);
    final units = _layoutUnits(measured);
    final lines = _balancedLines(units, width, style.wordGap);
    final placed = <_PlacedWord>[];
    var lineTop = 0.0;
    for (final line in lines) {
      final words = line.expand((unit) => unit.words).toList(growable: false);
      final ascent = words.fold<double>(
        0,
        (value, word) => _max(value, word.baseline),
      );
      final descent = words.fold<double>(
        0,
        (value, word) => _max(value, word.painter.height - word.baseline),
      );
      var rightEdge = width;
      for (final word in words) {
        final left = rightEdge - word.painter.width;
        placed.add(
          _PlacedWord(
            painter: word.painter,
            offset: Offset(left, lineTop + ascent - word.baseline),
          ),
        );
        rightEdge = left - style.wordGap;
      }
      lineTop += ascent + descent + style.lineGap;
    }
    final height = lines.isEmpty ? 0.0 : lineTop - style.lineGap;
    return QpcV4ReflowLayout._(size: Size(width, height), words: placed);
  }

  final Size size;
  final List<_PlacedWord> _words;

  void paint(Canvas canvas, Offset offset) {
    for (final word in _words) {
      word.painter.paint(canvas, offset + word.offset);
    }
  }
}

_MeasuredWord _measure(QpcV4GlyphWord word, QpcV4ReflowStyle style) {
  final painter = TextPainter(
    text: TextSpan(
      text: word.glyphText,
      style: TextStyle(
        fontFamily: qpcV4PageFontFamily(word.pageNumber),
        fontSize: style.fontSize,
        color: style.fallbackColor,
      ),
    ),
    textDirection: TextDirection.rtl,
    textScaler: TextScaler.noScaling,
  )..layout();
  return _MeasuredWord(
    word: word,
    painter: painter,
    baseline: painter.computeDistanceToActualBaseline(TextBaseline.alphabetic),
  );
}

List<_LineUnit> _layoutUnits(List<_MeasuredWord> words) {
  if (words.length < 2 || !words.last.word.isAyahMarker) {
    return words.map((word) => _LineUnit([word])).toList(growable: false);
  }
  return [
    for (final word in words.take(words.length - 2)) _LineUnit([word]),
    _LineUnit([words[words.length - 2], words.last]),
  ];
}

List<List<_LineUnit>> _balancedLines(
  List<_LineUnit> units,
  double width,
  double gap,
) {
  if (units.isEmpty) return const [];
  final count = units.length;
  final costs = List<double>.filled(count + 1, double.infinity);
  final breaks = List<int>.filled(count, count);
  costs[count] = 0;
  for (var start = count - 1; start >= 0; start--) {
    var lineWidth = 0.0;
    for (var end = start; end < count; end++) {
      lineWidth += units[end].width(gap) + (end == start ? 0 : gap);
      final overflow = _max(0, lineWidth - width);
      if (overflow > 0 && end > start) break;
      final isLast = end == count - 1;
      final slack = _max(0, width - lineWidth);
      var lineCost = overflow > 0
          ? width * width * 20 + overflow * overflow * 20
          : slack * slack * (isLast ? .85 : 1);
      final contentWords = units
          .sublist(start, end + 1)
          .expand((unit) => unit.words)
          .where((word) => !word.word.isAyahMarker)
          .length;
      if (isLast && contentWords == 1 && count > 2) {
        lineCost += width * width * 3;
      }
      if (lineWidth < width * .42 && count > 2) {
        lineCost += width * width * .7;
      }
      final total = lineCost + costs[end + 1];
      if (total < costs[start]) {
        costs[start] = total;
        breaks[start] = end + 1;
      }
    }
  }
  final lines = <List<_LineUnit>>[];
  var start = 0;
  while (start < count) {
    final end = breaks[start];
    if (end <= start || end > count) {
      throw StateError('Unable to balance QPC V4 reflow lines');
    }
    lines.add(units.sublist(start, end));
    start = end;
  }
  return lines;
}

double _max(double first, double second) => first > second ? first : second;

final class _MeasuredWord {
  const _MeasuredWord({
    required this.word,
    required this.painter,
    required this.baseline,
  });

  final QpcV4GlyphWord word;
  final TextPainter painter;
  final double baseline;
}

final class _LineUnit {
  const _LineUnit(this.words);

  final List<_MeasuredWord> words;

  double width(double gap) =>
      words.fold<double>(0, (sum, word) => sum + word.painter.width) +
      gap * (words.length - 1);
}

final class _PlacedWord {
  const _PlacedWord({required this.painter, required this.offset});

  final TextPainter painter;
  final Offset offset;
}

final class QpcV4ReflowPainter extends CustomPainter {
  const QpcV4ReflowPainter(this.layout);

  final QpcV4ReflowLayout layout;

  @override
  void paint(Canvas canvas, Size size) => layout.paint(canvas, Offset.zero);

  @override
  bool shouldRepaint(QpcV4ReflowPainter oldDelegate) =>
      oldDelegate.layout != layout;
}

class QpcV4ReflowAyahView extends StatelessWidget {
  const QpcV4ReflowAyahView({
    required this.ayah,
    this.semanticLabel,
    this.style = const QpcV4ReflowStyle(),
    super.key,
  });

  final QpcV4GlyphAyah ayah;
  final String? semanticLabel;
  final QpcV4ReflowStyle style;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final layout = QpcV4ReflowLayout.calculate(
          ayah: ayah,
          width: constraints.maxWidth,
          style: style,
        );
        return Semantics(
          image: true,
          label: semanticLabel,
          child: SizedBox(
            width: layout.size.width,
            height: layout.size.height,
            child: RepaintBoundary(
              child: CustomPaint(
                painter: QpcV4ReflowPainter(layout),
                isComplex: true,
              ),
            ),
          ),
        );
      },
    );
  }
}

Future<ui.Image> renderQpcV4AyahToImage({
  required QpcV4GlyphAyah ayah,
  required double logicalWidth,
  double pixelRatio = 2,
  QpcV4ReflowStyle style = const QpcV4ReflowStyle(),
  Color background = const Color(0xFFFFFCF5),
  double padding = 20,
}) async {
  final contentWidth = logicalWidth - (padding * 2);
  if (contentWidth <= 0 || pixelRatio <= 0) {
    throw ArgumentError('Image width, padding, and pixel ratio are invalid.');
  }
  final layout = QpcV4ReflowLayout.calculate(
    ayah: ayah,
    width: contentWidth,
    style: style,
  );
  final logicalSize = Size(logicalWidth, layout.size.height + padding * 2);
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..scale(pixelRatio)
    ..drawRect(Offset.zero & logicalSize, Paint()..color = background);
  layout.paint(canvas, Offset(padding, padding));
  return recorder.endRecording().toImage(
    (logicalSize.width * pixelRatio).ceil(),
    (logicalSize.height * pixelRatio).ceil(),
  );
}
