import 'package:flutter/material.dart';

/// Colours and type of the qibla page, dark and light.
class QiblaStyle {
  const QiblaStyle._({
    required this.dark,
    required this.ground,
    required this.sky,
    required this.horizon,
    required this.onSky,
    required this.text,
    required this.soft,
    required this.faint,
    required this.fill,
    required this.primary,
    required this.primaryShadow,
    required this.onPrimary,
    required this.disc,
    required this.discRim,
    required this.discShadow,
    required this.arrivalGlow,
    required this.kaabaShadow,
  });

  factory QiblaStyle.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;

  /// [sky] and [horizon] are only used until the shader is loaded.
  final Color ground, sky, horizon;

  final Color onSky, text, soft, faint, fill;
  final List<Color> primary;
  final List<BoxShadow> primaryShadow;
  final Color onPrimary;

  /// The circle behind the Kaaba, from its top to its foot.
  final List<Color> disc;
  final Color discRim;
  final BoxShadow discShadow, arrivalGlow;
  final Color kaabaShadow;

  static const _dark = QiblaStyle._(
    dark: true,
    ground: Color(0xFF04100E),
    sky: Color(0xFF07281F),
    horizon: Color(0xFF4CC393),
    onSky: Color(0xFFF4F6EA),
    text: Color(0xFFEEF0DF),
    soft: Color.fromRGBO(238, 240, 223, .74),
    faint: Color.fromRGBO(238, 240, 223, .58),
    fill: Color.fromRGBO(255, 255, 255, .10),
    primary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    primaryShadow: [],
    onPrimary: Color(0xFF07201A),
    disc: [Color(0xFF125541), Color(0xFF2A9672), Color(0xFF5CD3A8)],
    discRim: Color(0xFFD9FFEE),
    discShadow: BoxShadow(
      color: Color.fromRGBO(140, 240, 198, .35),
      blurRadius: 14,
    ),
    arrivalGlow: BoxShadow(
      color: Color.fromRGBO(140, 240, 198, .55),
      blurRadius: 30,
    ),
    kaabaShadow: Color.fromRGBO(2, 17, 12, .5),
  );

  static const _light = QiblaStyle._(
    dark: false,
    ground: Color(0xFFFBFAF5),
    sky: Color(0xFFFBFAF5),
    horizon: Color(0xFF7FD5B0),
    onSky: Color(0xFF07402F),
    text: Color(0xFF0C2A21),
    soft: Color.fromRGBO(12, 42, 33, .80),
    faint: Color.fromRGBO(12, 42, 33, .66),
    fill: Color.fromRGBO(14, 94, 68, .085),
    primary: [Color(0xFF0F7A59), Color(0xFF07563F)],
    primaryShadow: [
      BoxShadow(
        color: Color.fromRGBO(7, 86, 63, .38),
        blurRadius: 24,
        spreadRadius: -8,
        offset: Offset(0, 12),
      ),
    ],
    onPrimary: Color(0xFFFFFFFF),
    disc: [Color(0xFFFFFFFF), Color(0xFFF6FAF5), Color(0xFFE6F3EB)],
    discRim: Color(0xFFFFFFFF),
    discShadow: BoxShadow(
      color: Color.fromRGBO(6, 74, 56, .30),
      blurRadius: 16,
      offset: Offset(0, 6),
    ),
    arrivalGlow: BoxShadow(
      color: Color.fromRGBO(255, 255, 255, .85),
      blurRadius: 26,
    ),
    kaabaShadow: Color.fromRGBO(11, 74, 54, .28),
  );

  /// Digits come from Outfit and Arabic from ThmanyahSans, as in the app.
  static TextStyle sans(double size, Color color, {bool bold = false}) =>
      TextStyle(
        fontFamily: 'Outfit',
        fontFamilyFallback: const ['ThmanyahSans'],
        fontSize: size,
        fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
        height: 1.4,
        color: color,
      );

  static TextStyle serif(double size, Color color) => TextStyle(
    fontFamily: 'ThmanyahSerifDisplay',
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.35,
    color: color,
  );

  static TextStyle number(double size, Color color) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: FontWeight.w500,
    letterSpacing: -size * .034,
    height: 1.15,
    color: color,
  );
}
