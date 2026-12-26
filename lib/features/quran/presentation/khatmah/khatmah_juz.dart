import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'khatmah_plan.dart';
import 'khatmah_style.dart';

/// Where the thirty juz stand: a thin strip, or a board of squares.
@immutable
final class KhatmahJuzLayout {
  const KhatmahJuzLayout({
    required this.strip,
    required this.board,
    required this.unit,
  });

  final Rect strip, board;
  final double unit;

  Rect tile(int juz, double open) {
    final i = juz - 1;
    final gap = 4 * unit;
    final width = (strip.width - 29 * gap) / 30;
    final thin = Rect.fromLTWH(
      strip.right - (i + 1) * width - i * gap,
      strip.top,
      width,
      strip.height,
    );
    if (open <= 0) return thin;
    final space = 10 * unit;
    final w = (board.width - 4 * space) / 5;
    final h = (board.height - 5 * space) / 6;
    final square = Rect.fromLTWH(
      board.right - (i % 5 + 1) * w - (i % 5) * space,
      board.top + (i ~/ 5) * (h + space),
      w,
      h,
    );
    return Rect.lerp(thin, square, open)!;
  }

  /// The juz under a finger, on the open board.
  int? at(Offset point) {
    for (var juz = 1; juz <= KhatmahMushaf.juzCount; juz++) {
      if (tile(juz, 1).contains(point)) return juz;
    }
    return null;
  }
}

/// All thirty in one drawing, so the strip can grow into the board.
class KhatmahJuzPainter extends CustomPainter {
  KhatmahJuzPainter({
    required this.layout,
    required this.style,
    required this.open,
    required this.fill,
    required this.current,
    super.repaint,
  });

  final KhatmahJuzLayout layout;
  final KhatmahStyle style;

  /// 0 the strip, 1 the board.
  final ValueGetter<double> open;

  /// How much of a juz is read.
  final double Function(int juz) fill;
  final ValueGetter<int> current;

  static final _numbers = <(int, double, Color, bool), TextPainter>{};

  TextPainter _number(int juz, double size, Color color, bool strong) {
    if (_numbers.length > 240) {
      for (final painter in _numbers.values) {
        painter.dispose();
      }
      _numbers.clear();
    }
    return _numbers[(juz, size, color, strong)] ??= TextPainter(
      text: TextSpan(
        text: '$juz',
        style: style.number(
          size,
          color: color,
          weight: strong ? FontWeight.w600 : FontWeight.w500,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
  }

  @override
  void paint(Canvas canvas, Size size) {
    final t = open();
    final u = layout.unit;
    final now = current();
    final named = ((t - .62) / .38).clamp(0.0, 1.0);
    final radius = Radius.circular(ui.lerpDouble(3.5, 21, t)! * u);
    for (var juz = 1; juz <= KhatmahMushaf.juzCount; juz++) {
      final rect = layout.tile(juz, t);
      final shape = RRect.fromRectAndRadius(rect, radius);
      final part = fill(juz);
      final done = part >= 1;
      canvas.drawRRect(shape, Paint()..color = style.fill);
      if (part > 0) {
        final colors = done || t < .5
            ? style.tile
            : [style.tilePart, style.tilePart];
        final paint = Paint()
          ..shader = ui.Gradient.linear(
            rect.topCenter,
            rect.bottomCenter,
            t < .5 && !style.dark
                ? [style.accent, style.accent]
                : t < .5
                ? const [Color(0xFF3FA57F), Color(0xFF3FA57F)]
                : colors,
          );
        // The strip fills from its right end, a square from its floor.
        final read = done
            ? rect
            : Rect.lerp(
                Rect.fromLTRB(
                  rect.right - rect.width * part,
                  rect.top,
                  rect.right,
                  rect.bottom,
                ),
                Rect.fromLTRB(
                  rect.left,
                  rect.bottom - rect.height * part,
                  rect.right,
                  rect.bottom,
                ),
                t,
              )!;
        canvas
          ..save()
          ..clipRRect(shape)
          ..drawRect(read, paint)
          ..restore();
      }
      if (named <= 0) continue;
      final strong = juz == now;
      if (strong) {
        canvas.drawRRect(
          shape.inflate(1.2 * u),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 2.5 * u
            ..color = style.accent.withValues(alpha: named),
        );
      }
      final color = done
          ? const Color(0xFFFFFFFF)
          : strong
          ? style.text
          : style.faint;
      final text = _number(
        juz,
        (strong ? 25 : 18) * u,
        color.withValues(alpha: color.a * (named * 20).round() / 20),
        strong,
      );
      text.paint(canvas, rect.center - Offset(text.width / 2, text.height / 2));
    }
  }

  @override
  bool shouldRepaint(KhatmahJuzPainter old) => true;
}
