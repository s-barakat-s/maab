import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_look.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_sky.dart';

/// A small horizon inside a card, in the colour of its section.
class RadioCardHorizon extends CustomPainter {
  const RadioCardHorizon({
    required this.tint,
    required this.look,
    required this.apex,
  });

  final RadioTint tint;
  final RadioLook look;

  /// Top of the horizon line, from the top of the card.
  final double apex;

  /// The card shows the same sky as a page, at half its size.
  static const _scale = .5;
  static const _radius = 470.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas
      ..clipRect(Offset.zero & size)
      ..scale(_scale);
    final area = size / _scale;
    look.dark ? _night(canvas, area) : _day(canvas, area);
  }

  void _day(Canvas canvas, Size size) => paintPearl(
    canvas,
    size,
    apex: apex / _scale,
    deep: tint.mid,
    bright: tint.light,
    ground: look.card,
    radius: _radius,
    reach: apex / _scale + 20,
    power: .92,
  );

  void _night(Canvas canvas, Size size) {
    final ground = look.sheet;
    final line = apex / _scale;
    final centre = Offset(size.width / 2, line + _radius);
    final reach = line + 40;
    final total = _radius + reach;
    Color glow(Color color, double alpha) =>
        Color.alphaBlend(color.withValues(alpha: alpha), ground);
    canvas
      ..drawRect(
        Offset.zero & size,
        Paint()
          ..shader = ui.Gradient.radial(
            centre,
            total,
            [
              ground,
              glow(tint.mid, .20),
              glow(tint.light, .78),
              glow(tint.light, .46),
              glow(tint.mid, .34),
              glow(tint.deep, .30),
              glow(tint.deep, .10),
            ],
            [
              (_radius - 60) / total,
              (_radius - 4) / total,
              _radius / total,
              (_radius + reach * .10) / total,
              (_radius + reach * .30) / total,
              (_radius + reach * .60) / total,
              1,
            ],
          ),
      )
      // The line itself, brightest in the middle.
      ..drawCircle(
        centre,
        _radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 3
          ..shader = ui.Gradient.linear(
            Offset.zero,
            Offset(size.width, 0),
            [
              tint.light.withValues(alpha: .25),
              Color.lerp(tint.pale, const Color(0xFFFFFFFF), .5)!,
              tint.light.withValues(alpha: .25),
            ],
            const [0, .5, 1],
          ),
      );
  }

  @override
  bool shouldRepaint(RadioCardHorizon old) =>
      old.tint != tint || old.look != look || old.apex != apex;
}
