import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

/// Where the moon rests in each view, in design units (390 wide).
abstract final class CalendarLayout {
  static const width = 390.0, maxWidth = 460.0;

  static const nightMoon = Rect.fromLTWH(-15, -128, 420, 420);
  static const nightSky = 660.0;

  /// The top of the horizon, and its radius.
  static const horizon = 250.0, horizonRadius = 560.0;
  static const monthSky = 844.0;

  static const weekCell = 51.7;
  static const monthRow = 49.0;
}

/// Colours of the calendar in one theme.
///
/// Dark is a night sky. Light is the hour the full moon rises: an ivory sky,
/// a warm veil and a silver blue at the horizon. The moon keeps its own colour
/// in both.
class CalendarStyle {
  const CalendarStyle._({
    required this.dark,
    required this.ground,
    required this.ink,
    required this.text,
    required this.soft,
    required this.faint,
    required this.line,
    required this.nightButton,
    required this.monthButton,
    required this.buttonShadow,
    required this.week,
    required this.weekShadow,
    required this.selected,
    required this.onSelected,
    required this.selectedShadow,
    required this.ring,
    required this.sheet,
    required this.monthMoon,
    required this.moon,
  });

  factory CalendarStyle.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;
  final Color ground;

  /// The big number and the month's name; then the other words.
  final Color ink, text, soft, faint, line;
  final Color nightButton, monthButton;
  final List<BoxShadow> buttonShadow;

  /// The capsule behind the chosen day of the week.
  final Color week;
  final List<BoxShadow> weekShadow;

  final List<Color> selected;
  final Color onSelected;
  final List<BoxShadow> selectedShadow;

  /// Around the white days.
  final Color ring;
  final Color sheet;
  final Rect monthMoon;
  final MoonTones moon;

  static const _dark = CalendarStyle._(
    dark: true,
    ground: Color(0xFF04100E),
    ink: Color(0xFFEEF0DF),
    text: Color(0xFFEEF0DF),
    soft: Color.fromRGBO(238, 240, 223, .74),
    faint: Color.fromRGBO(238, 240, 223, .56),
    line: Color.fromRGBO(238, 240, 223, .10),
    nightButton: Color.fromRGBO(9, 25, 21, .90),
    monthButton: Color.fromRGBO(238, 240, 223, .075),
    buttonShadow: [],
    week: Color.fromRGBO(238, 240, 223, .075),
    weekShadow: [],
    selected: [Color(0xFFFFFDF2), Color(0xFFDAD5C2)],
    onSelected: Color(0xFF1B1A12),
    selectedShadow: [],
    ring: Color.fromRGBO(226, 220, 196, .55),
    sheet: Color(0xFF0A1D19),
    monthMoon: Rect.fromLTWH(145, 98, 100, 100),
    moon: MoonTones(
      tone: 0,
      lift: 0,
      soft: .34,
      low: Color(0xFF5C5850),
      mid: Color(0xFFBEB9AD),
      high: Color(0xFFFFFEF9),
      shade: Color.fromRGBO(8, 18, 16, .72),
      shadow: Color(0x00000000),
      halo: Color.fromRGBO(246, 240, 218, .30),
    ),
  );

  static const _light = CalendarStyle._(
    dark: false,
    ground: Color(0xFFFBFAF6),
    ink: Color(0xFF1B2430),
    text: Color(0xFF1B2430),
    soft: Color.fromRGBO(27, 36, 48, .80),
    faint: Color.fromRGBO(27, 36, 48, .64),
    line: Color.fromRGBO(27, 36, 48, .12),
    nightButton: Color.fromRGBO(255, 255, 255, .86),
    monthButton: Color.fromRGBO(255, 255, 255, .86),
    buttonShadow: [
      BoxShadow(
        color: Color.fromRGBO(40, 36, 30, .26),
        blurRadius: 18,
        spreadRadius: -8,
        offset: Offset(0, 8),
      ),
    ],
    week: Color(0xFFFFFFFF),
    weekShadow: [
      BoxShadow(
        color: Color.fromRGBO(40, 52, 78, .36),
        blurRadius: 26,
        spreadRadius: -14,
        offset: Offset(0, 14),
      ),
    ],
    selected: [Color(0xFF283445), Color(0xFF1B2430)],
    onSelected: Color(0xFFFBFAF5),
    selectedShadow: [
      BoxShadow(
        color: Color.fromRGBO(27, 36, 48, .50),
        blurRadius: 18,
        spreadRadius: -8,
        offset: Offset(0, 10),
      ),
    ],
    ring: Color.fromRGBO(27, 36, 48, .38),
    sheet: Color(0xFFFFFFFF),
    monthMoon: Rect.fromLTWH(139, 92, 112, 112),
    moon: MoonTones(
      tone: 1,
      lift: .42,
      soft: .14,
      low: Color(0xFF7F7A70),
      mid: Color(0xFFC6C1B5),
      high: Color(0xFFFFFDF6),
      shade: Color.fromRGBO(184, 193, 209, .88),
      shadow: Color.fromRGBO(60, 54, 48, .30),
      halo: Color.fromRGBO(255, 254, 248, .95),
    ),
  );

  TextStyle sans(double size, {bool bold = false, Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSans,
    fontSize: size,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    color: color ?? text,
    height: 1.4,
  );

  TextStyle serif(double size, {Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSerifDisplay,
    fontSize: size,
    fontWeight: FontWeight.w700,
    color: color ?? text,
    height: 1.4,
  );

  TextStyle number(
    double size, {
    FontWeight weight = FontWeight.w500,
    Color? color,
    double height = 1.2,
    double spacing = 0,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    fontWeight: weight,
    color: color ?? text,
    height: height,
    letterSpacing: spacing,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}

/// How `shaders/moon.frag` tints the one picture of the moon.
class MoonTones {
  const MoonTones({
    required this.tone,
    required this.lift,
    required this.soft,
    required this.low,
    required this.mid,
    required this.high,
    required this.shade,
    required this.shadow,
    required this.halo,
  });

  final double tone, lift, soft;
  final Color low, mid, high, shade, shadow, halo;
}
