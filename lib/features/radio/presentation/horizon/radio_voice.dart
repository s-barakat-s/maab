import 'dart:math' as math;
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:flutter/scheduler.dart';
import 'package:flutter/widgets.dart';
import 'package:tasbeh/features/radio/presentation/horizon/radio_sky.dart';

/// What the sound on the horizon is doing.
enum RadioVoiceMode { silent, seeking, speaking }

/// The clock of everything that lives while the radio plays: the wave, the
/// waiting arc and the live dot. It stops completely in silence, so a paused
/// radio costs nothing.
class RadioVoice extends ChangeNotifier {
  RadioVoice(TickerProvider vsync) {
    _ticker = vsync.createTicker(_tick);
  }

  late final Ticker _ticker;
  Duration _last = Duration.zero;
  RadioVoiceMode _mode = RadioVoiceMode.silent;
  bool _calm = false;
  final _loud = _Ramp();
  final _seek = _Ramp();

  double time = 0;

  /// 0 silent .. 1 speaking.
  double get loudness => _loud.value * fade;
  double get seeking => _seek.value;

  /// The sleep timer lowers the wave together with the sound.
  double fade = 1;

  RadioVoiceMode get mode => _mode;

  /// With animations turned off in the phone, the wave stands still.
  set calm(bool value) {
    if (value == _calm) return;
    _calm = value;
    _wake();
  }

  set mode(RadioVoiceMode value) {
    if (value == _mode) return;
    _mode = value;
    final speaking = value == RadioVoiceMode.speaking;
    _loud.go(speaking ? 1 : 0, speaking ? 1.3 : .55);
    _seek.go(value == RadioVoiceMode.seeking ? 1 : 0, .3);
    _wake();
  }

  bool get _resting =>
      _loud.done && _seek.done && _mode == RadioVoiceMode.silent;

  void _wake() {
    if (_calm) {
      _loud.finish();
      _seek.finish();
      _ticker.stop();
      time = 1.15;
      notifyListeners();
    } else if (!_ticker.isActive && !_resting) {
      _last = Duration.zero;
      _ticker.start();
    }
  }

  void _tick(Duration now) {
    // A long gap (another page, a locked phone) must not make the wave jump.
    final step = ((now - _last).inMicroseconds / 1e6).clamp(0.0, .05);
    _last = now;
    time += step;
    _loud.advance(step);
    _seek.advance(step);
    if (_resting) _ticker.stop();
    notifyListeners();
  }

  /// A held phrase, then a breath.
  double get breath {
    final p = (time % 4.6) / 4.6;
    final hush = math.exp(-math.pow((p - .96) / .035, 2));
    return (.72 + .20 * math.sin(time * 2.1) + .10 * math.sin(time * 5.3 + 1)) *
        (1 - .62 * hush);
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }
}

class _Ramp {
  double _from = 0, _to = 0, _t = 1, _length = 1;

  bool get done => _t >= 1;

  double get value =>
      _from + (_to - _from) * (1 - math.pow(1 - _t, 3.4).toDouble());

  void go(double target, double seconds) {
    _from = value;
    _to = target;
    _length = seconds;
    _t = 0;
  }

  void advance(double step) => _t = math.min(1, _t + step / _length);
  void finish() => _t = 1;
}

/// The sound itself: fine lines standing on the horizon, all drawn in one call.
class RadioWavePainter extends CustomPainter {
  RadioWavePainter({
    required this.voice,
    required this.color,
    required this.dark,
    required this.apex,
    required this.unit,
    this.opacity = 1,
    this.reach = 176,
    this.radius = radioHorizonRadius,
  }) : super(repaint: voice);

  final RadioVoice voice;
  final Color color;
  final bool dark;

  /// Logical pixels.
  final double apex;
  final double unit;
  final double opacity;

  /// Height of the loudest line, in design units.
  final double reach;
  final double radius;

  static const _count = 96;

  /// How loud each line can get: uneven, like a voice.
  static final Float64List _profile = () {
    var seed = 77;
    final list = Float64List(_count);
    for (var i = 0; i < _count; i++) {
      seed = (seed * 16807) % 2147483647;
      list[i] =
          .30 +
          .70 *
              (math.sin(i * .41) * math.sin(i * .173 + 1.1) +
                      .30 * math.sin(i * 1.13))
                  .abs() *
              (.65 + .35 * seed / 2147483647);
    }
    return list;
  }();

  // Each line is a strip of 3 rows by 4 columns; the outer columns are clear,
  // which keeps the edges soft on every renderer.
  static const _rows = 3, _columns = 4;
  static const _offsets = [-1.45, -.55, .55, 1.45];
  static final Uint16List _indices = () {
    final list = Uint16List(_count * (_rows - 1) * (_columns - 1) * 6);
    var at = 0;
    for (var line = 0; line < _count; line++) {
      for (var row = 0; row < _rows - 1; row++) {
        for (var column = 0; column < _columns - 1; column++) {
          final a = line * _rows * _columns + row * _columns + column;
          final b = a + _columns;
          for (final v in [a, a + 1, b, a + 1, b + 1, b]) {
            list[at++] = v;
          }
        }
      }
    }
    return list;
  }();

  static final _points = Float32List(_count * _rows * _columns * 2);
  static final _colors = Int32List(_count * _rows * _columns);

  @override
  void paint(Canvas canvas, Size size) {
    if (opacity <= .004 || apex < -60 * unit) return;
    canvas.save();
    canvas.scale(unit);
    final centreX = size.width / unit / 2;
    final centreY = apex / unit + radius;
    final spread = math.asin(math.min(.95, centreX / radius)) * .966;
    final t = voice.time;
    final loud = voice.loudness;
    final breath = voice.breath;
    final pulse = ((t * .75) % 1) * 2.8 - 1.4;
    final rgb = color.toARGB32() & 0x00FFFFFF;
    int shade(double alpha) =>
        ((alpha * opacity * 255).round().clamp(0, 255) << 24) | rgb;
    final base = shade(dark ? .95 : 1);
    final middle = shade(dark ? .60 : .80);
    final tip = shade(0);
    final middleAt = dark ? .35 : .5;

    var p = 0, k = 0;
    for (var i = 0; i < _count; i++) {
      final u = i / (_count - 1) * 2 - 1;
      final angle = u * spread;
      final envelope = math.pow(math.cos(u * math.pi / 2 * .94), 1.5);
      final motion =
          .5 +
          .5 *
              math.sin(t * (2.3 + (i * 7 % 5) * .55) + i * 1.7) *
              math.sin(t * 1.31 + i * .37);
      // The sound grows from the middle outwards.
      final rise = (loud * 1.6 - u.abs() * .6).clamp(0.0, 1.0);
      final length =
          8 * (.35 + .65 * loud) +
          reach *
              envelope *
              _profile[i] *
              (.58 + .56 * motion) *
              breath *
              rise +
          voice.seeking * 26 * math.exp(-math.pow((u - pulse) / .17, 2));
      final sin = math.sin(angle), cos = math.cos(angle);
      for (var row = 0; row < _rows; row++) {
        final along =
            radius +
            2 +
            length *
                (row == 0
                    ? 0
                    : row == 1
                    ? middleAt
                    : 1);
        final tone = row == 0
            ? base
            : row == 1
            ? middle
            : tip;
        for (var column = 0; column < _columns; column++) {
          final across = _offsets[column];
          _points[p++] = centreX + sin * along + cos * across;
          _points[p++] = centreY - cos * along + sin * across;
          _colors[k++] = column == 0 || column == _columns - 1 ? tip : tone;
        }
      }
    }
    final vertices = ui.Vertices.raw(
      ui.VertexMode.triangles,
      _points,
      colors: _colors,
      indices: _indices,
    );
    canvas.drawVertices(
      vertices,
      BlendMode.dst,
      Paint()..blendMode = dark ? BlendMode.plus : BlendMode.srcOver,
    );
    vertices.dispose();
    canvas.restore();
  }

  @override
  bool shouldRepaint(RadioWavePainter old) =>
      old.apex != apex ||
      old.opacity != opacity ||
      old.color != color ||
      old.dark != dark ||
      old.unit != unit ||
      old.reach != reach ||
      old.voice != voice;
}
