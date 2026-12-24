import 'package:flutter/painting.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

/// Colours and type of the misbaha pages. Fonts are the ones already declared
/// in the app: ThmanyahSans, ThmanyahSerifDisplay and IBM Plex (numbers).
class TasbeehTheme {
  const TasbeehTheme._({
    required this.dark,
    required this.text,
    required this.textSoft,
    required this.textFaint,
    required this.fill,
    required this.hairline,
    required this.sheet,
    required this.sheetShadow,
    required this.primary,
    required this.onPrimary,
    required this.background,
    required this.backgroundStops,
  });

  factory TasbeehTheme.of({required bool dark}) => dark ? _dark : _light;

  final bool dark;
  final Color text, textSoft, textFaint, fill, hairline, sheet, sheetShadow;
  final Color primary, onPrimary;
  final List<Color> background;
  final List<double> backgroundStops;

  static const _dark = TasbeehTheme._(
    dark: true,
    text: Color(0xFFEDF1E2),
    textSoft: Color.fromRGBO(237, 241, 226, .74),
    textFaint: Color.fromRGBO(237, 241, 226, .58),
    fill: Color.fromRGBO(237, 241, 226, .07),
    hairline: Color.fromRGBO(237, 241, 226, .26),
    sheet: Color(0xFF0A1D1A),
    sheetShadow: Color.fromRGBO(0, 0, 0, .28),
    primary: Color(0xFFEDF1E2),
    onPrimary: Color(0xFF07201A),
    background: [Color(0xFF0B2A24), Color(0xFF061614), Color(0xFF04100E)],
    backgroundStops: [0, .42, 1],
  );

  static const _light = TasbeehTheme._(
    dark: false,
    text: Color(0xFF12342A),
    textSoft: Color.fromRGBO(18, 52, 42, .76),
    textFaint: Color.fromRGBO(18, 52, 42, .64),
    fill: Color.fromRGBO(18, 52, 42, .055),
    hairline: Color.fromRGBO(18, 52, 42, .22),
    sheet: Color(0xFFFFFEFA),
    sheetShadow: Color.fromRGBO(18, 52, 42, .09),
    primary: Color(0xFF1C5845),
    onPrimary: Color(0xFFF8F7EE),
    background: [Color(0xFFDDEBDD), Color(0xFFF1F4E9), Color(0xFFF6F5EC)],
    backgroundStops: [0, .34, 1],
  );

  TextStyle sans(
    double size, {
    bool bold = false,
    Color? color,
    double height = 1.4,
  }) => TextStyle(
    fontFamily: 'ThmanyahSans',
    fontSize: size,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    color: color ?? text,
    height: height,
  );

  TextStyle serif(double size, {Color? color, double height = 1.5}) =>
      TextStyle(
        fontFamily: 'ThmanyahSerifDisplay',
        fontSize: size,
        fontWeight: FontWeight.w700,
        color: color ?? text,
        height: height,
      );

  TextStyle devotional(
    String phrase,
    double size, {
    Color? color,
    double height = 1.5,
  }) => TextStyle(
    fontFamily: AppFonts.editorialFor(phrase),
    fontSize: size,
    fontWeight: FontWeight.w400,
    color: color ?? text,
    height: height,
  );

  TextStyle number(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double spacing = 0,
    bool tabular = false,
  }) => TextStyle(
    fontFamily: 'IBMPlexSansArabic',
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    letterSpacing: spacing,
    height: 1,
    fontFeatures: tabular ? const [FontFeature.tabularFigures()] : null,
  );
}
