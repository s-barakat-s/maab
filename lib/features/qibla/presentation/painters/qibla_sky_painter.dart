import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';

import '../../domain/qibla_motion.dart';
import '../qibla_style.dart';
import '../widgets/qibla_layout.dart';

/// Loads `shaders/qibla_sky.frag` once.
abstract final class QiblaSkyShader {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  /// Safe to call often. Without the shader a plain horizon is drawn.
  static Future<void> load() => _loading ??=
      ui.FragmentProgram.fromAsset('shaders/qibla_sky.frag').then<void>(
        (program) => _program = program,
        onError: (Object error) => debugPrint('qibla_sky.frag: $error'),
      );

  static ui.FragmentShader? create() => _program?.fragmentShader();
}

class QiblaSkyPainter extends CustomPainter {
  QiblaSkyPainter({
    required this.shader,
    required this.motion,
    required this.time,
    required this.layout,
    required this.style,
    required this.pixelRatio,
    required super.repaint,
  });

  final ui.FragmentShader? shader;
  final QiblaMotion motion;
  final ValueGetter<double> time;
  final QiblaLayout layout;
  final QiblaStyle style;
  final double pixelRatio;

  @override
  void paint(Canvas canvas, Size size) {
    final shader = this.shader;
    if (shader == null) return _paintPlain(canvas, size);
    final nearness = math.exp(-motion.angle.abs() / 30);
    // The same order as the uniforms in qibla_sky.frag.
    final uniforms = [
      layout.unit,
      layout.unit * pixelRatio,
      time(),
      layout.width / 2,
      layout.apex,
      layout.radius,
      layout.edgeAngle,
      layout.lightAngle(motion.position) / layout.edgeAngle,
      QiblaMotion.smooth(0, 1, motion.arrival),
      nearness,
      motion.known,
      style.dark ? 0.0 : 1.0,
    ];
    for (var i = 0; i < uniforms.length; i++) {
      shader.setFloat(i, uniforms[i]);
    }
    canvas.drawRect(Offset.zero & size, Paint()..shader = shader);
  }

  void _paintPlain(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = style.sky);
    canvas.drawCircle(
      Offset(layout.width / 2, layout.apex + layout.radius) * layout.unit,
      layout.radius * layout.unit,
      Paint()..color = style.ground,
    );
    canvas.drawCircle(
      Offset(layout.width / 2, layout.apex + layout.radius) * layout.unit,
      layout.radius * layout.unit,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 * layout.unit
        ..color = style.horizon,
    );
  }

  @override
  bool shouldRepaint(QiblaSkyPainter old) =>
      old.shader != shader ||
      old.style != style ||
      old.pixelRatio != pixelRatio ||
      old.layout != layout;
}
