import 'package:flutter/material.dart';
import 'package:tasbeh/core/theme/app_theme.dart';

/// Colours and type of the khatmah pages. Dark is the night horizon, light is
/// «اللؤلؤة»: an ivory sky whose colour gathers at the horizon.
@immutable
final class KhatmahStyle {
  const KhatmahStyle._({
    required this.dark,
    required this.ground,
    required this.text,
    required this.soft,
    required this.faint,
    required this.sky,
    required this.disc,
    required this.fill,
    required this.line,
    required this.accent,
    required this.track,
    required this.lit,
    required this.tile,
    required this.tilePart,
    required this.primary,
    required this.onPrimary,
    required this.primaryShadow,
    required this.sheet,
    required this.danger,
  });

  factory KhatmahStyle.of(BuildContext context) =>
      Theme.of(context).brightness == Brightness.dark ? _dark : _light;

  final bool dark;
  final Color ground, text, soft, faint;

  /// Words and round buttons that stand on the sky.
  final Color sky, disc;
  final Color fill, line, accent;

  /// The part of the horizon still to be read, and the part already lit.
  final Color track, lit;

  /// A finished juz, top to bottom, and the finished part of the current one.
  final List<Color> tile;
  final Color tilePart;
  final List<Color> primary;
  final Color onPrimary;
  final List<BoxShadow> primaryShadow;
  final Color sheet, danger;

  static const _dark = KhatmahStyle._(
    dark: true,
    ground: Color(0xFF04100E),
    text: Color(0xFFEEF0DF),
    soft: Color.fromRGBO(238, 240, 223, .74),
    faint: Color.fromRGBO(238, 240, 223, .58),
    sky: Color(0xFFF4F6EA),
    disc: Color.fromRGBO(255, 255, 255, .10),
    fill: Color.fromRGBO(238, 240, 223, .075),
    line: Color.fromRGBO(238, 240, 223, .10),
    accent: Color(0xFF7BE8BC),
    track: Color(0xB804100E),
    lit: Color(0xFFD9FFEE),
    tile: [Color(0xFF1E7A5C), Color(0xFF10483A)],
    tilePart: Color.fromRGBO(94, 220, 168, .32),
    primary: [Color(0xFFF6F8EE), Color(0xFFDDE3CE)],
    onPrimary: Color(0xFF07201A),
    primaryShadow: [],
    sheet: Color(0xFF0A1D19),
    danger: Color(0xFFFF9A8F),
  );

  static const _light = KhatmahStyle._(
    dark: false,
    ground: Color(0xFFFBFAF5),
    text: Color(0xFF0C2A21),
    soft: Color.fromRGBO(12, 42, 33, .80),
    faint: Color.fromRGBO(12, 42, 33, .66),
    sky: Color(0xFF07402F),
    disc: Color.fromRGBO(255, 255, 255, .70),
    fill: Color.fromRGBO(24, 88, 66, .085),
    line: Color.fromRGBO(20, 60, 45, .13),
    accent: Color(0xFF0F7A59),
    track: Color.fromRGBO(10, 74, 55, .16),
    lit: Color(0xFF0F7A59),
    tile: [Color(0xFF17946C), Color(0xFF0B6249)],
    tilePart: Color.fromRGBO(23, 148, 108, .30),
    primary: [Color(0xFF0F7A59), Color(0xFF064A38)],
    onPrimary: Color(0xFFFFFFFF),
    primaryShadow: [
      BoxShadow(
        color: Color.fromRGBO(6, 74, 56, .55),
        blurRadius: 26,
        spreadRadius: -12,
        offset: Offset(0, 16),
      ),
    ],
    sheet: Color(0xFFFFFFFF),
    danger: Color(0xFFB3261E),
  );

  TextStyle sans(double size, {bool bold = false, Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSans,
    fontSize: size,
    height: 1.4,
    fontWeight: bold ? FontWeight.w700 : FontWeight.w500,
    color: color ?? text,
    fontFeatures: const [FontFeature.tabularFigures()],
  );

  TextStyle serif(double size, {Color? color}) => TextStyle(
    fontFamily: AppFonts.thmanyahSerifDisplay,
    fontSize: size,
    height: 1.4,
    fontWeight: FontWeight.w700,
    color: color ?? text,
  );

  TextStyle number(
    double size, {
    Color? color,
    FontWeight weight = FontWeight.w500,
  }) => TextStyle(
    fontFamily: 'Outfit',
    fontSize: size,
    height: 1.15,
    fontWeight: weight,
    letterSpacing: size > 90 ? size * -.036 : 0,
    color: color ?? text,
    fontFeatures: const [FontFeature.tabularFigures()],
  );
}
