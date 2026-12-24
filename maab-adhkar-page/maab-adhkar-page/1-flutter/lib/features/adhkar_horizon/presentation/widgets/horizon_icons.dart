import 'package:flutter/widgets.dart';

enum HorizonGlyph {
  back,
  plus,
  minus,
  search,
  pen,
  trash,
  grip,
  close,
  check,
  bookmark,
  copy,
  share,
  settings,
  headphones,
}

/// Line icons of these pages, drawn on a 24 x 24 grid.
class HorizonIcon extends StatelessWidget {
  const HorizonIcon(
    this.glyph, {
    super.key,
    required this.color,
    this.size = 20,
    this.stroke = 1.8,
    this.filled = false,
  });

  final HorizonGlyph glyph;
  final Color color;
  final double size, stroke;
  final bool filled;

  @override
  Widget build(BuildContext context) =>
      CustomPaint(size: Size.square(size), painter: _GlyphPainter(this));
}

class _GlyphPainter extends CustomPainter {
  const _GlyphPainter(this.icon);

  final HorizonIcon icon;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 24);
    final p = _paths[icon.glyph] ??= _build(icon.glyph);
    final paint = Paint()
      ..strokeWidth = icon.stroke
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..color = icon.color;
    if (icon.filled) canvas.drawPath(p, paint);
    canvas.drawPath(p, paint..style = PaintingStyle.stroke);
  }

  static final _paths = <HorizonGlyph, Path>{};

  static Path _build(HorizonGlyph glyph) {
    final p = Path();
    switch (glyph) {
      case HorizonGlyph.back:
        p.moveTo(9, 5);
        p.lineTo(16, 12);
        p.lineTo(9, 19);
      case HorizonGlyph.plus:
        p.moveTo(12, 5);
        p.lineTo(12, 19);
        p.moveTo(5, 12);
        p.lineTo(19, 12);
      case HorizonGlyph.minus:
        p.moveTo(5, 12);
        p.lineTo(19, 12);
      case HorizonGlyph.search:
        p.addOval(Rect.fromCircle(center: const Offset(11, 11), radius: 6.5));
        p.moveTo(20, 20);
        p.lineTo(15.8, 15.8);
      case HorizonGlyph.pen:
        p.moveTo(4, 20);
        p.lineTo(5, 15.8);
        p.lineTo(16.3, 4.5);
        p.arcToPoint(
          const Offset(19, 4.5),
          radius: const Radius.circular(1.9),
          largeArc: false,
          clockwise: true,
        );
        p.lineTo(19.5, 5);
        p.arcToPoint(
          const Offset(19.5, 7.7),
          radius: const Radius.circular(1.9),
          largeArc: false,
          clockwise: true,
        );
        p.lineTo(8.2, 19);
        p.close();
        p.moveTo(14.5, 6.5);
        p.lineTo(17.5, 9.5);
      case HorizonGlyph.trash:
        p.moveTo(5, 7);
        p.lineTo(19, 7);
        p.moveTo(9.5, 7);
        p.lineTo(9.5, 4.5);
        p.lineTo(14.5, 4.5);
        p.lineTo(14.5, 7);
        p.moveTo(7, 7);
        p.lineTo(7.8, 19.5);
        p.lineTo(16.2, 19.5);
        p.lineTo(17, 7);
      case HorizonGlyph.grip:
        p.moveTo(5, 9);
        p.lineTo(19, 9);
        p.moveTo(5, 15);
        p.lineTo(19, 15);
      case HorizonGlyph.close:
        p.moveTo(6, 6);
        p.lineTo(18, 18);
        p.moveTo(18, 6);
        p.lineTo(6, 18);
      case HorizonGlyph.check:
        p.moveTo(5, 12.5);
        p.lineTo(9.5, 17);
        p.lineTo(19, 7.5);
      case HorizonGlyph.bookmark:
        p.moveTo(6.5, 3.5);
        p.lineTo(17.5, 3.5);
        p.lineTo(17.5, 20.5);
        p.lineTo(12, 16.5);
        p.lineTo(6.5, 20.5);
        p.close();
      case HorizonGlyph.copy:
        p.addRRect(RRect.fromLTRBR(8, 8, 20, 20, const Radius.circular(2)));
        p.moveTo(16, 8);
        p.lineTo(16, 5);
        p.arcToPoint(
          const Offset(15, 4),
          radius: const Radius.circular(1),
          largeArc: false,
          clockwise: false,
        );
        p.lineTo(5, 4);
        p.arcToPoint(
          const Offset(4, 5),
          radius: const Radius.circular(1),
          largeArc: false,
          clockwise: false,
        );
        p.lineTo(4, 15);
        p.arcToPoint(
          const Offset(5, 16),
          radius: const Radius.circular(1),
          largeArc: false,
          clockwise: false,
        );
        p.lineTo(8, 16);
      case HorizonGlyph.share:
        p.moveTo(12, 15);
        p.lineTo(12, 3);
        p.moveTo(12, 3);
        p.lineTo(7.5, 7.5);
        p.moveTo(12, 3);
        p.lineTo(16.5, 7.5);
        p.moveTo(5, 12);
        p.lineTo(5, 19);
        p.arcToPoint(
          const Offset(7, 21),
          radius: const Radius.circular(2),
          largeArc: false,
          clockwise: false,
        );
        p.lineTo(17, 21);
        p.arcToPoint(
          const Offset(19, 19),
          radius: const Radius.circular(2),
          largeArc: false,
          clockwise: false,
        );
        p.lineTo(19, 12);
      case HorizonGlyph.settings:
        p.moveTo(3, 5);
        p.lineTo(15, 5);
        p.moveTo(19, 5);
        p.lineTo(21, 5);
        p.moveTo(3, 12);
        p.lineTo(6, 12);
        p.moveTo(10, 12);
        p.lineTo(21, 12);
        p.moveTo(3, 19);
        p.lineTo(11, 19);
        p.moveTo(15, 19);
        p.lineTo(21, 19);
        p.addOval(Rect.fromCircle(center: const Offset(17, 5), radius: 2));
        p.addOval(Rect.fromCircle(center: const Offset(8, 12), radius: 2));
        p.addOval(Rect.fromCircle(center: const Offset(13, 19), radius: 2));
      case HorizonGlyph.headphones:
        p.moveTo(4, 15);
        p.lineTo(4, 12);
        p.arcToPoint(
          const Offset(20, 12),
          radius: const Radius.circular(8),
          largeArc: false,
          clockwise: true,
        );
        p.lineTo(20, 15);
        p.addRRect(RRect.fromLTRBR(3, 14, 7, 20, const Radius.circular(1.5)));
        p.addRRect(RRect.fromLTRBR(17, 14, 21, 20, const Radius.circular(1.5)));
    }
    return p;
  }

  @override
  bool shouldRepaint(_GlyphPainter old) =>
      old.icon.glyph != icon.glyph ||
      old.icon.color != icon.color ||
      old.icon.stroke != icon.stroke ||
      old.icon.filled != icon.filled;
}
