part of 'tasbeeh_strand.dart';

/// Replaceable glass and metal artwork, in local bead-radius units.
class _BeadMaterial {
  _BeadMaterial(TasbeehBeadStyle style, this.dark) {
    final color = beadColor(style);
    final emerald = style == TasbeehBeadStyle.emerald;
    final light = emerald
        ? const Color(0xFF6AEAD0)
        : Color.lerp(color, Colors.white, .45)!;
    final deep = emerald
        ? const Color(0xFF203832)
        : Color.lerp(
            color,
            Colors.black,
            style == TasbeehBeadStyle.pearl ? .24 : .64,
          )!;
    shadow = Paint()
      ..color = color.withValues(alpha: dark ? .32 : .30)
      ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .32);
    body = Paint()
      ..shader = RadialGradient(
        center: const Alignment(.10, .98),
        radius: .97,
        colors: [
          light,
          Color.lerp(light, color, .24)!,
          color,
          Color.lerp(color, deep, .58)!,
          deep,
        ],
        stops: const [0, .19, .40, .70, 1],
      ).createShader(_unit);
  }
  final bool dark;
  late final Paint shadow, body;
  static const _unit = Rect.fromLTWH(-1, -1, 2, 2);
  final _rim = Paint()
    ..shader = const RadialGradient(
      center: Alignment(0, .05),
      radius: .53,
      colors: [Colors.transparent, Color(0x22FFFFFF), Color(0x99FFFFFF)],
      stops: [.86, .96, 1],
    ).createShader(_unit);
  final _shine = Paint()..color = const Color(0xE6FFFFFF);
  static const _gold = LinearGradient(
    colors: [
      Color(0xFF704108),
      Color(0xFFFBE394),
      Color(0xFFB77E14),
      Color(0xFFFFEDAB),
      Color(0xFF956009),
      Color(0xFFDBAB42),
      Color(0xFF704108),
    ],
  );

  void glass(Canvas canvas, Offset p, double rx, double ry) {
    if (rx <= 0 || ry <= 0) return;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.scale(rx, ry);
    canvas.drawOval(const Rect.fromLTWH(-.68, .12, 1.42, 1.87), shadow);
    canvas.drawOval(_unit, body);
    canvas.drawOval(_unit, _rim);
    canvas.drawOval(
      _unit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .022
        ..color = dark ? const Color(0x60FFFFFF) : const Color(0x40513F2E),
    );
    canvas.translate(-.28, -.39);
    canvas.rotate(.33);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-.14, -.20, .28, .4),
        const Radius.circular(.07),
      ),
      _shine,
    );
    canvas.restore();
  }

  void tassel(Canvas canvas, Offset p, double r, double swing) {
    if (r <= 0) return;
    canvas.save();
    canvas.translate(p.dx, p.dy);
    canvas.rotate(swing);
    canvas.scale(r);
    final skirt = Path()
      ..moveTo(-.75, 4.63)
      ..quadraticBezierTo(-.88, 6.8, -.9, 9.3)
      ..quadraticBezierTo(0, 9.36, .9, 9.3)
      ..quadraticBezierTo(.86, 6.7, .75, 4.63)
      ..close();
    canvas.drawPath(
      skirt.shift(const Offset(0, .23)),
      Paint()
        ..color = const Color(0x66472A02)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, .34),
    );
    canvas.drawPath(
      skirt,
      Paint()..shader = _gold.createShader(skirt.getBounds()),
    );
    final thread = Paint()
      ..strokeWidth = .029
      ..strokeCap = StrokeCap.round;
    for (var i = -20; i <= 20; i++) {
      final x = i / 20;
      thread.color = Color.lerp(
        const Color(0xB2573307),
        const Color(0xB2FFF0AA),
        .5 + .5 * math.sin(i * 2.52),
      )!;
      canvas.drawPath(
        Path()
          ..moveTo(.74 * x, 4.65)
          ..quadraticBezierTo(
            .85 * x,
            6.4,
            .9 * x + .025 * math.sin(i),
            9.31 + .03 * math.cos(i * 4),
          ),
        thread,
      );
    }
    glass(canvas, const Offset(0, 1.55), .97, 1.54);
    final collar = Path()
      ..moveTo(-.92, 4.53)
      ..lineTo(-.61, 3.31)
      ..quadraticBezierTo(-.54, 3.03, 0, 3.03)
      ..quadraticBezierTo(.54, 3.03, .61, 3.31)
      ..lineTo(.92, 4.53)
      ..quadraticBezierTo(.95, 4.8, .65, 4.8)
      ..lineTo(-.65, 4.8)
      ..quadraticBezierTo(-.95, 4.8, -.92, 4.53)
      ..close();
    final cap = Path()
      ..moveTo(-.52, .12)
      ..cubicTo(-.43, -.37, .43, -.37, .52, .12)
      ..quadraticBezierTo(.53, .27, 0, .24)
      ..quadraticBezierTo(-.53, .27, -.52, .12);
    for (final metal in [cap, collar]) {
      final bounds = metal.getBounds();
      canvas.drawPath(
        metal,
        Paint()
          ..shader = const LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Color(0xFFD79B31),
              Color(0xFFF7D993),
              Color(0xFFE2B752),
              Color(0xFF754000),
              Color(0xFFDDA42C),
              Color(0xFF674401),
            ],
            stops: [0, .28, .8, .89, .96, 1],
          ).createShader(bounds),
      );
      canvas.drawPath(
        metal,
        Paint()
          ..shader = _gold.createShader(bounds)
          ..color = const Color(0x48FFFFFF),
      );
      canvas.drawOval(
        Rect.fromCenter(
          center:
              bounds.centerLeft +
              Offset(bounds.width * .31, -bounds.height * .23),
          width: .12,
          height: .15,
        ),
        _shine,
      );
    }
    canvas.drawOval(const Rect.fromLTWH(.49, 4.05, .17, .48), _shine);
    canvas.restore();
  }
}

class TasbeehBeadSwatch extends StatelessWidget {
  const TasbeehBeadSwatch(this.style, {required this.size, super.key});
  final TasbeehBeadStyle style;
  final double size;
  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SwatchPainter(
      style,
      Theme.of(context).brightness == Brightness.dark,
    ),
  );
}

class _SwatchPainter extends CustomPainter {
  const _SwatchPainter(this.style, this.dark);
  final TasbeehBeadStyle style;
  final bool dark;
  @override
  void paint(Canvas canvas, Size size) {
    _BeadMaterial(
      style,
      dark,
    ).glass(canvas, size.center(Offset.zero), size.width / 2, size.height / 2);
  }

  @override
  bool shouldRepaint(_SwatchPainter old) =>
      style != old.style || dark != old.dark;
}
