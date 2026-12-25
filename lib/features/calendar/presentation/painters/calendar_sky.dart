import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/adhkar_horizon/domain/horizon_light.dart';
import 'package:tasbeh/features/adhkar_horizon/presentation/painters/horizon_painter.dart';

import '../calendar_style.dart';

/// A still sky, drawn once into a picture and then only moved, so scrolling
/// and the moon's journey stay light.
class CalendarSky extends StatefulWidget {
  const CalendarSky({
    super.key,
    required this.month,
    required this.style,
    required this.unit,
  });

  /// The horizon of the month, or the sky of one night.
  final bool month;
  final CalendarStyle style;

  /// Logical pixels per design unit.
  final double unit;

  @override
  State<CalendarSky> createState() => _CalendarSkyState();
}

class _CalendarSkyState extends State<CalendarSky> {
  ui.Image? _image;
  Object? _key;

  bool get _usesHorizon => widget.month && widget.style.dark;

  @override
  void initState() {
    super.initState();
    if (_usesHorizon) _loadHorizon();
  }

  @override
  void didUpdateWidget(CalendarSky old) {
    super.didUpdateWidget(old);
    if (_usesHorizon) _loadHorizon();
  }

  void _loadHorizon() {
    if (HorizonShader.ready) return;
    HorizonShader.load().then((_) {
      if (mounted) setState(() {});
    });
  }

  @override
  void dispose() {
    _image?.dispose();
    super.dispose();
  }

  void _bake(Size size, double ratio) {
    final key = (
      size,
      ratio,
      widget.style,
      widget.unit,
      _usesHorizon && HorizonShader.ready,
    );
    if (key == _key || size.isEmpty) return;
    _key = key;
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder)..scale(ratio * widget.unit);
    final design = size / widget.unit;
    if (widget.month) {
      widget.style.dark
          ? _darkMonth(canvas, design, ratio * widget.unit)
          : _lightMonth(canvas, design);
    } else {
      widget.style.dark
          ? _darkNight(canvas, design)
          : _lightNight(canvas, design);
    }
    final picture = recorder.endRecording();
    _image?.dispose();
    _image = picture.toImageSync(
      (size.width * ratio).ceil(),
      (size.height * ratio).ceil(),
    );
    picture.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ratio = MediaQuery.devicePixelRatioOf(context);
    return LayoutBuilder(
      builder: (context, box) {
        _bake(box.biggest, ratio);
        return RawImage(
          image: _image,
          width: box.maxWidth,
          height: box.maxHeight,
          fit: BoxFit.fill,
        );
      },
    );
  }

  // --- one night ------------------------------------------------------------

  void _darkNight(Canvas canvas, Size size) {
    final cx = size.width / 2;
    final random = math.Random(12);
    final star = Paint();
    // As many stars per area on a tablet as on a phone.
    for (var i = 0; i < 130 * size.width / 390; i++) {
      final a = .15 + .6 * math.pow(random.nextDouble(), 3);
      star.color = Color.fromRGBO(238, 240, 223, a);
      canvas.drawCircle(
        Offset(random.nextDouble() * size.width, random.nextDouble() * 520),
        .4 + .6 * random.nextDouble(),
        star,
      );
    }
    _glow(
      canvas,
      Rect.fromCenter(center: Offset(cx, 200), width: 510, height: 640),
      const Color.fromRGBO(226, 230, 205, .20),
    );
  }

  void _lightNight(Canvas canvas, Size size) {
    final rect = Offset.zero & size;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.linear(
          Offset.zero,
          const Offset(0, 844),
          const [
            Color(0xFFFBFAF6),
            Color(0xFFF4EDE6),
            Color(0xFFEDDED3),
            Color(0xFFDBD3D6),
            Color(0xFFB4BED3),
            Color(0xFFCBD2DF),
            Color(0xFFE7E9EB),
            Color(0xFFFBFAF6),
          ],
          const [0, .22, .40, .50, .595, .66, .72, .78],
        ),
    );
    final center = Offset(size.width / 2, 82);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          360,
          const [
            Color.fromRGBO(255, 254, 248, .95),
            Color.fromRGBO(255, 254, 248, .95),
            Color.fromRGBO(255, 254, 248, 0),
          ],
          const [0, 200 / 360, 1],
        ),
    );
  }

  // --- the month --------------------------------------------------------------

  void _darkMonth(Canvas canvas, Size size, double pixels) {
    final shader = HorizonShader.create();
    HorizonPainter(
      frames: [
        HorizonFrame(
          light: _moonlight,
          apex: CalendarLayout.horizon,
          radius: CalendarLayout.horizonRadius,
          glow: 1.25,
        ),
      ],
      shaders: [?shader],
      day: 0,
      time: 7.3,
      pixels: pixels,
    ).paint(canvas, size);
    shader?.dispose();
    _glow(
      canvas,
      Rect.fromCircle(center: Offset(size.width / 2, 148), radius: 120),
      widget.style.moon.halo,
    );
  }

  void _lightMonth(Canvas canvas, Size size) {
    const radius = CalendarLayout.horizonRadius;
    final cx = size.width / 2;
    final center = Offset(cx, CalendarLayout.horizon + 2 + radius);
    final rect = Offset.zero & size;
    final ground = widget.style.ground;
    canvas.drawRect(rect, Paint()..color = ground);
    // From the line upwards: silver blue, a warm veil, ivory.
    const outer = radius + 260;
    double up(double t) => (radius + 260 * t) / outer;
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          center,
          outer,
          [
            const Color(0xFFEFE2DA),
            const Color(0xFFA3AAB8),
            const Color(0xFF7F93B4),
            const Color(0xFFC0BBBF),
            const Color(0xFFE7D3C6),
            const Color(0xFFF3EBE4),
            ground,
          ],
          [up(0), up(.035), up(.14), up(.31), up(.50), up(.74), 1],
        ),
    );
    // The moon opens the sky around it.
    final moon = Offset(cx, 148);
    canvas.drawRect(
      rect,
      Paint()
        ..shader = ui.Gradient.radial(
          moon,
          170,
          const [
            Color.fromRGBO(255, 254, 248, .95),
            Color.fromRGBO(255, 254, 248, .95),
            Color.fromRGBO(255, 254, 248, .55),
            Color.fromRGBO(255, 254, 248, 0),
          ],
          const [0, .235, .50, 1],
        ),
    );
    canvas
      ..drawCircle(
        center,
        radius,
        Paint()
          ..color = const Color(0xFFFFFFFF)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8),
      )
      ..drawCircle(center, radius + 1, Paint()..color = const Color(0xFFFFFFFF))
      ..drawCircle(
        center,
        radius,
        Paint()
          ..shader = ui.Gradient.radial(
            center,
            radius,
            [ground, const Color(0xFFFFFFFF)],
            [(radius - 26) / radius, 1],
          ),
      );
  }

  static void _glow(Canvas canvas, Rect rect, Color color) {
    canvas
      ..save()
      ..translate(rect.center.dx, rect.center.dy)
      ..scale(rect.width / 2, rect.height / 2)
      ..drawCircle(
        Offset.zero,
        1,
        Paint()
          ..shader = ui.Gradient.radial(Offset.zero, 1, [
            color,
            color.withValues(alpha: 0),
          ]),
      )
      ..restore();
  }

  /// Moonlight on the horizon: the light of the approved dark design.
  static final _moonlight = HorizonLight(
    width: .9,
    farAmount: .16,
    stars: .8,
    hot: _linear(0xFFFDF4),
    mid: _linear(0xD8D2BE),
    far: _linear(0x8A8370),
    top: _linear(0x080A09),
    bottom: _linear(0x1B1C18),
  );

  static Rgb _linear(int hex) {
    double channel(int v) => math.pow((v & 255) / 255, 2.2).toDouble();
    return (channel(hex >> 16), channel(hex >> 8), channel(hex));
  }
}
