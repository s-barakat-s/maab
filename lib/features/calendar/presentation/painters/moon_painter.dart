import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/services.dart';
import 'package:flutter/widgets.dart';

import '../calendar_style.dart';

/// The picture and the shader of the moon, loaded once for the whole app.
class MoonArt extends ChangeNotifier {
  MoonArt._();

  static final instance = MoonArt._();
  static const _asset = 'assets/image/calendar/moon.webp';

  Future<void>? _loading;
  ui.FragmentShader? _shader;

  /// The picture at full size, then each time half as big: a small moon drawn
  /// from the big picture would shimmer.
  final _levels = <ui.Image>[];

  bool get ready => _levels.isNotEmpty;

  Future<void> load() => _loading ??= _load();

  Future<void> _load() async {
    try {
      final program = await ui.FragmentProgram.fromAsset('shaders/moon.frag');
      _shader = program.fragmentShader();
    } on Object catch (e) {
      // The page still works: the moon is drawn without its fine edge.
      debugPrint('moon.frag: $e');
    }
    final data = await rootBundle.load(_asset);
    final codec = await ui.instantiateImageCodec(data.buffer.asUint8List());
    final full = (await codec.getNextFrame()).image;
    codec.dispose();
    _levels.add(full);
    while (_levels.last.width > 128) {
      _levels.add(_half(_levels.last));
    }
    notifyListeners();
  }

  static ui.Image _half(ui.Image image) {
    final size = image.width ~/ 2;
    final recorder = ui.PictureRecorder();
    Canvas(recorder).drawImageRect(
      image,
      Offset.zero & Size.square(image.width.toDouble()),
      Offset.zero & Size.square(size.toDouble()),
      Paint()..filterQuality = FilterQuality.low,
    );
    final picture = recorder.endRecording();
    final half = picture.toImageSync(size, size);
    picture.dispose();
    return half;
  }

  /// The smallest picture that is still sharp at [pixels] wide.
  ui.Image _level(double pixels) =>
      _levels.lastWhere((i) => i.width >= pixels, orElse: () => _levels.first);

  /// Draws the moon in [rect]. [phase]: 0 new, pi full. [pixels]: device
  /// pixels per unit of the canvas.
  void paint(
    Canvas canvas,
    Rect rect,
    double phase,
    MoonTones tones,
    double pixels,
  ) {
    if (!ready) return;
    final image = _level(rect.width * pixels);
    final x = math.sin(phase), z = -math.cos(phase);
    final shader = _shader;
    canvas.save();
    canvas.translate(rect.left, rect.top);
    if (shader == null) {
      _plain(canvas, rect.width, image, x, z, tones);
    } else {
      var i = 0;
      void put(double v) => shader.setFloat(i++, v);
      void rgb(Color c) {
        put(c.r);
        put(c.g);
        put(c.b);
      }

      put(rect.width);
      put(pixels);
      put(x);
      put(z);
      put(tones.soft);
      put(tones.tone);
      put(tones.lift);
      rgb(tones.low);
      rgb(tones.mid);
      rgb(tones.high);
      rgb(tones.shade);
      put(tones.shade.a);
      shader.setImageSampler(0, image, filterQuality: FilterQuality.low);
      canvas.drawRect(
        Offset.zero & Size.square(rect.width),
        Paint()..shader = shader,
      );
    }
    canvas.restore();
  }

  void _plain(
    Canvas canvas,
    double d,
    ui.Image image,
    double x,
    double z,
    MoonTones tones,
  ) {
    final box = Offset.zero & Size.square(d);
    canvas.clipPath(Path()..addOval(box));
    canvas.drawImageRect(
      image,
      Offset.zero & Size.square(image.width.toDouble()),
      box,
      Paint()..filterQuality = FilterQuality.low,
    );
    if (z > .97) return;
    // The dark side: half the disc, and the half ellipse that follows the edge.
    final half = Path()
      ..addArc(box, x > 0 ? math.pi / 2 : -math.pi / 2, math.pi)
      ..close();
    final middle = Path()
      ..addOval(
        Rect.fromCenter(center: box.center, width: d * z.abs(), height: d),
      );
    canvas.drawPath(
      Path.combine(
        z > 0 ? PathOperation.difference : PathOperation.union,
        half,
        middle,
      ),
      Paint()..color = tones.shade,
    );
  }
}

/// The big moon, on its way between the two views.
class MoonPainter extends CustomPainter {
  MoonPainter({
    required this.rect,
    required this.phase,
    required this.style,
    required this.pixels,
    required super.repaint,
  });

  /// Read on every frame, so moving the moon never rebuilds a widget.
  final ValueGetter<Rect> rect;
  final ValueGetter<double> phase;
  final CalendarStyle style;
  final double pixels;

  @override
  void paint(Canvas canvas, Size size) {
    final r = rect();
    if (r.bottom < -40 || !MoonArt.instance.ready) return;
    final tones = style.moon;
    if (tones.shadow.a > 0) {
      final radius = r.width / 2;
      final blur = 14 + r.width * .08;
      final center = r.center.translate(0, 7 + r.width * .036);
      final outer = radius + blur;
      canvas.drawCircle(
        center,
        outer,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            outer,
            [
              tones.shadow,
              tones.shadow,
              tones.shadow.withValues(alpha: tones.shadow.a * .34),
              tones.shadow.withValues(alpha: 0),
            ],
            [0, (radius - blur * .6) / outer, radius / outer, 1],
          ),
      );
    }
    MoonArt.instance.paint(canvas, r, phase(), tones, pixels);
  }

  @override
  bool shouldRepaint(MoonPainter old) =>
      old.style != style || old.pixels != pixels;
}

/// A small moon in the week.
class SmallMoon extends StatelessWidget {
  const SmallMoon({
    super.key,
    required this.phase,
    required this.tones,
    required this.size,
  });

  final double phase, size;
  final MoonTones tones;

  @override
  Widget build(BuildContext context) => CustomPaint(
    size: Size.square(size),
    painter: _SmallMoonPainter(
      phase,
      tones,
      MediaQuery.devicePixelRatioOf(context),
    ),
  );
}

class _SmallMoonPainter extends CustomPainter {
  _SmallMoonPainter(this.phase, this.tones, this.pixels)
    : super(repaint: MoonArt.instance);

  final double phase, pixels;
  final MoonTones tones;

  @override
  void paint(Canvas canvas, Size size) =>
      MoonArt.instance.paint(canvas, Offset.zero & size, phase, tones, pixels);

  @override
  bool shouldRepaint(_SmallMoonPainter old) =>
      old.phase != phase || old.tones != tones || old.pixels != pixels;
}
