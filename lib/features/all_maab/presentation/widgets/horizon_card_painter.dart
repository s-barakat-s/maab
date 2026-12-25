import 'dart:ui' as ui;

import 'package:flutter/material.dart';

/// The lit horizon of the reading card, drawn with plain gradients: no image
/// and no shader, and it is painted once.
class HorizonCardPainter extends CustomPainter {
  const HorizonCardPainter({required this.dark, this.overhang = 0});

  final bool dark;

  /// How much of the drawing is above the card's top edge.
  final double overhang;

  /// Where the line is, from the top of the card, and how round.
  static const apex = 110.0, radius = 467.0;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.clipRect(Offset.zero & size);
    dark ? _night(canvas, size) : _day(canvas, size);
  }

  // Colour by distance from the line: below it < 0 < above it.
  static const _nightCentre = [
    (-48.0, Color(0xFF07221B)),
    (-24.0, Color(0xFF0D2E23)),
    (-12.0, Color(0xFF1B4C3A)),
    (-6.0, Color(0xFF2F6E55)),
    (-3.0, Color(0xFF6A9B85)),
    (-1.0, Color(0xFFD7EDE2)),
    (0.0, Color(0xFFFFFFFF)),
    (1.5, Color(0xFFF8FFFF)),
    (3.0, Color(0xFFCEFFED)),
    (5.0, Color(0xFF9BEACC)),
    (8.0, Color(0xFF6AD1AB)),
    (12.0, Color(0xFF50BA94)),
    (18.0, Color(0xFF40A27E)),
    (28.0, Color(0xFF318465)),
    (42.0, Color(0xFF256A50)),
    (60.0, Color(0xFF1B5540)),
    (84.0, Color(0xFF144332)),
    (110.0, Color(0xFF0E3326)),
  ];
  static const _nightEdge = [
    (-48.0, Color(0xFF061915)),
    (-24.0, Color(0xFF071C17)),
    (-12.0, Color(0xFF0D281F)),
    (-6.0, Color(0xFF14362A)),
    (-3.0, Color(0xFF1F4335)),
    (-1.0, Color(0xFF3B594C)),
    (0.0, Color(0xFF5B9B80)),
    (1.5, Color(0xFF4D9175)),
    (3.0, Color(0xFF3F866A)),
    (5.0, Color(0xFF347C61)),
    (8.0, Color(0xFF2B7157)),
    (12.0, Color(0xFF24664E)),
    (18.0, Color(0xFF1E5944)),
    (28.0, Color(0xFF184B39)),
    (42.0, Color(0xFF123F30)),
    (60.0, Color(0xFF0E3529)),
    (84.0, Color(0xFF0B2C21)),
    (110.0, Color(0xFF082119)),
  ];
  static const _dayColours = [
    (-46.0, Color(0xFFFBFAF5)),
    (-14.0, Color(0xFFF1F8F1)),
    (-1.0, Color(0xFFD3EFE1)),
    (-.9, Color(0xFFFFFFFF)),
    (.9, Color(0xFFFFFFFF)),
    (1.4, Color(0xFF19A878)),
    (8.0, Color(0xFF169D70)),
    (23.0, Color(0xFF5EC2A1)),
    (51.0, Color(0xFFB3E1CF)),
    (92.0, Color(0xFFE4F2E9)),
    (140.0, Color(0xFFF6F8F2)),
  ];

  // x, y (parts of the card) and size: scattered by hand, clear of the words.
  static const _stars = [
    (.10, .22, .7),
    (.17, .46, .5),
    (.24, .12, .6),
    (.31, .33, .8),
    (.36, .08, .5),
    (.42, .24, .6),
    (.27, .56, .5),
    (.06, .58, .6),
    (.46, .48, .5),
    (.96, .30, .6),
    (.55, .07, .5),
    (.93, .60, .5),
  ];

  static Shader _rings(Offset centre, List<(double, Color)> stops) {
    final reach = radius + stops.last.$1;
    return ui.Gradient.radial(
      centre,
      reach,
      [for (final (_, colour) in stops) colour],
      [for (final (distance, _) in stops) (radius + distance) / reach],
    );
  }

  void _night(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final centre = Offset(size.width / 2, overhang + apex + radius);
    canvas.drawRect(area, Paint()..shader = _rings(centre, _nightEdge));

    // The light is strongest in the middle and dies out towards the sides.
    canvas.saveLayer(area, Paint());
    canvas.drawRect(area, Paint()..shader = _rings(centre, _nightCentre));
    canvas.drawRect(
      area,
      Paint()
        ..blendMode = BlendMode.dstIn
        ..shader = ui.Gradient.linear(
          Offset.zero,
          Offset(size.width, 0),
          const [
            Color(0x00FFFFFF),
            Color(0x2EFFFFFF),
            Color(0x94FFFFFF),
            Color(0xE6FFFFFF),
            Color(0xFFFFFFFF),
            Color(0xE6FFFFFF),
            Color(0x94FFFFFF),
            Color(0x2EFFFFFF),
            Color(0x00FFFFFF),
          ],
          const [0, .12, .25, .38, .5, .62, .75, .88, 1],
        ),
    );
    canvas.restore();

    final star = Paint()..color = const Color(0x8CEAF6EE);
    for (final (x, y, r) in _stars) {
      canvas.drawCircle(
        Offset(x * size.width, overhang + y * (size.height - overhang)),
        r,
        star,
      );
    }
  }

  void _day(Canvas canvas, Size size) {
    final area = Offset.zero & size;
    final centre = Offset(size.width / 2, overhang + apex + radius);
    canvas.drawRect(area, Paint()..shader = _rings(centre, _dayColours));

    // Where the light breaks through.
    const glow = 120.0;
    final sun = Offset(size.width / 2, overhang + apex);
    canvas.drawRect(
      Rect.fromCircle(center: sun, radius: glow),
      Paint()
        ..shader = ui.Gradient.radial(
          sun,
          glow,
          const [
            Color(0xE6FFFFFA),
            Color(0x73FFFFF8),
            Color(0x29FFFFF5),
            Color(0x00FFFFF5),
          ],
          const [0, .12, .42, 1],
        ),
    );
  }

  @override
  bool shouldRepaint(HorizonCardPainter old) =>
      old.dark != dark || old.overhang != overhang;
}
