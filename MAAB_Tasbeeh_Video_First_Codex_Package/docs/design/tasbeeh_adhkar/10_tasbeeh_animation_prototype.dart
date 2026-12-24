import 'dart:math' as math;
import 'dart:ui' show lerpDouble;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

void main() => runApp(const MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Directionality(textDirection: TextDirection.rtl, child: TasbeehScreen()),
    ));

const _target = 33;
const _ink = Color(0xFF12352B);
const _green = Color(0xFF1B5845);

class TasbeehScreen extends StatefulWidget {
  const TasbeehScreen({super.key});
  @override
  State<TasbeehScreen> createState() => _TasbeehScreenState();
}

class _TasbeehScreenState extends State<TasbeehScreen> with TickerProviderStateMixin {
  // قيمة متصلة من 0 لـ 33: الكسر هو الحبة اللي بتعدّي الفتحة دلوقتي
  late final _beads = AnimationController(vsync: this, upperBound: _target.toDouble());
  late final _finish =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 3600));
  late final _ripple =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 550));
  int _count = 0;
  Offset _tapAt = Offset.zero;

  Future<void> _increment() async {
    if (_count >= _target) return;
    setState(() => _count++);
    HapticFeedback.lightImpact();
    await _beads.animateTo(_count.toDouble(),
        duration: const Duration(milliseconds: 260), curve: Curves.easeOutCubic);
    if (mounted && _beads.value == _target && !_finish.isAnimating) _finish.forward();
  }

  void _reset() {
    setState(() => _count = 0);
    _beads.value = 0;
    _finish.value = 0;
  }

  @override
  void dispose() {
    _beads.dispose();
    _finish.dispose();
    _ripple.dispose();
    super.dispose();
  }

  // جزء من الـ timeline بين ثانيتين معينين
  double _part(double from, double to, [Curve curve = Curves.easeOut]) =>
      Interval(from / 3.6, to / 3.6, curve: curve).transform(_finish.value);

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTapDown: (d) {
          if (_count >= _target) return;
          _tapAt = d.localPosition;
          _ripple.forward(from: 0);
          _increment();
        },
        // سحب الحبة من اليمين للشمال
        onHorizontalDragEnd: (d) {
          if ((d.primaryVelocity ?? 0) < 0) _increment();
        },
        child: Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFFDDEBDD), Color(0xFFF4F4EA)],
            ),
          ),
          child: AnimatedBuilder(
            animation: Listenable.merge([_beads, _finish, _ripple]),
            builder: (context, _) => LayoutBuilder(builder: (context, box) {
              // التصميم مقاس على شاشة 390×844
              final sx = box.maxWidth / 390, sy = box.maxHeight / 844;
              final chrome = 1 - _part(.1, .5);
              final number = 1 - _part(1.3, 1.7);
              final message = _part(2.2, 2.7);
              final buttons = _part(3.0, 3.6);

              return Stack(children: [
                Positioned.fill(
                  child: CustomPaint(
                    painter: _MisbahaPainter(
                      progress: _beads.value,
                      zoom: _part(.35, 2.2, Curves.easeInOutCubic),
                      wave: _part(2.6, 3.4, Curves.linear),
                      tap: _tapAt,
                      ripple: _ripple.value,
                    ),
                  ),
                ),
                _fadeText(110 * sy, chrome, 'سبحان الله وبحمده', 28, _ink),
                _fadeText(270 * sy, number, '$_count', 88, _ink),
                _fadeText(380 * sy, number, 'من $_target', 15, _green),
                _fadeText(285 * sy, message, 'تقبّل الله منك', 30, _ink),
                _fadeText(335 * sy, message, '$_target مرة\nسبحان الله وبحمده', 15, _green),
                Positioned(
                  left: 24 * sx,
                  right: 24 * sx,
                  bottom: 36 * sy + 20 * (1 - buttons),
                  child: IgnorePointer(
                    ignoring: buttons < 1,
                    child: Opacity(
                      opacity: buttons,
                      child: Column(children: [
                        FilledButton(
                          style: FilledButton.styleFrom(
                              backgroundColor: _green,
                              minimumSize: const Size.fromHeight(54)),
                          onPressed: _reset, // هنا تنقل للذكر التالي
                          child: const Text('الذكر التالي'),
                        ),
                        TextButton(
                          onPressed: _reset,
                          child: const Text('مرة أخرى', style: TextStyle(color: _green)),
                        ),
                      ]),
                    ),
                  ),
                ),
              ]);
            }),
          ),
        ),
      ),
    );
  }

  Widget _fadeText(double top, double opacity, String text, double size, Color color) =>
      Positioned(
        top: top,
        left: 0,
        right: 0,
        child: IgnorePointer(
          child: Opacity(
            opacity: opacity,
            child: Text(text,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: size, color: color, fontWeight: FontWeight.w600)),
          ),
        ),
      );
}

class _MisbahaPainter extends CustomPainter {
  _MisbahaPainter({
    required this.progress,
    required this.zoom,
    required this.wave,
    required this.tap,
    required this.ripple,
  });

  final double progress, zoom, wave, ripple;
  final Offset tap;

  @override
  void paint(Canvas canvas, Size size) {
    if (ripple > 0 && ripple < 1) {
      canvas.drawCircle(tap, 12 + 40 * ripple,
          Paint()..color = _green.withOpacity(.14 * (1 - ripple)));
    }

    // الـ "زووم أوت": مجرد lerp لمركز الدايرة ونصف قطرها وحجم الحبة
    final s = math.min(size.width / 390, size.height / 844);
    final center = Offset(
        size.width / 2, lerpDouble(660, 333, zoom)! * size.height / 844);
    final radius = lerpDouble(312, 164, zoom)! * s;
    final bead = lerpDouble(23, 13.5, zoom)! * s;

    final gap = 1.6 * (1 - zoom); // الفتحة بتقفل
    final slots = _target + 1 + gap;
    final step = 2 * math.pi / slots;
    final spin = math.pi * zoom; // عشان الشرّابة تنزل تحت

    Offset at(double pos) {
      final a = -math.pi / 2 + pos * step + spin;
      return center + Offset(math.cos(a), math.sin(a)) * radius;
    }

    // الخيط
    canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = const Color(0xFFB99A5B));

    final f = progress - progress.floorToDouble();
    Offset? tassel;
    // k من 0 لـ 32 حبات، و 33 هي الشرّابة
    for (var k = 0; k <= _target; k++) {
      final rel = (k - progress) % (_target + 1);
      final pos = rel > _target
          ? gap / 2 - f * (1 + gap) // الحبة اللي بتعدّي الفتحة
          : gap / 2 + rel;
      final p = at(pos);
      if (k == _target) {
        tassel = p;
        continue;
      }
      // موجة اللمعة بعد ما الدايرة تكتمل
      var glow = 0.0;
      if (wave > 0 && wave < 1) {
        glow = math.max(0.0, 1 - (k - wave * 40 + 3).abs() / 4);
      }
      _bead(canvas, p, bead, bead, glow);
    }
    _tassel(canvas, tassel!, bead);
  }

  void _bead(Canvas canvas, Offset c, double rx, double ry, [double glow = 0]) {
    final rect = Rect.fromCenter(center: c, width: rx * 2, height: ry * 2);
    canvas.drawOval(
        rect.shift(Offset(0, ry * .45)),
        Paint()
          ..color = const Color(0x3312805F)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, rx * .35));
    canvas.drawOval(
        rect,
        Paint()
          ..shader = RadialGradient(
            center: const Alignment(.1, .75),
            radius: 1.1,
            colors: [
              Color.lerp(const Color(0xFF6BE6BC), Colors.white, glow)!,
              Color.lerp(const Color(0xFF12805F), const Color(0xFF6BE6BC), glow)!,
              const Color(0xFF173B31),
            ],
            stops: const [0, .42, 1],
          ).createShader(rect));
    // نقطة الانعكاس
    canvas.drawOval(
        Rect.fromCenter(
            center: c + Offset(-rx * .35, -ry * .4), width: rx * .4, height: ry * .28),
        Paint()..color = Colors.white.withOpacity(.85));
  }

  // الشرّابة دايماً بتتدلى لتحت (جاذبية) مع ميلة صغيرة أثناء الحركة
  void _tassel(Canvas canvas, Offset p, double r) {
    canvas.save();
    canvas.translate(p.dx, p.dy);
    final f = progress - progress.floorToDouble();
    canvas.rotate(.12 * math.sin(f * math.pi) - .18 * math.sin(zoom * math.pi));
    _bead(canvas, Offset.zero, r * .85, r * 1.3);

    const gold = LinearGradient(
        colors: [Color(0xFF8C6415), Color(0xFFF0CF7A), Color(0xFFA87B22)]);
    final cap = Rect.fromLTWH(-r * .55, r * 1.25, r * 1.1, r * 1.1);
    canvas.drawRRect(RRect.fromRectAndRadius(cap, Radius.circular(r * .45)),
        Paint()..shader = gold.createShader(cap));
    final threads = Paint()
      ..strokeWidth = r * .1
      ..shader = gold.createShader(Rect.fromLTWH(-r * .7, 0, r * 1.4, r));
    for (var i = -6; i <= 6; i++) {
      canvas.drawLine(Offset(i * r * .08, cap.bottom),
          Offset(i * r * .11, cap.bottom + r * 2.6), threads);
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MisbahaPainter old) => true;
}
