import 'package:flutter/painting.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

/// The colours of one sky.
class AdhanSkyColors {
  const AdhanSkyColors({
    required this.hot,
    required this.mid,
    required this.far,
    required this.top,
    required this.bottom,
    required this.ink,
    required this.button,
    this.farAmount = .3,
    this.stars = 0,
    this.side = 0,
    this.rays = 0,
  });

  /// The line itself, the glow next to it, and the last glow far away. In the
  /// light theme [mid] is the colour on the horizon and [far] deepens it.
  final Color hot, mid, far;
  final Color top, bottom;

  /// Words on this sky.
  final Color ink;

  /// Selected controls under this sky, top to bottom.
  final (Color, Color) button;
  final double farAmount, stars, side, rays;

  static AdhanSkyColors lerp(AdhanSkyColors a, AdhanSkyColors b, double t) {
    if (t <= 0) return a;
    if (t >= 1) return b;
    Color c(Color x, Color y) => Color.lerp(x, y, t)!;
    double d(double x, double y) => x + (y - x) * t;
    return AdhanSkyColors(
      hot: c(a.hot, b.hot),
      mid: c(a.mid, b.mid),
      far: c(a.far, b.far),
      top: c(a.top, b.top),
      bottom: c(a.bottom, b.bottom),
      ink: c(a.ink, b.ink),
      button: (c(a.button.$1, b.button.$1), c(a.button.$2, b.button.$2)),
      farAmount: d(a.farAmount, b.farAmount),
      stars: d(a.stars, b.stars),
      side: d(a.side, b.side),
      rays: d(a.rays, b.rays),
    );
  }
}

/// Colours and type of the adhan pages. To change the light treatment, change
/// [_light]: nothing else knows its colours.
class AdhanTheme {
  const AdhanTheme._({
    required this.dark,
    required this.prayers,
    required this.emerald,
    required this.ground,
    required this.calmTop,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.fill,
    required this.skyFill,
    required this.card,
    required this.cardLine,
    required this.cardShadow,
    required this.onButton,
    required this.switchOn,
    required this.knobOff,
    required this.dots,
    this.stop,
  });

  factory AdhanTheme.of({required bool dark}) => dark ? _dark : _light;

  final bool dark;

  /// Fajr to isha.
  final List<AdhanSkyColors> prayers;

  /// The sky of the pages that belong to no prayer.
  final AdhanSkyColors emerald;
  final Color ground, calmTop, text, soft, faint, line, fill, skyFill;
  final Color card, cardLine;
  final List<BoxShadow> cardShadow;
  final Color onButton, switchOn, knobOff;

  /// The button that ends the adhan: warm at night, whatever the prayer.
  final ((Color, Color), Color)? stop;

  /// The mark under the current prayer, and the switch of each one.
  final List<Color> dots;

  /// The sky at [position]: 1.5 is halfway from dhuhr to asr, and 5 is fajr
  /// again.
  AdhanSkyColors sky(double position) {
    final index = position.floor(), length = prayers.length;
    return AdhanSkyColors.lerp(
      prayers[index % length],
      prayers[(index + 1) % length],
      position - index,
    );
  }

  static const _night = Color(0xFFF4F6EA);
  static const _cream = (Color(0xFFF6F8EE), Color(0xFFDDE3CE));

  static const _dark = AdhanTheme._(
    dark: true,
    prayers: [
      AdhanSkyColors(
        hot: Color(0xFFFFF1E6),
        mid: Color(0xFF8E9BF0),
        far: Color(0xFFC58AB8),
        top: Color(0xFF0A0C28),
        bottom: Color(0xFF2A2458),
        ink: _night,
        button: _cream,
        stars: 1,
      ),
      AdhanSkyColors(
        hot: Color(0xFFF6FFFF),
        mid: Color(0xFF58C4CE),
        far: Color(0xFF1C7683),
        top: Color(0xFF03161B),
        bottom: Color(0xFF0C3B45),
        ink: _night,
        button: _cream,
        farAmount: .34,
        stars: .3,
      ),
      AdhanSkyColors(
        hot: Color(0xFFFFF3D6),
        mid: Color(0xFFFFB04A),
        far: Color(0xFFD8761E),
        top: Color(0xFF120E06),
        bottom: Color(0xFF3A2508),
        ink: _night,
        button: _cream,
        farAmount: .32,
        stars: .55,
        side: -1,
        rays: 1,
      ),
      AdhanSkyColors(
        hot: Color(0xFFFFF1E2),
        mid: Color(0xFFFF8A4C),
        far: Color(0xFF9C3448),
        top: Color(0xFF0B0A20),
        bottom: Color(0xFF4A1C34),
        ink: _night,
        button: _cream,
        farAmount: .42,
        stars: .5,
        side: 1,
      ),
      AdhanSkyColors(
        hot: Color(0xFFEEF4FF),
        mid: Color(0xFF7FA6F5),
        far: Color(0xFF33539E),
        top: Color(0xFF040A1C),
        bottom: Color(0xFF0F2150),
        ink: _night,
        button: _cream,
        stars: 1,
      ),
    ],
    emerald: AdhanSkyColors(
      hot: Color(0xFFF1FFF6),
      mid: Color(0xFF4CC393),
      far: Color(0xFF0F6B4D),
      top: Color(0xFF04140F),
      bottom: Color(0xFF07281F),
      ink: _night,
      button: _cream,
      farAmount: .16,
      stars: .45,
    ),
    ground: Color(0xFF04100E),
    calmTop: Color(0xFF0B2B22),
    text: Color(0xFFEEF0DF),
    soft: Color.fromRGBO(238, 240, 223, .74),
    faint: Color.fromRGBO(238, 240, 223, .56),
    line: Color.fromRGBO(238, 240, 223, .10),
    fill: Color.fromRGBO(238, 240, 223, .075),
    skyFill: Color.fromRGBO(255, 255, 255, .10),
    card: Color.fromRGBO(238, 240, 223, .052),
    cardLine: Color.fromRGBO(238, 240, 223, .08),
    cardShadow: [],
    onButton: Color(0xFF07201A),
    switchOn: Color(0xFF2E9C76),
    knobOff: Color(0xFF6E7F78),
    dots: [
      Color(0xFFA9A6F5),
      Color(0xFF6FD3DE),
      Color(0xFFFFC665),
      Color(0xFFFF9A78),
      Color(0xFF8FB2FA),
    ],
    stop: ((Color(0xFFFFF6EA), Color(0xFFF6DCC6)), Color(0xFF3A1220)),
  );

  static const _paper = Color(0xFFFBFAF6);
  static const _white = Color(0xFFFFFFFF);

  static const _light = AdhanTheme._(
    dark: false,
    prayers: [
      AdhanSkyColors(
        hot: _white,
        mid: Color(0xFFE58BB4),
        far: Color(0xFF5A58C8),
        top: _paper,
        bottom: _paper,
        ink: Color(0xFF241F66),
        button: (Color(0xFF6A62C4), Color(0xFF3E3A98)),
      ),
      AdhanSkyColors(
        hot: _white,
        mid: Color(0xFF3CC3D6),
        far: Color(0xFF0E84B8),
        top: _paper,
        bottom: _paper,
        ink: Color(0xFF08384F),
        button: (Color(0xFF1A7FA3), Color(0xFF0C5672)),
      ),
      AdhanSkyColors(
        hot: _white,
        mid: Color(0xFFFFB936),
        far: Color(0xFFD98310),
        top: _paper,
        bottom: _paper,
        ink: Color(0xFF4A2503),
        button: (Color(0xFFB0620F), Color(0xFF7E4207)),
      ),
      AdhanSkyColors(
        hot: _white,
        mid: Color(0xFFFF7F55),
        far: Color(0xFFD2476A),
        top: _paper,
        bottom: _paper,
        ink: Color(0xFF4F1130),
        button: (Color(0xFFC24661), Color(0xFF8A2547)),
      ),
      AdhanSkyColors(
        hot: _white,
        mid: Color(0xFF5F8CE6),
        far: Color(0xFF23429E),
        top: _paper,
        bottom: _paper,
        ink: Color(0xFF0F1D54),
        button: (Color(0xFF3A5DBB), Color(0xFF1D3684)),
      ),
    ],
    emerald: AdhanSkyColors(
      hot: _white,
      mid: Color(0xFF19A878),
      far: Color(0xFF0B7A57),
      top: _paper,
      bottom: _paper,
      ink: Color(0xFF07402F),
      button: (Color(0xFF1F6A53), Color(0xFF134A39)),
    ),
    ground: Color(0xFFFBFAF5),
    calmTop: Color(0xFFEAF5EE),
    text: Color(0xFF0C2A21),
    soft: Color.fromRGBO(12, 42, 33, .80),
    faint: Color.fromRGBO(12, 42, 33, .63),
    line: Color.fromRGBO(20, 60, 45, .13),
    fill: Color.fromRGBO(24, 88, 66, .085),
    skyFill: Color.fromRGBO(255, 255, 255, .72),
    card: _white,
    cardLine: Color.fromRGBO(20, 70, 52, .07),
    cardShadow: [
      BoxShadow(
        color: Color.fromRGBO(18, 66, 48, .22),
        blurRadius: 34,
        spreadRadius: -18,
        offset: Offset(0, 18),
      ),
    ],
    onButton: Color(0xFFFBFAF5),
    switchOn: Color(0xFF2E9C76),
    knobOff: Color(0xFF94A19A),
    dots: [
      Color(0xFF7C74D6),
      Color(0xFF1E9CBB),
      Color(0xFFDE8E1C),
      Color(0xFFDD5668),
      Color(0xFF3E63C2),
    ],
  );

  TextStyle sans(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
    double height = 1.4,
  }) => TextStyle(
    fontFamily: AppFonts.primary,
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    height: height,
  );

  TextStyle serif(double size, {Color? color, double height = 1.3}) =>
      TextStyle(
        fontFamily: AppFonts.expressive,
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color ?? text,
        height: height,
      );

  /// Digits of equal width: a changing number never moves its neighbours.
  /// Arabic words next to them stay in the app's own face.
  TextStyle number(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
    double height = 1.2,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontFamilyFallback: const [AppFonts.primary],
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    height: height,
    letterSpacing: spacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
