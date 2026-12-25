import 'package:flutter/material.dart';

/// Colours and type of the pages that sit on a horizon.
///
/// Dark is the approved night look. Light is the «pearl» treatment: an ivory
/// sky, and the colour only where the sky meets the ground.
class HorizonPalette {
  const HorizonPalette._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.fill,
    required this.button,
    required this.card,
    required this.cardLine,
    required this.cardShadow,
    required this.sheet,
    required this.accent,
    required this.gold,
    required this.primary,
    required this.onPrimary,
    required this.primaryShadow,
  });

  factory HorizonPalette.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? night : pearl;

  final bool dark;
  final Color ground, text, soft, faint, line, fill;

  /// Behind the round buttons of the header, over the sky.
  final Color button;
  final Color card, cardLine, sheet, accent, gold;
  final List<BoxShadow> cardShadow, primaryShadow;
  final List<Color> primary;
  final Color onPrimary;

  static const night = HorizonPalette._(
    dark: true,
    ground: Color(0xFF04100E),
    text: Color(0xFFEEF0DF),
    soft: Color.fromRGBO(238, 240, 223, .74),
    faint: Color.fromRGBO(238, 240, 223, .56),
    line: Color.fromRGBO(238, 240, 223, .10),
    fill: Color.fromRGBO(238, 240, 223, .075),
    button: Color.fromRGBO(238, 240, 223, .09),
    card: Color.fromRGBO(238, 240, 223, .052),
    cardLine: Color.fromRGBO(238, 240, 223, .08),
    cardShadow: [],
    sheet: Color(0xFF0A1D19),
    accent: Color(0xFF5BD6A3),
    gold: Color(0xFFD9BC84),
    primary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    onPrimary: Color(0xFF07201A),
    primaryShadow: [],
  );

  static const pearl = HorizonPalette._(
    dark: false,
    ground: Color(0xFFFBFAF5),
    text: Color(0xFF0C2A21),
    soft: Color.fromRGBO(12, 42, 33, .80),
    faint: Color.fromRGBO(12, 42, 33, .63),
    line: Color.fromRGBO(20, 60, 45, .13),
    fill: Color.fromRGBO(24, 88, 66, .085),
    button: Color.fromRGBO(255, 255, 255, .72),
    card: Color(0xFFFFFFFF),
    cardLine: Color.fromRGBO(20, 70, 52, .07),
    cardShadow: [
      BoxShadow(
        color: Color.fromRGBO(18, 66, 48, .22),
        blurRadius: 34,
        spreadRadius: -18,
        offset: Offset(0, 18),
      ),
    ],
    sheet: Color(0xFFFFFFFF),
    accent: Color(0xFF14785A),
    gold: Color(0xFF8A6218),
    primary: [Color(0xFF1F6A53), Color(0xFF134A39)],
    onPrimary: Color(0xFFF7F5EC),
    primaryShadow: [
      BoxShadow(
        color: Color.fromRGBO(19, 74, 57, .45),
        blurRadius: 24,
        spreadRadius: -10,
        offset: Offset(0, 14),
      ),
    ],
  );

  TextStyle sans(double size, {Color? color, bool bold = false}) => TextStyle(
    fontFamily: 'ThmanyahSans',
    fontSize: size,
    height: 1.4,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    color: color ?? text,
  );

  TextStyle serif(double size, {Color? color}) => TextStyle(
    fontFamily: 'ThmanyahSerifDisplay',
    fontSize: size,
    height: 1.35,
    fontWeight: FontWeight.w700,
    color: color ?? text,
  );

  TextStyle number(double size, {Color? color, FontWeight? weight}) =>
      TextStyle(
        fontFamily: 'Outfit',
        fontSize: size,
        height: 1.2,
        fontWeight: weight ?? FontWeight.w500,
        color: color ?? text,
      );
}
