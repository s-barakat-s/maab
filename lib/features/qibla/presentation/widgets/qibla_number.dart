import 'package:flutter/widgets.dart';

import '../../domain/qibla_motion.dart';
import '../qibla_style.dart';

/// Keeps the big number still while it counts: its digits have different
/// widths, so its centre and size follow them softly instead of jumping.
class QiblaNumberFace {
  QiblaNumberFace(this.color);

  final Color color;

  /// Font size of one and two digits, and of three.
  static const size = 148.0, smallSize = 134.0;

  /// Height of the digits themselves at [size], with a little air.
  static const height = 118.0;

  final _painters = <int, TextPainter>{};
  double _width = 0, _scale = 1;

  /// Width of the text at [size], and its present scale.
  double get width => _width;
  double get scale => _scale;

  bool advance(double dt, int number, {bool snap = false}) {
    final width = _painter(number).width;
    final scale = number > 99 ? smallSize / size : 1.0;
    if (snap || _width == 0) {
      _width = width;
      _scale = scale;
      return false;
    }
    _width = QiblaMotion.settle(_width, width, dt);
    _scale = QiblaMotion.settle(_scale, scale, dt);
    return (_width - width).abs() > .05 || (_scale - scale).abs() > .0005;
  }

  TextPainter _painter(int number) => _painters[number] ??= TextPainter(
    text: TextSpan(text: '$number°', style: QiblaStyle.number(size, color)),
    textDirection: TextDirection.ltr,
  )..layout();

  void dispose() {
    for (final painter in _painters.values) {
      painter.dispose();
    }
  }
}

class QiblaNumberPainter extends CustomPainter {
  const QiblaNumberPainter({
    required this.face,
    required this.number,
    required this.width,
    required this.scale,
  });

  final QiblaNumberFace face;
  final int number;
  final double width, scale;

  @override
  void paint(Canvas canvas, Size size) {
    final text = face._painter(number);
    final k = size.height / QiblaNumberFace.height * scale;
    canvas.translate(size.width / 2, size.height / 2);
    canvas.scale(k);
    text.paint(canvas, Offset(-width / 2, -text.height / 2));
  }

  @override
  bool shouldRepaint(QiblaNumberPainter old) =>
      old.face != face ||
      old.number != number ||
      old.width != width ||
      old.scale != scale;
}
