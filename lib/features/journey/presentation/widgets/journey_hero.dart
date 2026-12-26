import 'package:flutter/material.dart';
import 'package:tasbeh/features/journey/domain/journey_words.dart';
import 'package:tasbeh/shared/horizon/horizon_page.dart';
import 'package:tasbeh/shared/horizon/horizon_palette.dart';
import 'package:tasbeh/shared/horizon/horizon_sky.dart';

/// The number of days, coming up from behind the horizon like a sunrise.
class JourneyHero extends StatelessWidget {
  const JourneyHero({
    required this.streak,
    required this.longest,
    required this.entrance,
    super.key,
  });

  final int streak, longest;
  final Animation<double> entrance;

  /// Top of the line, from the top of the header.
  static const line = 302.0;

  @override
  Widget build(BuildContext context) {
    final p = HorizonPalette.of(context);
    final apex = HorizonPage.headerTop(context) + line;
    return Stack(
      children: [
        Positioned.fill(
          child: HorizonSky(
            tone: HorizonTone.emerald,
            apex: apex,
            light: entrance.drive(CurveTween(curve: Curves.easeOutCubic)),
          ),
        ),
        Positioned(
          top: 0,
          left: 0,
          right: 0,
          height: apex + 40,
          child: Semantics(
            label: '$streak',
            child: RepaintBoundary(
              child: CustomPaint(
                painter: JourneyNumberPainter(
                  number: streak,
                  line: apex,
                  dark: p.dark,
                  rise: entrance.drive(
                    CurveTween(
                      curve: const Interval(0, .82, curve: Curves.easeOutQuart),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        Padding(
          padding: EdgeInsets.fromLTRB(24, apex + 40, 24, 30),
          child: HorizonReveal(
            animation: entrance,
            from: .34,
            child: SizedBox(
              width: double.infinity,
              child: Column(
                children: [
                  Text(
                    JourneyWords.streakTitle(streak),
                    textAlign: TextAlign.center,
                    style: p.serif(streak == 0 ? 33 : 40),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    longest == 0
                        ? 'أتمّ وردك وتبدأ رحلتك'
                        : 'أطول سلسلة ${JourneyWords.days(longest)}',
                    textAlign: TextAlign.center,
                    style: p.sans(15.5, color: p.soft),
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}

/// Paints the number so that its feet dissolve into the light of the line.
class JourneyNumberPainter extends CustomPainter {
  JourneyNumberPainter({
    required this.number,
    required this.line,
    required this.dark,
    this.rise = kAlwaysCompleteAnimation,
  }) : super(repaint: rise);

  final int number;

  /// Height of the horizon.
  final double line;
  final bool dark;
  final Animation<double> rise;

  static const _size = 340.0;
  static const _night = [
    Color(0xFFF4FFF9),
    Color(0xFF8CF0C6),
    Color(0xFF7BE0B6),
    Color(0x0045B98C),
  ];
  static const _pearl = [
    Color(0xFF0B5A44),
    Color(0xFF07402F),
    Color(0xFF07402F),
    // Towards the green of the sky: a fading dark green turns grey over the
    // light on the line.
    Color(0x001FAE80),
  ];

  @override
  void paint(Canvas canvas, Size size) {
    if (rise.value <= 0) return;
    // The gradient belongs to the sky, not to the number: rising, the number
    // walks out of the dissolved part.
    final ink = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        stops: const [0, .55, .62, .82],
        colors: dark ? _night : _pearl,
      ).createShader(Rect.fromLTRB(0, line - 278, size.width, line + 72));
    var text = _layout(_size, ink);
    // Longer numbers get smaller and keep standing on the same line.
    final room = size.width - 56;
    if (text.width > room) {
      final smaller = _size * room / text.width;
      text.dispose();
      text = _layout(smaller, ink);
    }
    final base = text.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final feet = line + 22 + 150 * (1 - rise.value);
    text
      ..paint(canvas, Offset((size.width - text.width) / 2, feet - base))
      ..dispose();
  }

  TextPainter _layout(double size, Paint ink) => TextPainter(
    text: TextSpan(
      text: '$number',
      style: TextStyle(
        fontFamily: 'Outfit',
        fontSize: size,
        fontWeight: FontWeight.w500,
        letterSpacing: number > 9 ? -size * .03 : 0,
        foreground: ink,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout();

  @override
  bool shouldRepaint(JourneyNumberPainter old) =>
      number != old.number || line != old.line || dark != old.dark;
}
