import 'package:flutter/material.dart';

/// Colours and type of the Home page.
///
/// Dark is «الحرير»: a silk dome in an emerald night. Light is «الضي»: an
/// emerald dome under an ivory sky that gathers its green at the horizon.
@immutable
class HomeStyle {
  const HomeStyle._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.accent,
    required this.card,
    required this.cardShadow,
    required this.fill,
    required this.primary,
    required this.onPrimary,
    required this.primaryShadow,
    required this.sky,
    required this.skyGlow,
    required this.sheetShadow,
    required this.dome,
    required this.domeUnlit,
    required this.domeWidth,
  });

  static HomeStyle of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;
  final Color ground, text, soft, faint, line, accent, card, fill;
  final List<BoxShadow> cardShadow;

  /// The current prayer and the round "continue" button.
  final List<Color> primary;
  final Color onPrimary;
  final List<BoxShadow> primaryShadow;

  /// Top to bottom, then the light behind the dome, centre to edge.
  final List<Color> sky, skyGlow;
  final List<BoxShadow> sheetShadow;

  /// The same dome before and after the light reaches it.
  final String dome, domeUnlit;

  /// Width of the dome artwork on the 390 wide design; its height is
  /// [domeHeight] in both themes.
  final double domeWidth;
  static const double domeHeight = 340;

  /// Words written on the dome are ivory in both themes.
  static const onDome = Color(0xFFF7F8EC);

  static const _folder = 'assets/image/home/dome';

  static const _dark = HomeStyle._(
    dark: true,
    ground: Color(0xFF04140F),
    text: Color(0xFFEEF0E0),
    soft: Color(0xFFBFC4B6),
    faint: Color(0xFFA0A798),
    line: Color(0x21EEF0E0),
    accent: Color(0xFF7FE0B4),
    card: Color(0xFF13211C),
    cardShadow: [],
    fill: Color(0x1FFFFFFF),
    primary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    onPrimary: Color(0xFF07201A),
    primaryShadow: [],
    sky: [Color(0xFF052219), Color(0xFF06291F)],
    skyGlow: [Color(0xFF1F8A64), Color(0xFF0C5540), Color(0x000C5540)],
    sheetShadow: [],
    dome: '$_folder/dark_1.webp',
    domeUnlit: '$_folder/dark_0.webp',
    domeWidth: 420,
  );

  static const _light = HomeStyle._(
    dark: false,
    ground: Color(0xFFF9F7F0),
    text: Color(0xFF0B3529),
    soft: Color(0xFF3B574C),
    faint: Color(0xFF576C62),
    line: Color(0x1F28321E),
    accent: Color(0xFF14805C),
    card: Color(0xFFFFFFFC),
    cardShadow: [
      BoxShadow(
        color: Color(0x1F183C2C),
        blurRadius: 26,
        spreadRadius: -12,
        offset: Offset(0, 14),
      ),
      BoxShadow(color: Color(0x0D183C2C), spreadRadius: 1),
    ],
    fill: Color(0x140B3529),
    primary: [Color(0xFF1C6A51), Color(0xFF0E3D30)],
    onPrimary: Color(0xFFFAF9F1),
    primaryShadow: [
      BoxShadow(
        color: Color(0x6B0D3027),
        blurRadius: 18,
        spreadRadius: -8,
        offset: Offset(0, 10),
      ),
    ],
    sky: [Color(0xFFF9F5E9), Color(0xFFD3EBDC), Color(0xFF3FA982)],
    skyGlow: [Color(0xFFFFFEF8), Color(0xA6FFFEF8), Color(0x00FFFEF8)],
    sheetShadow: [
      BoxShadow(
        color: Color(0x47083224),
        blurRadius: 34,
        spreadRadius: -8,
        offset: Offset(0, -12),
      ),
    ],
    dome: '$_folder/light_1.webp',
    domeUnlit: '$_folder/light_0.webp',
    domeWidth: 540,
  );

  TextStyle title(double size, {Color? color}) => TextStyle(
    fontFamily: 'ThmanyahSerifDisplay',
    fontSize: size,
    fontWeight: FontWeight.w700,
    height: 1.35,
    color: color ?? text,
  );

  TextStyle sans(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    fontFamily: 'ThmanyahSans',
    fontSize: size,
    fontWeight: weight,
    height: 1.4,
    color: color ?? soft,
  );

  TextStyle number(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w400,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: weight,
    height: 1.4,
    fontFeatures: const [FontFeature.tabularFigures()],
    color: color ?? soft,
  );
}
