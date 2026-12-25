import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/presentation/motion/adhan_curves.dart';

/// The voice, standing on the horizon like grass on a hill.
///
/// All the lines are one mesh, so the whole wave is a single draw call.
class AdhanWavePainter extends CustomPainter {
  AdhanWavePainter({
    required this.apex,
    required this.unit,
    required this.color,
    required this.grown,
    required this.playing,
    required this.voice,
    required this.time,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final ValueGetter<double> apex, grown, playing, voice, time;

  /// Logical pixels per design unit.
  final double unit;
  final Color color;

  static const _lines = 96, _radius = 560.0, _half = 1.45;

  /// Across: soft edge, middle, soft edge. Along: root, middle, tip.
  static final _indices = () {
    final list = Uint16List(_lines * 24);
    var n = 0;
    for (var line = 0; line < _lines; line++) {
      for (var row = 0; row < 2; row++) {
        for (var column = 0; column < 2; column++) {
          final a = line * 9 + row * 3 + column;
          for (final i in [a, a + 1, a + 3, a + 1, a + 4, a + 3]) {
            list[n++] = i;
          }
        }
      }
    }
    return list;
  }();

  final _points = Float32List(_lines * 18);
  final _colors = Int32List(_lines * 9);

  @override
  void paint(Canvas canvas, Size size) {
    final height = grown();
    if (height <= .01) return;
    final t = time(), play = playing(), v = voice();
    final first = v.floor(), part = v - first;
    final top = apex() / unit, middle = size.width / 2 / unit;
    final opacity = AdhanCurve.unit(height * 1.6);
    final rgb = color.toARGB32() & 0xFFFFFF;
    int tone(double alpha) => ((alpha * opacity * 255).round() << 24) | rgb;
    final colors = [tone(1), tone(.72), tone(0)], clear = rgb;
    final spread = .966 * math.asin(195 / _radius) * size.width / unit / 390;

    for (var i = 0; i < _lines; i++) {
      final across = i / (_lines - 1) * 2 - 1;
      final envelope = math
          .pow(math.cos(across * math.pi / 2 * .94), 1.5)
          .toDouble();
      final shape =
          AdhanCurve.mix(_shape(i, first), _shape(i, first + 1), part) *
          (.78 + .22 * math.sin(i * 7.3));
      final speaking =
          .62 +
          .38 *
              (.5 + .5 * math.sin(t * 5.2 + i * .9)) *
              (.6 + .4 * math.sin(t * 2.1 + i * .23)) +
          .12 * math.sin(t * 9 + i * 1.7);
      final length =
          8 +
          140 * envelope * shape * AdhanCurve.mix(.55, speaking, play) * height;
      final angle = across * spread;
      final s = math.sin(angle), c = math.cos(angle);
      for (var row = 0; row < 3; row++) {
        final r = _radius + 3 + (length - 3) * row / 2;
        final x = middle + s * r, y = top + _radius - c * r;
        for (var column = 0; column < 3; column++) {
          final n = i * 9 + row * 3 + column, side = (column - 1) * _half;
          _points[n * 2] = (x + c * side) * unit;
          _points[n * 2 + 1] = (y + s * side) * unit;
          _colors[n] = column == 1 ? colors[row] : clear;
        }
      }
    }
    final mesh = ui.Vertices.raw(
      VertexMode.triangles,
      _points,
      colors: _colors,
      indices: _indices,
    );
    canvas.drawVertices(mesh, BlendMode.dst, Paint());
    mesh.dispose();
  }

  /// Every voice has its own shape.
  static double _shape(int i, int voice) {
    final s = voice * 5.0, even = voice.isEven;
    return .30 +
        .70 *
            (math.sin(i * (even ? .41 : .37) + s) *
                        math.sin(i * (even ? .173 : .21) + 1.1 + s * 2) +
                    .30 * math.sin(i * 1.13 + s))
                .abs();
  }

  @override
  bool shouldRepaint(AdhanWavePainter old) =>
      old.color != color || old.unit != unit;
}
