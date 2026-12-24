import 'package:flutter/widgets.dart';

enum TasbeehGlyph { back, chart, reset, vibration, up, down }

/// The six line icons used on these pages, drawn on a 24 x 24 grid.
/// Swap for the app's own SVG icons if preferred (same shapes are in /icons).
class TasbeehIcon extends StatelessWidget {
  const TasbeehIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 20,
    this.stroke = 1.8,
  });

  final TasbeehGlyph glyph;
  final Color color;
  final double size;
  final double stroke;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(glyph, color, stroke));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color, this.stroke);

  final TasbeehGlyph glyph;
  final Color color;
  final double stroke;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = Path();
    void line(List<double> v) {
      p.moveTo(v[0], v[1]);
      for (var i = 2; i < v.length; i += 2) {
        p.lineTo(v[i], v[i + 1]);
      }
    }

    switch (glyph) {
      case TasbeehGlyph.back:
        line([9, 5, 16, 12, 9, 19]);
      case TasbeehGlyph.up:
        line([6, 15, 12, 9, 18, 15]);
      case TasbeehGlyph.down:
        line([6, 9, 12, 15, 18, 9]);
      case TasbeehGlyph.chart:
        line([4, 20, 20, 20]);
        line([7, 16, 7, 11]);
        line([12, 16, 12, 6]);
        line([17, 16, 17, 8]);
      case TasbeehGlyph.reset:
        p.moveTo(4, 9);
        p.arcToPoint(
          const Offset(3.7, 14),
          radius: const Radius.circular(8),
          largeArc: true,
        );
        line([4, 4, 4, 9, 9, 9]);
      case TasbeehGlyph.vibration:
        p.addRRect(RRect.fromLTRBR(8, 4, 16, 20, const Radius.circular(2)));
        line([4.5, 8, 4.5, 16]);
        line([1.5, 10, 1.5, 14]);
        line([19.5, 8, 19.5, 16]);
        line([22.5, 10, 22.5, 14]);
    }
    canvas.drawPath(
      p,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = color,
    );
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph || old.color != color || old.stroke != stroke;
}
