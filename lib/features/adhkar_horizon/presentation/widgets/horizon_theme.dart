import 'package:flutter/painting.dart';

/// Colours and type of the adhkar pages. Fonts are the ones the app declares:
/// ThmanyahSans, ThmanyahSerifDisplay, Outfit (numbers) and Amiri; the mushaf
/// hand comes from part 2.
class HorizonTheme {
  const HorizonTheme._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.fill,
    required this.field,
    required this.fieldLine,
    required this.outline,
    required this.card,
    required this.cardOpen,
    required this.cardLifted,
    required this.cardLine,
    required this.cardShadow,
    required this.primary,
    required this.primaryShadow,
    required this.onPrimary,
    required this.duas,
    required this.sheet,
    required this.sheetLine,
    required this.scrim,
    required this.kept,
    required this.onKept,
    required this.match,
    required this.counter,
    required this.counterFill,
  });

  factory HorizonTheme.of({required bool dark}) => dark ? _dark : _light;

  final bool dark;
  final Color ground, text, soft, faint, line, fill, field, fieldLine, outline;
  final Color card, cardOpen, cardLifted, cardLine;
  final List<BoxShadow> cardShadow;
  final List<Color> primary;
  final List<BoxShadow> primaryShadow;
  final Color onPrimary;

  /// The card that opens Hisn al-Muslim, top to bottom.
  final List<Color> duas;
  final List<Color> sheet;
  final Color sheetLine, scrim;

  /// "في المفضلة".
  final Color kept, onKept;
  final Color match, counter, counterFill;

  static const _dark = HorizonTheme._(
    dark: true,
    ground: Color(0xFF04100E),
    text: Color(0xFFEDF1E2),
    soft: Color.fromRGBO(237, 241, 226, .74),
    faint: Color.fromRGBO(237, 241, 226, .58),
    line: Color.fromRGBO(237, 241, 226, .09),
    fill: Color.fromRGBO(237, 241, 226, .07),
    field: Color.fromRGBO(237, 241, 226, .08),
    fieldLine: Color.fromRGBO(237, 241, 226, .5),
    outline: Color.fromRGBO(237, 241, 226, .2),
    card: Color.fromRGBO(237, 241, 226, .052),
    cardOpen: Color.fromRGBO(237, 241, 226, .085),
    cardLifted: Color(0xFF14302A),
    cardLine: Color.fromRGBO(237, 241, 226, .09),
    cardShadow: [],
    primary: [Color(0xFFEDF1E2), Color(0xFFEDF1E2)],
    primaryShadow: [],
    onPrimary: Color(0xFF07201A),
    duas: [Color(0xFF0C2A22), Color(0xFF071B16)],
    sheet: [Color(0xFF10302A), Color(0xFF081B17), Color(0xFF05130F)],
    sheetLine: Color.fromRGBO(237, 241, 226, .13),
    scrim: Color.fromRGBO(2, 8, 6, .62),
    kept: Color(0xFF17503C),
    onKept: Color(0xFFEAF6EC),
    match: Color(0xFF7FE0EC),
    counter: Color.fromRGBO(169, 139, 240, .16),
    counterFill: Color.fromRGBO(169, 139, 240, .36),
  );

  static const _light = HorizonTheme._(
    dark: false,
    ground: Color(0xFFF7F5EC),
    text: Color(0xFF0F2F26),
    soft: Color.fromRGBO(15, 47, 38, .74),
    faint: Color.fromRGBO(15, 47, 38, .64),
    line: Color.fromRGBO(60, 52, 24, .11),
    fill: Color.fromRGBO(82, 70, 30, .075),
    field: Color.fromRGBO(82, 70, 30, .065),
    fieldLine: Color.fromRGBO(15, 47, 38, .45),
    outline: Color.fromRGBO(15, 47, 38, .2),
    card: Color(0xFFFFFDF7),
    cardOpen: Color(0xFFFFFDF7),
    cardLifted: Color(0xFFFFFFFF),
    cardLine: Color.fromRGBO(60, 52, 24, .075),
    cardShadow: [
      BoxShadow(
        color: Color.fromRGBO(60, 52, 24, .11),
        blurRadius: 22,
        spreadRadius: -10,
        offset: Offset(0, 10),
      ),
    ],
    primary: [Color(0xFF174A3C), Color(0xFF0D3027)],
    primaryShadow: [
      BoxShadow(
        color: Color.fromRGBO(13, 48, 39, .42),
        blurRadius: 22,
        spreadRadius: -11,
        offset: Offset(0, 12),
      ),
    ],
    onPrimary: Color(0xFFF7F5EC),
    duas: [Color(0xFFE3EEE2), Color(0xFFFFFDF7)],
    sheet: [Color(0xFFFFFEFA), Color(0xFFFFFEFA), Color(0xFFFFFEFA)],
    sheetLine: Color.fromRGBO(60, 52, 24, .08),
    scrim: Color.fromRGBO(18, 52, 42, .38),
    kept: Color(0xFFDCEFE2),
    onKept: Color(0xFF14533F),
    match: Color(0xFF0B7A8C),
    counter: Color.fromRGBO(120, 92, 200, .12),
    counterFill: Color.fromRGBO(120, 92, 200, .26),
  );

  /// Words that sit on the sky instead of the ground. [day] is the softness of
  /// the sky under them in the light theme.
  Color onSky(double day) =>
      dark ? text : Color.lerp(const Color(0xFFFBFAF3), text, day)!;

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

  TextStyle number(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    height: 1.2,
  );
}
