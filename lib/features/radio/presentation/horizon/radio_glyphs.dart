import 'package:flutter/widgets.dart';

enum RadioGlyph {
  back,
  search,
  heart,
  timer,
  next,
  previous,
  list,
  play,
  pause,
  chart,
  car,
  plus,
  close,
  settings,
  library,
  more,
  check,
  shuffle,
  refresh,
  dial,
  edit,
}

/// Line icons of the radio pages on a 24 x 24 grid.
class RadioIcon extends StatelessWidget {
  const RadioIcon(
    this.glyph, {
    required this.color,
    this.size = 20,
    this.stroke = 1.8,
    this.filled = false,
    super.key,
  });

  final RadioGlyph glyph;
  final Color color;
  final double size, stroke;
  final bool filled;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _GlyphPainter(glyph, color, stroke, filled),
  );
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.glyph, this.color, this.stroke, this.filled);

  final RadioGlyph glyph;
  final Color color;
  final double stroke;
  final bool filled;

  static final _paths = <RadioGlyph, Path>{};

  static bool _solid(RadioGlyph glyph) => switch (glyph) {
    RadioGlyph.play || RadioGlyph.pause || RadioGlyph.more => true,
    _ => false,
  };

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final path = _paths[glyph] ??= _build(glyph);
    final paint = Paint()..color = color;
    if (_solid(glyph)) {
      canvas.drawPath(path, paint);
      return;
    }
    final skip = glyph == RadioGlyph.next || glyph == RadioGlyph.previous;
    if (filled || skip) canvas.drawPath(path, paint);
    canvas.drawPath(
      path,
      paint
        ..style = PaintingStyle.stroke
        ..strokeWidth = stroke
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round,
    );
  }

  static Path _build(RadioGlyph glyph) {
    final p = Path();
    void line(double x0, double y0, double x1, double y1) => p
      ..moveTo(x0, y0)
      ..lineTo(x1, y1);
    void ring(double x, double y, double r) =>
        p.addOval(Rect.fromCircle(center: Offset(x, y), radius: r));
    switch (glyph) {
      case RadioGlyph.back:
        p
          ..moveTo(9, 5)
          ..lineTo(16, 12)
          ..lineTo(9, 19);
      case RadioGlyph.search:
        ring(11, 11, 6.5);
        line(20, 20, 15.8, 15.8);
      case RadioGlyph.heart:
        p
          ..moveTo(12, 20)
          ..cubicTo(12, 20, 4.5, 15.4, 4.5, 9.8)
          ..arcToPoint(
            const Offset(12, 7.2),
            radius: const Radius.circular(4.3),
          )
          ..arcToPoint(
            const Offset(19.5, 9.8),
            radius: const Radius.circular(4.3),
          )
          ..cubicTo(19.5, 15.4, 12, 20, 12, 20)
          ..close();
      case RadioGlyph.timer:
        ring(12, 13, 7.5);
        p
          ..moveTo(12, 9)
          ..lineTo(12, 13)
          ..lineTo(14.5, 14.8);
        line(9.5, 2.5, 14.5, 2.5);
      case RadioGlyph.next:
        // Transport arrows follow the sound, not the writing direction:
        // «next» always points right.
        line(18, 6, 18, 18);
        p
          ..moveTo(16, 12)
          ..lineTo(6, 6)
          ..lineTo(6, 18)
          ..close();
      case RadioGlyph.previous:
        line(6, 6, 6, 18);
        p
          ..moveTo(8, 12)
          ..lineTo(18, 6)
          ..lineTo(18, 18)
          ..close();
      case RadioGlyph.list:
        line(4, 7, 20, 7);
        line(4, 12, 20, 12);
        line(4, 17, 20, 17);
      case RadioGlyph.play:
        p
          ..moveTo(8, 5.2)
          ..lineTo(8, 18.8)
          ..lineTo(19, 12)
          ..close();
      case RadioGlyph.pause:
        const corner = Radius.circular(1.2);
        p
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(6.5, 5, 3.6, 14),
              corner,
            ),
          )
          ..addRRect(
            RRect.fromRectAndRadius(
              const Rect.fromLTWH(13.9, 5, 3.6, 14),
              corner,
            ),
          );
      case RadioGlyph.chart:
        line(4, 20, 20, 20);
        line(7, 16, 7, 11);
        line(12, 16, 12, 6);
        line(17, 16, 17, 8);
      case RadioGlyph.car:
        p
          ..moveTo(4, 16)
          ..lineTo(4, 12.5)
          ..lineTo(6, 7)
          ..lineTo(18, 7)
          ..lineTo(20, 12.5)
          ..lineTo(20, 18.5)
          ..lineTo(17, 18.5)
          ..lineTo(17, 16)
          ..moveTo(4, 16)
          ..lineTo(20, 16)
          ..moveTo(7, 16)
          ..lineTo(7, 18.5)
          ..lineTo(4, 18.5)
          ..lineTo(4, 16);
        line(4.5, 12, 19.5, 12);
      case RadioGlyph.plus:
        line(12, 5, 12, 19);
        line(5, 12, 19, 12);
      case RadioGlyph.close:
        line(6, 6, 18, 18);
        line(18, 6, 6, 18);
      case RadioGlyph.settings:
        line(3, 5, 15, 5);
        line(19, 5, 21, 5);
        line(3, 12, 6, 12);
        line(10, 12, 21, 12);
        line(3, 19, 11, 19);
        line(15, 19, 21, 19);
        ring(17, 5, 2);
        ring(8, 12, 2);
        ring(13, 19, 2);
      case RadioGlyph.library:
        p
          ..moveTo(6.5, 3.5)
          ..lineTo(17.5, 3.5)
          ..lineTo(17.5, 20.5)
          ..lineTo(12, 16.5)
          ..lineTo(6.5, 20.5)
          ..close();
      case RadioGlyph.more:
        ring(5.5, 12, 1.7);
        ring(12, 12, 1.7);
        ring(18.5, 12, 1.7);
      case RadioGlyph.check:
        p
          ..moveTo(5, 12.5)
          ..lineTo(9.5, 17)
          ..lineTo(19, 7.5);
      case RadioGlyph.shuffle:
        p
          ..moveTo(3.5, 7)
          ..lineTo(7, 7)
          ..cubicTo(12, 7, 12, 17, 17, 17)
          ..lineTo(20, 17)
          ..moveTo(3.5, 17)
          ..lineTo(7, 17)
          ..cubicTo(12, 17, 12, 7, 17, 7)
          ..lineTo(20, 7)
          ..moveTo(17.6, 4.6)
          ..lineTo(20, 7)
          ..lineTo(17.6, 9.4)
          ..moveTo(17.6, 14.6)
          ..lineTo(20, 17)
          ..lineTo(17.6, 19.4);
      case RadioGlyph.refresh:
        p
          ..addArc(
            Rect.fromCircle(center: const Offset(12, 12), radius: 7.5),
            -.55,
            -5.1,
          )
          ..moveTo(19, 3.6)
          ..lineTo(18.8, 8.4)
          ..lineTo(14, 8.2);
      case RadioGlyph.dial:
        p.addRRect(
          RRect.fromRectAndRadius(
            const Rect.fromLTWH(3.5, 8, 17, 12),
            const Radius.circular(3),
          ),
        );
        ring(8.6, 14, 2.4);
        line(14, 12.4, 17.4, 12.4);
        line(14, 15.6, 17.4, 15.6);
        line(7, 8, 16.5, 3.6);
      case RadioGlyph.edit:
        p
          ..moveTo(5, 19)
          ..lineTo(5.8, 15.2)
          ..lineTo(15.8, 5.2)
          ..lineTo(18.8, 8.2)
          ..lineTo(8.8, 18.2)
          ..close();
    }
    return p;
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.glyph != glyph ||
      old.color != color ||
      old.stroke != stroke ||
      old.filled != filled;
}
