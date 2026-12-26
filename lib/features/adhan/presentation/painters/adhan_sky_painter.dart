import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhan/presentation/theme/adhan_theme.dart';

/// Loads `shaders/adhan_sky.frag` once.
abstract final class AdhanSkyShader {
  static ui.FragmentProgram? _program;
  static Future<void>? _loading;

  static bool get ready => _program != null;

  /// Safe to call often. If the shader cannot be loaded, a plain gradient is
  /// drawn instead and the pages still work.
  static Future<void> load() => _loading ??=
      ui.FragmentProgram.fromAsset('shaders/adhan_sky.frag').then<void>(
        (program) => _program = program,
        onError: (Object error) => debugPrint('adhan_sky.frag: $error'),
      );

  static ui.FragmentShader? create() => _program?.fragmentShader();
}

/// One sky: its colours and where its horizon is.
class AdhanSkyLayer {
  const AdhanSkyLayer({
    required this.colors,
    required this.apex,
    this.radius = 560,
    this.spread = 1,
    this.lightWidth = .9,
    this.breath = 0,
    this.richness = 0,
    this.spark = 1,
    this.reveal,
    this.clip,
    this.opacity = 1,
  });

  final AdhanSkyColors colors;

  /// Top of the horizon, in logical pixels.
  final double apex;

  /// Radius of the horizon in design units, and how far its light reaches.
  final double radius, spread, lightWidth;

  /// Extra light over the horizon: a slow breath, or the voice of the adhan.
  final double breath;
  final double richness, spark, opacity;

  /// Opens the sky as a soft circle: where it starts and its radius.
  final (Offset, double)? reveal;
  final RRect? clip;
}

/// Draws the skies on top of each other: normally one, two while a page opens.
/// [layers] is asked on every paint, so a moving sky rebuilds no widgets.
class AdhanSkyPainter extends CustomPainter {
  AdhanSkyPainter({
    required this.layers,
    required this.theme,
    required this.time,
    required this.devicePixels,
    required Listenable repaint,
  }) : super(repaint: repaint);

  final List<AdhanSkyLayer> Function() layers;
  final AdhanTheme theme;
  final ValueGetter<double> time;
  final double devicePixels;
  final _shaders = <ui.FragmentShader>[];

  @override
  void paint(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    final all = layers();
    for (var i = 0; i < all.length; i++) {
      final layer = all[i];
      if (layer.opacity <= .002) continue;
      if (_shaders.length <= i) {
        final shader = AdhanSkyShader.create();
        if (shader != null) _shaders.add(shader);
      }
      final paint = Paint();
      if (i < _shaders.length) {
        _set(_shaders[i], layer, size);
        paint.shader = _shaders[i];
      } else {
        paint.shader = _plain(layer, size);
      }
      final clip = layer.clip;
      if (clip == null) {
        canvas.drawRect(rect, paint);
      } else {
        canvas.drawRRect(clip, paint);
      }
    }
  }

  void _set(ui.FragmentShader shader, AdhanSkyLayer layer, Size size) {
    final colors = layer.colors, unit = 390 / size.width;
    final reveal = layer.reveal;
    var i = 0;
    void put(List<double> values) {
      for (final value in values) {
        shader.setFloat(i++, value);
      }
    }

    void rgb(Color c) => put([c.r, c.g, c.b]);

    // The same order as the uniforms in adhan_sky.frag.
    put([unit, devicePixels / unit, time(), theme.dark ? 0 : 1]);
    put([195, layer.apex * unit, layer.radius, layer.spread]);
    put([layer.lightWidth, layer.breath, layer.richness, layer.opacity]);
    put([colors.stars, colors.side, colors.rays, layer.spark]);
    put([
      (reveal?.$1.dx ?? 0) * unit,
      (reveal?.$1.dy ?? 0) * unit,
      reveal == null ? -1 : reveal.$2 * unit,
    ]);
    rgb(colors.far);
    put([colors.farAmount]);
    rgb(colors.hot);
    rgb(colors.mid);
    rgb(colors.top);
    rgb(colors.bottom);
    rgb(theme.ground);
  }

  ui.Shader _plain(AdhanSkyLayer layer, Size size) => ui.Gradient.linear(
    Offset.zero,
    Offset(0, layer.apex),
    [layer.colors.top, layer.colors.mid, theme.ground],
    const [0, .98, 1],
  );

  @override
  bool shouldRepaint(AdhanSkyPainter old) =>
      old.theme != theme || old.devicePixels != devicePixels;
}
